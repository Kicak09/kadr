// The whole way needs the media frameworks and the folders of the app.
#if canImport(AVFoundation)
import AVFoundation
import XCTest
@testable import Kadr

/// Files that are lost and found again, exports that are interrupted, and work that is not wanted any more.
@MainActor
final class SafekeepingTests: XCTestCase {
    private func wait(_ seconds: Double = 60, until isDone: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !isDone() {
            guard Date() < end else { return XCTFail("Waited \(seconds) s for nothing") }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    /// The sample film with recordings of its own, so that deleting them takes nothing from other tests
    private func film() async throws -> (film: ProjectDocument, media: UUID, file: URL) {
        var film = try await ExportPipelineTests.sampleProject()
        (film.overlays, film.titles, film.audioClips, film.captionsVisible) = ([], [], [], false)
        let id = film.clips[0].mediaID
        let name = "test-\(UUID().uuidString).mov"
        let file = AppFolders.media.appendingPathComponent(name)
        try FileManager.default.copyItem(at: AppFolders.media.appendingPathComponent("test-clip.mov"), to: file)
        film.media[id]?.fileName = name
        return (film, id, file)
    }

    func testALostRecorderSoundIsNoticedAndReplaced() async throws {
        var (film, id, file) = try await self.film()
        defer { try? FileManager.default.removeItem(at: file) }
        film.voice.masteringEnabled = false
        film.media[id]?.externalAudio = ExternalAudioLink(fileName: "nie-ma.wav", offset: 0, confidence: 1, duration: 3)
        let title = L.Browser.recorderSound(film.media[id]?.title ?? "")
        XCTAssertEqual(film.missingMedia.map(\.title), [title])
        // The preview goes on with the sound of the camera.
        let build = try await CompositionBuilder.build(film, requiresMastering: false)
        let tracks = try await build.composition.loadTracks(withMediaType: .audio)
        XCTAssertFalse(tracks.isEmpty)
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        do {
            try await VideoExporter.export(film, lut: nil, settings: ExportSettings(codec: .h264), to: target) { _ in }
            XCTFail("A film without its sound must not be exported unnoticed")
        } catch { XCTAssertEqual(error as? KadrError, .missingFile(title)) }
        film.replaceSound("nie-ma.wav", with: file.lastPathComponent, duration: 3)
        XCTAssertTrue(film.missingMedia.isEmpty)
        XCTAssertEqual(film.media[id]?.playable, film.media[id])
    }

    func testALostPictureBehindAShotIsNoticed() async throws {
        var (film, _, file) = try await self.film()
        defer { try? FileManager.default.removeItem(at: file) }
        let ground = MediaItem(kind: .image, fileName: "nie-ma.png", title: "Tło")
        film.media[ground.id] = ground
        film.clips[0].backdrop = Backdrop(style: .picture, pictureID: ground.id)
        XCTAssertEqual(film.missingMedia.map(\.title), ["Tło"])
    }

    func testAnInterruptedExportStartsAgain() async throws {
        let (film, _, file) = try await self.film()
        let state = AppState()
        state.edit { $0 = film }
        var tries = 0
        state.makeFilm = { _, _, _, url, _ in
            tries += 1
            if tries == 1 {
                state.leave()
                state.comeBack()
                throw NSError(domain: "AVFoundationErrorDomain", code: -11847)
            }
            try Data([1]).write(to: url)
            return nil
        }
        let before = Set(state.finished.map(\.id))
        state.exportVideo(ExportSettings(codec: .h264))
        XCTAssertNotNil(state.job)
        try await wait { state.job == nil }
        XCTAssertEqual(tries, 2)
        XCTAssertNil(state.message)
        let new = state.finished.filter { !before.contains($0.id) }
        XCTAssertEqual(new.count, 1)
        new.forEach { state.deleteFinished($0.id) }
        state.deleteProject(state.document.id)
        try? FileManager.default.removeItem(at: file)
    }

    func testAFailureThatIsNoInterruptionIsTold() async throws {
        let (film, _, file) = try await self.film()
        let state = AppState()
        state.edit { $0 = film }
        var tries = 0
        state.makeFilm = { _, _, _, _, _ in tries += 1; state.leave(); state.comeBack(); throw KadrError.diskFull(5) }
        state.exportVideo(ExportSettings(codec: .h264))
        try await wait { state.job == nil }
        XCTAssertEqual(tries, 1, "A full disk stays full after the return")
        XCTAssertEqual(state.message, KadrError.diskFull(5).localizedDescription)
        state.deleteProject(state.document.id)
        try? FileManager.default.removeItem(at: file)
    }

    func testTheOpenFilmIsSavedAndDeletedWithItsRecordings() async throws {
        let (film, _, file) = try await self.film()
        let state = AppState()
        state.newProject()
        state.edit { $0.media = film.media; $0.clips = film.clips }
        state.edit { $0.name = "Do usunięcia" }
        let id = state.document.id
        state.leave()
        state.store.finish()
        XCTAssertEqual(state.store.load(id)?.name, "Do usunięcia")
        let undo = AppFolders.undo.appendingPathComponent(id.uuidString + ".json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: undo.path))
        state.deleteProject(id)
        state.store.finish()
        XCTAssertNotEqual(state.document.id, id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: state.store.url(id).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: undo.path))
        if state.store.filesInUse() != nil { XCTAssertFalse(FileManager.default.fileExists(atPath: file.path)) }
        try? FileManager.default.removeItem(at: file)
        state.deleteProject(state.document.id)
    }

    /// Five quick touches of a setting leave one new file.
    func testOnlyTheLastSettingIsMastered() async throws {
        let sound = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: sound) }
        // Long enough that no pass is ready before the next touch.
        try {
            let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false))
            let file = try AVAudioFile(forWriting: sound, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480_000))
            buffer.frameLength = 480_000
            let data = try XCTUnwrap(buffer.floatChannelData)
            for frame in 0..<480_000 { data[0][frame] = Float(sin(Double(frame) * 0.03) * 0.2) }
            for _ in 0..<30 { try file.write(from: buffer) }
        }()
        let engine = AudioMasteringEngine()
        let all = (0..<5).map { number in var settings = VoicePreset.iphone.settings; settings.presenceDB = Double(number) + 0.123; return settings }
        let targets = all.map { AudioMasteringEngine.targetURL(for: sound, preset: .iphone, settings: $0) }
        defer { for target in targets { try? FileManager.default.removeItem(at: target) } }
        var passes: [Task<URL, any Error>] = []
        for (settings, target) in zip(all, targets) {
            await engine.keep(only: [target])
            passes.append(Task { try await engine.master(sound, preset: .iphone, settings: settings, isNeeded: false) })
            try await Task.sleep(for: .milliseconds(60))
        }
        for pass in passes { _ = try? await pass.value }
        XCTAssertEqual(targets.map { FileManager.default.fileExists(atPath: $0.path) }, [false, false, false, false, true])

        // An export keeps its pass, whatever is touched meanwhile.
        try FileManager.default.removeItem(at: targets[4])
        let export = Task { try await engine.master(sound, preset: .iphone, settings: all[4]) }
        try await Task.sleep(for: .milliseconds(60))
        await engine.keep(only: [])
        let ready = try await export.value
        XCTAssertTrue(FileManager.default.fileExists(atPath: ready.path))
    }

    func testDescriptionsOfPacksAreReadOnce() {
        let first = PackLibrary.installed()
        let reads = PackLibrary.readDescriptions
        XCTAssertEqual(PackLibrary.installed(), first)
        FontLibraryManager.shared.reload()
        XCTAssertEqual(PackLibrary.readDescriptions, reads)
    }
}
#endif

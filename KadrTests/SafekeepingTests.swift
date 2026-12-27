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
        try await wait { !state.isCleaning }
        XCTAssertNotEqual(state.document.id, id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: state.store.url(id).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: undo.path))
        if state.store.filesInUse() != nil { XCTAssertFalse(FileManager.default.fileExists(atPath: file.path)) }
        try? FileManager.default.removeItem(at: file)
        state.deleteProject(state.document.id)
    }

    /// The film is ready while the app is away: the next start must not make it again.
    func testAnExportThatEndsWhileAwayLeavesNoNote() async throws {
        let (film, _, file) = try await self.film()
        let state = AppState()
        state.edit { $0 = film }
        var noted = false
        state.makeFilm = { _, _, _, url, _ in
            state.leave()
            noted = UserDefaults.standard.data(forKey: "exports.waiting") != nil
            try Data([1]).write(to: url)
            return nil
        }
        let before = Set(state.finished.map(\.id))
        state.exportVideo(ExportSettings(codec: .h264))
        try await wait { state.job == nil }
        XCTAssertTrue(noted, "closed in the middle it goes on after the next start")
        XCTAssertNil(UserDefaults.standard.data(forKey: "exports.waiting"))
        XCTAssertEqual(state.finished.filter { !before.contains($0.id) }.count, 1, state.message ?? "")
        state.comeBack()
        state.finished.filter { !before.contains($0.id) }.forEach { state.deleteFinished($0.id) }
        state.deleteProject(state.document.id)
        try await wait { !state.isCleaning }
        try? FileManager.default.removeItem(at: file)
    }

    /// A film that waits in the row of the export may be deleted, its recordings stay until the export is over.
    func testDeletingAFilmKeepsWhatARunningExportNeeds() async throws {
        let (film, _, file) = try await self.film()
        let state = AppState()
        state.newProject()
        state.edit { $0.media = film.media; $0.clips = film.clips }
        let id = state.document.id
        state.newProject()
        var goesOn = false
        state.makeFilm = { _, _, _, _, _ in
            while !goesOn { try await Task.sleep(for: .milliseconds(20)) }
            throw KadrError.diskFull(5)
        }
        state.exportProjects([id], ExportSettings(codec: .h264))
        XCTAssertNotNil(state.job)
        try await Task.sleep(for: .milliseconds(200))
        state.deleteProject(id)
        XCTAssertTrue(state.isCleaning)
        try await wait { !state.isCleaning }
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        goesOn = true
        try await wait { state.job == nil }
        try? FileManager.default.removeItem(at: file)
        state.deleteProject(state.document.id)
        try await wait { !state.isCleaning }
    }

    func testCleaningKeepsTheFilesOfAWrittenProject() async throws {
        let state = AppState()
        let name = "test-\(UUID().uuidString)"
        let places = ["\(name)-a.wav", "\(name)-b.wav"].map { AppFolders.media.appendingPathComponent($0) }
        for url in places { try Data([1]).write(to: url) }
        let project = AppFolders.exports.appendingPathComponent(name + ".fcpxml")
        try "<media-rep src=\"\(places[0].absoluteString)\"/>".write(to: project, atomically: true, encoding: .utf8)
        let canClean = state.store.filesInUse() != nil
        state.deleteUnusedFiles()
        try await wait { !state.isCleaning }
        XCTAssertTrue(FileManager.default.fileExists(atPath: places[0].path))
        if canClean { XCTAssertFalse(FileManager.default.fileExists(atPath: places[1].path)) }
        for url in places + [project] { try? FileManager.default.removeItem(at: url) }
    }

    func testTypingWithAPauseIsOneStep() async throws {
        let state = AppState()
        state.newProject()
        state.edit { $0.name = "Przed" }
        var gesture = EditGesture(state.document)
        state.edit(&gesture) { $0.name = "1" }
        try await Task.sleep(for: .seconds(1.2))
        state.edit(&gesture) { $0.name = "12" }
        state.undo()
        XCTAssertEqual(state.document.name, "Przed")
        // After "Cofnij" typing is a new step.
        state.edit(&gesture) { $0.name = "3" }
        state.undo()
        XCTAssertEqual(state.document.name, "Przed")
        state.deleteProject(state.document.id)
        try await wait { !state.isCleaning }
    }

    /// Saved again under the same name, the element comes back with its new picture.
    func testAnElementSavedAgainComesBackAsItIsNow() async throws {
        let (film, _, file) = try await self.film()
        let state = AppState()
        state.edit { $0 = film }
        let name = "test-\(UUID().uuidString.prefix(8))"
        var files = [file]
        func save(_ width: Int, _ height: Int) throws {
            let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            let url = AppFolders.media.appendingPathComponent("\(name)-\(width).png")
            try FilmSampler.write(XCTUnwrap(context.makeImage()), to: url)
            files.append(url)
            let item = MediaItem(kind: .image, fileName: url.lastPathComponent, title: name, width: Double(width), height: Double(height))
            let clip = OverlayClip(mediaID: item.id, start: 0, duration: 1)
            state.edit { $0.media[item.id] = item; $0.overlays = [clip] }
            state.saveTemplate(clip, named: name)
        }
        func added() async throws -> MediaItem? {
            state.edit { $0.overlays = [] }
            let own = try XCTUnwrap(state.packs.first { $0.id == PackLibrary.ownID })
            state.addGraphic(try XCTUnwrap(own.graphics.first { $0.name == name }), of: own)
            try await wait { !state.document.overlays.isEmpty }
            return state.document.overlays.first.flatMap { state.document.media[$0.mediaID] }
        }
        try save(40, 20)
        let first = try await added()
        XCTAssertEqual(first?.width, 40)
        let again = try await added()
        XCTAssertEqual(again?.id, first?.id, "the same picture is not copied twice")
        try save(20, 40)
        let second = try await added()
        XCTAssertEqual(second?.width, 20)
        XCTAssertEqual(second?.height, 40)
        try PackLibrary.updateOwn { pack in
            for old in pack.graphics where old.name == name { try? FileManager.default.removeItem(at: PackLibrary.effectURL(old.file, of: pack)) }
            pack.graphics.removeAll { $0.name == name }
        }
        state.deleteProject(state.document.id)
        try await wait { !state.isCleaning }
        for url in files { try? FileManager.default.removeItem(at: url) }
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
            for _ in 0..<4 { try file.write(from: buffer) }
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

import AVFoundation
import SwiftUI
import VideoToolbox
import XCTest
@testable import Kadr

/// Runs the real compositor, mixer and encoder on a generated clip. Skipped on machines without Metal.
@MainActor
final class ExportPipelineTests: XCTestCase {
    override func setUp() async throws {
        try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "No Metal device")
    }

    func testExportsEditedFilm() async throws {
        XCTAssertNotNil(MetalContext.shared, "Shaders did not load")
        var document = try await Self.sampleProject()
        let expected = document.edl.duration
        XCTAssertEqual(expected, 4.5, accuracy: 0.05, "The cut second shortens the film; the dissolve uses trimmed picture")
        document.look = LookPreset.nostalgia35.parameters
        let url = AppFolders.exports.appendingPathComponent("test.mp4")
        try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .h264), to: url) { _ in }

        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, expected, accuracy: 0.15)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let size = try await track.load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 1080, height: 1920))
        let sound = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(sound.count, 1)

        let brightness = try await Self.brightness(of: url, at: 1)
        XCTAssertGreaterThan(brightness, 0.08)
        XCTAssertLessThan(brightness, 0.95)
    }

    func testOriginalAndLookDiffer() async throws {
        var document = try await Self.sampleProject()
        document.captionsVisible = false
        document.titles = []
        let url = AppFolders.exports.appendingPathComponent("noir.mp4")
        document.look = LookPreset.noir.parameters
        try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .h264), to: url) { _ in }
        let pixels = try await Self.pixels(of: url, at: 0.8)
        let colourfulness = pixels.map { Double(max($0.x, $0.y, $0.z) - min($0.x, $0.y, $0.z)) }.reduce(0, +) / Double(pixels.count)
        XCTAssertLessThan(colourfulness, 0.03, "Noir must be grey")
    }

    /// The paused preview must show a frame, keep a seek made while it was still building, and follow a new look.
    func testPreviewShowsFramesAndFollowsEdits() async throws {
        var document = try await Self.sampleProject()
        let engine = PreviewEngine()
        engine.rebuild(document, lut: nil) { RenderOptions() }
        engine.seek(to: 1)
        let first = try await Self.nextFrame(of: engine)
        XCTAssertEqual(engine.currentTime, 1, accuracy: 0.001)
        XCTAssertGreaterThan(first.brightness, 0.05, "Black preview")
        document.look = LookPreset.noir.parameters
        engine.refresh(document, lut: nil, options: RenderOptions())
        let second = try await Self.nextFrame(of: engine)
        XCTAssertGreaterThan(first.colour, 0.05)
        XCTAssertLessThan(second.colour, first.colour / 2, "The new look is not visible while paused")
    }

    /// Light laid over the film at the playhead: the film stays below it.
    func testAPreviewWithLightOverItIsNotBlack() async throws {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Packs/analog.kadrpack")
        let pack = try PackLibrary.install(source)
        let state = AppState()
        defer { state.deleteProject(state.document.id) }
        let film = try await Self.sampleProject()
        state.edit { $0 = film }
        state.reloadPacks()
        state.setFormat(.portrait)
        state.preview.seek(to: 0.2)
        for (index, mode) in [Cutout.Mode.none, .screen].enumerated() {
            state.edit { film in
                film.overlays.removeAll()
                (film.clips[0].cutout.mode, film.clips[0].backdrop.style) = (mode, mode == .none ? .black : .color)
                film.look = pack.looks[index * 4].look
            }
            state.addEffect(try XCTUnwrap(pack.effects.first), of: pack)
            try await Self.wait { state.document.overlays.contains { $0.blend == .screen } }
            try await Self.wait { !state.preview.isBuilding }
            for time in [0.2, 0.6, 0.2] {
                state.preview.seek(to: time)
                let frame = try await Self.nextFrame(of: state.preview)
                print("CHECK light over the film: \(mode) at \(time): \(frame.brightness), failed \(RenderMeter.shared.take().error ?? "nothing")")
                XCTAssertGreaterThan(frame.brightness, 0.05, "\(mode) at \(time)")
            }
            // The exported film goes through the same renderer, but without the preview.
            let sampler = await AppState.sampler(state.document, nil)
            let exported = try await FilmSampler.picture(try XCTUnwrap(sampler), at: 0.6)
            let pixels = AutoLookAnalyzer.linearPixels(of: exported.value)
            let light = pixels.map { Double($0.x + $0.y + $0.z) / 3 }.reduce(0, +) / Double(max(pixels.count, 1))
            print("CHECK light over the finished film: \(mode): \(light)")
            XCTAssertGreaterThan(light, 0.05)
        }
    }

    // MARK: Fluid work

    private static func buffer(_ width: Int, _ height: Int) throws -> CVPixelBuffer { try XCTUnwrap(LookThumbnailer.buffer(width: width, height: height)) }

    func testRenderersShareKernelsAndPictures() throws {
        let context = try XCTUnwrap(MetalContext.shared)
        XCTAssertTrue(try context.store() === context.store())
    }

    /// A title that rests is written once, and a kept one is the same picture as a fresh one.
    func testARestingTitleIsDrawnOnce() throws {
        let context = try XCTUnwrap(MetalContext.shared)
        var title = TitleClip(text: "Rozdział pierwszy", start: 0, duration: 6, style: CaptionStyle())
        title.style.backing = CaptionStyle.automaticBacking
        var snapshot = RenderSnapshot()
        snapshot.titles = [RenderSnapshot.Text(cue: title.cue, style: title.style)]
        snapshot.duration = 6
        func bytes(_ buffer: CVPixelBuffer) -> Data {
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
            return CVPixelBufferGetBaseAddress(buffer).map { Data(bytes: $0, count: CVPixelBufferGetBytesPerRow(buffer) * CVPixelBufferGetHeight(buffer)) } ?? Data()
        }
        let (kept, output) = (try RenderPipeline(context: context), try Self.buffer(270, 480))
        try kept.render(snapshot: snapshot, time: 0.2, frameIndex: 0, output: output) { _ in nil }
        _ = RenderMeter.shared.take()
        for frame in 0..<60 { try kept.render(snapshot: snapshot, time: 2.5 + Double(frame) / 30, frameIndex: 1, output: output) { _ in nil } }
        XCTAssertEqual(RenderMeter.shared.take().texts, 1)
        let fresh = try Self.buffer(270, 480)
        try RenderPipeline(context: context).render(snapshot: snapshot, time: 2.5 + 59.0 / 30, frameIndex: 1, output: fresh) { _ in nil }
        XCTAssertEqual(bytes(output), bytes(fresh))
        // Every change is seen.
        snapshot.titles[0].style.textColor = RGBAColor(hex: 0xFF0000)
        try kept.render(snapshot: snapshot, time: 3, frameIndex: 1, output: output) { _ in nil }
        XCTAssertNotEqual(bytes(output), bytes(fresh))
    }

    /// Frames that overlap on the graphics processor show the same as frames that wait for each other, also while a text writes over its last picture.
    func testOverlappingFramesShowTheSame() async throws {
        let context = try XCTUnwrap(MetalContext.shared)
        var style = CaptionStyle()
        style.animation = .trackingCollapse
        let title = TitleClip(text: "Każda litera", start: 0, duration: 3, style: style)
        var snapshot = RenderSnapshot()
        snapshot.titles = [RenderSnapshot.Text(cue: title.cue, style: title.style)]
        snapshot.duration = 3
        func bytes(_ buffer: CVPixelBuffer) -> Data {
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
            return CVPixelBufferGetBaseAddress(buffer).map { Data(bytes: $0, count: CVPixelBufferGetBytesPerRow(buffer) * CVPixelBufferGetHeight(buffer)) } ?? Data()
        }
        let (fluid, waiting) = (try RenderPipeline(context: context), try RenderPipeline(context: context))
        let pictures = try (0..<24).map { _ in (try Self.buffer(270, 480), try Self.buffer(270, 480)) }
        let done = expectation(description: "All frames are finished")
        done.expectedFulfillmentCount = pictures.count
        for (index, picture) in pictures.enumerated() {
            try fluid.render(snapshot: snapshot, time: Double(index) / 30, frameIndex: 1, output: picture.0, sourceFrame: { _ in nil }, completion: { error in
                XCTAssertNil(error)
                done.fulfill()
            })
            try waiting.render(snapshot: snapshot, time: Double(index) / 30, frameIndex: 1, output: picture.1) { _ in nil }
        }
        await fulfillment(of: [done], timeout: 20)
        for (index, picture) in pictures.enumerated() { XCTAssertEqual(bytes(picture.0), bytes(picture.1), "\(index)") }
    }

    /// While a slider moves, a film of two hours is described anew with every step. The limit is generous: a slow machine passes.
    func testALongFilmIsDescribedInTime() {
        var film = ProjectDocument(name: "Test", recipe: .essay)
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 7200, width: 1920, height: 1080)
        item.transcript = (0..<18_000).map { TranscriptWord(text: "słowo\($0)", start: Double($0) * 0.4, end: Double($0) * 0.4 + 0.3) }
        film.media[item.id] = item
        film.clips = (0..<600).map { VideoClip(mediaID: item.id, sourceStart: Double($0) * 12, sourceEnd: Double($0) * 12 + 11) }
        let cut = CutFilm(film)
        let build = TimelineBuild(composition: AVMutableComposition(), audioMix: AVMutableAudioMix(), segments: [], overlays: [], duration: cut.edl.duration)
        let started = Date()
        let snapshot = CompositionBuilder.snapshot(film, cut: cut, build: build, lut: nil, options: RenderOptions())
        XCTAssertLessThan(Date().timeIntervalSince(started), 3)
        XCTAssertEqual(snapshot.captions.count, cut.cues.count)
    }

    /// The picture of an insert is ready before its first frame.
    func testInsertsAreReadAheadOfTime() async throws {
        let context = try XCTUnwrap(MetalContext.shared)
        let url = AppFolders.media.appendingPathComponent("ahead-\(UUID().uuidString).png")
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
        }
        try XCTUnwrap(picture.pngData()).write(to: url)
        var snapshot = RenderSnapshot()
        snapshot.overlays = [RenderSnapshot.Overlay(clip: OverlayClip(mediaID: UUID(), start: 2, duration: 2), imageURL: url, geometry: SourceGeometry(naturalWidth: 300, naturalHeight: 300), appliesLook: false)]
        snapshot.duration = 4
        let (pipeline, output) = (try RenderPipeline(context: context), try Self.buffer(270, 480))
        try pipeline.render(snapshot: snapshot, time: 0, frameIndex: 0, output: output) { _ in nil }
        let file = try XCTUnwrap(RenderStore.File(url))
        let store = try context.store()
        try await Self.wait { store.isReady(.still(file)) }
        _ = RenderMeter.shared.take()
        try pipeline.render(snapshot: snapshot, time: 3, frameIndex: 90, output: output) { _ in nil }
        XCTAssertEqual(RenderMeter.shared.take().waits, 0)
    }

    /// While an edge is dragged its frames come without waiting for new tracks.
    func testAnEdgeIsShownBeforeTheTracksAreReady() async throws {
        let document = try await Self.sampleProject()
        let engine = PreviewEngine { _, _ in
            try await Task.sleep(for: .seconds(600))
            throw KadrError.emptyTimeline
        }
        engine.rebuild(document, lut: nil) { RenderOptions() }
        let media = document.clips[0].mediaID
        for step in 0..<20 { engine.showEdge(of: media, at: Double(step) * 0.1) }
        try await Self.wait { engine.edgeFrame != nil }
        XCTAssertNotNil(engine.edgeFrame)
        XCTAssertTrue(engine.isBuilding)
        engine.rebuild(ProjectDocument(name: "Empty", recipe: .essay), lut: nil) { RenderOptions() }
        XCTAssertNil(engine.edgeFrame)
    }

    /// A build that fails leaves the old film with the newest colours and a playhead that moves.
    func testAFailedBuildDoesNotHoldTheFilm() async throws {
        final class Switch: @unchecked Sendable { var fails = false }
        let state = Switch()
        var document = try await Self.sampleProject()
        let engine = PreviewEngine { document, cut in
            if state.fails { throw KadrError.noVideoTrack }
            return try await CompositionBuilder.build(document, cut: cut, requiresMastering: false)
        }
        engine.rebuild(document, lut: nil) { RenderOptions() }
        let first = try await Self.nextFrame(of: engine)
        state.fails = true
        engine.rebuild(document, lut: nil) { RenderOptions() }
        engine.showAfterBuild(2)
        document.look = LookPreset.noir.parameters
        engine.refresh(document, lut: nil, options: RenderOptions())
        try await Self.wait { !engine.isBuilding }
        XCTAssertNotNil(engine.errorMessage)
        let second = try await Self.nextFrame(of: engine)
        XCTAssertLessThan(second.colour, first.colour / 2, "The last change is not visible")
        engine.seek(to: 0.5)
        engine.play()
        try await Self.wait { engine.currentTime > 1 }
        XCTAssertGreaterThan(engine.currentTime, 1)
        engine.pause()
    }

    func testTempoLastsAndAShortPartEndsWhereItShould() async throws {
        let document = try await Self.sampleProject()
        let engine = PreviewEngine()
        let before = engine.tempo
        defer { engine.tempo = before }
        engine.rebuild(document, lut: nil) { RenderOptions() }
        try await Self.wait { !engine.isBuilding }
        engine.tempo = .fastest
        XCTAssertEqual(engine.player.rate, 0)
        engine.play(from: 0.5, to: 2)
        XCTAssertEqual(engine.player.rate, 2)
        try await Self.wait { !engine.isPlaying }
        XCTAssertEqual(engine.currentTime, 2, accuracy: 0.001)
        engine.seek(to: 0)
        engine.play()
        engine.rebuild(document, lut: nil) { RenderOptions() }
        try await Self.wait { !engine.isBuilding }
        // On a slow machine the film may be over by now: then it stands.
        try await Self.wait { engine.player.rate == 2 || !engine.isPlaying }
        if engine.isPlaying { XCTAssertEqual(engine.player.rate, 2, "New tracks keep the tempo") }
        XCTAssertEqual(PreviewEngine().tempo, .fastest)
        engine.pause()
        engine.seek(to: 0)
        engine.play(isRecording: true)
        XCTAssertEqual(engine.player.rate, 1, "A commentary is spoken to the film as it is")
        engine.playFaster()
        XCTAssertEqual(engine.player.rate, 1)
        engine.pause()
    }

    /// Texts are tried on the finished film: a white insert above a dark shot counts.
    func testTheSamplerSeesInserts() async throws {
        var document = try await Self.sampleProject()
        let name = "white-\(UUID().uuidString).png"
        let white = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 400)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
        }
        try XCTUnwrap(white.pngData()).write(to: AppFolders.media.appendingPathComponent(name))
        let item = MediaItem(kind: .image, fileName: name, title: "white", duration: 0, width: 400, height: 400)
        document.media[item.id] = item
        func light(_ document: ProjectDocument) async throws -> Double {
            let generator = try await FilmSampler.generator(document, lut: nil)
            let picture = try await FilmSampler.picture(generator, at: 1)
            let pixels = AutoLookAnalyzer.linearPixels(of: picture.value)
            return pixels.map { Double($0.y) }.reduce(0, +) / Double(max(pixels.count, 1))
        }
        document.overlays = []
        let before = try await light(document)
        document.overlays = [OverlayClip(mediaID: item.id, start: 0, duration: 3, layout: .fullscreen)]
        let after = try await light(document)
        XCTAssertGreaterThan(before, 0.01)
        XCTAssertGreaterThan(after, before + 0.2)
        document.overlays[0].isGraphic = true
        let without = try await light(document)
        XCTAssertEqual(without, before, accuracy: 0.02, "A drawing does not measure itself")
    }

    /// Blur, mosaic, a dark film and black ends on a picture of fine stripes
    func testEffectsChangeTheFilmForAWhile() async throws {
        var document = try await Self.sampleProject()
        let name = "stripes-\(UUID().uuidString).png"
        let stripes = UIGraphicsImageRenderer(size: CGSize(width: 1920, height: 1080)).image { context in
            for column in 0..<96 {
                (column % 2 == 0 ? UIColor.white : UIColor.black).setFill()
                context.fill(CGRect(x: column * 20, y: 0, width: 20, height: 1080))
            }
        }
        try XCTUnwrap(stripes.pngData()).write(to: AppFolders.media.appendingPathComponent(name))
        let item = MediaItem(kind: .image, fileName: name, title: "stripes", duration: 0, width: 1920, height: 1080)
        document.media[item.id] = item
        document.titles = []
        document.captionsVisible = false
        document.aspect = .youtube
        var insert = OverlayClip(mediaID: item.id, start: 0, duration: 3, layout: .fullscreen)
        insert.animation = .off
        document.overlays = [insert]
        /// Contrast in the middle and at the edge, and the mean light
        func look(_ document: ProjectDocument, at time: Double) async throws -> (middle: Double, edge: Double, light: Double) {
            let picture = try await FilmSampler.still(document, lut: nil, at: time, withWords: true).value
            func part(_ x: Double, _ y: Double) throws -> [Double] {
                let (width, height) = (Double(picture.width), Double(picture.height))
                let cut = try XCTUnwrap(picture.cropping(to: CGRect(x: x * width, y: y * height, width: 0.1 * width, height: 0.06 * height)))
                return AutoLookAnalyzer.linearPixels(of: cut).map { Double($0.y) }
            }
            func contrast(_ values: [Double]) -> Double { (values.max() ?? 0) - (values.min() ?? 0) }
            let (middle, edge) = (try part(0.45, 0.39), try part(0.02, 0.02))
            return (contrast(middle), contrast(edge), middle.reduce(0, +) / Double(max(middle.count, 1)))
        }
        let plain = try await look(document, at: 1.5)
        XCTAssertGreaterThan(plain.middle, 0.6)

        func with(_ effect: FilmEffect) -> ProjectDocument {
            var changed = document
            changed.overlays.append(effect.clip(start: 0.5, duration: 2))
            return changed
        }
        let blurred = try await look(with(FilmEffect(.blur)), at: 1.5)
        XCTAssertLessThan(blurred.middle, plain.middle * 0.25)
        XCTAssertLessThan(blurred.edge, plain.edge * 0.4, "the whole picture")
        XCTAssertGreaterThan(blurred.light, plain.light * 0.4, "still the same film")
        let before = try await look(with(FilmEffect(.blur)), at: 0.2)
        XCTAssertEqual(before.middle, plain.middle, accuracy: 0.05, "sharp again before and after")

        let covered = try await look(with(FilmEffect(.mosaic)), at: 0.55)
        XCTAssertLessThan(covered.middle, plain.middle * 0.6, "covered from the first frame on")
        XCTAssertGreaterThan(covered.edge, plain.edge * 0.8, "only the face")
        let dark = try await look(with(FilmEffect(.darken)), at: 1.5)
        XCTAssertLessThan(dark.light, plain.light * 0.6)
        let larger = try await look(with(FilmEffect(.magnify)), at: 1.5)
        XCTAssertGreaterThan(larger.middle, plain.middle * 0.6)

        document.overlays[0].blend = .multiply
        let ink = try await look(document, at: 1.5)
        XCTAssertLessThan(ink.light, plain.light, "white disappears")
    }

    /// A white card takes a colour, and words stay with their card when another one lies on it.
    func testWhiteCardsAreColouredAndCoverEachOther() async throws {
        var document = try await Self.sampleProject()
        (document.titles, document.captionsVisible, document.look, document.overlays) = ([], false, .neutral, [])
        let white = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        }
        XCTAssertEqual(RenderPipeline.mainTone([UInt8](repeating: 255, count: 4000)), 1)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("white-\(UUID().uuidString).png")
        try white.write(to: url)
        let item = try MediaImporter.loadPicture(url)
        document.media[item.id] = item
        func card(_ tint: RGBAColor, level: Int) -> OverlayClip {
            var clip = OverlayClip(mediaID: item.id, start: 0, duration: 3)
            (clip.isGraphic, clip.layout, clip.tint, clip.level, clip.animation) = (true, .framed, tint, level, .off)
            clip.frame = OverlayFrameStyle(cornerRadius: 0, shadow: 0, hasBorder: false, scale: 0.8, springIn: false, appliesLook: false)
            return clip
        }
        func middle(_ film: ProjectDocument) async throws -> [SIMD3<Float>] {
            let still = try await FilmSampler.still(film, lut: nil, at: 1.5, withWords: true).value
            let part = try XCTUnwrap(still.cropping(to: CGRect(x: Double(still.width) * 0.3, y: Double(still.height) * 0.36, width: Double(still.width) * 0.4, height: Double(still.height) * 0.12)))
            return AutoLookAnalyzer.linearPixels(of: part).map { SIMD3($0.x, $0.y, $0.z) }
        }
        let (below, above) = (card(RGBAColor(red: 0.1, green: 0.2, blue: 0.7), level: 0), card(RGBAColor(red: 0.7, green: 0.1, blue: 0.1), level: 1))
        document.overlays = [below]
        let blue = try await middle(document)
        XCTAssertTrue(blue.allSatisfy { $0.z > $0.x * 3 }, "a pure white drawing takes the colour")
        var words = TitleClip(text: "MMMM MMMM", start: 0, duration: 3, style: CaptionStyle())
        words.style.textColor = .white
        words.style.size = 0.09
        words.style.shadowOpacity = 0
        words.style.verticalPosition = 0.42
        words.plate = TextPlate(overlay: below.id, area: .full, size: 0.09)
        document.titles = [words]
        let written = try await middle(document)
        XCTAssertTrue(written.contains { $0.x > 0.5 }, "the words are on their card")
        document.overlays = [below, above]
        let covered = try await middle(document)
        XCTAssertTrue(covered.allSatisfy { $0.x > $0.z * 3 }, "the upper card covers the words of the lower one")
    }

    /// The preview keeps its tracks while an element gets another look, so the new look has to reach it without them.
    func testThePreviewFollowsEveryChangeOfAnElement() async throws {
        var document = try await Self.sampleProject()
        document.overlays[0].isGraphic = true
        let build = try await CompositionBuilder.build(document, requiresMastering: false)
        document.overlays[0].layout = .fullscreen
        document.overlays[0].frame.scale = 0.33
        document.overlays[0].transform.base.x = 0.2
        document.overlays[0].crop = CropArea(x: 0.1, y: 0.1, width: 0.5, height: 0.5)
        document.overlays[0].cutout.mode = .screen
        document.overlays[0].color = ClipColor()
        document.overlays[0].color?.exposure = 0.4
        document.overlays[0].tint = .amber
        var colors = ElementColors([.white, RGBAColor(hex: 0x111111)])
        colors.to[0] = .amber
        document.overlays[0].colors = colors
        let shown = try XCTUnwrap(CompositionBuilder.snapshot(document, build: build, lut: nil, options: RenderOptions()).overlays.first).clip
        XCTAssertEqual(shown, document.overlays[0])
    }

    /// A call stops the film, and the button shows it.
    func testACallStopsTheFilm() async throws {
        let state = AppState()
        let document = try await Self.sampleProject()
        state.edit { $0 = document }
        try await Self.wait { !state.preview.isBuilding && state.preview.duration > 0 }
        state.preview.play()
        XCTAssertTrue(state.preview.isPlaying)
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil,
                                        userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        try await Self.wait { !state.preview.isPlaying }
        XCTAssertFalse(state.preview.isPlaying)
    }

    /// Whatever stops the picture ends the commentary, once.
    func testACommentaryEndsWithTheFilm() async throws {
        final class Silent: NarrationRecorder {
            private(set) var stops = 0
            override func isAllowed() async -> Bool { true }
            override func begin(onInterruption: @escaping @MainActor () -> Void) throws {}
            override func stop() -> URL? {
                stops += 1
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("spoken-\(UUID().uuidString).m4a")
                guard let sound = AudioLibraryManager.url(for: AudioAssetRef(origin: .bundled, path: "Ambient/soft_rain.m4a", title: "")) else { return nil }
                return (try? FileManager.default.copyItem(at: sound, to: url)).map { url }
            }
        }
        let state = AppState()
        var recorders: [Silent] = []
        state.makeRecorder = { start in
            let recorder = Silent(start: start)
            recorders.append(recorder)
            return recorder
        }
        let document = try await Self.sampleProject()
        state.edit { $0 = document }
        let stops: [@MainActor () -> Void] = [
            { state.preview.pause() },
            { NotificationCenter.default.post(name: AVPlayerItem.didPlayToEndTimeNotification, object: state.preview.player.currentItem) },
            { NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil, userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue]) },
            { state.preview.seek(to: 1.5) },
        ]
        for (index, stop) in stops.enumerated() {
            try await Self.wait { !state.preview.isBuilding && state.preview.duration > 0 }
            state.preview.seek(to: 0.5)
            state.toggleRecording()
            XCTAssertEqual(recorders.count, index + 1)
            try await Self.wait { state.preview.isPlaying }
            stop()
            try await Self.wait { state.recorder == nil }
            XCTAssertNil(state.recorder)
            XCTAssertEqual(recorders[index].stops, 1)
            XCTAssertEqual(state.document.audioClips.count(where: { $0.lane == .narration }), index + 1)
        }
        XCTAssertEqual(state.document.audioClips.last { $0.lane == .narration }?.start ?? 0, 0.5, accuracy: 0.05)
        // A second tap before the microphone is ready ends the same recording.
        state.toggleRecording()
        state.toggleRecording()
        XCTAssertEqual(recorders.count, stops.count + 1)
        XCTAssertNil(state.recorder)
        for sound in state.audioLibrary.sounds where sound.asset.path.contains("spoken-") { state.audioLibrary.delete(sound) }
    }

    /// Bars and voices are made once, however often the playhead moves.
    func testThePlayheadLeavesTheTimelineAlone() async throws {
        let state = AppState()
        let document = try await Self.sampleProject()
        state.edit { $0 = document }
        let made = state.timelineContent
        XCTAssertEqual(made.bars.count, document.clips.count + document.overlays.count + document.titles.count + state.document.audioClips.count)
        for step in 0..<100 { state.preview.seek(to: Double(step) * 0.04); XCTAssertEqual(state.timelineContent.revision, made.revision) }
        state.edit { $0.titles[0].start = 1 }
        XCTAssertEqual(state.timelineContent.revision, made.revision + 1)
    }

    /// A recording and its words that arrive under a moving finger stay, and going back takes only the movement away.
    func testAMovementKeepsWhatArrivesMeanwhile() async throws {
        let state = AppState()
        var document = try await Self.sampleProject()
        document.sfx.isEnabled = false
        state.edit { [document] in $0 = document }
        let before = state.document
        let shot = before.clips[0].id
        var gesture = EditGesture(state.document)
        state.isDragging = true
        state.edit(&gesture) { $0.moveEdge(of: shot, isStart: true, by: 0.5) }
        state.edit(&gesture) { $0.moveEdge(of: shot, isStart: true, by: 0.8) }
        var item = try XCTUnwrap(before.media.values.first)
        (item.id, item.title) = (UUID(), "Nowe")
        let added = item
        state.edit("import-1") { $0.media[added.id] = added }
        let main = before.clips[0].mediaID
        state.edit { $0.media[main]?.transcript = [] }
        state.edit(&gesture) { $0.moveEdge(of: shot, isStart: true, by: 1) }
        state.isDragging = false
        XCTAssertEqual(state.document.media[added.id]?.title, "Nowe")
        XCTAssertEqual(state.document.media[main]?.transcript, [])
        XCTAssertEqual(state.document.clips[0].sourceStart, 1, accuracy: 0.001)
        state.undo()
        XCTAssertEqual(state.document.clips[0].sourceStart, 0, accuracy: 0.001)
        XCTAssertEqual(state.document.media[added.id]?.title, "Nowe")
        XCTAssertEqual(state.document.media[main]?.transcript, [])
        state.undo()
        XCTAssertNil(state.document.media[added.id])
        XCTAssertEqual(state.document.clips, before.clips)
    }

    /// Without a chosen element the quick cuts take the shot below the playhead.
    func testCuttingAtThePlayheadWithoutChoosing() async throws {
        let state = AppState()
        var document = try await Self.sampleProject()
        document.clips = [document.clips[0]]
        state.edit { [document] in $0 = document }
        state.selection = nil
        state.preview.seek(to: 1)
        state.trimHere(isStart: true)
        XCTAssertEqual(state.document.clips[0].sourceStart, 1, accuracy: 0.02)
        state.undo()
        XCTAssertEqual(state.document.clips[0].sourceStart, 0, accuracy: 0.001)
        state.preview.seek(to: 1)
        state.trimHere(isStart: false)
        XCTAssertEqual(state.document.clips[0].sourceEnd, 1, accuracy: 0.02)
    }

    /// One range of colour changes, the others and grey stay.
    func testSingleColoursInTheFilm() async throws {
        var document = try await Self.sampleProject()
        (document.titles, document.captionsVisible, document.look, document.overlays) = ([], false, .neutral, [])
        func pixels(_ change: HueShift?, in range: Int = 0) async throws -> [SIMD3<Float>] {
            var film = document
            if let change {
                var hues = [HueShift](repeating: HueShift(), count: 8)
                hues[range] = change
                film.look.hues = hues
            }
            let still = try await FilmSampler.still(film, lut: nil, at: 1, withWords: true).value
            return AutoLookAnalyzer.linearPixels(of: still).map { SIMD3($0.x, $0.y, $0.z) }
        }
        func spread(_ colour: SIMD3<Float>) -> Float { colour.max() - colour.min() }
        let plain = try await pixels(nil)
        // The picture goes from orange to blue: the brown side has more red than blue.
        let brown = plain.indices.filter { plain[$0].x > plain[$0].z * 1.7 && spread(plain[$0]) > 0.05 }
        let blue = plain.indices.filter { plain[$0].z > plain[$0].x * 1.15 }
        XCTAssertGreaterThan(brown.count, 20)
        func mean(_ values: [SIMD3<Float>], _ places: [Int]) -> Float { places.reduce(0) { $0 + spread(values[$1]) } / Float(max(places.count, 1)) }
        let calm = try await pixels(HueShift(saturation: -1), in: 1)
        XCTAssertEqual(calm.count, plain.count)
        XCTAssertLessThan(mean(calm, brown), mean(plain, brown) * 0.4, "wood loses its colour")
        if blue.count > 20 { XCTAssertEqual(mean(calm, blue), mean(plain, blue), accuracy: 0.02, "blue stays") }
        let other = try await pixels(HueShift(hue: 1, saturation: 1, brightness: 1), in: 3)
        XCTAssertEqual(mean(other, brown), mean(plain, brown), accuracy: 0.01, "there is no green in the picture")
        let bright = try await pixels(HueShift(brightness: 1), in: 1)
        XCTAssertGreaterThan(brown.reduce(0) { $0 + bright[$1].y }, brown.reduce(0) { $0 + plain[$1].y } * 1.15)
    }

    /// A second camera finds its place by the sound, and the film shows it only where it was chosen. A hidden track is not in the film.
    func testCamerasAndTracks() async throws {
        let state = AppState()
        let document = try await Self.sampleProject()
        state.edit { $0 = document; $0.overlays = []; $0.titles = [] }
        let copy = AppFolders.media.appendingPathComponent("second-\(UUID().uuidString).mov")
        try FileManager.default.copyItem(at: AppFolders.media.appendingPathComponent("test-clip.mov"), to: copy)
        let main = document.clips[0].mediaID
        var second = try await MediaImporter.inspect(copy)
        second.camera = CameraLink(main: main, offset: 0)
        let added = second
        state.edit { $0.media[added.id] = added }
        state.preview.seek(to: 1)
        XCTAssertEqual(state.camerasHere.map(\.id), [second.id])
        state.showCamera(second.id)
        XCTAssertEqual(state.document.cameraShown(at: 1.5), second.id)
        let build = try await CompositionBuilder.build(state.document, requiresMastering: false)
        XCTAssertEqual(build.overlays.count, state.document.overlays.count)
        state.toggleLane(.overlays)
        let hidden = try await CompositionBuilder.build(state.document, requiresMastering: false)
        XCTAssertTrue(hidden.overlays.isEmpty)
        state.toggleLane(.overlays)
        state.pickEverything()
        XCTAssertFalse(state.picked.isEmpty)
        state.deletePicked()
        XCTAssertTrue(state.document.overlays.isEmpty)
        XCTAssertFalse(state.isPicking)
        state.undo()
        XCTAssertFalse(state.document.overlays.isEmpty)
    }

    /// One colour of a drawing changes in the film and in the lists; the other one stays.
    func testOneColourOfADrawingChangesInTheFilm() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let drawing = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 400), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
            UIColor(red: 0.84, green: 0.23, blue: 0.18, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 400))
        }
        let name = "two-\(UUID().uuidString).png"
        try XCTUnwrap(drawing.pngData()).write(to: AppFolders.media.appendingPathComponent(name))
        let item = MediaItem(kind: .image, fileName: name, title: "two", duration: 0, width: 400, height: 400)
        var document = try await Self.sampleProject()
        document.media[item.id] = item
        var clip = OverlayClip(mediaID: item.id, start: 0, duration: 3, layout: .fullscreen)
        clip.animation = .off
        let picture = try XCTUnwrap(drawing.cgImage)
        let found = ElementColors.main(of: Tinting.opaque(picture))
        XCTAssertEqual(found.count, 2)
        var colors = ElementColors(found)
        let red = try XCTUnwrap(found.firstIndex { $0.red > $0.blue + 0.3 })
        colors.to[red] = RGBAColor(hex: 0x2050D0)
        func share(_ image: CGImage, _ test: (SIMD3<Float>) -> Bool) -> Double {
            let pixels = AutoLookAnalyzer.linearPixels(of: image)
            return Double(pixels.count(where: test)) / Double(max(pixels.count, 1))
        }
        func film(_ colors: ElementColors?) async throws -> CGImage {
            clip.colors = colors
            document.overlays = [clip]
            return try await FilmSampler.picture(FilmSampler.generator(document, lut: nil), at: 1).value
        }
        let (before, after) = (try await film(nil), try await film(colors))
        let small = try XCTUnwrap(Tinting.apply(colors, to: picture))
        XCTAssertGreaterThan(share(before) { $0.x > $0.z * 3 }, 0.4)
        for image in [after, small] {
            XCTAssertLessThan(share(image) { $0.x > $0.z * 3 }, 0.03)
            XCTAssertGreaterThan(share(image) { $0.z > $0.x * 3 }, 0.4)
            XCTAssertGreaterThan(share(image) { min($0.x, $0.y, $0.z) > 0.7 }, 0.4, "white stays")
        }
    }

    /// The route of a pack is drawn on in the film, backwards as well, and stands still when it is switched off.
    func testAnObjectMovesInTheFilm() async throws {
        let archive = try ZipArchive(Data(contentsOf: XCTUnwrap(Bundle.main.url(forResource: "podroze", withExtension: "kadrpack"))))
        let pack = try AssetPack.decode(XCTUnwrap(archive.contents(of: "pack.json")))
        let route = try XCTUnwrap(pack.graphics.first { $0.id == "route" })
        XCTAssertEqual(route.object?.play, .whole)
        let url = AppFolders.media.appendingPathComponent("route-\(UUID().uuidString).png")
        try XCTUnwrap(archive.contents(of: route.file)).write(to: url)
        let item = try await MediaImporter.load(url)
        var document = try await Self.sampleProject()
        document.media[item.id] = item
        var clip = route.clip(of: item.id)
        (clip.start, clip.duration, clip.layout, clip.animation, clip.isGraphic) = (0, 2, .fullscreen, .off, false)
        /// Part of the picture that is nearly white; without a change that of the film alone
        func whites(_ change: ((inout ObjectMotion) -> Void)?) async throws -> [Double] {
            var moved = clip
            if let change { change(&moved.object!) }
            document.overlays = change == nil ? [] : [moved]
            let generator = try await FilmSampler.generator(document, lut: nil)
            var amounts: [Double] = []
            for time in [0.1, 1.9] {
                let pixels = AutoLookAnalyzer.linearPixels(of: try await FilmSampler.picture(generator, at: time).value)
                amounts.append(Double(pixels.count { min($0.x, $0.y, $0.z) > 0.45 }) / Double(max(pixels.count, 1)))
            }
            return amounts
        }
        let film = try await whites(nil)
        func pictures(_ change: @escaping (inout ObjectMotion) -> Void) async throws -> [Double] { zip(try await whites(change), film).map { $0 - $1 } }
        let runs = try await pictures { _ in }
        XCTAssertGreaterThan(runs[1], runs[0] + 0.001, "empty, then the whole way")
        let back = try await pictures { $0.isReversed = true }
        XCTAssertGreaterThan(back[0], back[1] + 0.001)
        let stands = try await pictures { ($0.isOn, $0.held) = (false, 1) }
        // The film below it moves, so a little changes anyway.
        XCTAssertLessThan(abs(stands[0] - stands[1]), 0.6 * abs(runs[1] - runs[0]))
        let player = await DrawingPlayer.open(url, maximumSize: 160)
        let small = await player?.frame(0)
        XCTAssertEqual(max(small?.value.width ?? 0, small?.value.height ?? 0), 160)
    }

    /// The cards of the look browser and the waveform monitor show the real picture.
    func testLookCardsAndScope() async throws {
        let project = try await Self.sampleProject()
        let item = try XCTUnwrap(project.media.values.first)
        let gallery = LookGallery()
        await gallery.update(.init(file: item.fileName, second: 1, isImage: false), looks: [(id: "plain", look: .neutral), (id: "noir", look: LookPreset.noir.parameters)])
        func colour(_ id: String) throws -> Double {
            let pixels = AutoLookAnalyzer.linearPixels(of: try XCTUnwrap(gallery.pictures[id]))
            return pixels.map { Double(max($0.x, $0.y, $0.z) - min($0.x, $0.y, $0.z)) }.reduce(0, +) / Double(max(pixels.count, 1))
        }
        XCTAssertGreaterThan(try colour("plain"), 0.05)
        XCTAssertLessThan(try colour("noir"), try colour("plain") / 3)

        // Black on the left, white on the right.
        let bytes: [UInt8] = (0..<64).flatMap { [UInt8](repeating: $0 % 8 < 4 ? 0 : 255, count: 4) }
        let counts = bytes.withUnsafeBytes { WaveformScope.counts($0, width: 8, height: 8, rowBytes: 32, columns: 8, levels: 10) }
        XCTAssertEqual(counts[9 * 8], 8)
        XCTAssertEqual(counts[7], 8)
        XCTAssertEqual(counts.reduce(0, +), 64)
    }

    func testHalfOfATemplateElementBelongsToTheUser() {
        let item = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 10)
        var document = ProjectDocument(name: "Test")
        document.media[item.id] = item
        document.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 10)]
        var graphic = OverlayClip(mediaID: item.id, start: 0.5, duration: 3)
        (graphic.isFromTemplate, graphic.templatePlace) = (true, 0)
        document.overlays = [graphic]
        XCTAssertTrue(document.split(.overlay(graphic.id), at: 2))
        XCTAssertEqual(document.overlays.map(\.templatePlace), [0, nil])
        XCTAssertNil(document.overlays[1].isFromTemplate)
    }

    /// Speed changes reach the tracks: the file has the planned length and its picture runs at the planned speed.
    func testSpeedAndKeyframesReachTheFile() async throws {
        var document = try await Self.sampleProject()
        document.overlays = []
        document.titles = []
        document.captionsVisible = false
        document.motion.zoomMode = .none
        document.look = .neutral
        document.clips = [document.clips[0]]
        document.media[document.clips[0].mediaID]?.pauseCuts = []
        let url = AppFolders.exports.appendingPathComponent("speed.mp4")
        func export() async throws -> Double {
            _ = try await CompositionBuilder.build(document, requiresMastering: true)
            try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .h264), to: url) { _ in }
            let asset = AVURLAsset(url: url)
            let sound = try await asset.loadTracks(withMediaType: .audio)
            XCTAssertEqual(sound.count, 1)
            return try await asset.load(.duration).seconds
        }
        document.clips[0].speed = ClipSpeed(rate: 1, curve: SpeedShape.montage.points)
        let planned = document.edl.duration
        XCTAssertNotEqual(planned, 3, accuracy: 0.1)
        let curved = try await export()
        XCTAssertEqual(curved, planned, accuracy: 0.15)

        document.clips[0].speed = ClipSpeed(rate: 2)
        document.clips[0].transform.setKey(.identity, at: 0)
        document.clips[0].transform.setKey(FrameTransform(opacity: 0), at: 2)
        let fast = try await export()
        XCTAssertEqual(fast, 1.5, accuracy: 0.15)
        let early = try await Self.brightness(of: url, at: 0.1)
        let late = try await Self.brightness(of: url, at: 1.3)
        XCTAssertGreaterThan(early, 0.1)
        XCTAssertLessThan(late, 0.02, "faded out at source second 2, film second 1")
    }

    /// Paper white stays white and mid grey stays grey without a filter; the correction of one shot is visible.
    func testNeutralPictureStaysNeutral() async throws {
        func render(_ value: CGFloat, isLog: Bool = false) async throws -> Float {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let picture = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format).image { context in
                UIColor(red: value, green: value, blue: value, alpha: 1).setFill()
                context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            }
            let rendered = await LookThumbnailer.shared.render(Unchecked(try XCTUnwrap(picture.cgImage)), look: .neutral, width: 64, height: 64, isLog: isLog)
            let pixels = AutoLookAnalyzer.linearPixels(of: try XCTUnwrap(rendered).value)
            let linear = pixels.map(\.y).reduce(0, +) / Float(max(pixels.count, 1))
            return (1.055 * pow(linear, 1 / 2.4) - 0.055) * 255
        }
        let white = try await render(1)
        XCTAssertGreaterThan(white, 248)
        let grey = try await render(0.5)
        XCTAssertEqual(grey, 127.5, accuracy: 2)
        // Middle grey has the code value 0.488 in Apple Log and 18 % reflectance.
        let log = try await render(0.488, isLog: true)
        XCTAssertEqual(log, 117.6, accuracy: 4)

        var document = try await Self.sampleProject()
        document.captionsVisible = false
        document.titles = []
        document.overlays = []
        document.look = .neutral
        let url = AppFolders.exports.appendingPathComponent("shot.mp4")
        try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .h264), to: url) { _ in }
        let before = try await Self.brightness(of: url, at: 0.8)
        for index in document.clips.indices { document.clips[index].color = ClipColor(exposure: -1) }
        try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .h264), to: url) { _ in }
        let after = try await Self.brightness(of: url, at: 0.8)
        XCTAssertLessThan(after, before * 0.9)

        // A look on the first shot alone: that one gets darker, the last one stays.
        for index in document.clips.indices { document.clips[index].color = nil }
        let end = document.edl.duration - 0.3
        try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .h264), to: url) { _ in }
        let last = try await Self.brightness(of: url, at: end)
        document.clips[0].look = LookParameters(exposureEV: -1.5)
        try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .h264), to: url) { _ in }
        let dark = try await Self.brightness(of: url, at: 0.8)
        XCTAssertLessThan(dark, before * 0.8)
        let same = try await Self.brightness(of: url, at: end)
        XCTAssertEqual(same, last, accuracy: 0.03)
    }

    /// The master: ProRes with uncompressed sound and more than 8 bits, and the same picture as the film for the web.
    func testMasterIsProRes() async throws {
        print("CHECK ProRes encoder: \(VideoExporter.canWriteMaster)")
        // The simulator of an Intel Mac has none; the export screen hides the choice then.
        guard VideoExporter.canWriteMaster else { throw XCTSkip("No ProRes encoder here") }
        var document = try await Self.sampleProject()
        document.clips = [document.clips[0]]
        let url = AppFolders.exports.appendingPathComponent("master.mov")
        let loudness = try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .master), to: url) { _ in }
        XCTAssertNotNil(loudness)
        let asset = AVURLAsset(url: url)
        let picture = try await asset.loadTracks(withMediaType: .video)
        let formats = try await XCTUnwrap(picture.first).load(.formatDescriptions)
        XCTAssertEqual(formats.first.map(CMFormatDescriptionGetMediaSubType), kCMVideoCodecType_AppleProRes422)
        let sound = try await asset.loadTracks(withMediaType: .audio)
        let kinds = try await XCTUnwrap(sound.first).load(.formatDescriptions)
        XCTAssertEqual(kinds.first.map(CMFormatDescriptionGetMediaSubType), kAudioFormatLinearPCM)
        let web = AppFolders.exports.appendingPathComponent("web.mp4")
        try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .h264), to: web) { _ in }
        let master = try await Self.brightness(of: url, at: 0.5)
        let small = try await Self.brightness(of: web, at: 0.5)
        XCTAssertEqual(master, small, accuracy: 0.03)
    }

    /// A deleted file leaves a black shot in the preview and an error with its name in the export.
    func testMissingRecording() async throws {
        var document = try await Self.sampleProject()
        var gone = try XCTUnwrap(document.media[document.clips[0].mediaID])
        (gone.id, gone.fileName, gone.title) = (UUID(), "nie-ma.mov", "Zgubiony")
        document.media[gone.id] = gone
        document.clips.insert(VideoClip(mediaID: gone.id, sourceStart: 0, sourceEnd: 1), at: 1)
        let build = try await CompositionBuilder.build(document, requiresMastering: false)
        XCTAssertEqual(build.segments.filter { $0.trackID == kCMPersistentTrackID_Invalid }.count, 1)
        do {
            try await VideoExporter.export(document, lut: nil, settings: ExportSettings(), to: AppFolders.exports.appendingPathComponent("gone.mp4")) { _ in }
            XCTFail("exported with a hole")
        } catch { XCTAssertEqual(error as? KadrError, .missingFile("Zgubiony")) }
    }

    /// Voice, music and boosts together must not clip.
    func testLoudMixIsLimited() async throws {
        var document = try await Self.sampleProject()
        document.voice.volume = 1.5
        for index in document.clips.indices { document.clips[index].volume = 2 }
        let url = AppFolders.exports.appendingPathComponent("loud.mp4")
        try await VideoExporter.export(document, lut: nil, settings: ExportSettings(codec: .h264), to: url) { _ in }
        let peak = try await Self.peak(of: url)
        XCTAssertGreaterThan(peak, 0.2)
        XCTAssertLessThan(peak, 1.0)
    }

    /// Red circle on a green screen: the green goes, the red stays, inserts and backdrops show through.
    func testGreenScreenAndBackdrop() async throws {
        let size = 240
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { context in
            UIColor(red: 0.12, green: 0.70, blue: 0.24, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: size, height: size))
            // A shadow on the screen
            UIColor(red: 0.07, green: 0.42, blue: 0.14, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 200, width: size, height: 40))
            UIColor(red: 0.80, green: 0.15, blue: 0.12, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 70, y: 70, width: 100, height: 100))
        }
        var cutout = Cutout()
        cutout.mode = .screen
        cutout.key = RGBAColor(red: 0.12, green: 0.70, blue: 0.24)
        var backdrop = Backdrop()
        backdrop.style = .color
        backdrop.color = RGBAColor(red: 0.1, green: 0.1, blue: 0.9)
        let rendered = await LookThumbnailer.shared.render(Unchecked(try XCTUnwrap(picture.cgImage)), look: .neutral, width: size, height: size, cutout: cutout, backdrop: backdrop)
        let result = try XCTUnwrap(rendered).value
        func pixel(_ x: Int, _ y: Int) throws -> SIMD3<Float> {
            var data = [UInt8](repeating: 0, count: 4)
            let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
            let crop = try XCTUnwrap(result.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
            data.withUnsafeMutableBytes { bytes in
                CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            return SIMD3(Float(data[0]), Float(data[1]), Float(data[2])) / 255
        }
        for (x, y) in [(10, 10), (230, 120), (120, 225)] {
            let screen = try pixel(x, y)
            XCTAssertGreaterThan(screen.z, 0.6, "backdrop at \(x), \(y): \(screen)")
            XCTAssertLessThan(screen.y, 0.3, "no green left at \(x), \(y): \(screen)")
        }
        let figure = try pixel(120, 120)
        XCTAssertGreaterThan(figure.x, 0.6, "\(figure)")
        XCTAssertLessThan(figure.z, 0.35, "\(figure)")
    }

    /// The disc of the sample film moves two pixels per frame: tracking finds it, and the film can keep it in place.
    func testTracksTheDisc() async throws {
        let document = try await Self.sampleProject()
        let item = try XCTUnwrap(document.media[document.clips[0].mediaID])
        let url = AppFolders.media.appendingPathComponent(item.fileName)
        let start = CGRect(x: 580.0 / 1280, y: 260.0 / 720, width: 200.0 / 1280, height: 200.0 / 720)  // frame 30
        let found = try await ObjectTracker.track(start, at: 1, in: url, range: TimeSpan(start: 0, end: 2.9)) { _ in }
        XCTAssertGreaterThan(found.count, 30)
        XCTAssertEqual(found.map(\.time), found.map(\.time).sorted())
        for step in found {
            let expected = (620 + step.time * 60) / 1280
            XCTAssertEqual(Double(step.box.midX), expected, accuracy: 0.03, "at \(step.time)")
        }
    }

    /// The picture is still, only the disc moves: no camera movement may be found.
    func testCameraMotionOfAStillShot() async throws {
        let document = try await Self.sampleProject()
        let item = try XCTUnwrap(document.media[document.clips[0].mediaID])
        let motion = try await CameraMotionAnalyzer.analyze(AppFolders.media.appendingPathComponent(item.fileName), range: TimeSpan(start: 0, end: 2)) { _ in }
        XCTAssertEqual(motion.aspect, 16.0 / 9, accuracy: 0.02)
        XCTAssertEqual(Double(motion.times.count), 60, accuracy: 2)
        for step in motion.steps { XCTAssertEqual(step.x, 0, accuracy: 0.004) }
    }

    /// The check behind the button in the settings, with its generated film.
    func testSelfCheck() async throws {
        final class Log { var results: [SelfCheck.Result] = [] }
        let log = Log()
        await SelfCheck.run(ProjectDocument(name: "Pusty", recipe: .essay), speechModel: .turbo) { result in
            log.results.append(result)
            print("CHECK \(Date().formatted(date: .omitted, time: .standard)) \(result.state) \(result.title): \(result.detail)")
        }
        XCTAssertGreaterThan(log.results.count, 9)
        for line in DiagnosticLog.shared.text().split(separator: "\n").suffix(12) { print("CHECK LOG \(line)") }
        let failed = log.results.filter { $0.state == .failed && $0.title != L.Audio.isolation }  // the simulator may lack sound isolation
        XCTAssertTrue(failed.isEmpty, failed.map { "\($0.title): \($0.detail)" }.joined(separator: "; "))
    }

    /// Ninety quiet seconds end an export at a normal pace, but not one that needs a quarter of a minute for every picture.
    func testAStalledExportIsNoticedAtItsOwnPace() async {
        func quietChecks(picturesPerCheck: Int, checksPerPicture: Int, isEncoderBusy: Bool = false) async -> Int {
            let watch = ExportWatch()
            var answer = 0
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                watch.add(ResumeOnce(continuation))
                for check in 0..<60 {
                    if check % checksPerPicture == 0 { for _ in 0..<picturesPerCheck { watch.count(isPicture: true) } }
                    XCTAssertFalse(watch.hasStalled())
                }
                while !watch.hasStalled(isEncoderBusy: isEncoderBusy), answer < 500 { answer += 1 }
                watch.stop()
            }
            return answer
        }
        let (fast, slow) = await (quietChecks(picturesPerCheck: 150, checksPerPicture: 1), quietChecks(picturesPerCheck: 1, checksPerPicture: 3))
        XCTAssertLessThan(fast, 20)
        XCTAssertGreaterThan(slow, 50)
        XCTAssertLessThan(slow, 125)
        let busy = await quietChecks(picturesPerCheck: 150, checksPerPicture: 1, isEncoderBusy: true)
        XCTAssertTrue((110...125).contains(busy))
    }

    /// Every ready pack is in the app and can be read from there.
    func testAllPacksComeWithTheApp() throws {
        let files = Bundle.main.urls(forResourcesWithExtension: AssetPack.fileExtension, subdirectory: nil)?.map { $0 as URL } ?? []
        XCTAssertEqual(try Set(files.map { try PackLibrary.manifest(of: $0).id }),
                       ["analog", "miniatury", "nauka", "notatki", "podroze", "retro", "rozmowa", "swiatlo", "technologia", "warsztat", "wykresy"])
    }

    /// The isolated track keeps the length and the start of the original.
    func testVoiceIsolationKeepsTheTiming() async throws {
        try XCTSkipUnless(VoiceIsolator.isAvailable, "No sound isolation on this system")
        let document = try await Self.sampleProject()
        let item = try XCTUnwrap(document.media[document.clips[0].mediaID])
        let source = AppFolders.media.appendingPathComponent(item.fileName)
        let result = try await VoiceIsolator.isolate(source, amount: 0.8, sampleRate: 48_000)
        defer { try? FileManager.default.removeItem(at: result) }
        let before = try await AudioAnalyzer.shared.envelope(of: source).duration
        let after = try await AudioAnalyzer.shared.envelope(of: result).duration
        XCTAssertEqual(after, before, accuracy: 0.05)
    }

    /// Single frames of the film for a person to judge: captions, title, insert, every look and every transition.
    func testPictures() async throws {
        guard let folder = ProcessInfo.processInfo.environment["KADR_SCREENSHOTS"] else { throw XCTSkip("No target folder") }
        let base = try await Self.sampleProject()
        func save(_ document: ProjectDocument, _ time: Double, _ name: String) async throws {
            let build = try await CompositionBuilder.build(document, requiresMastering: false)
            let snapshot = CompositionBuilder.snapshot(document, build: build, lut: nil, options: RenderOptions())
            let generator = AVAssetImageGenerator(asset: build.composition)
            generator.videoComposition = CompositionBuilder.videoComposition(build: build, snapshot: snapshot, frameRate: 30, scale: 0.5)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            let image = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
            try XCTUnwrap(UIImage(cgImage: image).pngData()).write(to: URL(fileURLWithPath: "\(folder)/film-\(name).png"))
        }
        for time in [0.8, 1.2, 3.2] { try await save(base, time, "essay-\(time)") }
        var plain = base
        plain.titles = []
        plain.overlays = []
        plain.captionsVisible = false
        // The texts that every pack has, with captions running below them, upright and wide.
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Packs/rozmowa.kadrpack")
        let pack = try PackLibrary.install(packs)
        FontLibraryManager.shared.reload()
        for (id, time) in [("lower_box", 1.0), ("lower", 1.0), ("lower", 0.25), ("lower", 2.85), ("list", 1.6), ("pointer", 1.0), ("signed", 1.0)] {
            let ready = try XCTUnwrap(pack.titles.first { $0.id == id })
            for aspect in [AspectPreset.reels, .youtube] {
                var film = base
                film.aspect = aspect
                film.overlays = []
                film.titles = [TitleClip(text: ready.text, start: 0, duration: 3, style: ready.style)]
                try await save(film, time, "text-\(id)-\(time)-\(aspect.rawValue)")
            }
        }
        PackLibrary.remove(pack.id)
        for look in LookPreset.allCases {
            plain.look = look.parameters
            try await save(plain, 0.8, "look-\(look.rawValue)")
        }
        plain.look = base.look
        plain.clips[0].transform.base = FrameTransform(x: 0.08, y: -0.1, scale: 0.7, rotation: 12)
        plain.overlays = [OverlayClip(mediaID: plain.clips[0].mediaID, start: 0, duration: 3, transform: TransformTrack(base: FrameTransform(y: 0.22, scale: 0.6, rotation: -8)))]
        plain.titles = [TitleClip(text: "Większy tytuł", start: 0, style: plain.titleStyle, transform: TransformTrack(base: FrameTransform(scale: 1.4, rotation: -6)))]
        try await save(plain, 0.8, "transform")
        plain.clips[0].transform = TransformTrack()
        plain.overlays = []
        plain.titles = []
        plain.look = .neutral
        plain.look.shadowWheel = ColorWheel(x: -0.5, y: -0.3)
        plain.look.highlightWheel = ColorWheel(x: 0.6, y: 0.3)
        try await save(plain, 0.8, "look-wheels")
        plain.look = base.look
        for kind in TransitionKind.allCases where kind != .cut {
            plain.clips[1].transition = ClipTransition(kind: kind, duration: 0.5)
            let middle = plain.edl.segments.last.map { $0.start + 0.25 } ?? 2.25
            try await save(plain, middle, "transition-\(kind.rawValue)")
        }
    }

    private static func brightness(_ buffer: CVPixelBuffer) -> Double {
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image)
        let pixels = image.map(AutoLookAnalyzer.linearPixels) ?? []
        return pixels.map { Double($0.x + $0.y + $0.z) / 3 }.reduce(0, +) / Double(max(pixels.count, 1))
    }

    private static func nextFrame(of engine: PreviewEngine) async throws -> (brightness: Double, colour: Double) {
        // The last of the frames that arrive within a second, so an outdated one is not taken for the answer.
        var latest: CVPixelBuffer?
        var quiet = 0
        for _ in 0..<1200 where quiet < 40 {
            try await Task.sleep(for: .milliseconds(50))
            if let output = engine.videoOutput {
                let time = output.itemTime(forHostTime: CACurrentMediaTime())
                if output.hasNewPixelBuffer(forItemTime: time), let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) {
                    latest = buffer
                    quiet = 0
                    continue
                }
            }
            if latest != nil { quiet += 1 }
        }
        let buffer = try XCTUnwrap(latest, "No frame arrived: \(engine.errorMessage ?? "no error")")
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image)
        let pixels = AutoLookAnalyzer.linearPixels(of: try XCTUnwrap(image))
        let count = Double(max(pixels.count, 1))
        return (pixels.map { Double($0.x + $0.y + $0.z) / 3 }.reduce(0, +) / count,
                pixels.map { Double(max($0.x, $0.y, $0.z) - min($0.x, $0.y, $0.z)) }.reduce(0, +) / count)
    }

    /// A blocked main thread has to show up in the journal.
    func testJournalNoticesAFrozenScreen() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hang-\(UUID().uuidString).txt")
        let log = DiagnosticLog(url: url)
        let watch = MainThreadWatch(log: log)
        watch.setActive(true)
        try await Task.sleep(for: .seconds(1))
        await MainActor.run { _ = usleep(1_500_000) }
        try await Task.sleep(for: .seconds(1))
        watch.setActive(false)
        XCTAssertTrue(log.text().contains("screen stood still"), log.text())
        XCTAssertTrue(DiagnosticMonitor.device.contains("iPadOS"))
    }

    /// Draws the real interface with a real project; the workflow uploads the pictures.
    func testScreenshots() async throws {
        guard let folder = ProcessInfo.processInfo.environment["KADR_SCREENSHOTS"] else { throw XCTSkip("No target folder") }
        let (state, scene, window) = try await Self.studio()
        state.preview.seek(to: 1.0)
        for (index, page) in WorkspacePage.allCases.enumerated() {
            state.page = page
            state.showsSafeZones = page == .edit
            try await Task.sleep(for: .seconds(3))
            try await Self.capture(window, to: "\(folder)/\(index + 1)-\(page.rawValue).png")
        }
        state.page = .edit
        for (index, tabs) in [(BrowserTab.styles, InspectorTab.captions), (.media, .motion)].enumerated() {
            (state.browserTab, state.inspectorTab) = tabs
            state.selection = index == 0 ? nil : state.document.overlays.first.map { .overlay($0.id) }
            try await Task.sleep(for: .seconds(1.5))
            try await Self.capture(window, to: "\(folder)/\(index + 6)-\(tabs.0.rawValue).png")
        }
        // Several elements, a silent track and a second camera
        if let main = state.document.clips.first?.mediaID, var second = state.document.media[main] {
            second.id = UUID()
            second.camera = CameraLink(main: main, offset: 0)
            let added = second
            state.edit { $0.media[added.id] = added; $0.script = "Dzień dobry. Dziś pokażę, jak złożyć prosty stół z trzech desek. Zaczynamy od wymiarów." }
            state.toggleLane(.ambient)
            (state.browserTab, state.inspectorTab, state.selection) = (.looks, .color, nil)
            try await Task.sleep(for: .seconds(4))
            try await Self.capture(window, to: "\(folder)/28-cameras.png")
            state.pickEverything()
            state.inspectorTab = .audio
            try await Task.sleep(for: .seconds(2))
            try await Self.capture(window, to: "\(folder)/29-several.png")
            state.endPicking()
            state.toggleLane(.ambient)
            state.edit { $0.media[added.id] = nil; $0.script = nil }
        }
        // A selected clip with a speed curve and keyframes.
        if let clip = state.document.clips.first {
            (state.browserTab, state.inspectorTab) = (.looks, .motion)
            state.selection = .clip(clip.id)
            state.setSpeed(ClipSpeed(rate: 1, curve: SpeedShape.slowMiddle.points), of: clip.id)
            state.applyCameraMove(.pushIn)
            try await Task.sleep(for: .seconds(4))
            try await Self.capture(window, to: "\(folder)/8-speed.png")
        }
        // Work in the picture: a selected text that was moved by hand, then the captions, then the large preview.
        if let title = state.document.titles.first {
            state.preview.seek(to: title.start + min(title.duration / 2, 1))
            state.selection = .title(title.id)
            state.placeSelection("test") { $0 = FrameTransform(x: 0.06, y: -0.08, scale: 1.2, rotation: -6) }
            XCTAssertTrue(state.canvasElements.contains { $0.selection == .title(title.id) })
            try await Task.sleep(for: .seconds(3))
            try await Self.capture(window, to: "\(folder)/12-canvas-title.png")
            state.preview.seek(to: 1.0)
        }
        state.selection = .captions
        state.isPreviewLarge = true
        try await Task.sleep(for: .seconds(3))
        try await Self.capture(window, to: "\(folder)/13-canvas-large.png")
        state.isPreviewLarge = false
        // The new tools in full height: background removal, stabilization, reels from a long recording, repeated takes.
        let speech = "Dlaczego większość nagrań brzmi źle? Największy błąd to odległość mikrofonu od ust. Postaw go 20 centymetrów od siebie. Taka odległość usuwa pogłos i nagranie brzmi lepiej. "
            + "Zaczynamy od lampy przy oknie. Zaczynamy od yyy lampy. Zaczynamy od lampy przy samym oknie. Sprawdź, jak zmienia się twarz w miękkim świetle."
        var words: [TranscriptWord] = []
        for text in speech.split(separator: " ") {
            let start = (words.last?.end ?? 0) + (words.last?.text.hasSuffix(".") ?? false ? 0.8 : 0.05)
            words.append(TranscriptWord(text: String(text), start: start, end: start + 0.4))
        }
        state.edit { document in
            for id in document.media.keys { document.media[id]?.transcript = words }
            document.clips[0].cutout.mode = .screen
            document.clips[0].backdrop.style = .color
        }
        state.selection = state.document.clips.first.map { .clip($0.id) }
        state.inspectorTab = .motion
        window.rootViewController = UIHostingController(rootView: HStack(alignment: .top, spacing: 1) {
            VStack(spacing: 0) {
                CutoutSection(cutout: state.binding(\.clips[0].cutout), backdrop: state.binding(\.clips[0].backdrop), mediaID: state.document.clips[0].mediaID)
                StabilizationSection(clip: state.document.clips[0], strength: state.binding(\.clips[0].stabilization.strength))
                TransformSection()
            }
            .frame(width: 330)
            VStack(spacing: 1) {
                ReelPageView().frame(height: 330)
                TakesSheet()
            }
        }.background(StudioTheme.background).environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent))
        try await Task.sleep(for: .seconds(3))
        try await Self.capture(window, to: "\(folder)/9-tools.png")
        // Crop, formats and the scan.
        state.setFormat(.portrait)
        window.rootViewController = UIHostingController(rootView: HStack(spacing: 1) {
            CropSheet()
            VStack(spacing: 1) {
                FormatPicker().padding(16)
                NavigationStack { ScanView() }
            }
        }.background(StudioTheme.background).environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent))
        try await Task.sleep(for: .seconds(4))
        try await Self.capture(window, to: "\(folder)/10-crop-scan.png")
        window.rootViewController = UIHostingController(rootView: HStack(alignment: .top, spacing: 1) {
            FontList(selection: .constant("Inter")).frame(width: 340)
            ScrollView { CaptionsTabView() }.frame(width: 340)
        }.background(StudioTheme.background).environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent))
        try await Task.sleep(for: .seconds(3))
        try await Self.capture(window, to: "\(folder)/14-fonts.png")
        // The first pack, installed for real, with one of its looks and a light effect.
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Packs/analog.kadrpack")
        let pack = try PackLibrary.install(source)
        state.reloadPacks()
        XCTAssertTrue(FontLibraryManager.shared.entries.contains { $0.id == "Bebas Neue" && $0.category == .sans })
        XCTAssertEqual(state.audioLibrary.sounds.filter { $0.category == "Lo-fi beat" && $0.asset.origin == .user }.count, pack.sounds.count)
        state.edit { $0.look = pack.looks[4].look }
        XCTAssertNotNil(PackLibrary.lut(named: try XCTUnwrap(pack.looks[4].look.lutFileName)))
        state.preview.seek(to: 0.2)
        state.addEffect(pack.effects[0], of: pack)
        // A busy simulator takes its time.
        for _ in 0..<30 where !state.document.overlays.contains(where: { $0.blend == .screen }) { try await Task.sleep(for: .seconds(1)) }
        try await Task.sleep(for: .seconds(2))
        XCTAssertTrue(state.document.overlays.contains { $0.blend == .screen })
        window.rootViewController = UIHostingController(rootView: StudioWorkspaceView().environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent))
        state.page = .edit
        state.browserTab = .styles
        try await Task.sleep(for: .seconds(5))
        try await Self.capture(window, to: "\(folder)/15-pack-styles.png")
        let shown = state.preview.lastFrame.map(Self.brightness)
        let report = RenderMeter.shared.take()
        print("CHECK preview with an effect: brightness \(shown ?? -1), at \(state.preview.currentTime), builds \(state.preview.isBuilding), item \(state.preview.player.currentItem?.status.rawValue ?? -1) \(state.preview.player.currentItem?.error?.localizedDescription ?? "no error"), size \(state.preview.lastFrame.map { "\(CVPixelBufferGetWidth($0))x\(CVPixelBufferGetHeight($0))" } ?? "none"), player at \(state.preview.player.currentTime().seconds), frames \(report.frames), failed \(report.error ?? "nothing")")
        XCTAssertGreaterThan(shown ?? 0, 0.05, "Black preview")
        window.rootViewController = UIHostingController(rootView: HStack(alignment: .top, spacing: 1) {
            LookBrowser(gallery: LookGallery()).frame(width: 330)
            PackBrowser(gallery: LookGallery()).frame(width: 330)
        }.background(StudioTheme.background).environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent))
        try await Task.sleep(for: .seconds(9))
        try await Self.capture(window, to: "\(folder)/16-pack.png")
        // Themes: ready titles and graphics in the film.
        for (number, name) in ["nauka", "swiatlo"].enumerated() {
            let theme = try PackLibrary.install(source.deletingLastPathComponent().appendingPathComponent("\(name).kadrpack"))
            state.reloadPacks()
            state.openPackID = theme.id
            state.browserTab = .packs
            state.edit { $0.titles.removeAll(); $0.overlays.removeAll() }
            state.preview.seek(to: 0)
            state.addPackTitle(theme.titles[number == 0 ? 1 : 0])
            state.addGraphic(try XCTUnwrap(theme.graphics.first { $0.id == "fine_arrow" }), of: theme)
            try await Self.wait { !state.document.overlays.isEmpty }
            XCTAssertEqual(state.document.overlays.count, 1, state.message ?? "")
            guard !state.document.overlays.isEmpty else { return }
            await state.match(.overlay(state.document.overlays[0].id))
            XCTAssertTrue(state.document.overlays[0].tint != nil || state.document.overlays[0].colors?.isPlain == false)
            state.preview.seek(to: 0.8)
            window.rootViewController = UIHostingController(rootView: StudioWorkspaceView().environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent))
            try await Task.sleep(for: .seconds(5))
            try await Self.capture(window, to: "\(folder)/\(17 + number)-theme-\(name).png")
            if number == 0 {
                // Saved, sent as a file and opened again as somebody else would do it.
                state.saveTemplate(state.document.overlays[0], named: "Moja strzałka")
                state.saveTemplate(state.document.titles[0], named: "Mój napis")
                state.saveFilmTemplate(named: "Mój film")
                state.exportOwnPack()
                let sent = try PackLibrary.install(XCTUnwrap(state.ownPackFile))
                XCTAssertEqual(sent.templates.first?.graphics.count, 1)
                XCTAssertEqual(sent.titles.map(\.name), ["Mój napis"])
                XCTAssertEqual(sent.visibleGraphics.first?.template?.tint, state.document.overlays[0].tint)
                let before = state.document.titles.count
                state.applyTemplate(try XCTUnwrap(sent.templates.first), of: sent)
                try await Self.wait { state.document.titles.count > before }
                XCTAssertEqual(state.document.titles.count, before + 1)
                XCTAssertEqual(state.sheet, .templateTexts, "The words of a template are written first")
                state.sheet = nil
                try await Task.sleep(for: .seconds(2))
                PackLibrary.remove(sent.id)
                PackLibrary.remove(PackLibrary.ownID)
            }
            if number == 0 {
                // All graphics in one place, then one that moves by itself with its settings.
                state.browserTab = .graphics
                state.selection = nil
                try await Task.sleep(for: .seconds(6))
                try await Self.capture(window, to: "\(folder)/19-graphics.png")
                state.panels.graphicShelf = .pictures
                state.panels.graphicCategory = .objects
                state.edit { $0.overlays.removeAll() }
                let talk = try PackLibrary.install(source.deletingLastPathComponent().appendingPathComponent("rozmowa.kadrpack"))
                state.addGraphic(try XCTUnwrap(talk.graphics.first { $0.id == "wave" }), of: talk)
                try await Task.sleep(for: .seconds(8))
                try await Self.wait { !state.preview.isPlaying }
                XCTAssertEqual(state.document.overlays.count, 1)
                XCTAssertFalse(state.preview.isPlaying, "shows the movement and stops")
                try await Self.capture(window, to: "\(folder)/20-graphics-moving.png")
                state.panels.graphicCategory = nil
                // Coloured once, then used again at the playhead and listed as it looks now.
                let drawing = state.document.overlays[0].id
                state.edit { document in document.overlays.update(drawing) { ($0.tint, $0.animation) = (.sage, ElementAnimation(entrance: .grow)) } }
                state.selection = .overlay(drawing)
                state.copySelection()
                try await Self.wait { !state.preview.isBuilding }
                state.preview.seek(to: 2.5)
                state.paste()
                XCTAssertEqual(state.document.overlays.count, 2)
                let copy = try XCTUnwrap(state.document.overlays.last)
                XCTAssertEqual(copy.start, 2.5, accuracy: 0.001)
                XCTAssertEqual(copy.tint, .sage)
                XCTAssertEqual(state.selection, .overlay(copy.id))
                state.stretchSelection(.film)
                XCTAssertEqual(state.document.overlays.last?.end ?? 0, state.edl.duration, accuracy: 0.01)
                state.panels.graphicShelf = .used
                try await Task.sleep(for: .seconds(7))
                try await Self.capture(window, to: "\(folder)/25-used.png")
                state.edit { $0.overlays.removeLast() }
                state.panels.graphicShelf = .everyday
            }
            if number == 0 {
                // Ready grounds for words: the text fits, follows its card, and survives another look.
                let notes = try PackLibrary.install(source.deletingLastPathComponent().appendingPathComponent("notatki.kadrpack"))
                state.reloadPacks()
                FontLibraryManager.shared.reload()
                state.edit { $0.overlays.removeAll(); $0.titles.removeAll() }
                state.preview.seek(to: 0.2)
                state.addGraphic(try XCTUnwrap(notes.graphics.first { $0.id == "sticky_card" }), of: notes)
                try await Self.wait { !state.document.titles.isEmpty }
                let words = try XCTUnwrap(state.document.titles.first)
                XCTAssertEqual(state.selection, .title(words.id))
                let largest = words.style.size
                state.edit { $0.titles[0].text = "Znacznie dłuższy tekst, który musi się zmieścić na tej samej małej karteczce, choćby drobniejszymi literami" }
                XCTAssertLessThan(state.document.titles[0].style.size, largest)
                state.placeSelection("test") { ($0.x, $0.rotation) = (-0.12, 6) }
                XCTAssertEqual(state.document.overlays[0].transform.base.rotation, 6)
                XCTAssertEqual(state.document.titles[0].transform.base.rotation, 6)
                state.replaceGraphic(state.document.overlays[0].id, with: try XCTUnwrap(notes.graphics.first { $0.id == "paper_card" }), of: notes)
                XCTAssertEqual(state.document.titles.count, 1)
                XCTAssertTrue(state.document.titles[0].text.hasPrefix("Znacznie"))
                XCTAssertEqual(state.document.titles[0].style.fontID, "DM Serif Display")
                // Every colour by itself, taken from the film; the letters stay readable.
                let card = state.document.overlays[0].id
                await state.match(.overlay(card))
                let colors = try XCTUnwrap(state.document.overlays[0].colors)
                XCTAssertGreaterThan(colors.from.count, 0)
                XCTAssertFalse(colors.isPlain)
                state.addGraphic(try XCTUnwrap(notes.graphics.first { $0.id == "clean_list" }), of: notes)
                try await Self.wait { state.document.titles.count == 2 }
                await state.matchEverything()
                XCTAssertTrue(state.document.overlays.allSatisfy { $0.colors != nil || $0.tint != nil })
                state.browserTab = .graphics
                state.panels.graphicPack = notes.id
                state.panels.graphicCategory = .cards
                try await Task.sleep(for: .seconds(7))
                state.preview.pause()
                state.preview.seek(to: 2.6)
                try await Task.sleep(for: .seconds(2))
                try await Self.capture(window, to: "\(folder)/26-cards.png")
                (state.panels.graphicPack, state.panels.graphicCategory) = (nil, nil)
                state.edit { $0.overlays.removeAll() }
                XCTAssertTrue(state.document.titles.isEmpty, "words go with their cards")
                PackLibrary.remove(notes.id)

                // The film is blurred below a title and gets sharp again with it.
                var title = TitleClip(text: "Zapamiętaj to zdanie", start: 1, duration: 2, style: CaptionStyle())
                title.style.verticalPosition = 0.5
                let written = title
                state.edit { $0.titles.append(written) }
                state.blurBelow(written.id)
                let blur = try XCTUnwrap(state.document.effect(for: written.id))
                XCTAssertEqual(blur.start, 1 - FilmEffect.lead, accuracy: 0.001)
                state.edit { $0.titles[0].start = 1.5 }
                XCTAssertEqual(state.document.effect(for: written.id)?.start ?? 0, 1.5 - FilmEffect.lead, accuracy: 0.001)
                state.showBrowser(.looks)
                state.selection = .overlay(blur.id)
                try await Self.wait { !state.preview.isBuilding }
                state.preview.seek(to: 2.6)
                try await Task.sleep(for: .seconds(6))
                try await Self.capture(window, to: "\(folder)/27-effects.png")
                state.selection = nil
                state.freezeFrame()
                try await Self.wait { state.document.overlays.contains { $0.isInsert } }
                XCTAssertEqual(state.document.overlaysInOrder.first?.isInsert, true, "the still picture lies under the blur")
                state.edit { $0.titles.removeAll() }
                XCTAssertFalse(state.document.overlays.contains { $0.effect != nil })
                state.edit { $0.overlays.removeAll() }
            }
            PackLibrary.remove(theme.id)
        }
        state.selection = nil
        for (index, sheet) in [ActiveSheet.export, .settings, .takes].enumerated() {
            state.sheet = sheet
            try await Task.sleep(for: .seconds(4))
            try await Self.capture(window, to: "\(folder)/\(20 + index)-sheet-\(sheet.rawValue).png")
            state.sheet = nil
            try await Task.sleep(for: .seconds(2))
        }
        // What goes out beside the film
        let inserted = try XCTUnwrap(state.document.media.values.first { item in state.document.clips.contains { $0.mediaID == item.id } })
        state.setSource(SourceCredit(title: "Spacer po lesie", author: "Jan Przykład", link: "https://example.com/las", licence: "CC BY 4.0"), ofMedia: inserted.id)
        state.edit { $0.intro = "Kilka spokojnych ujęć i jedna myśl na koniec." }
        XCTAssertTrue(state.usedSources.contains { $0.credit?.author == "Jan Przykład" })
        state.sheet = .export
        try await Task.sleep(for: .seconds(4))
        for (index, share) in [0.35, 0.65, 1].enumerated() {
            Self.scroll(window, to: share)
            try await Task.sleep(for: .seconds(2))
            try await Self.capture(window, to: "\(folder)/\(39 + index)-publishing.png")
        }
        state.sheet = .settings
        try await Task.sleep(for: .seconds(4))
        Self.scroll(window, to: 1)
        try await Task.sleep(for: .seconds(2))
        try await Self.capture(window, to: "\(folder)/42-update.png")
        state.sheet = .licences
        try await Task.sleep(for: .seconds(4))
        try await Self.capture(window, to: "\(folder)/43-licences.png")
        state.sheet = nil
        try await Task.sleep(for: .seconds(2))
        state.page = .edit
        state.selection = state.document.clips.first { $0.mediaID == inserted.id }.map { .clip($0.id) }
        state.wantedSection = L.Sources.title
        try await Task.sleep(for: .seconds(4))
        try await Self.capture(window, to: "\(folder)/44-source.png")
        state.selection = nil
        // Panels moved by hand
        for (name, tab, layout) in [
            ("usual", BrowserTab.graphics, DeskLayout()), ("tall", .looks, DeskLayout(library: 460, timeline: 220, isTall: true)),
            ("wide", .graphics, DeskLayout(library: 420, settings: 260)), ("sounds", .sounds, DeskLayout(timeline: 160)),
            ("away", .graphics, DeskLayout(hidden: [.library, .settings, .timeline]))
        ] {
            state.browserTab = tab
            state.layout = layout
            try await Task.sleep(for: .seconds(3))
            try await Self.capture(window, to: "\(folder)/45-windows-\(name).png")
        }
        state.layout = DeskLayout()
        // Upright: both panels below the timeline
        if scene.screen.bounds.height > scene.screen.bounds.width {
            window.transform = .identity
            window.frame = scene.screen.bounds
            window.rootViewController = UIHostingController(rootView: StudioWorkspaceView().environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent).statusBarHidden())
            for (index, page) in [WorkspacePage.edit, .text].enumerated() {
                state.page = page
                state.selection = index == 0 ? state.document.clips.first.map { .clip($0.id) } : nil
                try await Task.sleep(for: .seconds(4))
                try await Self.capture(window, to: "\(folder)/\(23 + index)-upright-\(page.rawValue).png")
            }
            for (name, layout) in [("moved", DeskLayout(uprightTimeline: 180, uprightPanels: 520, share: 0.65)), ("no-settings", DeskLayout(hidden: [.settings])), ("away", DeskLayout(hidden: [.library, .settings, .timeline]))] {
                state.layout = layout
                try await Task.sleep(for: .seconds(3))
                try await Self.capture(window, to: "\(folder)/46-upright-\(name).png")
            }
            state.layout = DeskLayout()
            state.page = .edit
            window.bounds = CGRect(x: 0, y: 0, width: scene.screen.bounds.height, height: scene.screen.bounds.width)
            window.center = CGPoint(x: scene.screen.bounds.midX, y: scene.screen.bounds.midY)
            window.transform = CGAffineTransform(rotationAngle: .pi / 2)
        }
        PackLibrary.remove(pack.id)
        XCTAssertFalse(PackLibrary.installed().contains { $0.id == pack.id })
        state.reloadPacks()
        window.rootViewController = UIHostingController(rootView: StudioWorkspaceView().environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent))
        state.newProject()
        state.page = .text
        try await Task.sleep(for: .seconds(3))
        try await Self.capture(window, to: "\(folder)/11-empty.png")
        state.page = .edit
        window.isHidden = true
    }

    /// Charts, handwriting, the pickers of the bar, chosen words and the upright format
    func testScreenshotsOfWriting() async throws {
        guard let folder = ProcessInfo.processInfo.environment["KADR_SCREENSHOTS"] else { throw XCTSkip("No target folder") }
        let (state, _, window) = try await Self.studio()
        defer { window.isHidden = true }
        func studio() -> UIViewController { UIHostingController(rootView: StudioWorkspaceView().environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent).statusBarHidden()) }
        state.edit { $0.titles.removeAll(); $0.overlays.removeAll() }
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Packs")
        for name in ["notatki", "nauka", "wykresy"] { _ = try PackLibrary.install(packs.appendingPathComponent("\(name).kadrpack")) }
        state.reloadPacks()
        let charts = try XCTUnwrap(state.packs.first { $0.graphics.contains { $0.id == "bars_week" } })

        // A chart with own numbers and its panel
        state.preview.seek(to: 0.2)
        state.addGraphic(try XCTUnwrap(charts.graphics.first { $0.id == "bars_week" }), of: charts)
        try await Self.wait { !state.document.overlays.isEmpty }
        let chart = try XCTUnwrap(state.document.overlays.first)
        XCTAssertNotNil(chart.chart)
        state.edit { film in film.overlays.update(chart.id) { $0.chart?.values[1].value = 47 } }
        state.selection = .overlay(chart.id)
        state.inspectorTab = .motion
        try await Task.sleep(for: .seconds(8))
        state.preview.pause()
        state.preview.seek(to: chart.start + min(chart.duration - 0.2, 2.6))
        try await Task.sleep(for: .seconds(3))
        try await Self.capture(window, to: "\(folder)/30-chart.png")

        // Upright film: wider panels beside it
        let format = state.document.aspect
        state.setFormat(.portrait)
        state.showBrowser(.graphics)
        state.panels.graphicShelf = .pictures
        try await Task.sleep(for: .seconds(6))
        try await Self.capture(window, to: "\(folder)/31-portrait.png")
        state.setFormat(format)
        state.panels.graphicShelf = .everyday
        state.edit { $0.overlays.removeAll() }

        // What opens at "Grafika" and "Dźwięk"
        window.rootViewController = UIHostingController(rootView: HStack(alignment: .top, spacing: 24) {
            GraphicPicker {}.frame(width: 420, height: 560)
            SoundPicker {}.frame(width: 420, height: 560)
        }.padding(24).background(StudioTheme.background).environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent))
        try await Task.sleep(for: .seconds(8))
        try await Self.capture(window, to: "\(folder)/32-pickers.png")

        // Somebody writes on the film: a ring, an arrow and a line below, then a page of their own.
        window.rootViewController = studio()
        func write(_ session: InkSession) {
            func add(_ from: Double, _ count: Int, _ point: (Double) -> (Double, Double)) {
                var capture = InkCapture(pen: session.pen, ratio: state.document.aspect.ratio, time: 0)
                for step in 0...count {
                    let place = point(Double(step) / Double(count))
                    capture.add(x: place.0, y: place.1, time: Double(step) / 60, force: 0.45 + 0.2 * sin(Double(step) / 9))
                }
                session.add(capture, at: from)
            }
            add(0, 60) { (0.5 + 0.13 * cos(6.6 * $0 - 1.8), 0.42 + 0.2 * sin(6.6 * $0 - 1.8)) }
            add(1.2, 36) { (0.78 - 0.13 * $0, 0.72 - 0.17 * $0 - 0.05 * sin(3.1 * $0)) }
            add(1.9, 14) { (0.692 - 0.042 * $0, 0.52 + 0.03 * $0) }
            add(2.2, 14) { (0.65 + 0.018 * $0, 0.55 + 0.075 * $0) }
            // Loops as in a word
            add(2.6, 90) { (0.1 + 0.2 * $0 + 0.016 * sin(44 * $0), 0.8 + 0.045 * cos(44 * $0)) }
        }
        state.preview.seek(to: 0.4)
        state.beginInk()
        try await Task.sleep(for: .seconds(4))
        write(try XCTUnwrap(state.ink))
        try await Task.sleep(for: .seconds(2))
        try await Self.capture(window, to: "\(folder)/33-writing.png")
        state.endInk(saves: true)
        try await Self.wait { !state.document.overlays.isEmpty }
        let ink = try XCTUnwrap(state.document.overlays.first, state.message ?? "")
        XCTAssertEqual(ink.writing?.strokes.count, 5)
        XCTAssertNil(state.ink)
        try await Task.sleep(for: .seconds(8))
        state.preview.pause()
        state.preview.seek(to: ink.start + 2.2)
        try await Task.sleep(for: .seconds(3))
        try await Self.capture(window, to: "\(folder)/34-written.png")
        state.edit { $0.overlays.removeAll() }
        state.beginInk(board: InkBoard(paper: .cream, pattern: .dots))
        try await Task.sleep(for: .seconds(3))
        write(try XCTUnwrap(state.ink))
        try await Task.sleep(for: .seconds(2))
        try await Self.capture(window, to: "\(folder)/35-board.png")
        state.endInk(saves: false)
        XCTAssertNil(state.ink)

        // Many tracks with elements above each other, and the panel of a title
        let notes = try XCTUnwrap(state.packs.first { $0.graphics.contains { $0.id == "clean_list" } })
        state.preview.seek(to: 0.3)
        for id in ["bars_dark", "counter_money"] { state.addGraphic(try XCTUnwrap(charts.graphics.first { $0.id == id }), of: charts) }
        state.addGraphic(try XCTUnwrap(notes.graphics.first { $0.id == "clean_list" }), of: notes)
        try await Self.wait { state.document.overlays.count == 3 }
        state.edit { film in
            for index in film.overlays.indices { (film.overlays[index].start, film.overlays[index].duration) = (0.3 + 0.4 * Double(index), 3) }
            film.titles.append(TitleClip(text: "Spokojne światło", start: 0.4, duration: 3, style: film.titleStyle))
            for (lane, path) in [(AudioLane.music, "Music/lofi_jazzy_keys.m4a"), (.sfx, "SFX/keyboard.m4a")] {
                film.audioClips.append(AudioClip(lane: lane, asset: AudioAssetRef(origin: .bundled, path: path, title: "Klawisze"), start: 0.5))
            }
        }
        state.selection = state.document.titles.last.map { .title($0.id) }
        try await Task.sleep(for: .seconds(9))
        state.preview.pause()
        state.preview.seek(to: 2.2)
        try await Task.sleep(for: .seconds(3))
        try await Self.capture(window, to: "\(folder)/38-many-tracks.png")
        state.edit { $0.overlays.removeAll(); $0.titles.removeAll() }

        // The text page with chosen words
        let speech = "Dlaczego większość nagrań brzmi źle? Największy błąd to odległość mikrofonu od ust. Postaw go dwadzieścia centymetrów od siebie. Taka odległość usuwa pogłos. Sprawdź to na jednym zdaniu."
        var words: [TranscriptWord] = []
        for text in speech.split(separator: " ") {
            let start = (words.last?.end ?? 0) + (words.last?.text.hasSuffix(".") ?? false ? 0.12 : 0.02)
            words.append(TranscriptWord(text: String(text), start: start, end: start + 0.08))
        }
        words[7].confidence = 0.2
        let spoken = words
        state.edit { document in for id in document.media.keys { document.media[id]?.transcript = spoken } }
        state.page = .text
        try await Task.sleep(for: .seconds(3))
        state.textSelection = Set(spoken[6...9].map(\.id))
        try await Task.sleep(for: .seconds(2))
        try await Self.capture(window, to: "\(folder)/36-words.png")
        state.textSelection = []
        state.page = .edit
        state.showBrowser(.packs)
        state.openPackID = nil
        try await Task.sleep(for: .seconds(4))
        try await Self.capture(window, to: "\(folder)/37-packs.png")
    }

    /// The whole app with the sample film in a window that lies on its side
    private static func studio() async throws -> (AppState, UIWindowScene, UIWindow) {
        let state = AppState()
        let document = try await sampleProject()
        state.edit { $0 = document }
        // As after "add title"
        await state.protectTexts()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: StudioWorkspaceView().environment(state).preferredColorScheme(.dark).tint(StudioTheme.accent).statusBarHidden())
        // The simulator stands upright and cannot be turned from here, so the whole landscape window is turned in it.
        if scene.screen.bounds.height > scene.screen.bounds.width {
            window.bounds = CGRect(x: 0, y: 0, width: scene.screen.bounds.height, height: scene.screen.bounds.width)
            window.center = CGPoint(x: scene.screen.bounds.midX, y: scene.screen.bounds.midY)
            window.transform = CGAffineTransform(rotationAngle: .pi / 2)
        }
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(6))
        return (state, scene, window)
    }

    /// A busy simulator takes its time.
    private static func wait(_ isReady: () -> Bool) async throws {
        for _ in 0..<30 where !isReady() { try await Task.sleep(for: .seconds(1)) }
    }

    /// The workflow answers a ".want" file with a picture of the simulator's screen. Unlike drawHierarchy it contains Metal.
    /// Moves the longest list of the open sheet.
    private static func scroll(_ window: UIWindow, to share: Double) {
        func lists(_ view: UIView) -> [UIScrollView] { (view as? UIScrollView).map { [$0] } ?? view.subviews.flatMap(lists) }
        let list = lists(window.rootViewController?.presentedViewController?.view ?? window).max { $0.contentSize.height < $1.contentSize.height }
        guard let list, list.contentSize.height > list.bounds.height else { return }
        list.setContentOffset(CGPoint(x: 0, y: (list.contentSize.height - list.bounds.height) * share), animated: false)
    }

    private static func capture(_ window: UIWindow, to path: String) async throws {
        let request = path + ".want"
        try Data().write(to: URL(fileURLWithPath: request))
        // Slow machines need long. A late picture would show the next page under the name of this one.
        for _ in 0..<180 {
            if FileManager.default.fileExists(atPath: path) { return }
            try await Task.sleep(for: .milliseconds(250))
        }
        try? FileManager.default.removeItem(atPath: request)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: path))
    }

    private nonisolated static func peak(of url: URL) async throws -> Float {
        var peak: Float = 0
        try await AudioFileReader.read(url, sampleRate: 48_000, channels: 2) { samples in peak = max(peak, samples.map(abs).max() ?? 0) }
        return peak
    }

    // MARK: Material

    /// Two clips of a generated film, one cut, a dissolve, an insert, a title, captions and ambient sound.
    static func sampleProject() async throws -> ProjectDocument {
        let url = AppFolders.media.appendingPathComponent("test-clip.mov")
        if !FileManager.default.fileExists(atPath: url.path) { try await writeClip(to: url) }
        var item = try await MediaImporter.inspect(url)
        let words = "Zażółć gęślą jaźń w spokojnym kadrze.".split(separator: " ")
        item.transcript = words.enumerated().map { TranscriptWord(text: String($1), start: Double($0) * 0.3 + 0.2, end: Double($0) * 0.3 + 0.45) }
        item.transcript[1].isEmphasized = true
        var document = ProjectDocument(name: "Test", recipe: .essay)
        document.media[item.id] = item
        document.clips = [
            VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 3),
            VideoClip(mediaID: item.id, sourceStart: 0.5, sourceEnd: 3, transition: ClipTransition(kind: .filmDissolve, duration: 0.5)),
        ]
        document.media[item.id]?.pauseCuts = [TimeSpan(start: 2.5, end: 3)]
        document.overlays = [OverlayClip(mediaID: item.id, start: 2.6, duration: 1)]
        document.titles = [TitleClip(text: "Rozdział pierwszy", start: 0.2, duration: 2, style: document.titleStyle)]
        document.audioClips = [AudioClip(lane: .ambient, asset: AudioAssetRef(origin: .bundled, path: "Ambient/soft_rain.m4a", title: "Deszcz"), loops: true)]
        return document
    }

    private nonisolated static func writeClip(to url: URL) async throws {
        // An unfinished film never stands in the place of the finished one.
        let draft = FileManager.default.temporaryDirectory.appendingPathComponent("clip-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: draft, fileType: .mov)
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1280, AVVideoHeightKey: 720])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 1280, kCVPixelBufferHeightKey as String: 720,
        ])
        let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000])
        writer.add(video)
        writer.add(audio)
        guard writer.startWriting() else { throw try XCTUnwrap(writer.error) }
        writer.startSession(atSourceTime: .zero)
        // Whichever is ready gets its next part. Waiting for one of them alone can last for ever, because the writer may be waiting for the other.
        var (frame, part) = (0, 0)
        let deadline = Date.now.addingTimeInterval(180)
        while frame < 90 || part < 6 {
            var isWaiting = true
            if frame < 90, video.isReadyForMoreMediaData {
                adaptor.append(try picture(frame), withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
                (frame, isWaiting) = (frame + 1, false)
                if frame == 90 { video.markAsFinished() }
            }
            if part < 6, audio.isReadyForMoreMediaData {
                audio.append(try tone(start: part * 24_000, count: 24_000))
                (part, isWaiting) = (part + 1, false)
                if part == 6 { audio.markAsFinished() }
            }
            guard isWaiting else { continue }
            guard writer.status == .writing, Date.now < deadline else {
                writer.cancelWriting()
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        await writer.finishWriting()
        guard writer.status == .completed else { throw try XCTUnwrap(writer.error) }
        try FileManager.default.moveItem(at: draft, to: url)
    }

    /// Warm gradient with a moving disc.
    private nonisolated static func picture(_ frame: Int) throws -> CVPixelBuffer {
        var created: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1280, 720, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &created)
        let buffer = try XCTUnwrap(created)
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let context = try XCTUnwrap(CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: 1280, height: 720, bitsPerComponent: 8,
                                              bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue))
        let colors = [CGColor(red: 0.18, green: 0.24, blue: 0.34, alpha: 1), CGColor(red: 0.86, green: 0.62, blue: 0.38, alpha: 1)] as CFArray
        let gradient = try XCTUnwrap(CGGradient(colorsSpace: nil, colors: colors, locations: [0, 1]))
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 1280, y: 720), options: [])
        context.setFillColor(CGColor(red: 0.95, green: 0.90, blue: 0.80, alpha: 1))
        context.fillEllipse(in: CGRect(x: 520 + frame * 2, y: 260, width: 200, height: 200))
        return buffer
    }

    private nonisolated static func tone(start: Int, count: Int) throws -> CMSampleBuffer {
        var samples = (0..<count).map { Float(sin(Double(start + $0) * 2 * .pi * 220 / 48_000) * 0.2) }
        var format = AudioStreamBasicDescription(mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                                                 mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0)
        var description: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &format, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &description)
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: count * 4, blockAllocator: nil, customBlockSource: nil,
                                           offsetToData: 0, dataLength: count * 4, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        let data = try XCTUnwrap(block)
        CMBlockBufferReplaceDataBytes(with: &samples, blockBuffer: data, offsetIntoDestination: 0, dataLength: count * 4)
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: data, formatDescription: try XCTUnwrap(description), sampleCount: count,
                                                             presentationTimeStamp: CMTime(value: CMTimeValue(start), timescale: 48_000), packetDescriptions: nil, sampleBufferOut: &sample)
        return try XCTUnwrap(sample)
    }

    private nonisolated static func pixels(of url: URL, at time: Double) async throws -> [SIMD3<Float>] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.maximumSize = CGSize(width: 270, height: 480)
        // Without this the nearest keyframe comes back, which can be the first frame of the film.
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return AutoLookAnalyzer.linearPixels(of: try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image)
    }

    private static func brightness(of url: URL, at time: Double) async throws -> Double {
        let pixels = try await pixels(of: url, at: time)
        return pixels.map { Double($0.x + $0.y + $0.z) / 3 }.reduce(0, +) / Double(max(pixels.count, 1))
    }
}

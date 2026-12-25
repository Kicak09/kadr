import AVFoundation
import CoreGraphics
import UIKit

/// Tries every part of the app on this iPad and says in plain words what works. Nothing leaves the device.
enum SelfCheck {
    struct Result: Sendable, Identifiable {
        enum State: Sendable { case passed, failed, skipped }
        var title: String
        var state: State
        var detail: String
        var id: String { title }
    }

    private struct Failure: Error { var text: String }

    /// - Parameters:
    ///   - document: the open project; its first seconds are used, so the check covers real footage
    ///   - onResult: called after every step
    static func run(_ document: ProjectDocument, speechModel: WhisperModel, onResult: @escaping @MainActor (Result) -> Void) async {
        func step(_ title: String, _ body: () async throws -> String?) async {
            guard !Task.isCancelled else { return }
            do {
                let detail = try await body()
                await onResult(Result(title: title, state: detail == nil ? .skipped : .passed, detail: detail ?? L.Check.skipped))
            } catch let failure as Failure {
                await onResult(Result(title: title, state: .failed, detail: failure.text))
            } catch {
                await onResult(Result(title: title, state: .failed, detail: error.localizedDescription))
            }
        }

        await step(L.Check.device) { await device() }
        await step(L.Check.graphics) {
            guard let context = MetalContext.shared else { throw Failure(text: L.Check.noGraphics) }
            _ = try RenderPipeline(context: context)
            return context.device.name
        }
        await step(L.Check.fonts) {
            let fonts = await MainActor.run { FontLibraryManager.shared.entries }
            let missing = fonts.filter { $0.file == nil }.map(\.id)
            guard missing.isEmpty else { throw Failure(text: L.Check.missing(missing.joined(separator: ", "))) }
            return "\(fonts.count)"
        }
        await step(L.Check.sounds) {
            let assets = await MainActor.run { Array(AudioLibraryManager().catalog.values) }
            let broken = assets.filter { asset in
                guard let url = AudioLibraryManager.url(for: asset), let file = try? AVAudioFile(forReading: url) else { return true }
                return file.length == 0
            }
            guard broken.isEmpty, !assets.isEmpty else { throw Failure(text: L.Check.missing(broken.map(\.title).joined(separator: ", "))) }
            return "\(assets.count)"
        }

        var film: ProjectDocument?
        await step(L.Check.film) {
            film = try await shortFilm(document)
            return film?.name
        }
        guard let film, let clip = film.clips.first, let item = film.media[clip.mediaID] else { return }
        let source = AppFolders.media.appendingPathComponent(item.fileName)
        defer { if item.fileName == sampleName { try? FileManager.default.removeItem(at: source) } }

        for is4K in [false, true] {
            await step(is4K ? L.Check.export4K : L.Check.export) { try await export(film, is4K: is4K) }
        }
        await step(L.Audio.isolation) {
            guard VoiceIsolator.isAvailable else { throw Failure(text: L.Check.notAvailable) }
            guard item.hasAudio else { return nil }
            let started = Date()
            let short = try await VoiceIsolator.isolate(source, amount: 0.8, sampleRate: 48_000)
            defer { try? FileManager.default.removeItem(at: short) }
            return L.Check.seconds(Date().timeIntervalSince(started))
        }
        await step(L.Tracking.stabilization) {
            let started = Date()
            let motion = try await CameraMotionAnalyzer.analyze(source, range: clip.sourceRange) { _ in }
            let path = StabilizedPath(motion, strength: 0.5)
            return L.Check.motion(motion.times.count, Date().timeIntervalSince(started), Int(((path.zoom - 1) * 100).rounded()))
        }
        await step(L.Check.person) {
            guard item.fileName != sampleName else { return nil }
            var share: Double?
            let segmenter = PersonSegmenter()
            try await FrameReader.read(source, range: TimeSpan(start: clip.sourceStart, end: min(clip.sourceEnd, clip.sourceStart + 0.5)), maximumSide: 1280, interval: 1) { frame, _ in
                share = segmenter.mask(for: frame).map(coverage)
            }
            guard let share else { throw Failure(text: L.Check.notAvailable) }
            return L.Check.personShare(Int((share * 100).rounded()))
        }
        await step(L.Settings.transcription) {
            guard item.fileName != sampleName, item.hasAudio, item.duration <= 180, WhisperKitService.downloadedFolder(speechModel) != nil else { return nil }
            let started = Date()
            let words = try await TranscriptEngine.transcribe(item, model: speechModel) { _ in }
            return L.Check.words(words.count, Date().timeIntervalSince(started))
        }
    }

    // MARK: Steps

    @MainActor private static func device() -> String {
        let memory = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        let values = try? AppFolders.documents.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let free = Double(values?.volumeAvailableCapacityForImportantUsage ?? 0) / 1_000_000_000
        return "iPadOS \(UIDevice.current.systemVersion), \(String(format: "%.0f GB RAM", memory)), \(L.Check.free(free))"
    }

    private static func export(_ film: ProjectDocument, is4K: Bool) async throws -> String {
        let url = AppFolders.exports.appendingPathComponent("check-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let started = Date()
        try await VideoExporter.export(film, lut: nil, settings: ExportSettings(is4K: is4K), to: url) { _ in }
        let elapsed = Date().timeIntervalSince(started)
        let asset = AVURLAsset(url: url)
        let length = try await asset.load(.duration).seconds
        let planned = film.edl.duration
        guard abs(length - planned) < 0.2 else { throw Failure(text: L.Check.wrongLength(length, planned)) }
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Failure(text: L.Check.notAvailable) }
        let size = try await track.load(.naturalSize)
        // The sound has to be in the file, not only its track.
        let loudness = try await AudioAnalyzer.shared.envelope(of: url).percentile(0.9)
        guard loudness > -60 else { throw Failure(text: L.Check.silent) }
        return L.Check.speed(Int(size.width), Int(size.height), length / max(elapsed, 0.01))
    }

    private static func coverage(_ mask: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return 0 }
        let (width, height, stride) = (CVPixelBufferGetWidth(mask), CVPixelBufferGetHeight(mask), CVPixelBufferGetBytesPerRow(mask))
        var count = 0
        for y in 0..<height {
            let row = (base + y * stride).assumingMemoryBound(to: UInt8.self)
            for x in 0..<width where row[x] > 127 { count += 1 }
        }
        return Double(count) / Double(max(width * height, 1))
    }

    // MARK: Material

    private static let sampleName = "kadr-check.mov"

    /// Six seconds of the open project with a title and rain, or of a generated film when the project is empty.
    private static func shortFilm(_ document: ProjectDocument) async throws -> ProjectDocument {
        var film = document
        film.name = L.Check.yourFilm
        if let clip = film.clips.first(where: { document.media[$0.mediaID]?.kind == .video }) {
            var short = clip
            short.sourceEnd = min(clip.sourceEnd, clip.sourceStart + 6)
            film.clips = [short]
        } else {
            let url = AppFolders.media.appendingPathComponent(sampleName)
            try? FileManager.default.removeItem(at: url)
            try await SampleFilm.write(to: url, seconds: 3)
            let item = try await MediaImporter.inspect(url)
            film = ProjectDocument(name: L.Check.sampleFilm, recipe: .essay)
            film.media[item.id] = item
            film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 3)]
        }
        film.overlays = []
        film.titles = [TitleClip(text: "Zażółć gęślą jaźń", start: 0.2, duration: 2, style: film.titleStyle)]
        film.audioClips = [AudioClip(lane: .ambient, asset: AudioAssetRef(origin: .bundled, path: "Ambient/soft_rain.m4a", title: ""), loops: true)]
        return film
    }
}

/// A moving disc and a quiet tone, for checks without the user's footage.
enum SampleFilm {
    static func write(to url: URL, seconds: Int) async throws {
        let (width, height) = (1280, 720)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        input.expectsMediaDataInRealTime = false
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? KadrError.cannotReadFrames }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<seconds * 30 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            guard let picture = picture(frame, width, height) else { throw KadrError.cannotReadFrames }
            adaptor.append(picture, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? KadrError.cannotReadFrames }
    }

    private static func picture(_ frame: Int, _ width: Int, _ height: Int) -> CVPixelBuffer? {
        var created: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()] as CFDictionary, &created)
        guard let buffer = created, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        // Stripes give the motion analysis something to hold on to.
        for stripe in 0..<16 {
            let shade = 0.25 + Double((stripe * 7) % 16) / 40
            context.setFillColor(CGColor(red: shade, green: shade * 0.9, blue: shade * 0.8, alpha: 1))
            context.fill(CGRect(x: stripe * width / 16, y: (stripe % 3) * 40, width: width / 16, height: height))
        }
        context.setFillColor(CGColor(red: 0.95, green: 0.9, blue: 0.8, alpha: 1))
        context.fillEllipse(in: CGRect(x: 400 + frame * 2, y: 260, width: 200, height: 200))
        return buffer
    }
}

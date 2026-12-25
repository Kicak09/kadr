import AVFoundation

struct ExportSettings: Sendable, Equatable {
    enum Codec: String, CaseIterable, Sendable, Identifiable {
        case hevc, h264
        var id: String { rawValue }
    }
    var codec: Codec = .hevc
    var is4K = false
    /// Megabits per second at 1080p 30
    var quality: Double = 16
}

/// Streaming export: one frame is decoded, rendered and encoded at a time, so memory use does not
/// depend on the length of the film.
enum VideoExporter {
    static func export(_ document: ProjectDocument, lut: CubeLUT?, settings: ExportSettings, to url: URL,
                       progress: @escaping @Sendable (Double) -> Void) async throws {
        let build = try await CompositionBuilder.build(document, requiresMastering: true)
        let snapshot = CompositionBuilder.snapshot(document, build: build, lut: lut, options: RenderOptions(isFinal: true))
        let videoComposition = CompositionBuilder.videoComposition(build: build, snapshot: snapshot, frameRate: document.frameRate, scale: settings.is4K ? 2 : 1)
        try? FileManager.default.removeItem(at: url)

        let reader = try AVAssetReader(asset: build.composition)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        reader.timeRange = CMTimeRange(start: .zero, duration: .timeline(build.duration))

        let videoTracks = try await build.composition.loadTracks(withMediaType: .video)
        let videoOutput = AVAssetReaderVideoCompositionOutput(videoTracks: videoTracks, videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        videoOutput.videoComposition = videoComposition
        videoOutput.alwaysCopiesSampleData = false
        reader.add(videoOutput)

        let size = videoComposition.renderSize
        let pixelScale = size.width * size.height / (1920 * 1080)
        let bitrate = settings.quality * 1_000_000 * pow(pixelScale, 0.75) * Double(document.frameRate) / 30 * (settings.codec == .hevc ? 1 : 1.4)
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: Int(bitrate), AVVideoExpectedSourceFrameRateKey: document.frameRate,
            AVVideoMaxKeyFrameIntervalKey: document.frameRate * 2,
        ]
        if settings.codec == .h264 { compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel }
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: settings.codec == .hevc ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: compression,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ])
        videoInput.expectsMediaDataInRealTime = false
        writer.add(videoInput)

        var audio: (output: AVAssetReaderAudioMixOutput, input: AVAssetWriterInput)?
        let audioTracks = try await build.composition.loadTracks(withMediaType: .audio)
        if !audioTracks.isEmpty {
            let output = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
            ])
            output.audioMix = build.audioMix
            output.alwaysCopiesSampleData = false
            reader.add(output)
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000,
            ])
            input.expectsMediaDataInRealTime = false
            writer.add(input)
            audio = (output, input)
        }

        guard reader.startReading() else { throw KadrError.exportFailed(reader.error?.localizedDescription ?? "AVAssetReader") }
        guard writer.startWriting() else { throw KadrError.exportFailed(writer.error?.localizedDescription ?? "AVAssetWriter") }
        writer.startSession(atSourceTime: .zero)

        let total = build.duration
        let session = Unchecked((reader: reader, writer: writer))
        let picture = Unchecked((output: videoOutput, input: videoInput))
        let sound = Unchecked(audio)
        try await withTaskCancellationHandler {
            async let video: Void = pump(Unchecked(picture.value.output), into: Unchecked(picture.value.input), label: "kadr.export.video") { time in
                progress(min(time / max(total, 0.01), 1))
            }
            async let audio: Void = {
                guard let tracks = sound.value else { return }
                await pump(Unchecked(tracks.output), into: Unchecked(tracks.input), label: "kadr.export.audio") { _ in }
            }()
            _ = await (video, audio)
            try Task.checkCancellation()
        } onCancel: {
            session.value.reader.cancelReading()
        }

        if reader.status == .failed || writer.status == .failed {
            let reason = (reader.error ?? writer.error)?.localizedDescription ?? "?"
            writer.cancelWriting()
            throw KadrError.exportFailed(reason)
        }
        await writer.finishWriting()
        guard writer.status == .completed else { throw KadrError.exportFailed(writer.error?.localizedDescription ?? "?") }
        progress(1)
    }

    private static func pump(_ output: Unchecked<some AVAssetReaderOutput>, into input: Unchecked<AVAssetWriterInput>, label: String,
                             onSample: @escaping @Sendable (Double) -> Void) async {
        let queue = DispatchQueue(label: label, qos: .userInitiated)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let once = ResumeOnce(continuation)
            input.value.requestMediaDataWhenReady(on: queue) {
                while input.value.isReadyForMoreMediaData {
                    let isActive = autoreleasepool { () -> Bool in
                        guard !once.isDone, let sample = output.value.copyNextSampleBuffer() else { return false }
                        let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                        guard input.value.append(sample) else { return false }
                        onSample(time)
                        return true
                    }
                    guard isActive else {
                        if once.finish() { input.value.markAsFinished() }
                        return
                    }
                }
            }
        }
    }
}

/// Resumes a continuation exactly once.
final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?

    init(_ continuation: CheckedContinuation<Void, Never>) { self.continuation = continuation }

    var isDone: Bool { lock.withLock { continuation == nil } }

    /// `true` for the first call.
    func finish() -> Bool {
        let pending = lock.withLock { () -> CheckedContinuation<Void, Never>? in
            defer { continuation = nil }
            return continuation
        }
        pending?.resume()
        return pending != nil
    }
}

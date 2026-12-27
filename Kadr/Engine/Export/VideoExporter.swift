import AVFoundation
#if canImport(VideoToolbox)
import VideoToolbox
#endif

struct ExportSettings: Codable, Sendable, Equatable {
    enum Codec: String, Codable, CaseIterable, Sendable, Identifiable {
        case hevc, h264
        /// ProRes 422 with uncompressed sound, for further work
        case master
        var id: String { rawValue }
        var fileExtension: String { self == .master ? "mov" : "mp4" }
    }
    var codec: Codec = .hevc
    var is4K = false
    /// Megabits per second at 1080p 30
    var quality: Double = 16
    /// A film without a voice comes out as loud as one with a voice.
    var levelsSound: Bool?
    /// Every finished film goes to Photos by itself.
    var savesToPhotos: Bool?

    /// Bits per second of the picture
    func bitrate(width: Double, height: Double, frameRate: Int) -> Double {
        let share = width * height / (1920 * 1080)
        // Apple's target for ProRes 422 is 147 Mb/s at 1080p 30.
        if codec == .master { return 147_000_000 * share * Double(frameRate) / 30 }
        return quality * 1_000_000 * pow(share, 0.75) * Double(frameRate) / 30 * (codec == .hevc ? 1 : 1.4)
    }

    /// Expected size of the file in bytes
    func size(of document: ProjectDocument) -> Int64 {
        let scale = is4K ? 2.0 : 1
        let picture = bitrate(width: Double(document.aspect.canvasWidth) * scale, height: Double(document.aspect.canvasHeight) * scale, frameRate: document.frameRate)
        return Int64((picture + (codec == .master ? 2_304_000 : 256_000)) / 8 * document.edl.duration)
    }
}

/// Streaming export: one frame is decoded, rendered and encoded at a time, so memory use does not
/// depend on the length of the film.
enum VideoExporter {
    /// Not every device has an encoder for ProRes.
    static let canWriteMaster: Bool = {
        #if canImport(VideoToolbox)
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(allocator: nil, width: 1920, height: 1080, codecType: kCMVideoCodecType_AppleProRes422, encoderSpecification: nil,
                                                imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &session)
        if let session { VTCompressionSessionInvalidate(session) }
        return status == noErr
        #else
        return true
        #endif
    }()

    /// - Returns: loudness of the whole film in LUFS, `nil` without sound
    @discardableResult
    static func export(_ document: ProjectDocument, lut: CubeLUT?, settings: ExportSettings, to url: URL,
                       progress: @escaping @Sendable (Double) -> Void) async throws -> Double? {
        let isMaster = settings.codec == .master
        // A film with black holes must not leave the app unnoticed.
        if let missing = document.missingMedia.first { throw KadrError.missingFile(missing.title) }
        let free = (try? url.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
        if let free, free > 0, free < settings.size(of: document) + 200_000_000 { throw KadrError.diskFull(settings.size(of: document)) }
        let build = try await CompositionBuilder.build(document, requiresMastering: true)
        let snapshot = CompositionBuilder.snapshot(document, build: build, lut: lut, options: RenderOptions(isFinal: true))
        let videoComposition = CompositionBuilder.videoComposition(build: build, snapshot: snapshot, frameRate: document.frameRate, scale: settings.is4K ? 2 : 1, isMaster: isMaster)
        try? FileManager.default.removeItem(at: url)
        // A voice has its level already, and everything else was chosen to lie below it.
        var gain = 1.0
        if settings.levelsSound == true, CompositionBuilder.masteredFiles(document).isEmpty, let loudness = try await loudness(of: build).loudness {
            gain = pow(10, min(max(document.voice.mastering.targetLUFS - loudness, -15), 15) / 20)
        }

        let reader = try AVAssetReader(asset: build.composition)
        let writer = try AVAssetWriter(outputURL: url, fileType: isMaster ? .mov : .mp4)
        writer.shouldOptimizeForNetworkUse = !isMaster
        reader.timeRange = CMTimeRange(start: .zero, duration: .timeline(build.duration))

        let videoTracks = try await build.composition.loadTracks(withMediaType: .video)
        let videoOutput = AVAssetReaderVideoCompositionOutput(videoTracks: videoTracks, videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: isMaster ? kCVPixelFormatType_64RGBAHalf : kCVPixelFormatType_32BGRA,
        ])
        videoOutput.videoComposition = videoComposition
        videoOutput.alwaysCopiesSampleData = false
        reader.add(videoOutput)

        let size = videoComposition.renderSize
        let bitrate = settings.bitrate(width: size.width, height: size.height, frameRate: document.frameRate)
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: Int(bitrate), AVVideoExpectedSourceFrameRateKey: document.frameRate,
            AVVideoMaxKeyFrameIntervalKey: document.frameRate * 2,
        ]
        if settings.codec == .h264 { compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel }
        let codec: AVVideoCodecType = switch settings.codec {
        case .hevc: .hevc
        case .h264: .h264
        case .master: .proRes422
        }
        var picture: [String: Any] = [
            AVVideoCodecKey: codec,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ]
        if !isMaster { picture[AVVideoCompressionPropertiesKey] = compression }
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: picture)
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
            reader.add(output)
            let compressed: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]
            let plain: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
                                        AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false]
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: isMaster ? plain : compressed)
            input.expectsMediaDataInRealTime = false
            writer.add(input)
            audio = (output, input)
        }

        guard reader.startReading() else { throw KadrError.exportFailed(reader.error?.localizedDescription ?? "AVAssetReader") }
        guard writer.startWriting() else { throw KadrError.exportFailed(writer.error?.localizedDescription ?? "AVAssetWriter") }
        writer.startSession(atSourceTime: .zero)

        let total = build.duration
        let session = Unchecked((reader: reader, writer: writer))
        let frames = Unchecked((output: videoOutput, input: videoInput))
        let limiter = MasterLimiter(gain: gain)
        let sound = Unchecked(audio)
        let watch = ExportWatch()
        // An export that stands still ends with a message instead of a bar that never moves.
        let guardian = Task.detached(priority: .utility) {
            while !Task.isCancelled {
                try await Task.sleep(for: .seconds(5))
                // Everything rendered so far waits for the encoder: it is slow, not stuck. In a film that is stuck one side waits for samples.
                let isEncoderBusy = !frames.value.input.isReadyForMoreMediaData && sound.value?.input.isReadyForMoreMediaData != true
                if watch.hasStalled(isEncoderBusy: isEncoderBusy) {
                    let (reader, writer) = session.value
                    DiagnosticLog.shared.add("STALL", "\(watch.summary), reader \(reader.status.rawValue), writer \(writer.status.rawValue), encoder takes more: \(frames.value.input.isReadyForMoreMediaData)")
                    session.value.reader.cancelReading()
                    watch.stop()
                    return
                }
            }
        }
        defer { guardian.cancel() }
        try await withTaskCancellationHandler {
            async let video: Void = pump(Unchecked(frames.value.output), into: Unchecked(frames.value.input), label: "kadr.export.video", watch: watch) { time in
                progress(min(time / max(total, 0.01), 1))
            }
            async let audio: Void = {
                guard let tracks = sound.value else { return }
                await pump(Unchecked(tracks.output), into: Unchecked(tracks.input), label: "kadr.export.audio", watch: watch, limiter: limiter) { _ in }
            }()
            _ = await (video, audio)
            try Task.checkCancellation()
        } onCancel: {
            session.value.reader.cancelReading()
            watch.stop()
        }
        if watch.isStalled { throw KadrError.exportFailed(L.Errors.stalled) }

        if reader.status == .failed || writer.status == .failed {
            let reason = (reader.error ?? writer.error).map(L.Errors.plain) ?? "?"
            writer.cancelWriting()
            throw KadrError.exportFailed(reason)
        }
        await writer.finishWriting()
        guard writer.status == .completed else { throw KadrError.exportFailed(writer.error.map(L.Errors.plain) ?? "?") }
        progress(1)
        return limiter.loudness
    }

    /// Loudness of the film as it would be exported, without writing one.
    static func loudness(of build: TimelineBuild) async throws -> (loudness: Double?, peak: Double) {
        let tracks = try await build.composition.loadTracks(withMediaType: .audio)
        guard !tracks.isEmpty else { return (nil, 0) }
        let source = Unchecked((composition: build.composition, tracks: tracks, mix: build.audioMix))
        let work = Task.detached(priority: .userInitiated) {
            let reader = try AVAssetReader(asset: source.value.composition)
            let output = AVAssetReaderAudioMixOutput(audioTracks: source.value.tracks, audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
            ])
            output.audioMix = source.value.mix
            reader.add(output)
            guard reader.startReading() else { throw KadrError.exportFailed(reader.error?.localizedDescription ?? "AVAssetReader") }
            let limiter = MasterLimiter()
            while autoreleasepool(invoking: { () -> Bool in
                guard let sample = output.copyNextSampleBuffer() else { return false }
                limiter.process(sample)
                return true
            }) { try Task.checkCancellation() }
            if reader.status == .failed { throw KadrError.exportFailed(reader.error?.localizedDescription ?? "AVAssetReader") }
            return (loudness: limiter.loudness, peak: limiter.highestPeak)
        }
        return try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
    }

    private static func pump(_ output: Unchecked<some AVAssetReaderOutput>, into input: Unchecked<AVAssetWriterInput>, label: String, watch: ExportWatch, limiter: MasterLimiter? = nil,
                             onSample: @escaping @Sendable (Double) -> Void) async {
        let queue = DispatchQueue(label: label, qos: .userInitiated)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let once = ResumeOnce(continuation)
            watch.add(once)
            input.value.requestMediaDataWhenReady(on: queue) {
                while input.value.isReadyForMoreMediaData {
                    let isActive = autoreleasepool { () -> Bool in
                        guard !once.isDone, let sample = output.value.copyNextSampleBuffer() else { return false }
                        let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                        limiter?.process(sample)
                        guard input.value.append(sample) else { return false }
                        watch.count(isPicture: limiter == nil)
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

/// Voice, music and effects together may be louder than full scale. This keeps the film below -1 dB without distortion.
/// Used from one queue only.
final class MasterLimiter: @unchecked Sendable {
    private let gain: Double
    init(gain: Double = 1) { self.gain = gain }
    private var channels = [PeakLimiter(ceilingDB: -1, rate: 48_000), PeakLimiter(ceilingDB: -1, rate: 48_000)]
    private var samples: [Float] = []
    private var meters = [LoudnessMeter(rate: 48_000), LoudnessMeter(rate: 48_000)]

    /// Loudest value in front of the limiter; above 0.89 it had to work
    private(set) var highestPeak = 0.0

    /// Integrated loudness of everything that went through
    var loudness: Double? { LoudnessMeter.integrated(meters) }

    /// Changes interleaved stereo samples in place. The delay of 4 ms is far below one frame.
    func process(_ buffer: CMSampleBuffer) {
        guard let block = CMSampleBufferGetDataBuffer(buffer) else { return }
        let length = CMBlockBufferGetDataLength(block)
        samples = [Float](repeating: 0, count: length / MemoryLayout<Float>.stride)
        samples.withUnsafeMutableBytes { bytes in
            guard let base = bytes.baseAddress, CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes.count, destination: base) == noErr else { return }
            let values = bytes.bindMemory(to: Float.self)
            // One gain for both sides, so the stereo image stays still.
            var peak = 0.0
            for index in values.indices {
                let other = index ^ 1
                if index & 1 == 0 {
                    peak = Double(max(abs(values[index]), other < values.count ? abs(values[other]) : 0)) * gain
                    highestPeak = max(highestPeak, peak)
                }
                let limited = channels[index & 1].process(Double(values[index]) * gain, peak: peak)
                meters[index & 1].add(limited)
                values[index] = Float(limited)
            }
            CMBlockBufferReplaceDataBytes(with: base, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes.count)
        }
    }
}

/// Notices when neither picture nor sound moves on, and can end the waiting from outside.
final class ExportWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var waiting: [ResumeOnce] = []
    private var samples = 0
    private var lastSamples = -1
    private var quietChecks = 0
    private var stalled = false
    private var pictures = 0
    private var checks = 0

    /// For the log
    var summary: String { lock.withLock { "\(pictures) pictures and \(samples - pictures) pieces of sound in \(checks) checks, the last \(quietChecks) without any" } }

    var isStalled: Bool { lock.withLock { stalled } }
    func add(_ once: ResumeOnce) { lock.withLock { waiting.append(once) } }
    func count(isPicture: Bool) {
        lock.withLock {
            samples += 1
            if isPicture { pictures += 1 }
        }
    }

    /// Counts checks, not the clock: while the iPad holds the app nothing is expected to move.
    /// An encoder collects several pictures before it writes them, so a slow film gets more patience: the time of 20 pictures at its own pace, at most ten minutes.
    /// - Parameter isEncoderBusy: the encoder has work and takes nothing new; it always gets the ten minutes
    /// - Parameter limit: checks without a single new sample that are always allowed
    func hasStalled(isEncoderBusy: Bool = false, limit: Int = 18) -> Bool {
        lock.withLock {
            quietChecks = samples == lastSamples ? quietChecks + 1 : 0
            lastSamples = samples
            checks += 1
            let pace = pictures > 0 ? Double(checks - quietChecks) / Double(pictures) : 0
            let patience = isEncoderBusy ? 120 : max(limit, min(120, Int(pace * 20)))
            if quietChecks >= patience, waiting.contains(where: { !$0.isDone }) { stalled = true }
            return stalled
        }
    }

    func stop() { for once in lock.withLock({ waiting }) { _ = once.finish() } }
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

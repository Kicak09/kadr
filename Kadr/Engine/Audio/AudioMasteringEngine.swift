import AVFoundation

/// Offline voice mastering. The result is a file on disk, so playback costs nothing and the export
/// contains exactly what was heard.
actor AudioMasteringEngine {
    static let shared = AudioMasteringEngine()
    static let sampleRate = 48_000.0
    private struct Pass {
        let id = UUID()
        let task: Task<URL, any Error>
        /// An export waits for it.
        var isNeeded: Bool
    }

    private var running: [URL: Pass] = [:]
    private var hasTidied = false

    /// Location of the finished file, whether or not it exists yet.
    static func targetURL(for source: URL, preset: VoicePreset, settings: MasteringSettings) -> URL {
        let parameters = [settings.highPassHz, settings.deEss, settings.compressorThresholdDB, settings.compressorRatio, settings.presenceDB,
                          settings.noiseReduction, settings.targetLUFS, settings.ceilingDB, settings.isolation.amount].map { String(format: "%.3f", $0) }.joined(separator: "_")
        let key = AudioAnalyzer.cacheKey(source, "voice5|\(channels(for: preset))|\(parameters)")
        return AppFolders.audioCache.appendingPathComponent(key + ".caf")
    }

    static func finishedURL(for source: URL, preset: VoicePreset, settings: MasteringSettings) -> URL? {
        let url = targetURL(for: source, preset: preset, settings: settings)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Speech is one source in the middle; a guitar deserves its stereo image.
    private static func channels(for preset: VoicePreset) -> Int { preset == .vocalGuitar ? 2 : 1 }

    /// - Parameter isNeeded: `false` when the sound may still be changed; then `keep` stops the pass
    func master(_ source: URL, preset: VoicePreset, settings: MasteringSettings, isNeeded: Bool = true) async throws -> URL {
        if let finished = Self.finishedURL(for: source, preset: preset, settings: settings) { return finished }
        let target = Self.targetURL(for: source, preset: preset, settings: settings)
        if let pass = running[target] {
            if isNeeded { running[target]?.isNeeded = true }
            return try await pass.task.value
        }
        let channels = Self.channels(for: preset)
        let task = Task<URL, any Error>.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            // Pass 1: the noise floor comes from the shared envelope.
            let envelope = try await AudioAnalyzer.shared.envelope(of: source)
            var noiseFloor = pow(10, envelope.percentile(0.1) / 20)
            let speech = (try? await AudioAnalyzer.shared.speech(in: source)) ?? []
            // Both steps together stay below 30 dB: an empty room must not become as loud as a voice.
            // Speech arrives at one level first, because de-esser and compressor work with fixed thresholds.
            let before = pow(10, min(max(-20 - envelope.percentile(0.7, in: speech), -12), 24) / 20)
            var input = source
            // A voice with an instrument is music: isolation would remove the guitar.
            if settings.isolation.amount > 0, preset != .vocalGuitar {
                do {
                    input = try await VoiceIsolator.isolate(source, amount: settings.isolation.amount, sampleRate: Self.sampleRate)
                    noiseFloor *= 1 - settings.isolation.amount * 0.95
                } catch is CancellationError { throw CancellationError() } catch {
                    // Not available on this device: the noise reduction below still works.
                    input = source
                }
            }
            defer { if input != source { try? FileManager.default.removeItem(at: input) } }
            try await Self.render(input, to: target, channels: channels, settings: settings, noiseFloor: noiseFloor * before, before: before)
            return target
        }
        let pass = Pass(task: task, isNeeded: isNeeded)
        running[target] = pass
        // Stopped meanwhile, its place may belong to a newer one.
        defer { if running[target]?.id == pass.id { running[target] = nil } }
        return try await task.value
    }

    /// Every touch of a setting asks for another file. Passes for the earlier ones stop, and files nobody has used for a week go.
    func keep(only wanted: Set<URL>) {
        for (target, pass) in running where !pass.isNeeded && !wanted.contains(target) {
            pass.task.cancel()
            running[target] = nil
        }
        guard !hasTidied else { return }
        hasTidied = true
        let files = (try? FileManager.default.contentsOfDirectory(at: AppFolders.audioCache, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files where !file.lastPathComponent.hasSuffix(".stretch.caf") {
            let age = -((try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()).timeIntervalSinceNow
            // Left behind when the app was closed in the middle
            let isPiece = file.lastPathComponent.contains(".raw-") || file.lastPathComponent.contains(".part-")
            if isPiece ? age > 86_400 : file.pathExtension == "caf" && age > 7 * 86_400 && !wanted.contains(file.standardizedFileURL) && !wanted.contains(file) { try? FileManager.default.removeItem(at: file) }
        }
    }

    /// Notes that a film still uses the file. Once a day, because sounds made from it know it by its date.
    static func touch(_ file: URL) {
        guard let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, date.timeIntervalSinceNow < -86_400 else { return }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
    }

    private static func render(_ source: URL, to target: URL, channels: Int, settings: MasteringSettings, noiseFloor: Double, before: Double) async throws {
        let raw = target.deletingPathExtension().appendingPathExtension("raw-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: raw) }
        FileManager.default.createFile(atPath: raw.path, contents: nil)

        // Pass 2: filters and dynamics, plus the loudness of the result.
        var processors = (0..<channels).map { _ in VoiceProcessor(settings: settings, rate: sampleRate, noiseFloor: noiseFloor) }
        var meters = (0..<channels).map { _ in LoudnessMeter(rate: sampleRate) }
        let writer = try FileHandle(forWritingTo: raw)
        try await AudioFileReader.read(source, sampleRate: sampleRate, channels: channels) { samples in
            var output = samples
            for channel in 0..<channels {
                var lane = stride(from: channel, to: samples.count, by: channels).map { samples[$0] * Float(before) }
                processors[channel].process(&lane)
                for (index, value) in lane.enumerated() {
                    meters[channel].add(Double(value))
                    output[index * channels + channel] = value
                }
            }
            try output.withUnsafeBytes { try writer.write(contentsOf: Data($0)) }
        }
        try writer.close()

        // Loudness adds the power of both speakers; mono plays from both as well.
        let levels = meters.compactMap(\.integrated)
        var gain = 1.0
        if !levels.isEmpty {
            let power = levels.reduce(0) { $0 + pow(10, $1 / 10) } * (channels == 1 ? 2 : 1)
            gain = pow(10, min(max(settings.targetLUFS - 10 * log10(power), -20), 26, max(6, 30 - 20 * log10(before))) / 20)
        }

        // Pass 3: gain and limiter into the final file.
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: AVAudioChannelCount(channels), interleaved: false)
        else { throw KadrError.noAudioTrack }
        let partial = target.deletingPathExtension().appendingPathExtension("part-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: partial) }
        try autoreleasepool {
            let file = try AVAudioFile(forWriting: partial, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: channels,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ], commonFormat: .pcmFormatFloat32, interleaved: false)
            var limiters = (0..<channels).map { _ in PeakLimiter(ceilingDB: settings.ceilingDB, rate: sampleRate) }
            var toSkip = limiters[0].latency
            func write(_ frames: Int, _ value: (Int, Int) -> Double) throws {
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(frames, 1))),
                      let data = buffer.floatChannelData else { return }
                var count = 0
                for frame in 0..<frames {
                    // One gain for both sides, so the stereo image stays still.
                    let peak = (0..<channels).reduce(0.0) { max($0, abs(value(frame, $1) * gain)) }
                    for channel in 0..<channels {
                        let limited = limiters[channel].process(value(frame, channel) * gain, peak: peak)
                        if toSkip == 0 { data[channel][count] = Float(limited) }
                    }
                    if toSkip > 0 { toSkip -= 1 } else { count += 1 }  // the look-ahead delay is cut off the start
                }
                buffer.frameLength = AVAudioFrameCount(count)
                if count > 0 { try file.write(from: buffer) }
            }
            let reader = try FileHandle(forReadingFrom: raw)
            defer { try? reader.close() }
            while true {
                try Task.checkCancellation()
                let isFinished = try autoreleasepool { () -> Bool in
                    guard let data = try reader.read(upToCount: 65_536 * 4 * channels), !data.isEmpty else { return true }
                    try data.withUnsafeBytes { bytes in
                        let samples = bytes.bindMemory(to: Float.self)
                        try write(samples.count / channels) { Double(samples[$0 * channels + $1]) }
                    }
                    return false
                }
                if isFinished { break }
            }
            let latency = limiters[0].latency
            try write(latency) { _, _ in 0 }
        }
        if FileManager.default.fileExists(atPath: target.path) { return }
        try FileManager.default.moveItem(at: partial, to: target)
    }
}

import AVFoundation

/// Sound of a shot with a speed curve, as a file in its final length.
/// The system stretches such a sound from dozens of tiny pieces, and its reader can wait for one of them forever.
actor VoiceStretch {
    static let shared = VoiceStretch()
    private static let sampleRate = 48_000.0
    private var running: [URL: Task<URL, any Error>] = [:]

    /// One steady speed is safe with the system.
    static func isNeeded(for map: TimeMap) -> Bool {
        !map.isRealTime && (map.pieces.count > 1 || map.duration < 1)
    }

    /// - Parameter map: from the length on the timeline, starting at 0, to moments of the file
    func file(for source: URL, map: TimeMap) async throws -> URL {
        let knots = map.knots.map { String(format: "%.4f:%.4f", $0.source, $0.time) }.joined(separator: "_")
        let target = AppFolders.audioCache.appendingPathComponent(AudioAnalyzer.cacheKey(source, "stretch1|\(knots)") + ".stretch.caf")
        if FileManager.default.fileExists(atPath: target.path) {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: target.path)
            return target
        }
        if let task = running[target] { return try await task.value }
        let task = Task<URL, any Error>.detached(priority: .userInitiated) {
            Self.removeOld()
            try await Self.render(source, map: map, to: target)
            return target
        }
        running[target] = task
        defer { running[target] = nil }
        return try await task.value
    }

    private static func render(_ source: URL, map: TimeMap, to target: URL) async throws {
        let from = max(0, map.sourceStart - 0.05)
        var stretcher = TimeStretcher(map: map.shifted(bySource: -from), sampleRate: sampleRate, channels: 2)
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 2, interleaved: false) else { throw KadrError.noAudioTrack }
        let partial = target.deletingPathExtension().appendingPathExtension("part-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: partial) }
        var file: AVAudioFile? = try AVAudioFile(forWriting: partial, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false,
        ], commonFormat: .pcmFormatFloat32, interleaved: false)
        func write(_ samples: [Float]) throws {
            let frames = samples.count / 2
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)), let data = buffer.floatChannelData else { return }
            for frame in 0..<frames { (data[0][frame], data[1][frame]) = (samples[frame * 2], samples[frame * 2 + 1]) }
            buffer.frameLength = AVAudioFrameCount(frames)
            try file?.write(from: buffer)
        }
        try await AudioFileReader.read(source, sampleRate: sampleRate, channels: 2, range: TimeSpan(start: from, end: map.sourceEnd + 0.1)) { try write(stretcher.append($0)) }
        try write(stretcher.finish())
        file = nil  // closes it
        if FileManager.default.fileExists(atPath: target.path) { return }
        try FileManager.default.moveItem(at: partial, to: target)
    }

    /// Every touch of a curve makes a new file. Those nobody has used for two days go.
    private static func removeOld() {
        let files = (try? FileManager.default.contentsOfDirectory(at: AppFolders.audioCache, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files where file.lastPathComponent.hasSuffix(".stretch.caf") {
            let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            if date < Date(timeIntervalSinceNow: -2 * 86_400) { try? FileManager.default.removeItem(at: file) }
        }
    }
}

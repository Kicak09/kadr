import AVFoundation

/// Streams audio of any file (video, WAV, M4A, MP3) as interleaved 32-bit float.
enum AudioFileReader {
    /// - Parameter range: only this part; the first sample is then its beginning
    /// - Parameter handler: called with interleaved samples; buffers follow each other without gaps
    static func read(_ url: URL, sampleRate: Double, channels: Int, range: TimeSpan? = nil, handler: ([Float]) throws -> Void) async throws {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw KadrError.noAudioTrack }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        if let range { reader.timeRange = CMTimeRange(start: .timeline(range.start), end: .timeline(range.end)) }
        guard reader.startReading() else { throw reader.error ?? KadrError.noAudioTrack }
        var isFirst = true
        while true {
            try Task.checkCancellation()
            let isFinished = try autoreleasepool { () -> Bool in
                guard let sample = output.copyNextSampleBuffer() else { return true }
                if isFirst {
                    // Sound that starts later than the picture: fill with silence to keep one time base.
                    isFirst = false
                    let lead = CMSampleBufferGetPresentationTimeStamp(sample).seconds - (range?.start ?? 0)
                    if lead.isFinite, lead > 0.001 { try handler([Float](repeating: 0, count: Int(lead * sampleRate) * channels)) }
                }
                guard let block = CMSampleBufferGetDataBuffer(sample) else { return false }
                let length = CMBlockBufferGetDataLength(block)
                var samples = [Float](repeating: 0, count: length / MemoryLayout<Float>.size)
                let status = samples.withUnsafeMutableBytes { bytes in
                    CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes.count, destination: bytes.baseAddress!)
                }
                if status == noErr, !samples.isEmpty { try handler(samples) }
                return false
            }
            if isFinished { break }
        }
        if reader.status == .failed { throw reader.error ?? KadrError.noAudioTrack }
    }
}

/// Loudness envelopes on disk and in memory: silence detection, ducking, sync and waveforms share them.
actor AudioAnalyzer {
    static let shared = AudioAnalyzer()
    private var envelopes: [URL: EnergyEnvelope] = [:]
    private var running: [URL: Task<EnergyEnvelope, any Error>] = [:]
    private var seams: [URL: LoopSeam?] = [:]

    func envelope(of url: URL) async throws -> EnergyEnvelope {
        if let envelope = envelopes[url] { return envelope }
        if let task = running[url] { return try await task.value }
        let cacheFile = AppFolders.audioCache.appendingPathComponent(Self.cacheKey(url) + ".env")
        let task = Task<EnergyEnvelope, any Error>.detached(priority: .userInitiated) {
            if let data = try? Data(contentsOf: cacheFile), let cached = try? PropertyListDecoder().decode(EnergyEnvelope.self, from: data) { return cached }
            var accumulator = EnergyAccumulator(sampleRate: 16_000)
            try await AudioFileReader.read(url, sampleRate: 16_000, channels: 1) { accumulator.append($0) }
            let envelope = accumulator.finish()
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            try? encoder.encode(envelope).write(to: cacheFile)
            return envelope
        }
        running[url] = task
        defer { running[url] = nil }
        let envelope = try await task.value
        envelopes[url] = envelope
        return envelope
    }

    /// Where a song can go round in its rhythm; `nil` when it has no steady beat
    func seam(of url: URL) async -> LoopSeam? {
        if let known = seams[url] { return known }
        guard let envelope = try? await envelope(of: url) else { return nil }
        let seam = await Task.detached(priority: .userInitiated) { LoopSeamFinder.seam(in: envelope) }.value
        seams[url] = .some(seam)
        return seam
    }

    func speech(in url: URL) async throws -> [TimeSpan] {
        SilenceDetector.speech(in: try await envelope(of: url))
    }

    func purge() { envelopes.removeAll() }

    /// Name, size and date identify a file; the path does not, because iOS moves the app container.
    static func cacheKey(_ url: URL, _ extra: String = "") -> String {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let text = "\(url.lastPathComponent)|\(values?.fileSize ?? 0)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(extra)"
        let hash = text.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }  // FNV-1a
        return String(hash, radix: 16)
    }
}

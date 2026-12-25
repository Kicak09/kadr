import AVFoundation

/// Records a commentary with the microphone while the film runs.
@MainActor
final class NarrationRecorder {
    /// Where on the timeline the recording begins
    let start: Double
    private var recorder: AVAudioRecorder?

    init(start: Double) { self.start = start }

    static func isAllowed() async -> Bool { await AVAudioApplication.requestRecordPermission() }

    func begin() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true)
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(L.Audio.narration) \(format.string(from: Date()))").appendingPathExtension("m4a")
        let recorder = try AVAudioRecorder(url: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 160_000,
        ])
        guard recorder.record() else { throw KadrError.noAudioTrack }
        self.recorder = recorder
    }

    /// - Returns: the finished file
    func stop() -> URL? {
        guard let recorder else { return nil }
        recorder.stop()
        self.recorder = nil
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        return recorder.url
    }
}

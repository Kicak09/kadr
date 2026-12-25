import AVFoundation
import AudioToolbox

/// Separates the voice from traffic, fans and room echo with the sound isolation built into iPadOS.
/// Runs offline on a whole file; the timing of the result equals the source.
enum VoiceIsolator {
    private static var component: AudioComponentDescription {
        AudioComponentDescription(componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_AUSoundIsolation,
                                  componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
    }

    static let isAvailable: Bool = {
        var description = component
        return AudioComponentFindNext(nil, &description) != nil
    }()

    /// - Returns: temporary file, to be deleted by the caller
    static func isolate(_ source: URL, amount: Double, sampleRate: Double) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory
        let input = folder.appendingPathComponent("isolate-in-\(UUID().uuidString).caf")
        let output = folder.appendingPathComponent("isolate-out-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: input) }
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false) else { throw KadrError.noAudioTrack }
        do {
            // The engine reads plain audio files only, so the sound leaves the video first.
            var file: AVAudioFile? = try AVAudioFile(forWriting: input, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            try await AudioFileReader.read(source, sampleRate: sampleRate, channels: 1) { samples in
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)), let data = buffer.floatChannelData else { return }
                for (index, value) in samples.enumerated() { data[0][index] = value }
                buffer.frameLength = AVAudioFrameCount(samples.count)
                try file?.write(from: buffer)
            }
            file = nil
            try render(input, to: output, amount: amount, format: format)
            return output
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw error
        }
    }

    private static func render(_ input: URL, to output: URL, amount: Double, format: AVAudioFormat) throws {
        let file = try AVAudioFile(forReading: input, commonFormat: .pcmFormatFloat32, interleaved: false)
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let effect = AVAudioUnitEffect(audioComponentDescription: component)
        engine.attach(player)
        engine.attach(effect)
        engine.connect(player, to: effect, format: format)
        engine.connect(effect, to: engine.mainMixerNode, format: format)
        AudioUnitSetParameter(effect.audioUnit, AudioUnitParameterID(kAUSoundIsolationParam_SoundToIsolate), kAudioUnitScope_Global, 0,
                              AudioUnitParameterValue(kAUSoundIsolationSoundType_Voice), 0)
        AudioUnitSetParameter(effect.audioUnit, AudioUnitParameterID(kAUSoundIsolationParam_WetDryMixPercent), kAudioUnitScope_Global, 0,
                              AudioUnitParameterValue(amount * 100), 0)
        let block: AVAudioFrameCount = 4096
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: block)
        try engine.start()
        defer { engine.stop() }
        player.scheduleFile(file, at: nil, completionHandler: nil)
        player.play()

        let result = try AVAudioFile(forWriting: output, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: block), let data = buffer.floatChannelData else { throw KadrError.noAudioTrack }
        // The delay of the effect is cut off the start, so lips and voice stay together.
        var toSkip = Int((effect.auAudioUnit.latency * format.sampleRate).rounded())
        var remaining = Int(file.length)
        while remaining > 0 {
            try Task.checkCancellation()
            guard try engine.renderOffline(block, to: buffer) == .success else { throw KadrError.noAudioTrack }
            var frames = Int(buffer.frameLength)
            let skipped = min(toSkip, frames)
            if skipped > 0 {
                toSkip -= skipped
                frames -= skipped
                for index in 0..<frames { data[0][index] = data[0][index + skipped] }
            }
            frames = min(frames, remaining)
            guard frames > 0 else { continue }
            buffer.frameLength = AVAudioFrameCount(frames)
            try result.write(from: buffer)
            remaining -= frames
        }
    }
}

import Foundation

enum AudioLane: String, Codable, CaseIterable, Sendable, Identifiable {
    case music, ambient, sfx
    /// Speech recorded separately, for example a commentary
    case narration
    var id: String { rawValue }
    /// Fills the film from its start on and may loop
    var isBed: Bool { self == .music || self == .ambient }
}

/// Reference to a sound: bundled (`id` from catalog.json) or imported (file in Documents).
struct AudioAssetRef: Codable, Sendable, Equatable, Hashable {
    enum Origin: String, Codable, Sendable { case bundled, user }
    var origin: Origin
    /// Path relative to the origin's root folder.
    var path: String
    var title: String
}

/// A sound on the music, ambient or SFX lane (seconds on the timeline).
struct AudioClip: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var lane: AudioLane
    var asset: AudioAssetRef
    var start: Double = 0
    /// `nil` = until the end of the film (looped ambient and music).
    var duration: Double?
    var sourceStart: Double = 0
    /// Start of the repeated part, when the sound itself begins inside of a repetition
    var loopStart: Double?
    /// Linear gain.
    var volume: Double = 0.5
    var fadeIn: Double = 0
    var fadeOut: Double = 0
    var loops = false
    /// Placed by the auto-SFX planner; replaced whenever the plan is computed again.
    var isAutomatic = false
    /// Placed by a film template; the next one replaces it.
    var isFromTemplate: Bool?
    /// Words of a commentary, in the time of its file
    var transcript: [TranscriptWord]?
}

struct DuckingSettings: Codable, Sendable, Equatable {
    var isEnabled = true
    var attackMs: Double = 120
    var releaseMs: Double = 650
    var musicReductionDB: Double = -12
    var ambientReductionDB: Double = -8
    /// Speech threshold relative to the loudest voice level, in dB.
    var thresholdDB: Double = -32
}

enum VoicePreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case iphone, externalMic, vocalGuitar, reverberant
    var id: String { rawValue }

    var settings: MasteringSettings {
        switch self {
        case .iphone:
            MasteringSettings(highPassHz: 90, deEss: 0.45, compressorThresholdDB: -22,
                              compressorRatio: 3, presenceDB: 2.0, noiseReduction: 0.5)
        case .externalMic:
            MasteringSettings(highPassHz: 70, deEss: 0.55, compressorThresholdDB: -20,
                              compressorRatio: 2.6, presenceDB: 0.5, noiseReduction: 0.2)
        case .vocalGuitar:
            MasteringSettings(highPassHz: 40, deEss: 0.25, compressorThresholdDB: -16,
                              compressorRatio: 1.8, presenceDB: 0.5, noiseReduction: 0)
        case .reverberant:
            MasteringSettings(highPassHz: 120, deEss: 0.35, compressorThresholdDB: -26,
                              compressorRatio: 2.2, presenceDB: 2.5, noiseReduction: 0.85)
        }
    }
}

struct MasteringSettings: Codable, Sendable, Equatable, Hashable {
    var highPassHz: Double
    /// 0...1
    var deEss: Double
    var compressorThresholdDB: Double
    var compressorRatio: Double
    var presenceDB: Double
    /// 0...1, depth of the downward expander below the noise floor
    var noiseReduction: Double
    var targetLUFS: Double = -14
    var ceilingDB: Double = -1
    var isolation = VoiceIsolation()
}

struct VoiceSettings: Codable, Sendable, Equatable {
    var masteringEnabled = true
    var preset: VoicePreset = .iphone
    var mastering: MasteringSettings = VoicePreset.iphone.settings
    var volume: Double = 1

    /// Sound that comes from a separate recorder. `nil` = not chosen yet
    var recorderPreset: VoicePreset?
    var recorderMastering: MasteringSettings?

    /// A recorder close to the mouth needs less cleaning than the iPhone across the room, so both have settings of their own.
    func treatment(isRecorder: Bool) -> (preset: VoicePreset, settings: MasteringSettings) {
        guard isRecorder else { return (preset, mastering) }
        let chosen = recorderPreset ?? (preset == .iphone ? .externalMic : preset)
        var settings = recorderMastering ?? chosen.settings
        if recorderMastering == nil { settings.isolation = mastering.isolation }
        return (chosen, settings)
    }
}

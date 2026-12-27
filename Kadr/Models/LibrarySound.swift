import Foundation

struct LibrarySound: Identifiable, Sendable, Equatable {
    var asset: AudioAssetRef
    var lane: AudioLane
    var category: String
    /// Only bundled ambient and music have one.
    var mood: String?
    var license: String
    /// Words people look for that are not in the title
    var tags: [String] = []
    var seconds: Double?
    /// LUFS of a bed, of an effect its loudest tenth of a second
    var loudness: Double?
    /// Second at which a swell or a whoosh is loudest
    var peak: Double?
    /// Not offered any more; the films that have it still play it.
    var isHidden = false
    /// Author, page and licence, from the catalogue, the pack or the user
    var source: SourceCredit?
    var id: String { asset.origin.rawValue + "/" + asset.path }
    var shelf: SoundShelf { SoundShelf(lane: lane, category: category) }

    /// The songs and sounds of catalog.json, in its order
    static func bundled(_ catalog: Data) throws -> [LibrarySound] {
        struct Entry: Decodable {
            var file, title, kind, category, license: String
            var mood, source, author: String?
            var tags: [String]?
            var seconds, lufs, peak: Double?
            var hidden: Bool?
        }
        return try JSONDecoder().decode([Entry].self, from: catalog).compactMap { entry in
            guard let lane = AudioLane(rawValue: entry.kind) else { return nil }
            return LibrarySound(asset: AudioAssetRef(origin: .bundled, path: entry.file, title: entry.title), lane: lane, category: entry.category, mood: entry.mood, license: entry.license,
                                tags: entry.tags ?? [], seconds: entry.seconds, loudness: entry.lufs, peak: entry.peak, isHidden: entry.hidden == true,
                                source: SourceCredit(title: entry.title, author: entry.author ?? "", link: entry.source ?? "", licence: entry.license))
        }
    }

    /// How loud it comes into the film. Effects of the library are level already, and its quiet clicks are meant to be quiet.
    var volume: Double { BedLevel.volume(lane, loudness: levelledLoudness) }
    var effectGain: Double { BedLevel.effectGain(levelledLoudness) }
    private var levelledLoudness: Double? { lane == .sfx && asset.origin == .bundled ? nil : loudness }

    func matches(_ search: LibrarySearch) -> Bool { search.matches([asset.title, category, mood ?? "", L.Audio.shelf(shelf)] + tags) }

    /// "2:10", and for an effect "0,8 s"
    var length: String? {
        seconds.map { $0 < 10 ? TimeFormat.decimal($0) + " s" : String(format: "%d:%02d", Int($0.rounded()) / 60, Int($0.rounded()) % 60) }
    }
}

/// A sound with its place on the timeline
struct SoundPlace: Sendable, Equatable {
    var clip: AudioClip
    /// The bed it takes the place of
    var replaced: UUID?
}

/// A sound that is heard under a film without being part of it
struct SoundTrial: Sendable, Equatable {
    var film: UUID
    var sound: LibrarySound
    var place: SoundPlace
    /// The red line, where an effect has its loudest moment
    var moment: Double
    /// The tracks with this sound are still being made.
    var isStarting = true

    /// An effect is judged with the seconds around it. `nil` = the film goes on from the red line.
    func span(film length: Double) -> TimeSpan? {
        guard sound.lane == .sfx else { return nil }
        let clip = place.clip
        let end = clip.start + max(0, (sound.seconds ?? 1) - clip.sourceStart)
        return TimeSpan(start: max(0, clip.start - 1.5), end: min(length, max(end, moment) + 1.5))
    }
}

extension AudioClip {
    /// A swell leads up to something: its loudest moment comes to `time`, and what would lie before the film is left out.
    static func effect(_ asset: AudioAssetRef, at time: Double, peak: Double, volume: Double) -> AudioClip {
        AudioClip(lane: .sfx, asset: asset, start: max(0, time - peak), sourceStart: max(0, peak - time), volume: volume)
    }
}

extension ProjectDocument {
    /// Somebody speaks, in a recording or as a commentary.
    var hasVoice: Bool {
        let heard = heardMedia
        return audioClips.contains { $0.lane == .narration } || media.values.contains { heard.contains($0.id) && $0.isVoice && ($0.hasAudio || $0.externalAudio != nil) }
    }

    /// Decibels between the voice and a bed under it; `nil` without a voice that is brought to its level
    func distanceToVoice(of clip: AudioClip, loudness: Double) -> Double? {
        guard voice.masteringEnabled, hasVoice, clip.volume > 0.005 else { return nil }
        let reduction = clip.lane == .music ? ducking.musicReductionDB : ducking.ambientReductionDB
        let level = BedLevel.level(volume: clip.volume, loudness: loudness, reductionDB: ducking.isEnabled ? reduction : 0)
        return voice.mastering.targetLUFS + 20 * log10(max(voice.volume, 0.001)) - level
    }

    mutating func put(_ place: SoundPlace) {
        audioClips.removeAll { $0.id == place.replaced }
        audioClips.append(place.clip)
    }
}

/// How loud a sound lies in a talking film, in LUFS. The voice is brought to −14.
enum BedLevel {
    /// Of a file nobody has measured. Finished songs are about this loud, and too quiet does less harm than too loud.
    static let unmeasured = -14.0

    /// Where nobody speaks: music 11 below the voice, places 16. Under speech the ducking takes away another 9 or 8, so that every word stays clear and the bed is still heard on small speakers.
    static func wanted(_ lane: AudioLane) -> Double { lane == .music ? -25 : -30 }

    static func volume(_ lane: AudioLane, loudness: Double?) -> Double {
        let volume = switch lane {
        case .music, .ambient: pow(10, (wanted(lane) - (loudness ?? unmeasured)) / 20)
        case .sfx: 0.4 * effectGain(loudness)
        case .narration: 1.0
        }
        return min(max((volume * 100).rounded() / 100, 0.02), 1)
    }

    /// Brings an effect to the loudness of those in the library: −15 in its loudest tenth of a second
    static func effectGain(_ loudness: Double?) -> Double { loudness.map { pow(10, (-15 - $0) / 20) } ?? 1 }

    /// Closer than this the bed covers the words.
    static let closest = 6.0
    /// Farther than this nobody hears it on a phone.
    static let farthest = 36.0

    /// Level in the film of a bed with this slider
    static func level(volume: Double, loudness: Double, reductionDB: Double = 0) -> Double { loudness + 20 * log10(max(volume, 0.001)) + reductionDB }
}

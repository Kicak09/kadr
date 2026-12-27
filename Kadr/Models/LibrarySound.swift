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
    var id: String { asset.origin.rawValue + "/" + asset.path }
    var shelf: SoundShelf { SoundShelf(lane: lane, category: category) }

    /// The songs and sounds of catalog.json, in its order
    static func bundled(_ catalog: Data) throws -> [LibrarySound] {
        struct Entry: Decodable {
            var file, title, kind, category, license: String
            var mood: String?
            var tags: [String]?
            var seconds, lufs, peak: Double?
            var hidden: Bool?
        }
        return try JSONDecoder().decode([Entry].self, from: catalog).compactMap { entry in
            guard let lane = AudioLane(rawValue: entry.kind) else { return nil }
            return LibrarySound(asset: AudioAssetRef(origin: .bundled, path: entry.file, title: entry.title), lane: lane, category: entry.category, mood: entry.mood, license: entry.license,
                                tags: entry.tags ?? [], seconds: entry.seconds, loudness: entry.lufs, peak: entry.peak, isHidden: entry.hidden == true)
        }
    }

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
}

extension ProjectDocument {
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
        min(max((pow(10, (wanted(lane) - (loudness ?? unmeasured)) / 20) * 100).rounded() / 100, 0.02), 1)
    }

    /// Level in the film of a bed with this slider
    static func level(volume: Double, loudness: Double, reductionDB: Double = 0) -> Double { loudness + 20 * log10(max(volume, 0.001)) + reductionDB }
}

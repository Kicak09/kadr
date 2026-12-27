import Foundation

/// A file that is seen or heard in the film
struct NeededFile: Equatable, Sendable {
    /// The recording or picture it belongs to
    var media: UUID
    var name: String
    var title: String
    /// Sound of a separate recorder
    var isSound = false
}

extension ProjectDocument {
    /// Files without which the film would have a hole: shots, inserts, pictures behind them and separately recorded sound
    var neededFiles: [NeededFile] {
        let shown = Set(clips.map(\.mediaID) + clips.compactMap { $0.backdrop.style == .picture ? $0.backdrop.pictureID : nil } + overlays.map(\.mediaID))
        let heard = heardMedia
        return media.values.filter { shown.contains($0.id) }.sorted { $0.title < $1.title }.flatMap { item in
            let sound = heard.contains(item.id) ? item.externalAudio.map { NeededFile(media: item.id, name: $0.fileName, title: L.Browser.recorderSound(item.title), isSound: true) } : nil
            return [NeededFile(media: item.id, name: item.fileName, title: item.title)] + [sound].compactMap { $0 }
        }
    }

    /// A drawing of the app that was replaced by a new version. "Cofnij" brings it back together with its element.
    mutating func dropReplaced(_ id: UUID) { if !isPlaced(id) { media[id] = nil } }

    /// The same file under all recordings that share it: a recorder often runs through the whole day.
    mutating func replaceSound(_ old: String, with new: String, duration: Double) {
        for (id, item) in media {
            guard var sound = item.externalAudio, sound.fileName == old else { continue }
            (sound.fileName, sound.duration) = (new, duration)
            media[id]?.externalAudio = sound
        }
    }
}

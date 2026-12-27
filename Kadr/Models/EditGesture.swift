import Foundation

/// A finger that changes the film. Every step starts from the film before the gesture, so what it covered or pushed aside comes back.
struct EditGesture {
    let key = UUID().uuidString
    /// The film before the gesture, with everything other work has brought in since
    private(set) var base: ProjectDocument
    /// The film after the last step of the gesture
    var last: ProjectDocument
    /// How many steps back there were together with its own; `nil` until it has changed something
    var depth: Int?

    init(_ film: ProjectDocument) { (base, last) = (film, film) }

    /// An import or new captions may have finished under the finger. They belong to the film the next step starts from.
    /// - Returns: `false` when nothing else has changed the film
    mutating func takeIn(_ film: ProjectDocument) -> Bool {
        guard film != last else { return false }
        base = base.taking(film, without: last)
        last = film
        return true
    }
}

extension ProjectDocument {
    /// The film as other work has left it (`theirs`), without what a gesture had made of this one until then (`mine`).
    func taking(_ theirs: ProjectDocument, without mine: ProjectDocument) -> ProjectDocument {
        var film = theirs
        film.clips = clips.taking(theirs.clips, without: mine.clips)
        film.overlays = overlays.taking(theirs.overlays, without: mine.overlays)
        film.titles = titles.taking(theirs.titles, without: mine.titles)
        film.audioClips = audioClips.taking(theirs.audioClips, without: mine.audioClips)
        film.markers = markers.taking(theirs.markers, without: mine.markers)
        let waiting = (parked ?? []).taking(theirs.parked ?? [], without: mine.parked ?? [])
        film.parked = waiting.isEmpty ? nil : waiting
        let moved = (displaced ?? []).taking(theirs.displaced ?? [], without: mine.displaced ?? [])
        film.displaced = moved.isEmpty ? nil : moved
        // Of a recording a gesture only opens what was cut out of its silence.
        for (id, before) in media {
            guard let now = theirs.media[id], let own = mine.media[id] else { continue }
            if now.pauseCuts == own.pauseCuts, own.pauseCuts != before.pauseCuts { film.media[id]?.pauseCuts = before.pauseCuts }
            if now.joinCuts == own.joinCuts, own.joinCuts != before.joinCuts { film.media[id]?.joinCuts = before.joinCuts }
        }
        return film
    }
}

private extension Array where Element: Identifiable & Equatable {
    /// Every element as it was here, unless somebody else has changed, removed or added it.
    func taking(_ theirs: [Element], without mine: [Element]) -> [Element] {
        guard theirs != mine else { return self }
        func byID(_ list: [Element]) -> [Element.ID: Element] { Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) }
        let (now, own) = (byID(theirs), byID(mine))
        var result = compactMap { now[$0.id] == own[$0.id] ? $0 : now[$0.id] }
        for (index, element) in theirs.enumerated() where own[element.id] == nil && !result.contains(where: { $0.id == element.id }) {
            // A new one keeps its neighbour.
            let place = index == 0 ? 0 : result.firstIndex { $0.id == theirs[index - 1].id }.map { $0 + 1 } ?? result.count
            result.insert(element, at: place)
        }
        return result
    }
}

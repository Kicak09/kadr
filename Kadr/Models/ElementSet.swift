import Foundation

/// Finished elements on their way to another place: copied, or taken from those already in the film.
struct ElementSet: Codable, Sendable, Equatable {
    var overlays: [OverlayClip] = []
    var titles: [TitleClip] = []
    var sounds: [AudioClip] = []
    /// Files of the inserts, so the elements also fit into another project
    var media: [MediaItem] = []

    var count: Int { overlays.count + titles.count + sounds.count }
    var isEmpty: Bool { count == 0 }
    var start: Double { (overlays.map(\.start) + titles.map(\.start) + sounds.map(\.start)).min() ?? 0 }
}

/// An element of the film as it was finally designed, once for all its copies
struct UsedElement: Identifiable, Sendable {
    var elements: ElementSet
    /// How many times it stands in the film
    var count: Int
    /// Where it stands first
    var id: UUID
    var name: String

    /// What is written on the card now
    var words: PlateText? { elements.titles.first.flatMap { title in title.plate.map { PlateText(area: $0.area, sample: title.text, style: title.style) } } }
}

extension ProjectDocument {
    // MARK: Copying

    func elements(_ ids: Set<UUID>) -> ElementSet {
        let ids = withPartners(ids)
        var set = ElementSet()
        set.overlays = overlays.filter { ids.contains($0.id) }
        set.titles = titles.filter { ids.contains($0.id) }
        set.sounds = audioClips.filter { ids.contains($0.id) }
        let used = Set(set.overlays.map(\.mediaID))
        set.media = used.compactMap { media[$0] }.map { item in
            var item = item
            // The words belong to the film they were spoken in.
            (item.transcript, item.pauseCuts, item.joinCuts, item.keptSilences, item.keptPauses) = ([], [], nil, nil, nil)
            return item
        }
        return set
    }

    /// Everything above the film at one moment, with the effects that sound along. What stands through the whole film is there anyway.
    func elements(at time: Double) -> ElementSet {
        let inserts = overlays.filter { $0.start <= time && $0.end > time && $0.fillsFilm != true && $0.needsFilm != true }
        let texts = titles.filter { $0.start <= time && $0.start + $0.duration > time }
        let starts = inserts.map(\.start) + texts.map(\.start)
        let ends = inserts.map(\.end) + texts.map { $0.start + $0.duration }
        var ids = Set(inserts.map(\.id) + texts.map(\.id))
        if let first = starts.min(), let last = ends.max() {
            ids.formUnion(audioClips.filter { $0.lane == .sfx && !$0.isAutomatic && $0.start >= first - 0.1 && $0.start < last }.map(\.id))
        }
        return elements(ids)
    }

    /// Puts copies where the playhead stands. Elements copied together keep their distances.
    /// - Returns: the new identifiers
    @discardableResult
    mutating func paste(_ set: ElementSet, at times: [Double]) -> [UUID] {
        let film = edl.duration
        guard film > 0.1, !set.isEmpty else { return [] }
        // The same file may already be here under another number.
        var places: [UUID: UUID] = [:]
        for item in set.media {
            if media[item.id]?.fileName == item.fileName { places[item.id] = item.id; continue }
            if let known = media.values.first(where: { $0.fileName == item.fileName }) { places[item.id] = known.id; continue }
            var new = item
            if media[item.id] != nil { new.id = UUID() }
            media[new.id] = new
            places[item.id] = new.id
        }
        var added: [UUID] = []
        for time in times {
            var cards: [UUID: UUID] = [:]
            let shift = min(max(0, time), max(0, film - 0.5)) - set.start
            for var clip in set.overlays {
                guard let file = clip.effect == nil ? places[clip.mediaID] : clip.mediaID, clip.start + shift < film - 0.05 else { continue }
                let old = clip.id
                (clip.id, clip.mediaID) = (UUID(), file)
                cards[old] = clip.id
                clip.start += shift
                clip.duration = max(0.3, min(clip.duration, film - clip.start))
                (clip.isFromTemplate, clip.templatePlace, clip.fillsFilm) = (nil, nil, nil)
                clip.effect?.title = nil
                overlays.append(clip)
                added.append(clip.id)
            }
            for var title in set.titles where title.start + shift < film - 0.05 {
                title.id = UUID()
                if let card = title.plate?.overlay {
                    guard let new = cards[card] else { continue }
                    title.plate?.overlay = new
                }
                title.start += shift
                title.duration = max(0.3, min(title.duration, film - title.start))
                (title.isFromTemplate, title.templatePlace, title.isChapter, title.signs) = (nil, nil, nil, nil)
                titles.append(title)
                added.append(title.id)
            }
            for var sound in set.sounds where sound.start + shift < film - 0.05 {
                sound.id = UUID()
                sound.start += shift
                (sound.isAutomatic, sound.isFromTemplate, sound.templatePlace) = (false, nil, nil)
                audioClips.append(sound)
                added.append(sound.id)
            }
        }
        return added
    }

    // MARK: Look

    /// Colours, letters, frame and movement of a copied element. Place, size of an insert, text and time stay.
    /// - Returns: how many elements have changed
    @discardableResult
    mutating func giveLook(of set: ElementSet, to ids: Set<UUID>) -> Int {
        var changed = 0
        if let model = set.overlays.first {
            for index in overlays.indices where ids.contains(overlays[index].id) && overlays[index].id != model.id {
                let before = overlays[index]
                overlays[index].takeLook(of: model)
                if overlays[index] != before { changed += 1 }
            }
        }
        if let model = set.titles.first {
            for index in titles.indices where ids.contains(titles[index].id) && titles[index].id != model.id {
                let before = titles[index]
                var style = model.style
                (style.verticalPosition, style.side, style.leader, style.listMark) = (before.style.verticalPosition, before.style.side, before.style.leader, before.style.listMark)
                if before.plate != nil { (style.size, style.wrapWidth) = (before.style.size, before.style.wrapWidth) }
                (titles[index].style, titles[index].loop, titles[index].motionLength) = (style, model.loop, model.motionLength)
                if titles[index] != before { changed += 1 }
            }
        }
        if let model = set.sounds.first {
            for index in audioClips.indices where ids.contains(audioClips[index].id) && audioClips[index].id != model.id {
                let before = audioClips[index]
                (audioClips[index].volume, audioClips[index].fadeIn, audioClips[index].fadeOut) = (model.volume, model.fadeIn, model.fadeOut)
                if audioClips[index] != before { audioClips[index].isAutomatic = false; changed += 1 }
            }
        }
        return changed
    }

    /// The other elements that usually look the same: all copies of a drawing, all titles, all inserts of the user.
    func alike(_ id: UUID) -> Set<UUID> {
        if let card = card(below: id) { return alike(card.id) }
        if titles.contains(where: { $0.id == id }) { return Set(titles.filter { $0.plate == nil }.map(\.id)).subtracting([id]) }
        guard let clip = overlays.first(where: { $0.id == id }) else { return [] }
        if let effect = clip.effect { return Set(overlays.filter { $0.effect?.kind == effect.kind }.map(\.id)).subtracting([id]) }
        let name = media[clip.mediaID]?.title
        return Set(overlays.filter { clip.isInsert ? $0.isInsert : $0.mediaID == clip.mediaID || media[$0.mediaID]?.title == name }.map(\.id)).subtracting([id])
    }

    // MARK: What is already in the film

    /// Graphics and inserts as they look now, the newest first. Copies that only stand elsewhere are one entry.
    var usedOverlays: [UsedElement] {
        var found: [(model: OverlayClip, element: UsedElement)] = []
        for clip in overlays.reversed() where clip.needsFilm != true {
            guard let item = media[clip.mediaID] else { continue }
            let model = clip.bare
            if let index = found.firstIndex(where: { $0.model == model }) {
                found[index].element.count += 1
                if clip.start < (overlays.first { $0.id == found[index].element.id }?.start ?? 0) { found[index].element.id = clip.id }
            } else {
                found.append((model, UsedElement(elements: elements([clip.id]), count: 1, id: clip.id, name: item.title)))
            }
        }
        return found.map(\.element)
    }

    var usedTitles: [UsedElement] {
        var found: [(model: TitleClip, element: UsedElement)] = []
        for title in titles.reversed() where title.plate == nil {
            let model = title.bare
            if let index = found.firstIndex(where: { $0.model == model }) {
                found[index].element.count += 1
                if title.start < (titles.first { $0.id == found[index].element.id }?.start ?? 0) { found[index].element.id = title.id }
            } else {
                found.append((model, UsedElement(elements: elements([title.id]), count: 1, id: title.id, name: title.text.replacingOccurrences(of: "\n", with: " "))))
            }
        }
        return found.map(\.element)
    }

    // MARK: Time

    /// Puts one end of an insert or a title at a moment, wherever it was before. A film only reaches as far as its recording.
    /// - Returns: `false` when the element would be gone
    @discardableResult
    mutating func setEdge(of id: UUID, isStart: Bool, to time: Double) -> Bool {
        if let index = overlays.firstIndex(where: { $0.id == id }) {
            var clip = overlays[index]
            let old = clip.start
            let item = media[clip.mediaID]
            if isStart {
                guard time < clip.end - 0.1 else { return false }
                var shift = max(time, 0) - clip.start
                if item?.kind == .video {
                    shift = max(shift, -clip.sourceStart / max(clip.speed.rate, 0.1))
                    clip.sourceStart += shift * max(clip.speed.rate, 0.1)
                }
                clip.start += shift
                clip.duration -= shift
                clip.transform.shiftKeys(by: old - clip.start)
            } else {
                guard time > clip.start + 0.1 else { return false }
                clip.duration = time - clip.start
                if let item, item.kind == .video { clip.duration = min(clip.duration, max(0.1, (item.duration - clip.sourceStart) / max(clip.speed.rate, 0.1))) }
            }
            overlays[index] = clip
            return true
        }
        guard let index = titles.firstIndex(where: { $0.id == id }) else { return false }
        let (start, end) = (titles[index].start, titles[index].start + titles[index].duration)
        if isStart {
            guard time < end - 0.3 else { return false }
            titles[index].start = max(0, time)
            titles[index].duration = end - titles[index].start
            titles[index].transform.shiftKeys(by: start - titles[index].start)
        } else {
            guard time > start + 0.3 else { return false }
            titles[index].duration = time - start
        }
        return true
    }

    /// Where the shot below a moment ends
    func endOfShot(after time: Double, edl: EditDecisionList) -> Double {
        edl.segments.first { $0.isClipStart && $0.start > time + 0.05 }?.start ?? edl.duration
    }
}

private extension OverlayClip {
    mutating func takeLook(of model: OverlayClip) {
        (tint, animation, color) = (model.tint, model.animation, model.color)
        // Another drawing has other colours.
        if model.mediaID == mediaID || model.colors?.from == colors?.from { colors = model.colors }
        let size = frame.scale
        frame = model.frame
        frame.scale = size
        if let other = model.chart {
            chart?.font = other.font
            chart?.ground = other.ground
        }
        guard let other = model.object, var own = object else { return }
        (own.play, own.isOn, own.isReversed, own.speed, own.held) = (other.play, other.isOn, other.isReversed, other.speed, other.held)
        object = own
    }

    /// Without what only says where and when it stands
    var bare: OverlayClip {
        var clip = self
        (clip.id, clip.start, clip.duration) = (UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)), 0, 0)
        (clip.transform, clip.layout, clip.home, clip.fillsFilm, clip.isFromTemplate, clip.templatePlace, clip.isBesideTitle) = (TransformTrack(), .framed, nil, nil, nil, nil, nil)
        return clip
    }
}

private extension TitleClip {
    /// Titles of the same kind differ by their words.
    var bare: TitleClip {
        var title = self
        (title.id, title.text, title.start, title.duration) = (UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)), "", 0, 0)
        (title.transform, title.isChapter, title.isFromTemplate, title.templatePlace, title.signs) = (TransformTrack(), nil, nil, nil, nil)
        title.style.verticalPosition = 0
        return title
    }
}

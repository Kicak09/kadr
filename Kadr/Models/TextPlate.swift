import Foundation

/// The words of a note, a card or a bubble, as its pack describes them
struct PlateText: Codable, Sendable, Equatable {
    /// Room for the words, parts of the picture
    var area: CropArea
    var sample: String
    var style: CaptionStyle
    /// Letters in the colour of the drawing: outlines without a ground
    var followsTint: Bool?
    /// Its number runs up from zero; `nil` = when it is a large one
    var countsUp: Bool?
}

/// Ties a title to the drawing on which it is written. They stand, move and end together.
struct TextPlate: Codable, Sendable, Equatable {
    var overlay: UUID
    /// Room for the words, parts of the whole picture
    var area: CropArea
    /// The largest letters; longer texts get smaller ones by themselves
    var size: Double
    var followsTint: Bool?

    /// Room for the words in the canvas while the drawing rests, 0...1
    /// - Parameter box: resting place of the drawing
    func room(in box: CGRect, crop: CropArea?, isMirrored: Bool) -> CGRect {
        let crop = crop ?? .full
        var x = (area.x - crop.x) / max(crop.width, 0.01)
        let y = (area.y - crop.y) / max(crop.height, 0.01)
        let (width, height) = (area.width / max(crop.width, 0.01), area.height / max(crop.height, 0.01))
        if isMirrored { x = 1 - x - width }
        return CGRect(x: box.minX + x * box.width, y: box.minY + y * box.height, width: width * box.width, height: height * box.height)
    }

    /// The movement of the drawing for a text that rests at its own pivot
    static func follow(_ track: TransformTrack, box: CGRect, room: CGRect, side: TextSide?, pivot: (x: Double, y: Double), aspect: Double) -> TransformTrack {
        let middle = (x: Double(box.midX), y: Double(box.midY))
        let x = side == .leading ? room.minX : side == .trailing ? room.maxX : room.midX
        return track.mapped { value in
            let place = value.matrix(aspect: aspect, pivot: middle).apply(Double(x), Double(room.midY))
            var own = value
            (own.x, own.y) = (place.x - pivot.x, place.y - pivot.y)
            return own
        }
    }

    /// Largest size at which the words fit, found by halving
    /// - Parameter measure: width and height of the words at a size, in parts of the canvas
    static func fitting(_ wanted: Double, into room: CGSize, measure: (Double) -> CGSize?) -> Double {
        func fits(_ size: Double) -> Bool { measure(size).map { $0.width <= room.width * 1.001 && $0.height <= room.height * 1.001 } ?? true }
        if fits(wanted) { return wanted }
        var (low, high) = (0.006, wanted)
        for _ in 0..<9 {
            let middle = (low + high) / 2
            if fits(middle) { low = middle } else { high = middle }
        }
        return low
    }
}

extension ProjectDocument {
    /// The elements themselves and what belongs to them: the words of a card, the card of the words
    func withPartners(_ ids: Set<UUID>) -> Set<UUID> {
        var all = ids
        for title in titles {
            guard let card = title.plate?.overlay, ids.contains(title.id) || ids.contains(card), overlays.contains(where: { $0.id == card }) else { continue }
            all.formUnion([title.id, card])
        }
        return all
    }

    /// The words written on a drawing
    func words(on overlay: UUID) -> TitleClip? { titles.first { $0.plate?.overlay == overlay } }
    /// The drawing below a title
    func card(below title: UUID) -> OverlayClip? {
        guard let id = titles.first(where: { $0.id == title })?.plate?.overlay else { return nil }
        return overlays.first { $0.id == id }
    }

    /// Times and lives of cards and their words become the same again, whichever of them was changed.
    mutating func tieWords(since old: ProjectDocument?) {
        guard titles.contains(where: { $0.plate != nil }) else { return }
        titles.removeAll { title in
            guard let card = title.plate?.overlay, !overlays.contains(where: { $0.id == card }) else { return false }
            return old?.overlays.contains { $0.id == card } ?? false
        }
        for index in titles.indices {
            guard let card = titles[index].plate?.overlay else { continue }
            guard let place = overlays.firstIndex(where: { $0.id == card }) else { titles[index].plate = nil; continue }
            let title = titles[index]
            let before = old?.titles.first { $0.id == title.id }
            let was = old?.overlays.first { $0.id == card }
            if let before, let was, before.start != title.start || before.duration != title.duration, was.start == overlays[place].start, was.duration == overlays[place].duration {
                if before.duration != title.duration { overlays[place].transform.shiftKeys(by: was.start - title.start) }
                (overlays[place].start, overlays[place].duration) = (title.start, title.duration)
            } else { (titles[index].start, titles[index].duration) = (overlays[place].start, overlays[place].duration) }
            if let was, was.tint != overlays[place].tint, let tint = overlays[place].tint {
                let ink = title.plate?.followsTint == true ? tint : FilmPalette.ink(on: tint)
                titles[index].style.textColor = ink
                titles[index].style.secondLine?.textColor = ink
            }
            if let was, was.colors != overlays[place].colors, overlays[place].tint == nil, let ground = overlays[place].colors?.to.first ?? was.colors?.from.first {
                titles[index].style.textColor = title.plate?.followsTint == true ? ground : ElementColors.written(title.style.textColor, on: ground)
                if let second = title.style.secondLine { titles[index].style.secondLine?.textColor = title.plate?.followsTint == true ? ground : ElementColors.written(second.textColor, on: ground) }
            }
            let loop = overlays[place].animation?.loop
            titles[index].loop = loop == ElementLoop.none ? nil : loop
        }
    }
}

import CoreGraphics
import Foundation

/// Words that are written on notes, cards and bubbles
extension AppState {
    /// Resting place of an insert, 0...1
    static func restingBox(_ clip: OverlayClip, _ item: MediaItem, _ aspect: AspectPreset) -> CGRect {
        let canvas = CGSize(width: aspect.canvasWidth, height: aspect.canvasHeight)
        let source = clip.crop?.ratio(source: item.width / item.height) ?? item.width / item.height
        let rect = RenderPipeline.overlayRect(layout: clip.layout, scale: clip.frame.scale, sourceAspect: source, canvas: canvas, insets: aspect.safeInsets)
        return CGRect(x: rect.minX / canvas.width, y: rect.minY / canvas.height, width: rect.width / canvas.width, height: rect.height / canvas.height)
    }

    /// The words follow their card, and their letters get as large as the card allows.
    static func settleWords(in film: inout ProjectDocument, since old: ProjectDocument? = nil) {
        film.tieWords(since: old)
        for index in film.titles.indices {
            guard var plate = film.titles[index].plate, let card = film.overlays.first(where: { $0.id == plate.overlay }), let item = film.media[card.mediaID], item.width > 0, item.height > 0 else { continue }
            var title = film.titles[index]
            let before = old?.titles.first { $0.id == title.id }
            let was = old?.overlays.first { $0.id == card.id }
            // Changed by hand: that is the new wish.
            if let before, before.style.size != title.style.size, before.plate == plate { plate.size = title.style.size }
            let box = restingBox(card, item, film.aspect)
            let room = plate.room(in: box, crop: card.crop, isMirrored: card.isMirrored == true)
            title.style.verticalPosition = 0.5
            title.style.leader = nil
            let insets = film.aspect.safeInsets
            title.style.wrapWidth = min(1, max(0.02, Double(room.width) / (1 - 2 * max(insets.leading, insets.trailing))))
            let isSame = before.map { $0.text == title.text && $0.style == title.style && $0.plate == plate } ?? false
            if !isSame || was?.frame.scale != card.frame.scale || was?.crop != card.crop || old?.aspect != film.aspect {
                title.style.size = TextPlate.fitting(plate.size, into: room.size) { size in
                    var style = title.style
                    style.size = size
                    return textBox(title.cue, style, film.aspect)?.size
                }
            }
            title.transform = TextPlate.follow(card.transform, box: box, room: room, side: title.style.side, pivot: title.style.pivot(in: film.aspect), aspect: film.aspect.ratio)
            title.plate = plate
            film.titles[index] = title
        }
    }

    /// What really moves when the chosen element is moved
    var placedSelection: TimelineSelection? {
        if case .title(let id) = selection, let card = document.card(below: id) { return .overlay(card.id) }
        return selection
    }

    /// Writes on a card that has no words any more.
    func writeOn(_ id: UUID) {
        guard let card = document.overlays.first(where: { $0.id == id }), document.words(on: id) == nil else { return }
        let name = document.media[card.mediaID]?.title
        let known = packs.lazy.flatMap { pack in pack.graphics.filter { "\($0.name) (\(pack.name))" == name } }.first?.text
        let text = known ?? PlateText(area: CropArea(x: 0.1, y: 0.1, width: 0.8, height: 0.8), sample: L.Plates.sample, style: CaptionStyle())
        let title = text.title(on: card)
        edit { $0.titles.append(title) }
        selection = .title(title.id)
    }
}

extension PlateText {
    func title(on card: OverlayClip) -> TitleClip {
        var title = TitleClip(text: sample, start: card.start, duration: card.duration, style: style)
        title.plate = TextPlate(overlay: card.id, area: area, size: style.size, followsTint: followsTint)
        if let tint = card.tint { title.style.textColor = followsTint == true ? tint : FilmPalette.ink(on: tint) }
        return title
    }
}

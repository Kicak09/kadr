import CoreGraphics
import Foundation

/// Words that are written on notes, cards and bubbles
extension AppState {
    /// Resting place of an insert, 0...1
    nonisolated static func restingBox(_ clip: OverlayClip, _ item: MediaItem, _ aspect: AspectPreset) -> CGRect {
        let canvas = CGSize(width: aspect.canvasWidth, height: aspect.canvasHeight)
        let source = clip.crop?.ratio(source: item.width / item.height) ?? item.width / item.height
        let rect = RenderPipeline.overlayRect(layout: clip.layout, scale: clip.frame.scale, sourceAspect: source, canvas: canvas, insets: aspect.safeInsets)
        return CGRect(x: rect.minX / canvas.width, y: rect.minY / canvas.height, width: rect.width / canvas.width, height: rect.height / canvas.height)
    }

    /// The words follow their card, and their letters get as large as the card allows.
    static func settleWords(in film: inout ProjectDocument, since old: ProjectDocument? = nil) { settleWords(in: &film, since: old, by: .measuring) }

    nonisolated static func settleWords(in film: inout ProjectDocument, since old: ProjectDocument? = nil, by renderer: CaptionRenderer) {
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
                    return textBox(title.cue, style, film.aspect, by: renderer)?.size
                }
            }
            title.transform = TextPlate.follow(card.transform, box: box, room: room, side: title.style.side, pivot: title.style.pivot(in: film.aspect), aspect: film.aspect.ratio)
            title.plate = plate
            film.titles[index] = title
        }
    }

    /// A drawing that has a form of its own for the new format gets it, unless the user has given it another size or place.
    func refit(_ film: inout ProjectDocument, _ index: Int, from old: AspectPreset, to new: AspectPreset) {
        var clip = film.overlays[index]
        guard let title = film.media[clip.mediaID]?.title, let (pack, graphic) = packed(title), graphic.forms != nil else { return }
        // The forms of a bar chart are of no use to the ring it has become.
        if let kind = clip.chart?.kind, let own = graphic.chart?.kind, kind.size(.wide) != own.size(.wide) { return }
        let isDark = clip.isInk == true
        let (was, now) = (graphic.fitted(to: old.ratio, isDark: isDark), graphic.fitted(to: new.ratio, isDark: isDark))
        guard was != now else { return }
        // As it was put there, also when it was made smaller for the captions
        var made = was.clip(of: clip.mediaID)
        if made.chart != nil, let item = film.media[clip.mediaID] { made.keepWhole(in: old, item, above: film.captionsTop) }
        if was.file != now.file, var item = try? MediaImporter.loadPicture(PackLibrary.effectURL(now.file, of: pack)) {
            item.title = title
            film.media[item.id] = item
            clip.mediaID = item.id
            clip.crop = nil
        }
        if clip.frame.scale == was.scale || abs(clip.frame.scale - made.frame.scale) < 0.001 { clip.frame.scale = now.scale ?? clip.frame.scale }
        if clip.transform.base.x == was.x ?? 0 { clip.transform.base.x = now.x ?? 0 }
        if clip.transform.base.y == was.y ?? 0 { clip.transform.base.y = now.y ?? 0 }
        film.overlays[index] = clip
        guard let text = now.text, let place = film.titles.firstIndex(where: { $0.plate?.overlay == clip.id }) else { return }
        film.titles[place].plate?.area = text.area
        if film.titles[place].plate?.size == was.text?.style.size { film.titles[place].plate?.size = text.style.size }
    }

    /// The drawing of a pack from which an insert was made
    func packed(_ title: String) -> (AssetPack, AssetPack.Graphic)? {
        for pack in packs {
            if let graphic = pack.graphics.first(where: { "\($0.name) (\(pack.name))" == title }) { return (pack, graphic) }
        }
        return nil
    }

    /// What lies below a new drawing: `mixed` = bright and dark parts, where neither light nor dark lines can be read whole
    enum Ground: Sendable { case dark, mixed, bright }

    /// - Parameter clip: the drawing as it will stand in this film
    func ground(below graphic: AssetPack.Graphic, _ clip: OverlayClip, _ item: MediaItem, at time: Double) async -> Ground {
        var place = Self.restingBox(clip, item, document.aspect).offsetBy(dx: clip.transform.base.x, dy: clip.transform.base.y)
        if graphic.isFullscreen == true, let area = graphic.text?.area {
            // The ground around the words is brightened as well.
            place = CGRect(x: area.x, y: area.y, width: area.width, height: area.height).insetBy(dx: -0.05, dy: -0.05).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let sampler = await Self.sampler(document, lut?.value)
        func share(_ place: CGRect) async -> Double {
            let pixels = await Self.filmPixels(of: document, at: time + 0.5, sampler, under: place)
            return pixels.isEmpty ? 0 : Double(pixels.filter { Double($0.x) * 0.2126 + Double($0.y) * 0.7152 + Double($0.z) * 0.0722 > 0.3 }.count) / Double(pixels.count)
        }
        // Above 0.3 white letters have a contrast below 3. A chart gets a card on a mixed ground, so it turns dark later than a plain drawing. Brightening a dark film looks like a dirty lens.
        let bright = await share(place)
        guard graphic.isFullscreen == true else { return bright > (clip.chart == nil ? 0.5 : 0.85) ? .bright : bright > 0.12 ? .mixed : .dark }
        guard bright > 0.7 else { return .dark }
        return await share(CGRect(x: 0, y: 0, width: 1, height: 1)) > 0.5 ? .bright : .dark
    }

    /// What really moves when the chosen element is moved
    var placedSelection: TimelineSelection? {
        if case .title(let id) = selection, let card = document.card(below: id) { return .overlay(card.id) }
        return selection
    }

    /// Writes on a card that has no words any more.
    func writeOn(_ id: UUID) {
        guard let card = document.overlays.first(where: { $0.id == id }), document.words(on: id) == nil else { return }
        let known = document.media[card.mediaID].flatMap { packed($0.title)?.1 }?.fitted(to: document.aspect.ratio, isDark: card.isInk == true).text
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
        title.countsUp = countsUp ?? CaptionCue.isLargeNumber(sample) ? true : nil
        if let tint = card.tint {
            title.style.textColor = followsTint == true ? tint : FilmPalette.ink(on: tint)
            title.style.secondLine?.textColor = title.style.textColor
        }
        return title
    }
}

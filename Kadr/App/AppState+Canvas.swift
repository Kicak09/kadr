import CoreGraphics
import Foundation

/// An element as it lies on the canvas at one moment.
struct CanvasElement {
    var selection: TimelineSelection
    /// Resting place, 0...1, y down
    var box: CGRect
    var transform: FrameTransform
    /// Point around which it turns and grows
    var pivot: (x: Double, y: Double)
    var aspect: Double

    private var matrix: Affine2D { transform.matrix(aspect: aspect, pivot: pivot) }

    /// Clockwise from the top left, 0...1
    var corners: [CGPoint] {
        [(box.minX, box.minY), (box.maxX, box.minY), (box.maxX, box.maxY), (box.minX, box.maxY)].map { corner in
            let point = matrix.apply(Double(corner.0), Double(corner.1))
            return CGPoint(x: point.x, y: point.y)
        }
    }

    var center: CGPoint {
        let point = matrix.apply(Double(box.midX), Double(box.midY))
        return CGPoint(x: point.x, y: point.y)
    }

    /// Fingers are wide, so small elements get a margin.
    func contains(_ point: CGPoint, margin: Double = 0.02) -> Bool {
        let local = matrix.inverse.apply(Double(point.x), Double(point.y))
        return box.insetBy(dx: -margin, dy: -margin).contains(CGPoint(x: local.x, y: local.y))
    }
}

/// Finding and changing elements directly in the picture.
extension AppState {
    /// Everything visible at the playhead, front to back.
    var canvasElements: [CanvasElement] {
        let now = preview.currentTime
        let aspect = document.aspect.ratio
        // What is hidden or locked cannot be touched.
        let film = document.shown
        var front: [CanvasElement] = []
        var back: [CanvasElement] = []
        if let cue = captionCues.first(where: { now >= $0.start && now < $0.end }), film.captionsVisible,
           var box = textBox(cue, document.captionStyle) {
            if document.captionTransform == nil || document.captionTransform == .identity {
                let titles = document.titles.map { RenderSnapshot.Text(cue: $0.cue, style: $0.style, transform: $0.transform) }
                box.origin.y += CGFloat(CaptionRenderer.measuring.evasion(of: cue, style: document.captionStyle, titles: titles, at: now, canvasWidth: document.aspect.canvasWidth, canvasHeight: document.aspect.canvasHeight, aspect: document.aspect))
            }
            front.append(CanvasElement(selection: .captions, box: box, transform: document.captionTransform ?? .identity, pivot: document.captionStyle.pivot(in: document.aspect), aspect: aspect))
        }
        for title in film.titles.reversed() where !isLocked(title.id) && now >= title.start && now < title.start + title.duration {
            if let card = document.card(below: title.id), let item = document.media[card.mediaID], item.width > 0, item.height > 0 {
                // Card and words are one thing.
                let box = Self.restingBox(card, item, document.aspect)
                front.append(CanvasElement(selection: .title(title.id), box: box, transform: card.transform.value(at: now - card.start), pivot: (Double(box.midX), Double(box.midY)), aspect: aspect))
                continue
            }
            guard let box = textBox(title.cue, title.style) else { continue }
            let element = CanvasElement(selection: .title(title.id), box: box, transform: title.transform.value(at: now - title.start), pivot: title.style.pivot(in: document.aspect), aspect: aspect)
            if title.style.animation == .behindSpeakerChapter { back.append(element) } else { front.append(element) }
        }
        for clip in film.overlaysInOrder.reversed() where !isLocked(clip.id) && now >= clip.start && now < clip.end && clip.needsFilm != true {
            if let effect = clip.effect {
                // One over the whole picture is picked on the timeline.
                guard effect.area != .whole else { continue }
                let box = Self.restingBox(clip, MediaItem(kind: .image, fileName: "", title: "", width: effect.proportion * 1000, height: 1000), document.aspect)
                back.append(CanvasElement(selection: .overlay(clip.id), box: box, transform: clip.transform.value(at: now - clip.start), pivot: (Double(box.midX), Double(box.midY)), aspect: aspect))
                continue
            }
            guard let item = document.media[clip.mediaID], item.width > 0, item.height > 0 else { continue }
            let box = Self.restingBox(clip, item, document.aspect)
            // Light effects cover everything, so they are picked on the timeline.
            let isLight = clip.blend == .screen && selection != .overlay(clip.id)
            if isLight { continue }
            front.append(CanvasElement(selection: .overlay(clip.id), box: box, transform: clip.transform.value(at: now - clip.start), pivot: (Double(box.midX), Double(box.midY)), aspect: aspect))
        }
        if let piece = edl.segments.last(where: { $0.start <= now + 0.001 }), let clip = document.clips.first(where: { $0.id == piece.clipID }) {
            back.append(CanvasElement(selection: .clip(clip.id), box: CGRect(x: 0, y: 0, width: 1, height: 1),
                                      transform: clip.transform.value(at: min(piece.map.source(at: max(0, now - piece.start)), piece.sourceEnd)), pivot: (0.5, 0.5), aspect: aspect))
        }
        return front + back
    }

    func textBox(_ cue: CaptionCue, _ style: CaptionStyle) -> CGRect? { Self.textBox(cue, style, document.aspect) }

    static func textBox(_ cue: CaptionCue, _ style: CaptionStyle, _ aspect: AspectPreset) -> CGRect? { textBox(cue, style, aspect, by: .measuring) }

    nonisolated static func textBox(_ cue: CaptionCue, _ style: CaptionStyle, _ aspect: AspectPreset, by renderer: CaptionRenderer) -> CGRect? {
        let (width, height) = (aspect.canvasWidth, aspect.canvasHeight)
        return renderer.bounds(cue: cue, style: style, canvasWidth: width, canvasHeight: height, aspect: aspect).map {
            CGRect(x: $0.minX / Double(width), y: $0.minY / Double(height), width: $0.width / Double(width), height: $0.height / Double(height))
        }
    }

    /// The number of a step goes with the edge of its title, however long that is, until somebody moves it by hand.
    static func settleBadges(in film: inout ProjectDocument, since old: ProjectDocument? = nil) {
        var places: [(index: Int, text: CGRect, isLeading: Bool, item: MediaItem)] = []
        var isSettled = true
        for index in film.overlays.indices where film.overlays[index].isBesideTitle == true {
            let badge = film.overlays[index]
            let near = film.titles.filter { $0.start < badge.end && $0.start + $0.duration > badge.start }
            guard let item = film.media[badge.mediaID], let title = near.min(by: { abs($0.start - badge.start) < abs($1.start - badge.start) }) else { continue }
            if let old, old.aspect == film.aspect, let before = old.overlays.first(where: { $0.id == badge.id }), let was = old.titles.first(where: { $0.id == title.id }),
               was.text == title.text, was.style == title.style, was.transform.base == title.transform.base, before.frame.scale == badge.frame.scale {
                if before.transform.base != badge.transform.base {
                    film.overlays[index].isBesideTitle = false
                    continue
                }
            } else { isSettled = false }
            guard let rest = textBox(title.cue, title.style, film.aspect) else { continue }
            let corners = CanvasElement(selection: .title(title.id), box: rest, transform: title.transform.base, pivot: title.style.pivot(in: film.aspect), aspect: film.aspect.ratio).corners
            let (xs, ys) = (corners.map(\.x), corners.map(\.y))
            guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { continue }
            places.append((index, CGRect(x: left, y: top, width: right - left, height: bottom - top), title.style.side == .leading, item))
        }
        guard !isSettled else { return }
        // All numbers of a film stand on the same side: one name without room moves all of them.
        let hasRoom = places.allSatisfy { film.overlays[$0.index].hasRoom(beside: $0.text, in: film.aspect, $0.item) }
        for place in places { film.overlays[place.index].stand(beside: place.text, isLeading: place.isLeading, isApart: !hasRoom, in: film.aspect, place.item) }
    }

    /// A tap picks what lies on top; a second tap on the same place lets go.
    func tapCanvas(_ point: CGPoint) {
        let hit = canvasElements.first { $0.contains(point) }?.selection
        // A quick second tap opens what is written there: words, or the numbers of a chart.
        let isDouble = lastTap.map { $0.element == hit && Date().timeIntervalSince($0.date) < 0.35 } ?? false
        lastTap = hit.map { (Date(), $0) }
        if isDouble, case .overlay(let id) = hit, document.overlays.contains(where: { $0.id == id && $0.writing != nil }) {
            lastTap = nil
            return editInk(id)
        }
        if isDouble, let hit, let id = field(of: hit) {
            (selection, wantedField, lastTap) = (hit, id, nil)
            return
        }
        selection = hit == selection ? nil : hit
    }

    /// The element, if it has something to type
    private func field(of selection: TimelineSelection) -> UUID? {
        switch selection {
        case .title(let id): id
        case .overlay(let id): document.overlays.contains { $0.id == id && $0.chart != nil } ? id : nil
        default: nil
        }
    }

    // MARK: Basics

    func duplicateSelection() {
        guard let selection else { return }
        if let id = selectedElementID, document.withPartners([id]).count > 1, let span = selectedSpan {
            put(document.elements([id]), at: [span.end])
            return
        }
        var copy: TimelineSelection?
        edit { document in
            switch selection {
            case .clip(let id):
                document.editTimeline { document in
                    guard let index = document.clips.firstIndex(where: { $0.id == id }) else { return }
                    var clip = document.clips[index]
                    clip.id = UUID()
                    clip.transition = ClipTransition()
                    document.clips.insert(clip, at: index + 1)
                    copy = .clip(clip.id)
                }
            case .overlay(let id):
                guard var clip = document.overlays.first(where: { $0.id == id }) else { return }
                clip.id = UUID()
                clip.start = clip.end
                (clip.isFromTemplate, clip.templatePlace) = (nil, nil)
                document.overlays.append(clip)
                copy = .overlay(clip.id)
            case .title(let id):
                guard var title = document.titles.first(where: { $0.id == id }) else { return }
                title.id = UUID()
                title.start += title.duration
                (title.isFromTemplate, title.templatePlace) = (nil, nil)
                document.titles.append(title)
                copy = .title(title.id)
            case .audio(let id):
                guard var clip = document.audioClips.first(where: { $0.id == id }) else { return }
                clip.id = UUID()
                clip.start += clip.duration ?? 1
                (clip.isAutomatic, clip.isFromTemplate, clip.templatePlace) = (false, nil, nil)
                document.audioClips.append(clip)
                copy = .audio(clip.id)
            case .captions: break
            }
        }
        if let copy { self.selection = copy }
    }

    /// Turns by a right angle, starting from the closest one.
    func turnSelection() {
        placeSelection("turn-\(UUID().uuidString)") { value in
            let next = ((value.rotation / 90).rounded() + 1) * 90
            value.rotation = next > 180 ? next - 360 : next
        }
    }

    func mirrorSelection() {
        edit { document in
            switch self.selection {
            case .clip(let id): document.clips.update(id) { $0.isMirrored = $0.isMirrored == true ? nil : true }
            case .overlay(let id): document.overlays.update(id) { $0.isMirrored = $0.isMirrored == true ? nil : true }
            default: break
            }
        }
    }
}

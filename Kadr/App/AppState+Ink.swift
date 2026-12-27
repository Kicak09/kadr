import Foundation

/// Writing and drawing on the film
extension AppState {
    /// Stops the film and opens the glass for a pencil or a finger.
    /// - Parameter board: with a blank page below
    func beginInk(board: InkBoard? = nil) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        guard recorder == nil else { return }
        openInk(nil, start: min(preview.currentTime, max(0, edl.duration - 1)), InkDrawing(ratio: document.aspect.ratio, board: board))
    }

    /// Writes on in an element, or takes something away.
    func editInk(_ id: UUID) {
        guard recorder == nil, let clip = document.overlays.first(where: { $0.id == id }), var ink = clip.writing, let item = document.media[clip.mediaID], item.width > 0, item.height > 0 else { return }
        if ink.board == nil {
            // Colours given to the element become those of its ink.
            if let tint = clip.tint { ink.colors = ink.colors.map { _ in tint } } else if let shifts = clip.colors?.shifts, !shifts.isEmpty {
                ink.colors = ink.colors.map { FilmPalette.color(ElementColors.apply(shifts, to: FilmPalette.lab($0))) }
            }
        }
        let local = min(max(preview.currentTime - clip.start, 0), clip.duration)
        var seen = InkPlacement.seen(ink, rest: Self.restingBox(clip, item, document.aspect), place: clip.transform.value(at: local), crop: clip.crop, isMirrored: clip.isMirrored == true, aspect: document.aspect.ratio)
        // The hand finishes the whole again, also in the second half of a divided element.
        if seen.to != nil || seen.from != nil { (seen.to, seen.pace) = (nil, seen.pace == .timed ? .written : seen.pace) }
        openInk(id, start: clip.start, seen, place: clip.start + local)
    }

    private func openInk(_ clip: UUID?, start: Double, _ drawing: InkDrawing, place: Double? = nil) {
        preview.pause()
        stopListening()
        selection = nil
        ink = InkSession(film: document.id, clip: clip, start: start, place: place ?? start, drawing: drawing, wasLarge: isPreviewLarge, preview: preview)
        isPreviewLarge = true
        preview.seek(to: place ?? start)
        Task { await loadFilmColors() }
    }

    /// - Parameter saves: `false` = the film stays as it was
    func endInk(saves: Bool) {
        guard let session = ink, !session.isSaving else { return }
        preview.pause()
        guard saves else {
            // One wrong tap must not cost what was written.
            let isKept = session.keepDraft(isGivenUp: true)
            closeInk(session, keepsDraft: isKept)
            if isKept {
                say(L.Ink.givenUp, seconds: 10)
                note?.ink = session.film
            }
            return
        }
        guard session.film == document.id, session.isChanged || (session.clip == nil && session.drawing.board != nil) else { return closeInk(session) }
        guard session.drawing.board != nil || !session.isEmpty else {
            // Everything was wiped away: then there is no element either.
            if let id = session.clip { edit { film in film.overlays.removeAll { $0.id == id } } }
            return closeInk(session)
        }
        session.save(true)
        let drawing = session.drawing
        Task {
            do {
                let item = try await Self.picture(of: drawing, in: document.aspect, named: drawing.board == nil ? L.Ink.writing : L.Ink.board)
                guard session.film == document.id, ink === session else { return }
                var added: OverlayClip?
                let end = edl.duration
                edit { film in
                    film.media[item.id] = item
                    if let id = session.clip {
                        let aspect = film.aspect
                        guard let was = film.overlays.first(where: { $0.id == id }), let old = film.media[was.mediaID] else { return }
                        film.overlays.update(id) { Self.rewrite(&$0, drawing, old, item, aspect, at: session.place - was.start, until: end) }
                        film.dropReplaced(was.mediaID)
                    } else {
                        let clip = Self.clip(drawing, item, film.aspect, start: session.start, until: end)
                        film.overlays.append(clip)
                        added = clip
                    }
                }
                closeInk(session)
                if let id = added?.id ?? session.clip, let clip = document.overlays.first(where: { $0.id == id }) {
                    selection = .overlay(id)
                    // Once as the viewer will see it
                    playInk(clip)
                }
            } catch {
                // What was written stays on the glass.
                session.save(false)
                message = error.localizedDescription
            }
        }
    }

    /// The app was closed while somebody was writing: the strokes are on the glass again.
    /// - Parameter givenUp: somebody asks for what "Anuluj" has put away
    func resumeInk(givenUp: Bool = false) {
        let key = InkSession.draftKey(document.id)
        guard ink == nil, let data = UserDefaults.standard.data(forKey: key), let draft = try? JSONDecoder().decode(InkSession.Draft.self, from: data) else { return }
        guard givenUp || draft.isGivenUp != true else { return }
        let old = draft.clip.map { id in document.overlays.first { $0.id == id }?.writing }
        // Its element is gone in the meantime.
        if case .some(.none) = old { return UserDefaults.standard.removeObject(forKey: key) }
        openInk(draft.clip, start: draft.start, old.flatMap(\.self) ?? InkDrawing(ratio: draft.drawing.ratio), place: draft.place)
        ink?.resume(draft)
    }

    /// Starts and stops the film below the pen.
    func toggleInkLive() {
        guard let ink, !ink.toggleLive() else { return }
        say(L.Ink.noRoom)
    }

    /// Another film comes: what is unfinished waits in this one.
    /// - Returns: whether something waits
    @discardableResult
    func leaveInk() -> Bool {
        guard let session = ink else { return false }
        let isKept = session.keepDraft()
        closeInk(session, keepsDraft: isKept)
        return isKept
    }

    private func closeInk(_ session: InkSession, keepsDraft: Bool = false) {
        session.close()
        if !keepsDraft { UserDefaults.standard.removeObject(forKey: InkSession.draftKey(session.film)) }
        isPreviewLarge = session.wasLarge
        ink = nil
    }

    func playInk(_ clip: OverlayClip) {
        guard let live = clip.live else { return }
        playElement(from: clip.start, seconds: min(clip.duration, live.length + 1))
    }

    /// One change of the page or the pace is one step back.
    func changeInk(_ id: UUID, key: String? = nil, _ change: (inout InkDrawing) -> Void) {
        let end = edl.duration
        edit(key.map { "\(id)-ink-\($0)" }) { film in
            film.overlays.update(id) { clip in
                guard var ink = clip.writing else { return }
                change(&ink)
                clip.writing = ink
                // More time for the hand needs more time in the film.
                if ink.pace != .still { clip.duration = max(clip.duration, min(ink.comfortableLength(lead: clip.writingLead, exit: clip.writingExit), end - clip.start)) }
            }
        }
    }

    /// Another page also changes the picture that stands for the element on the timeline.
    func changeBoard(_ id: UUID, _ change: (inout InkBoard) -> Void) {
        guard let old = document.overlays.first(where: { $0.id == id })?.writing, var board = old.board else { return }
        change(&board)
        guard board != old.board else { return }
        var ink = old
        ink.setBoard(board)
        let (drawing, film) = (ink, document.id)
        Task {
            do {
                let item = try await Self.picture(of: drawing, in: document.aspect, named: L.Ink.board)
                guard film == document.id, document.overlays.first(where: { $0.id == id })?.writing == old else { return }
                edit { film in
                    film.media[item.id] = item
                    let replaced = film.overlays.first { $0.id == id }?.mediaID
                    film.overlays.update(id) { ($0.writing, $0.mediaID, $0.colors) = (drawing, item.id, nil) }
                    if let replaced { film.dropReplaced(replaced) }
                }
            } catch { message = error.localizedDescription }
        }
    }

    // MARK: Element

    /// The finished drawing as a picture file: for the timeline, the list "W filmie", packs, archives and other programs
    private static func picture(of drawing: InkDrawing, in aspect: AspectPreset, named title: String) async throws -> MediaItem {
        guard let area = drawing.area else { throw KadrError.cannotReadFrames }
        let (width, height) = (Double(area.width) * Double(aspect.canvasWidth), Double(area.height) * Double(aspect.canvasHeight))
        let scale = min(max(max(width, height), 480), 1600) / max(width, height)
        let url = AppFolders.media.appendingPathComponent("ink-\(UUID().uuidString.lowercased()).png")
        try await Task.detached(priority: .userInitiated) {
            let live = LiveDrawing.writing(drawing, lead: 0, exit: 0)
            guard let picture = live.image([.infinity], width: max(2, Int((width * scale).rounded())), height: max(2, Int((height * scale).rounded()))) else { throw KadrError.cannotReadFrames }
            try FilmSampler.write(picture, to: url)
        }.value
        // Its exact proportion: a thin line would be bent by whole pixels.
        return MediaItem(kind: .image, fileName: url.lastPathComponent, title: title, width: width * scale, height: height * scale)
    }

    private static func clip(_ drawing: InkDrawing, _ item: MediaItem, _ aspect: AspectPreset, start: Double, until end: Double) -> OverlayClip {
        var clip = OverlayClip(mediaID: item.id, start: start, duration: 1)
        (clip.writing, clip.isGraphic) = (drawing, true)
        (clip.frame.cornerRadius, clip.frame.shadow, clip.frame.springIn, clip.frame.appliesLook) = (0, 0, false, false)
        // The hand is the entrance. A page comes softly.
        clip.animation = ElementAnimation(entrance: drawing.board == nil ? .none : .fade, loop: .none, exit: .fade, length: 0.4)
        if drawing.board != nil { clip.layout = .fullscreen } else { clip.transform.base = settle(&clip, drawing, item, aspect).place }
        clip.duration = max(0.5, min(drawing.comfortableLength(lead: 0.3, exit: 0.4), end - start))
        return clip
    }

    /// Gives the element the size of its ink.
    private static func settle(_ clip: inout OverlayClip, _ drawing: InkDrawing, _ item: MediaItem, _ aspect: AspectPreset) -> (place: FrameTransform, rest: CGRect) {
        let area = drawing.area ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        (clip.layout, clip.crop, clip.isMirrored) = (.framed, nil, nil)
        clip.frame.scale = min(max(Double(max(area.width, area.height)), 0.05), 1)
        let rest = restingBox(clip, item, aspect)
        return (InkPlacement.place(area, rest: rest), rest)
    }

    /// New ink for an element that keeps its movements and its moment
    private static func rewrite(_ clip: inout OverlayClip, _ drawing: InkDrawing, _ old: MediaItem, _ item: MediaItem, _ aspect: AspectPreset, at local: Double, until end: Double) {
        if drawing.board == nil {
            let shown = clip.transform.value(at: min(max(local, 0), clip.duration))
            let was = restingBox(clip, old, aspect)
            let new = settle(&clip, drawing, item, aspect)
            clip.transform = InkPlacement.carried(clip.transform, shown: shown, rest: was, new: new.place, newRest: new.rest, aspect: aspect.ratio)
            (clip.tint, clip.colors) = (nil, nil)
        }
        let hasMore = drawing.strokes.count > clip.writing?.strokes.count ?? 0
        (clip.mediaID, clip.writing) = (item.id, drawing)
        if hasMore { clip.duration = max(clip.duration, min(drawing.comfortableLength(lead: clip.writingLead, exit: clip.writingExit), end - clip.start)) }
    }
}

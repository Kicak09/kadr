import Foundation
import UIKit

/// Doing something once and using it again: clipboard, look and the ends of elements.
extension AppState {
    /// The chosen insert, title or sound. Shots and captions belong to the film itself.
    var selectedElementID: UUID? {
        switch selection {
        case .overlay(let id), .title(let id), .audio(let id): id
        case .clip, .captions, nil: nil
        }
    }

    // MARK: Clipboard

    func copySelection() {
        if isPicking { copyPicked(); return }
        guard let id = selectedElementID else { return }
        remember(document.elements([id]))
    }

    /// Frame, text and sound that stand together at the playhead
    func copyEverythingHere() {
        if isPicking { copyPicked(); return }
        let set = document.elements(at: preview.currentTime)
        guard !set.isEmpty else { say(L.Again.nothingHere); return }
        remember(set)
    }

    func remember(_ set: ElementSet) {
        clipboard = set
        UserDefaults.standard.set(try? JSONEncoder().encode(set), forKey: Self.clipboardKey)
        UISelectionFeedbackGenerator().selectionChanged()
        say(set.count == 1 ? L.Again.copied : L.Again.copiedMany(set.count))
    }

    func paste() {
        guard let clipboard else { return }
        put(clipboard, at: [preview.currentTime])
    }

    /// Places for one film: beats of the music are too many.
    var pastePlaces: [Double] { document.markers.filter { $0.isBeat != true && $0.time < edl.duration - 0.05 }.map(\.time) }

    func pasteAtMarkers() {
        guard let clipboard else { return }
        put(clipboard, at: pastePlaces)
    }

    /// Starts exactly where the playhead stands.
    func put(_ set: ElementSet, at times: [Double]) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        // Copied from another film whose files are gone by now.
        guard !set.media.contains(where: \.isMissing) else { message = L.Again.fileGone; return }
        var added: [UUID] = []
        edit { added = $0.paste(set, at: times) }
        guard let first = added.first else { return }
        guard times.count == 1 else { selection = nil; say(L.Again.pastedMany(times.count), undoes: true); return }
        if let clip = document.overlays.first(where: { $0.id == first }) {
            let words = document.words(on: first)
            selection = added.count == (words == nil ? 1 : 2) ? words.map { .title($0.id) } ?? .overlay(first) : nil
            show(clip)
        } else if let title = document.titles.first(where: { $0.id == first }) {
            selection = added.count == 1 ? .title(first) : nil
            showElement(startingAt: title.start, duration: title.duration)
        } else { selection = .audio(first) }
    }

    /// A drawing that moves by itself does it once, everything else is shown at rest.
    func show(_ clip: OverlayClip) {
        if let object = clip.object, object.isOn, clip.fillsFilm != true, !preview.isPlaying {
            playElement(from: clip.start, seconds: min(clip.duration, max(1.5, min(object.length + 0.6, 4))))
        } else if let chart = clip.chart, chart.isAnimated, !preview.isPlaying {
            playChart(clip.id)
        } else if let ink = clip.writing, ink.pace != .still, !preview.isPlaying {
            playInk(clip)
        } else {
            showElement(startingAt: clip.start, duration: clip.duration)
        }
    }

    // MARK: Look

    /// Whether the copied element can lend its look to the chosen one
    var canPasteLook: Bool {
        switch selection {
        case .overlay(let id): clipboard?.overlays.first.map { $0.id != id } ?? false
        case .title(let id): clipboard?.titles.first.map { $0.id != id } ?? false
        case .audio(let id): clipboard?.sounds.first.map { $0.id != id } ?? false
        case .clip, .captions, nil: false
        }
    }

    func pasteLook() {
        guard let clipboard, let id = selectedElementID else { return }
        edit { $0.giveLook(of: clipboard, to: $0.withPartners([id])) }
    }

    /// All copies of a drawing, or all titles, look like the chosen one; new titles as well.
    func giveLookToAlike() {
        guard let id = selectedElementID else { return }
        let others = document.withPartners(document.alike(id))
        var changed = 0
        edit { document in
            changed = document.giveLook(of: document.elements([id]), to: others)
            if let title = document.titles.first(where: { $0.id == id }), title.plate == nil { document.titleStyle = title.style }
        }
        say(L.Again.lookGiven(changed), undoes: changed > 0)
    }

    /// Another drawing in the same place, with the same colour, size and entrance
    func replaceGraphic(_ id: UUID, with graphic: AssetPack.Graphic, of pack: AssetPack) {
        let isInk = graphic.hasDarkForm && document.overlays.first { $0.id == id }?.isInk == true
        let graphic = graphic.fitted(to: document.aspect.ratio, isDark: isInk)
        do {
            var item = try MediaImporter.loadPicture(PackLibrary.effectURL(graphic.file, of: pack))
            item.title = "\(graphic.name) (\(pack.name))"
            let new = item
            let hadColors = document.overlays.first { $0.id == id }?.colors != nil
            edit { document in
                document.media[new.id] = new
                document.overlays.update(id) { clip in
                    (clip.mediaID, clip.crop, clip.colors) = (new.id, nil, nil)
                    clip.object = graphic.object ?? graphic.template?.object
                    // The numbers that somebody has typed move into the new drawing.
                    let chart = graphic.chart ?? graphic.template?.chart
                    clip.chart = clip.chart.flatMap { old in chart?.taking(valuesOf: old) } ?? chart
                    (clip.isFrosted, clip.isInk) = (graphic.isFrosted, isInk ? true : nil)
                }
                // Another card for the same words
                guard let text = graphic.text, let card = document.overlays.first(where: { $0.id == id }) else { return }
                var fresh = text.title(on: card)
                if let index = document.titles.firstIndex(where: { $0.plate?.overlay == id }) {
                    (fresh.id, fresh.text, fresh.countsUp) = (document.titles[index].id, document.titles[index].text, document.titles[index].countsUp)
                    document.titles[index] = fresh
                } else { document.titles.append(fresh) }
            }
            if let clip = document.overlays.first(where: { $0.id == id }) { show(clip) }
            if hadColors { Task { await match(.overlay(id)) } }
        } catch { message = error.localizedDescription }
    }

    // MARK: Time

    enum Reach { case shot, film, whole }

    /// Without dragging anything: the end goes to the next cut or to the end of the film.
    func stretchSelection(_ reach: Reach) {
        let edl = edl
        guard let id = selectedElementID else { return }
        if case .audio = selection {
            guard let sound = document.audioClips.first(where: { $0.id == id }) else { return }
            let room = soundRoom(sound)
            let end = reach == .shot ? document.endOfShot(after: sound.start + (sound.duration ?? 0), edl: edl) : edl.duration
            edit { $0.audioClips.update(id) { $0.duration = max(0.1, min(end - $0.start, room)); $0.isAutomatic = false } }
        } else {
            edit { document in
                let end: Double = document.overlays.first { $0.id == id }?.end ?? document.titles.first { $0.id == id }.map { $0.start + $0.duration } ?? 0
                if reach == .whole { document.setEdge(of: id, isStart: true, to: 0) }
                document.setEdge(of: id, isStart: false, to: reach == .shot ? document.endOfShot(after: end, edl: edl) : edl.duration)
                if reach == .whole, document.overlays.first(where: { $0.id == id }).flatMap({ document.media[$0.mediaID] })?.kind == .image { document.overlays.update(id) { $0.fillsFilm = true } }
            }
        }
        if let span = selectedSpan { say(L.Again.lasts(TimeFormat.decimal(span.duration))) }
    }

    func lengthenSelection(by seconds: Double) {
        guard let id = selectedElementID, let span = selectedSpan else { return }
        let end = max(span.start + 0.4, span.end + seconds)
        if case .audio = selection {
            stepSound(id, isStart: false, frames: Int((end - span.end) * Double(document.frameRate)))
        } else { edit("length-\(id)") { $0.setEdge(of: id, isStart: false, to: end) } }
    }

    /// Brings the chosen element to the playhead.
    func moveSelectionHere() {
        guard let selection else { return }
        let time = min(preview.currentTime, max(0, edl.duration - 0.2))
        edit { document in
            switch selection {
            case .overlay(let id): document.overlays.update(id) { $0.start = time }
            case .title(let id): document.titles.update(id) { $0.start = time }
            case .audio(let id): document.audioClips.update(id) { $0.start = time; $0.isAutomatic = false }
            case .clip, .captions: break
            }
        }
        if let span = selectedSpan, selectedElementID.map({ id in !document.audioClips.contains { $0.id == id } }) == true { showElement(startingAt: span.start, duration: span.duration) }
    }

    /// When the chosen insert, title or sound is there
    var selectedSpan: TimeSpan? {
        switch selection {
        case .overlay(let id): document.overlays.first { $0.id == id }.map { TimeSpan(start: $0.start, end: $0.end) }
        case .title(let id): document.titles.first { $0.id == id }.map { TimeSpan(start: $0.start, end: $0.start + $0.duration) }
        case .audio(let id): document.audioClips.first { $0.id == id }.map { TimeSpan(start: $0.start, end: $0.duration.map { [start = $0.start] in start + $0 } ?? edl.duration) }
        case .clip, .captions, nil: nil
        }
    }

    // MARK: Going there

    /// Goes to an element, unless it is in the picture already. A text or a drawing is shown at rest, not in its first, still invisible frame.
    func reveal(_ span: TimeSpan, atRest: Bool, tapped: Double? = nil) {
        guard !span.contains(preview.currentTime) else { return }
        if preview.isPlaying { preview.pause() }
        if atRest { showElement(startingAt: span.start, duration: span.duration) } else { preview.seek(to: min(max(span.start, tapped ?? span.start), max(span.start, span.end - 0.05))) }
    }

    /// Chooses the first use of an element and goes there.
    func find(_ element: UsedElement) {
        if let clip = document.overlays.first(where: { $0.id == element.id }) {
            selection = .overlay(clip.id)
            reveal(TimeSpan(start: clip.start, end: clip.end), atRest: true)
        } else if let title = document.titles.first(where: { $0.id == element.id }) {
            selection = .title(title.id)
            reveal(TimeSpan(start: title.start, end: title.start + title.duration), atRest: true)
        }
    }

    // MARK: Short notes

    /// Said without a dialog, and gone by itself
    /// - Parameters:
    ///   - seconds: `nil` = as long as it takes to read
    ///   - undoes: the last change can be taken back beside the words
    func say(_ text: String, seconds: Double? = nil, undoes: Bool = false) {
        note = StudioNote(text: text, change: undoes && canUndo ? document.modifiedAt : nil)
        // Nobody has to look for it with a finger to have it read.
        UIAccessibility.post(notification: .announcement, argument: text)
        noteTask?.cancel()
        noteTask = Task {
            try? await Task.sleep(for: .seconds(seconds ?? StudioNote.seconds(for: text, undoes: undoes)))
            if !Task.isCancelled { note = nil }
        }
    }

    /// Whether the timeline is on the screen, so that a change there can be seen
    var showsTimeline: Bool { bottomMode == .timeline && !isPreviewLarge }
}

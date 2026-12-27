import AVFoundation
import Foundation

/// Texts that would get lost on a bright or busy place get a soft patch. Works on any film, also on one that is not open.
extension AppState {
    /// Waits until the hand rests, then looks at the texts that changed.
    func scheduleTextCheck() {
        textCheck?.cancel()
        textCheck = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { await self?.protectTexts(waitsForPause: true) }
        }
    }

    /// What was decided about contrast in a saved film stays as it is.
    func rememberTexts() {
        textCheck?.cancel()
        textMemory = TextMemory(film: document.textsChecked == true ? document : nil)
        if document.textsChecked != true, !document.titles.isEmpty || document.hasWords { scheduleTextCheck() }
    }

    /// Adds the patch where a text needs it and takes it away where it does not any more. Whoever switches it off by hand has decided.
    func protectTexts(waitsForPause: Bool = false) async {
        let film = document
        let memory = textMemory
        // The whole film is compared here, which would stop a moving finger on the main actor.
        let (places, known) = await Task.detached(priority: .userInitiated) { (TextPlace.all(in: film), memory.checked) }.value
        guard document.id == film.id, !Task.isCancelled else { return }
        if textMemory.film != nil { textMemory = TextMemory(known: known) }
        // Another style and back: the answer is known, only the patch went away with the style.
        let bare = Set(places.filter { !Self.isOpen($0, in: film, known) && known[$0.element]?.isLost == true && Self.backing(of: $0.element, in: film) == nil }.map(\.element))
        if !bare.isEmpty { amend { Verdict(seen: bare, lost: bare, tries: film.shadeTries ?? []).apply(to: &$0) } }
        let open = places.filter { Self.isOpen($0, in: film, known) }
        guard !open.isEmpty else { return }
        // Looking at dozens of moments would make a running film stutter.
        let verdict = await Self.examine(film, lut?.value, Set(open.map(\.element))) { [weak self] in
            while waitsForPause, !Task.isCancelled, self?.preview.isPlaying == true { try? await Task.sleep(for: .seconds(1)) }
        }
        guard let verdict, document.id == film.id, !Task.isCancelled else { return }
        for place in open { textMemory.known[place.element] = CheckedText(state: place.state, isLost: verdict.lost.contains(place.element)) }
        amend { verdict.apply(to: &$0) }
        scheduleSave()
    }

    /// A film with texts that changed since somebody looked at them is looked at again when it is opened or exported. Decided while the film is being written.
    nonisolated static func markOpenTexts(in film: inout ProjectDocument, _ memory: TextMemory) {
        guard film.textsChecked == true else { return }
        let (saved, known) = (film, memory.checked)
        if TextPlace.all(in: saved).contains(where: { isOpen($0, in: saved, known) }) { film.textsChecked = nil }
    }

    private nonisolated static func isOpen(_ place: TextPlace, in film: ProjectDocument, _ known: [TimelineSelection: CheckedText]) -> Bool {
        guard let known = known[place.element], known.state == place.state else { return true }
        // A shade without its tries would lie below every caption.
        return place.element == .captions && known.isLost && film.shadeTries == nil
    }

    struct CheckedText: Sendable {
        var state: TextPlace.State
        var isLost: Bool
    }

    /// Texts whose contrast was already looked at
    struct TextMemory: Sendable {
        var known: [TimelineSelection: CheckedText] = [:]
        /// The film as it was opened, when all its texts had been looked at before. Its places are worked out when somebody asks for them.
        var film: ProjectDocument?

        var checked: [TimelineSelection: CheckedText] {
            guard let film else { return known }
            let opened = TextPlace.all(in: film).map { ($0.element, CheckedText(state: $0.state, isLost: AppState.backing(of: $0.element, in: film) == CaptionStyle.automaticBacking)) }
            return Dictionary(opened, uniquingKeysWith: { first, _ in first }).merging(known) { _, new in new }
        }
    }

    fileprivate nonisolated static func backing(of element: TimelineSelection, in document: ProjectDocument) -> Double? {
        if case .title(let id) = element { document.titles.first { $0.id == id }?.style.backing } else { document.captionStyle.backing }
    }

    /// Where a text is after it was moved, turned or enlarged by hand
    private static func placed(_ box: CGRect, _ transform: FrameTransform, _ style: CaptionStyle, _ aspect: AspectPreset) -> CGRect {
        let corners = CanvasElement(selection: .captions, box: box, transform: transform, pivot: style.pivot(in: aspect), aspect: aspect.ratio).corners
        let (xs, ys) = (corners.map(\.x), corners.map(\.y))
        guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { return box }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    static func movedBox(_ cue: CaptionCue, _ style: CaptionStyle, _ transform: FrameTransform, _ aspect: AspectPreset) -> CGRect? {
        textBox(cue, style, aspect).map { placed($0, transform, style, aspect) }
    }

    /// The film as it goes into the file: every text of it has been looked at.
    static func protected(_ film: ProjectDocument, _ lut: CubeLUT?) async -> ProjectDocument {
        let elements = Set(TextPlace.all(in: film).map(\.element))
        guard film.textsChecked != true, !elements.isEmpty, let verdict = await examine(film, lut, elements, pause: {}) else { return film }
        var film = film
        verdict.apply(to: &film)
        return film
    }

    // MARK: Looking

    private struct Verdict {
        var seen: Set<TimelineSelection>
        var lost: Set<TimelineSelection> = []
        var tries: [CaptionTry] = []
        /// What lies behind the texts gives the patch its colour.
        var ground: [SIMD3<Float>] = []

        func apply(to document: inout ProjectDocument) {
            document.textsChecked = true
            if !lost.isEmpty, let color = TextShade.color(from: ground) { document.shadeColor = color }
            for index in document.titles.indices {
                let element = TimelineSelection.title(document.titles[index].id)
                if seen.contains(element) { protect(&document.titles[index].style, element) }
            }
            guard seen.contains(.captions) else { return }
            document.shadeTries = lost.contains(.captions) ? tries : nil
            protect(&document.captionStyle, .captions)
        }

        mutating func add(_ pixels: [SIMD3<Float>]) { ground += stride(from: 0, to: pixels.count, by: max(1, pixels.count / 200)).map { pixels[$0] } }

        private func protect(_ style: inout CaptionStyle, _ element: TimelineSelection) {
            if lost.contains(element) { style.backing = style.backing ?? CaptionStyle.automaticBacking } else if style.backing == CaptionStyle.automaticBacking { style.backing = nil }
        }
    }

    /// - Parameter pause: awaited before every picture
    /// - Returns: `nil` when it was cancelled
    private static func examine(_ document: ProjectDocument, _ lut: CubeLUT?, _ elements: Set<TimelineSelection>, pause: @MainActor () async -> Void) async -> Verdict? {
        var verdict = Verdict(seen: elements)
        await pause()
        let finished = await sampler(document, lut)
        for title in document.titles where elements.contains(.title(title.id)) {
            guard let box = textBox(title.cue, title.style, document.aspect) else { continue }
            let place = placed(box, title.transform.base, title.style, document.aspect)
            for part in [0.2, 0.8] where !verdict.lost.contains(.title(title.id)) {
                await pause()
                guard !Task.isCancelled else { return nil }
                let pixels = await filmPixels(of: document, at: title.start + title.duration * part, finished, under: place)
                verdict.add(pixels)
                var colors = [title.style.textColor]
                if let second = title.style.secondLine, second.boxColor == nil, title.text.contains(where: \.isNewline) { colors.append(second.textColor) }
                if title.style.leader == nil, title.style.listMark != nil || title.style.animation.decoratesWord { colors += brightAccent(title.style) }
                if colors.contains(where: { FilmPalette.isLost($0, on: pixels) }) { verdict.lost.insert(.title(title.id)) }
            }
        }
        guard elements.contains(.captions) else { return Task.isCancelled ? nil : verdict }
        let (edl, aspect, style) = (document.edl, document.aspect, document.captionStyle)
        let cues = document.captionCues(using: edl)
        let places = document.surfaces(at: cues.map { ($0.start + $0.end) / 2 }, edl: edl)
        let titles = document.titles.map { RenderSnapshot.Text(cue: $0.cue, style: $0.style, transform: $0.transform) }
        let colors = [style.textColor] + (style.animation.decoratesWord ? brightAccent(style) : [])
        var looks = CaptionTry.choice(surfaces: places.map { $0?.id }).map { (cue: cues[$0], moment: (cues[$0].start + cues[$0].end) / 2, place: places[$0]) }
        // A short insert may lie between the middles of two captions.
        var known = Set(places.compactMap { $0?.id })
        let edges = cues.flatMap { cue in [(cue: cue, moment: min(cue.start + 0.05, cue.end)), (cue: cue, moment: max(cue.end - 0.05, cue.start))] }
        for (edge, place) in zip(edges, document.surfaces(at: edges.map(\.moment), edl: edl)) {
            if let place, looks.count < 90, known.insert(place.id).inserted { looks.append((cue: edge.cue, moment: edge.moment, place: place)) }
        }
        for (cue, middle, place) in looks {
            guard let place, var box = textBox(cue, style, aspect) else { continue }
            await pause()
            guard !Task.isCancelled else { return nil }
            // Where the caption really is while a title pushes it aside
            if document.captionTransform ?? .identity == .identity {
                box.origin.y += CGFloat(CaptionRenderer.measuring.evasion(of: cue, style: style, titles: titles, at: middle, canvasWidth: aspect.canvasWidth, canvasHeight: aspect.canvasHeight, aspect: aspect))
            } else if let moved = document.captionTransform { box = placed(box, moved, style, aspect) }
            let pixels = await filmPixels(of: document, at: middle, finished, under: box)
            verdict.add(pixels)
            let isLost = colors.contains { FilmPalette.isLost($0, on: pixels) }
            if isLost { verdict.lost.insert(.captions) }
            verdict.tries.append(CaptionTry(surface: place.id, time: place.time, isClear: !isLost))
        }
        return Task.isCancelled ? nil : verdict
    }

    /// A dark accent would not gain anything from a dark patch.
    private static func brightAccent(_ style: CaptionStyle) -> [RGBAColor] { FilmPalette.luminance(style.accentColor) > 0.25 ? [style.accentColor] : [] }

    // MARK: Pictures

    /// The finished film without its texts, for looking at single moments
    static func sampler(_ document: ProjectDocument, _ lut: CubeLUT?) async -> Unchecked<AVAssetImageGenerator>? { try? await FilmSampler.generator(document, lut: lut) }

    /// The graded picture of one moment, small.
    /// - Parameter area: only this part of the frame, 0...1
    static func filmPixels(of document: ProjectDocument, at time: Double, _ film: Unchecked<AVAssetImageGenerator>?, under area: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) async -> [SIMD3<Float>] {
        let graded: Unchecked<CGImage>
        if let film, let picture = try? await FilmSampler.picture(film, at: min(max(0, time), max(0, document.edl.duration - 0.05))) { graded = picture } else {
            guard let picture = await gradedShot(of: document, at: time) else { return [] }
            graded = picture
        }
        let size = CGSize(width: graded.value.width, height: graded.value.height)
        let part = CGRect(x: area.minX * size.width, y: area.minY * size.height, width: area.width * size.width, height: area.height * size.height).intersection(CGRect(origin: .zero, size: size)).integral
        if part.width >= 4, part.height >= 4, part.size != size, let cut = graded.value.cropping(to: part) {
            let small = Unchecked(cut)
            return await Task.detached(priority: .userInitiated) { AutoLookAnalyzer.linearPixels(of: small.value) }.value
        }
        return await Task.detached(priority: .userInitiated) { AutoLookAnalyzer.linearPixels(of: graded.value) }.value
    }

    /// Only the shot of the main track, when the film cannot be put together
    private static func gradedShot(of document: ProjectDocument, at time: Double) async -> Unchecked<CGImage>? {
        guard let position = document.edl.source(at: time), let item = document.media[position.mediaID],
              let picture = try? await FrameGrabber.picture(of: item, at: position.time, maximumSize: 240) else { return nil }
        let shot = document.clips.first { $0.id == position.clipID }
        let look = shot?.look?.scaled(shot?.lookIntensity ?? 1) ?? document.look.scaled(document.lookIntensity)
        // The grabbed picture is already in ordinary colours, a log recording too.
        // In the shape of the film, so a place in the frame is a place in this picture.
        let height = Int((144 / document.aspect.ratio / 2).rounded()) * 2
        return await LookThumbnailer.shared.render(picture, look: look, width: 144, height: height, color: shot?.color, isLog: false) ?? picture
    }
}

extension TextPlace {
    var element: TimelineSelection { title.map { .title($0) } ?? .captions }
}

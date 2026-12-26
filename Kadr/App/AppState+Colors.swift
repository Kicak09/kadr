import Foundation

/// Colours for shapes and texts that come from the film itself.
extension AppState {
    /// Everything that changes the colours of the film.
    var filmColorsKey: String {
        let shots = document.clips.map { "\($0.mediaID)\(String(describing: $0.look))\($0.lookIntensity ?? 1)\(String(describing: $0.color))" }
        return shots.isEmpty ? "" : shots.joined() + "\(document.look)-\(document.lookIntensity)"
    }

    func loadFilmColors() async {
        let key = filmColorsKey
        guard key != loadedColorsKey else { return }
        guard !key.isEmpty else { (filmColors, loadedColorsKey) = ([], key); return }
        let length = edl.duration
        var pixels: [SIMD3<Float>] = []
        for part in [0.1, 0.3, 0.5, 0.7, 0.9] {
            guard !Task.isCancelled else { return }
            pixels += await filmPixels(at: length * part)
        }
        let found = pixels
        let colors = await Task.detached(priority: .userInitiated) { FilmPalette.colors(in: found) }.value
        guard !Task.isCancelled, !colors.isEmpty else { return }
        (filmColors, loadedColorsKey) = (colors, key)
    }

    /// The graded picture of one moment, small.
    /// - Parameter area: only this part of the frame, 0...1
    private func filmPixels(at time: Double, under area: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) async -> [SIMD3<Float>] {
        guard let position = edl.source(at: time), let item = document.media[position.mediaID],
              let picture = try? await FrameGrabber.picture(of: item, at: position.time, maximumSize: 240) else { return [] }
        let shot = document.clips.first { $0.id == position.clipID }
        let look = shot?.look?.scaled(shot?.lookIntensity ?? 1) ?? document.look.scaled(document.lookIntensity)
        let color = shot?.color
        // The grabbed picture is already in ordinary colours, a log recording too.
        // In the shape of the film, so a place in the frame is a place in this picture.
        let height = Int((144 / document.aspect.ratio / 2).rounded()) * 2
        let graded = await LookThumbnailer.shared.render(picture, look: look, width: 144, height: height, color: color, isLog: false) ?? picture
        let size = CGSize(width: graded.value.width, height: graded.value.height)
        let part = CGRect(x: area.minX * size.width, y: area.minY * size.height, width: area.width * size.width, height: area.height * size.height).intersection(CGRect(origin: .zero, size: size)).integral
        if part.width >= 4, part.height >= 4, part.size != size, let cut = graded.value.cropping(to: part) {
            let small = Unchecked(cut)
            return await Task.detached(priority: .userInitiated) { AutoLookAnalyzer.linearPixels(of: small.value) }.value
        }
        return await Task.detached(priority: .userInitiated) { AutoLookAnalyzer.linearPixels(of: graded.value) }.value
    }

    /// Gives the selected shape or text a colour from the film. Pressing again takes the next colour.
    func matchSelectionToFilm() {
        guard let selection else { return }
        Task { await match(selection) }
    }

    func match(_ selection: TimelineSelection) async {
        await loadFilmColors()
        let start: Double? = switch selection {
        case .overlay(let id): document.overlays.first { $0.id == id }?.start
        case .title(let id): document.titles.first { $0.id == id }?.start
        case .captions: preview.currentTime
        default: nil
        }
        guard let start, !filmColors.isEmpty else { message = L.Colors.none; return }
        // What lies below the element, not the average of the whole picture
        let place = canvasElements.first { $0.selection == selection }?.box ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        let pixels = await filmPixels(at: start + 0.5, under: place)
        let brightness = pixels.isEmpty ? 0.2 : pixels.reduce(0) { $0 + Double($1.x) * 0.2126 + Double($1.y) * 0.7152 + Double($1.z) * 0.0722 } / Double(pixels.count)
        let accent = FilmPalette.accent(from: filmColors, on: brightness, index: matchIndex)
        matchIndex += 1
        func paint(_ style: inout CaptionStyle) {
            if style.boxColor != nil {
                style.boxColor = accent
                style.textColor = FilmPalette.ink(on: accent)
                // The second label is its darker neighbour, or stays a plain text in the same colour.
                if style.secondLine?.boxColor != nil {
                    let dark = FilmPalette.deep(accent)
                    style.secondLine?.boxColor = dark
                    style.secondLine?.textColor = FilmPalette.ink(on: dark)
                } else if style.secondLine != nil { style.secondLine?.textColor = accent }
            } else {
                style.textColor = accent
                if style.secondLine?.boxColor != nil {
                    style.secondLine?.boxColor = accent
                    style.secondLine?.textColor = FilmPalette.ink(on: accent)
                } else if style.secondLine != nil { style.secondLine?.textColor = FilmPalette.pale(accent) }
            }
            // The line to a point and the numbers of a list
            if style.leader != nil || style.listMark != nil { style.accentColor = accent }
        }
        edit("colors") { document in
            switch selection {
            case .overlay(let id): document.overlays.update(id) { $0.tint = accent }
            case .title(let id): document.titles.update(id) { paint(&$0.style) }
            case .captions:
                if document.captionStyle.boxColor != nil { paint(&document.captionStyle) } else { document.captionStyle.accentColor = accent }
            default: break
            }
        }
    }

    /// Waits until the hand rests, then looks at the texts that changed.
    func scheduleTextCheck() {
        textCheck?.cancel()
        textCheck = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { await self?.protectTexts() }
        }
    }

    /// What was decided about contrast in a saved film stays as it is.
    func rememberTexts() {
        textCheck?.cancel()
        checkedTexts = document.textsChecked == true ? Dictionary(textPlaces.map { ($0.element, $0.state) }, uniquingKeysWith: { first, _ in first }) : [:]
        if document.textsChecked != true, !document.titles.isEmpty || document.hasWords { scheduleTextCheck() }
    }

    /// Every text without a contour or a label, with everything that decides whether it can be read.
    private var textPlaces: [(element: TimelineSelection, state: Int)] {
        func state(_ parts: AnyHashable...) -> Int { parts.hashValue }
        let film = "\(document.look)\(document.lookIntensity)\(document.aspect)"
        let shots = document.clips.map { "\($0.id)\($0.sourceStart)\($0.sourceEnd)\(String(describing: $0.color))\(String(describing: $0.look))\(String(describing: $0.lookIntensity))" }.joined()
        var result: [(element: TimelineSelection, state: Int)] = []
        for title in document.titles where Self.isBare(title.style) && title.style.animation != .behindSpeakerChapter {
            result.append((.title(title.id), state(film, shots, title.text, "\(title.style)", "\(title.transform.base)", title.start, title.duration)))
        }
        if document.hasWords, document.captionsVisible, Self.isBare(document.captionStyle) { result.append((.captions, state(film, shots, "\(document.captionStyle)", "\(String(describing: document.captionTransform))"))) }
        return result
    }

    /// Texts that would get lost on a bright or busy place get a soft patch, and lose it again where they do not need it any more.
    /// Whoever switches it off by hand has decided.
    func protectTexts() async {
        let film = document.id
        let open = textPlaces.filter { checkedTexts[$0.element] != $0.state }
        guard !open.isEmpty else { return }
        var lost: Set<TimelineSelection> = []
        // Only the shots that need it get the shade below their captions.
        var (darkened, clear): (Set<UUID>, Set<UUID>) = ([], [])
        for place in open {
            guard case .title(let id) = place.element, let title = document.titles.first(where: { $0.id == id }), let box = textBox(title.cue, title.style) else { continue }
            let shift = title.transform.base
            for part in [0.2, 0.8] where !lost.contains(place.element) {
                let pixels = await filmPixels(at: title.start + title.duration * part, under: box.offsetBy(dx: CGFloat(shift.x), dy: CGFloat(shift.y)))
                guard !Task.isCancelled else { return }
                var colors = [title.style.textColor]
                if let second = title.style.secondLine, second.boxColor == nil, title.text.contains(where: \.isNewline) { colors.append(second.textColor) }
                if title.style.leader == nil, title.style.listMark != nil || title.style.animation.decoratesWord { colors += Self.brightAccent(title.style) }
                if colors.contains(where: { FilmPalette.isLost($0, on: pixels) }) { lost.insert(place.element) }
            }
        }
        if open.contains(where: { $0.element == .captions }) {
            for cue in sampleCues {
                guard let shot = edl.source(at: (cue.start + cue.end) / 2)?.clipID, !darkened.contains(shot) else { continue }
                guard var box = textBox(cue, document.captionStyle) else { continue }
                // Where the caption really is while a title pushes it aside
                let (middle, titles, aspect) = ((cue.start + cue.end) / 2, document.titles.map { RenderSnapshot.Text(cue: $0.cue, style: $0.style, transform: $0.transform) }, document.aspect)
                if document.captionTransform ?? .identity == .identity { box.origin.y += CGFloat(CaptionRenderer.measuring.evasion(of: cue, style: document.captionStyle, titles: titles, at: middle, canvasWidth: aspect.canvasWidth, canvasHeight: aspect.canvasHeight, aspect: aspect)) }
                let pixels = await filmPixels(at: middle, under: box)
                guard !Task.isCancelled else { return }
                let colors = [document.captionStyle.textColor] + (document.captionStyle.animation.decoratesWord ? Self.brightAccent(document.captionStyle) : [])
                if colors.contains(where: { FilmPalette.isLost($0, on: pixels) }) { lost.insert(.captions); darkened.insert(shot) } else { clear.insert(shot) }
            }
        }
        guard document.id == film, !Task.isCancelled else { return }
        for place in open { checkedTexts[place.element] = place.state }
        let seen = Set(open.map(\.element))
        amend { document in
            document.textsChecked = true
            for index in document.titles.indices where seen.contains(.title(document.titles[index].id)) { Self.protect(&document.titles[index].style, isLost: lost.contains(.title(document.titles[index].id))) }
            if seen.contains(.captions) {
                let shots = document.clips.map(\.id).filter { clear.contains($0) && !darkened.contains($0) }
                document.clearShots = darkened.isEmpty || shots.isEmpty ? nil : shots
            }
            if seen.contains(.captions) { Self.protect(&document.captionStyle, isLost: lost.contains(.captions)) }
        }
    }

    /// One caption of every shot, so that a single bright scene is noticed; in a long film two dozen spread over it
    private var sampleCues: [CaptionCue] {
        var seen: Set<UUID> = []
        let cues = captionCues.filter { cue in edl.source(at: (cue.start + cue.end) / 2).map { seen.insert($0.clipID).inserted } ?? false }
        guard cues.count > 24 else {
            // One long recording has a single shot, but not a single light.
            let all = captionCues
            var result: [CaptionCue] = cues
            var known = Set(cues.map(\.id))
            let room: Int = 12 - cues.count
            for step in 0..<room where !all.isEmpty {
                let cue: CaptionCue = all[step * all.count / room]
                if known.insert(cue.id).inserted { result.append(cue) }
            }
            return result
        }
        return (0..<24).map { cues[$0 * cues.count / 24] }
    }

    /// Without a label or a contour that already does the work
    private static func isBare(_ style: CaptionStyle) -> Bool { style.boxColor == nil && (style.outline ?? 0) < 0.025 }

    /// A dark accent would not gain anything from a dark patch.
    private static func brightAccent(_ style: CaptionStyle) -> [RGBAColor] { FilmPalette.luminance(style.accentColor) > 0.25 ? [style.accentColor] : [] }

    private static func protect(_ style: inout CaptionStyle, isLost: Bool) {
        if isLost { style.backing = style.backing ?? CaptionStyle.automaticBacking } else if style.backing == CaptionStyle.automaticBacking { style.backing = nil }
    }

    // MARK: Animation

    /// Plays the element from just before its start.
    func playElement(from start: Double) {
        preview.seek(to: max(0, start - 0.15))
        preview.play()
    }

    /// A new element is still invisible in its first frame; this shows it at rest.
    func showElement(startingAt start: Double, duration: Double) {
        guard !preview.isPlaying else { return }
        preview.seek(to: min(start + min(1, duration * 0.5), edl.duration))
    }
}

// MARK: - Looks

extension AppState {
    /// The shot that gets the look instead of the whole film
    var lookShot: VideoClip? {
        guard panels.looksOnShot, case .clip(let id) = selection else { return nil }
        return document.clips.first { $0.id == id }
    }

    /// What is marked among the cards
    var chosenLook: LookParameters { lookShot?.look ?? document.look }

    func choose(look: LookParameters) {
        guard let shot = lookShot else { edit { $0.look = look; $0.lookIntensity = 1 }; return }
        edit { $0.clips.update(shot.id) { ($0.look, $0.lookIntensity) = (look, nil) } }
    }

    /// The shot looks like the film again.
    func removeShotLook(_ id: UUID) { edit { $0.clips.update(id) { ($0.look, $0.lookIntensity) = (nil, nil) } } }
}

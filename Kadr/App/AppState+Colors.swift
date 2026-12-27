import Foundation

/// Colours for shapes and texts that come from the film itself.
extension AppState {
    /// Everything that changes the colours of the film.
    var filmColorsKey: String {
        let shots = document.clips.map { "\($0.mediaID)\(String(describing: $0.look))\($0.lookIntensity ?? 1)\(String(describing: $0.color))" }
        return shots.isEmpty ? "" : shots.joined() + "\(document.look)-\(document.lookIntensity)" + document.covering.map { "\($0.id)\($0.start)\($0.duration)\($0.sourceStart)\(String(describing: $0.color))" }.joined()
    }

    func loadFilmColors() async {
        let key = filmColorsKey
        guard key != loadedColorsKey else { return }
        guard !key.isEmpty else { (filmColors, loadedColorsKey) = ([], key); return }
        let (length, film) = (edl.duration, await Self.sampler(document, lut?.value))
        var pixels: [SIMD3<Float>] = []
        for part in [0.1, 0.3, 0.5, 0.7, 0.9] {
            guard !Task.isCancelled else { return }
            pixels += await Self.filmPixels(of: document, at: length * part, film)
        }
        let found = pixels
        let colors = await Task.detached(priority: .userInitiated) { FilmPalette.colors(in: found) }.value
        guard !Task.isCancelled, !colors.isEmpty else { return }
        (filmColors, loadedColorsKey) = (colors, key)
    }

    /// Gives the selected shape or text a colour from the film. Pressing again takes the next colour.
    func matchSelectionToFilm() {
        guard let selection else { return }
        Task { await match(selection) }
    }

    /// All drawings and titles get the colours of the film, in one step that can be undone.
    func matchEverything() async {
        await loadFilmColors()
        guard !filmColors.isEmpty else { message = L.Colors.none; return }
        let (film, turn) = (document.id, matchIndex)
        let all = document.overlays.filter { $0.isGraphic == true && document.media[$0.mediaID]?.kind == .image }.map { TimelineSelection.overlay($0.id) }
            + document.titles.filter { $0.plate == nil }.map { TimelineSelection.title($0.id) }
        for element in all where film == document.id {
            matchIndex = turn
            await match(element)
        }
        matchIndex = turn + 1
        say(L.Colors.matched)
    }

    /// The main colours of a drawing, also those that only appear while it moves
    func colors(of clip: OverlayClip) async -> [RGBAColor] {
        guard let item = document.media[clip.mediaID], item.kind == .image, clip.isGraphic == true else { return [] }
        if let chart = clip.chart {
            let own = ChartDrawing.colors(chart, isInk: clip.isInk == true)
            return (chart.ground == .none ? [] : [own.ground]) + [own.main, own.accent]
        }
        if let known = drawnColors[item.id] { return known }
        let url = AppFolders.media.appendingPathComponent(item.fileName)
        guard let still = try? await FrameGrabber.picture(at: url, isImage: true, time: 0, maximumSize: 220) else { return [] }
        var pictures = [still]
        if let motion = clip.object, motion.count > 3, let player = await DrawingPlayer.open(url, maximumSize: 220) {
            for part in 1...3 { if let picture = await player.frame(motion.count * part / 4) { pictures.append(picture) } }
        }
        let seen = pictures
        let found = await Task.detached(priority: .userInitiated) { ElementColors.main(of: seen.flatMap { Tinting.opaque($0.value) }) }.value
        drawnColors[item.id] = found
        return found
    }

    /// Whether skin has to keep its colour
    private func isPerson(_ clip: OverlayClip) -> Bool {
        let name = document.media[clip.mediaID]?.title
        return packs.contains { pack in pack.graphics.contains { $0.category == GraphicCategory.people.rawValue && "\($0.name) (\(pack.name))" == name } }
    }

    /// Whether words are written on it, or could be: it is a ground and not a line
    private func isCard(_ clip: OverlayClip) -> Bool {
        if let chart = clip.chart { return chart.ground != .none }
        if let words = document.words(on: clip.id) { return words.plate?.followsTint != true }
        guard let title = document.media[clip.mediaID]?.title, let text = packed(title)?.1.text else { return false }
        return text.followsTint != true
    }

    func match(_ selection: TimelineSelection) async {
        // Words on a card: the card gets the colour, and the letters what can be read on it.
        if case .title(let id) = selection, let card = document.card(below: id) { return await match(.overlay(card.id)) }
        await loadFilmColors()
        let start: Double? = switch selection {
        case .overlay(let id): document.overlays.first { $0.id == id }?.start
        case .title(let id): document.titles.first { $0.id == id }?.start
        case .captions: preview.currentTime
        default: nil
        }
        guard let start, !filmColors.isEmpty else { message = L.Colors.none; return }
        // A drawing of several colours keeps its shades; a plain shape gets one colour that stands out.
        if case .overlay(let id) = selection, let clip = document.overlays.first(where: { $0.id == id }) {
            let drawn = await colors(of: clip)
            // Glass and shades let the film through, so they fit already.
            if drawn.isEmpty, clip.isGraphic == true { say(L.Colors.transparent); return }
            // Black bars stay dark and cards stay paper; a white arrow gets a real colour below.
            let isCard = isCard(clip)
            if drawn.count > 1 || isCard || drawn.first.map({ FilmPalette.lab($0).l < 0.35 }) == true {
                let fresh = ElementColors(drawn).matching(filmColors, turn: matchIndex, keepsSkin: isPerson(clip), isCard: isCard)
                let accent = fresh.to.first.map { FilmPalette.accent(from: filmColors, on: FilmPalette.luminance($0), index: matchIndex) }
                matchIndex += 1
                edit("colors") { document in
                    document.overlays.update(id) { ($0.colors, $0.tint) = (fresh, nil) }
                    // The numbers and dots of a list are the only strong colour on the card.
                    if isCard, let accent, let words = document.words(on: id) { document.titles.update(words.id) { $0.style.accentColor = accent } }
                }
                return
            }
        }
        // What lies below the element, not the average of the whole picture
        let place = canvasElements.first { $0.selection == selection }?.box ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        let pixels = await Self.filmPixels(of: document, at: start + 0.5, await Self.sampler(document, lut?.value), under: place)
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

    // MARK: Animation

    /// Plays the element from just before its start.
    /// - Parameter seconds: the film stops again after this time; `nil` = it runs on
    func playElement(from start: Double, seconds: Double? = nil) {
        let from = max(0, start - 0.15)
        if let seconds { return preview.play(from: from, to: start + seconds, asFilmed: true) }
        preview.seek(to: from)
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

import Foundation

/// Colours for shapes and texts that come from the film itself.
extension AppState {
    /// Everything that changes the colours of the film.
    var filmColorsKey: String {
        document.clips.isEmpty ? "" : document.clips.map(\.mediaID.uuidString).joined() + "\(document.look)-\(document.lookIntensity)"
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
        let look = document.look.scaled(document.lookIntensity)
        // In the shape of the film, so a place in the frame is a place in this picture.
        let height = Int((144 / document.aspect.ratio / 2).rounded()) * 2
        let graded = await LookThumbnailer.shared.render(picture, look: look, width: 144, height: height, isLog: item.isLog == true) ?? picture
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
            } else {
                style.textColor = accent
            }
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
        await protectTexts(key: "colors")
    }

    /// Texts that would get lost on a bright or busy place get a shadow and a thin contour.
    func protectTexts(key: String) async {
        let film = document.id
        var lost: Set<UUID> = []
        for title in document.titles where Self.isBare(title.style) && title.style.animation != .behindSpeakerChapter {
            guard let box = textBox(title.cue, title.style) else { continue }
            let shift = title.transform.base
            for part in [0.2, 0.8] where !lost.contains(title.id) {
                let pixels = await filmPixels(at: title.start + title.duration * part, under: box.offsetBy(dx: CGFloat(shift.x), dy: CGFloat(shift.y)))
                var colors = [title.style.textColor]
                if let second = title.style.secondLine, second.boxColor == nil, title.text.contains(where: \.isNewline) { colors.append(second.textColor) }
                if colors.contains(where: { FilmPalette.isLost($0, on: pixels) }) { lost.insert(title.id) }
            }
        }
        var losesCaptions = false
        if document.hasWords, Self.isBare(document.captionStyle) {
            let cues = captionCues
            for part in [0.1, 0.3, 0.5, 0.7, 0.9] where !losesCaptions && !cues.isEmpty {
                let cue = cues[min(Int(Double(cues.count) * part), cues.count - 1)]
                guard let box = textBox(cue, document.captionStyle) else { continue }
                losesCaptions = FilmPalette.isLost(document.captionStyle.textColor, on: await filmPixels(at: (cue.start + cue.end) / 2, under: box))
            }
        }
        guard document.id == film, !lost.isEmpty || losesCaptions else { return }
        edit(key) { document in
            for index in document.titles.indices where lost.contains(document.titles[index].id) { Self.protect(&document.titles[index].style) }
            if losesCaptions { Self.protect(&document.captionStyle) }
        }
    }

    /// Without a label or a contour that already does the work
    private static func isBare(_ style: CaptionStyle) -> Bool { style.boxColor == nil && (style.outline ?? 0) < 0.025 }

    private static func protect(_ style: inout CaptionStyle) {
        style.outline = max(style.outline ?? 0, 0.028)
        style.shadowOpacity = max(style.shadowOpacity, 0.75)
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

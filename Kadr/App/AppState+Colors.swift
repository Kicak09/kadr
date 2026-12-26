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
        elementStop?.cancel()
        preview.seek(to: from)
        preview.play()
        guard let seconds else { return }
        elementStop = Task {
            try? await Task.sleep(for: .seconds(seconds + start - from))
            // Whoever has moved on in the meantime is not stopped.
            guard !Task.isCancelled, preview.isPlaying, abs(preview.currentTime - start - seconds) < 0.6 else { return }
            preview.pause()
        }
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

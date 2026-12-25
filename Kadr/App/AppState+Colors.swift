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
    private func filmPixels(at time: Double) async -> [SIMD3<Float>] {
        guard let position = edl.source(at: time), let item = document.media[position.mediaID],
              let picture = try? await FrameGrabber.picture(of: item, at: position.time, maximumSize: 240) else { return [] }
        let look = document.look.scaled(document.lookIntensity)
        let graded = await LookThumbnailer.shared.render(picture, look: look, width: 144, height: 96) ?? picture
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
        let pixels = await filmPixels(at: start + 0.5)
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
        edit { document in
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

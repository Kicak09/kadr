import Foundation

/// Changes of the picture for a while, frozen and saved frames.
extension AppState {
    /// Starts at the playhead and is chosen at once, so that it can be set and moved.
    func addEffect(_ kind: FilmEffect.Kind, area: FilmEffect.Area? = nil, sparesPerson: Bool = false) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        var effect = FilmEffect(kind, area: area)
        effect.sparesPerson = sparesPerson
        let start = min(preview.currentTime, max(0, edl.duration - 1))
        let clip = effect.clip(start: start, duration: min(3, max(edl.duration - start, 0.5)))
        edit { $0.overlays.append(clip) }
        selection = .overlay(clip.id)
        // The first moments show nothing yet.
        showElement(startingAt: clip.start, duration: clip.duration)
    }

    /// The film is blurred as long as the title stands, also when the title is moved or made longer.
    func blurBelow(_ title: UUID) {
        guard let words = document.titles.first(where: { $0.id == title }) else { return }
        if let known = document.effect(for: title) {
            edit { $0.overlays.removeAll { $0.id == known.id } }
            return
        }
        var effect = FilmEffect(.blur)
        effect.title = title
        let start = max(0, words.start - FilmEffect.lead)
        let clip = effect.clip(start: start, duration: words.start + words.duration - start)
        edit { $0.overlays.append(clip) }
        showElement(startingAt: words.start, duration: words.duration)
    }

    func setEffect(_ id: UUID, _ key: String, _ change: (inout FilmEffect) -> Void) {
        edit("effect-\(id)-\(key)") { document in
            document.overlays.update(id) { clip in
                guard var effect = clip.effect else { return }
                let before = effect.area
                change(&effect)
                clip.effect = effect
                guard before != effect.area else { return }
                clip.layout = effect.area == .whole ? .fullscreen : .framed
                if before == .whole { clip.frame.scale = 0.45 }
            }
        }
    }

    // MARK: One picture

    /// The picture stands still while the sound goes on. It is an insert, so it can be made longer, moved and removed like one.
    func freezeFrame() {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        preview.pause()
        let (time, film, table) = (min(preview.currentTime, max(0, edl.duration - 0.6)), document, lut?.value)
        run(L.Effects.freeze) { _ in
            let picture = try await FilmSampler.still(film, lut: table, at: time, withWords: false, withEffects: false)
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(L.Effects.freeze) \(UUID().uuidString.prefix(4)).png")
            defer { try? FileManager.default.removeItem(at: file) }
            try FilmSampler.write(picture.value, to: file)
            var item = try MediaImporter.loadPicture(file)
            item.title = L.Effects.freeze
            // A still belongs to whoever owns the shot.
            item.source = film.edl.source(at: time).flatMap { film.media[$0.mediaID]?.source } ?? SourceCredit(isOwn: true)
            guard self.document.id == film.id else { return }
            var clip = OverlayClip(mediaID: item.id, start: time, duration: min(2, max(self.edl.duration - time, 0.5)))
            clip.layout = .fullscreen
            clip.animation = .off
            clip.isGraphic = false
            // Below everything that already stands there
            clip.level = min(0, self.document.overlays.compactMap(\.level).min() ?? 0) - 1
            let frozen = clip
            self.edit { document in
                document.media[item.id] = item
                document.overlays.append(frozen)
            }
            self.selection = .overlay(frozen.id)
            self.say(L.Effects.frozen)
        }
    }

    /// - Parameter withWords: with titles, captions and drawings
    func saveFrame(withWords: Bool) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        preview.pause()
        let (time, film, table) = (preview.currentTime, document, lut?.value)
        run(L.Effects.saveFrame) { _ in
            let picture = try await FilmSampler.still(film, lut: table, at: time, withWords: withWords)
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: file) }
            try FilmSampler.write(picture.value, to: file)
            if let problem = await PhotoSaver.store(file, isPicture: true) { self.message = problem } else { self.say(L.Effects.saved) }
        }
    }

    // MARK: Volume

    func addVolumeChange(to id: UUID, gain: Double) {
        guard let clip = document.audioClips.first(where: { $0.id == id }) else { return }
        let end = clip.duration.map { clip.start + $0 } ?? edl.duration
        let start = min(max(preview.currentTime, clip.start), max(clip.start, end - 1))
        edit { document in
            document.audioClips.update(id) { $0.changes = ($0.changes ?? []) + [VolumeChange(start: start - clip.start, duration: min(3, max(end - start, 0.5)), gain: gain)]; $0.isAutomatic = false }
        }
    }
}

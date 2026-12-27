import Foundation

/// Own numbers in the drawings that show some.
extension AppState {
    /// One change of a chart is one step back.
    func editChart(_ id: UUID, key: String? = nil, _ change: (inout ChartSpec) -> Void) {
        let end = edl.duration
        edit(key.map { "\(id)-chart-\($0)" }) { Self.change(&$0, id, until: end, change) }
        showGrown(id)
    }

    /// Everything typed into one field is one step back, however long it takes.
    func typeChart(_ id: UUID, _ gesture: inout EditGesture, _ change: (inout ChartSpec) -> Void) {
        let end = edl.duration
        edit(&gesture) { Self.change(&$0, id, until: end, change) }
        showGrown(id)
    }

    private static func change(_ film: inout ProjectDocument, _ id: UUID, until end: Double, _ change: (inout ChartSpec) -> Void) {
        film.overlays.update(id) { clip in
            guard let old = clip.chart else { return }
            var new = old
            change(&new)
            new.clean()
            clip.chart = new
            // A card of another colour is another drawing.
            if new.ground != old.ground { clip.colors = nil }
            // Values that come one after the other need time, and the last one has to be read.
            let needed = (clip.live?.length ?? 0) + 1.5
            if new.growth > old.growth, clip.duration < needed { clip.duration = max(clip.duration, min(needed, end - clip.start)) }
        }
    }

    /// While numbers are being typed they are seen as they will stand in the end.
    private func showGrown(_ id: UUID) {
        guard !preview.isPlaying, let clip = document.overlays.first(where: { $0.id == id }), let live = clip.live else { return }
        let rest = clip.start + min(live.length + 0.05, clip.duration * 0.88)
        if preview.currentTime < rest || preview.currentTime >= clip.end { preview.seek(to: rest) }
    }

    func playChart(_ id: UUID) {
        guard let clip = document.overlays.first(where: { $0.id == id }), let live = clip.live else { return }
        playElement(from: clip.start, seconds: min(clip.duration, live.length + 1))
    }

    /// The picture file says how wide and how high a chart is, so another shape is another file.
    func shapeChart(_ id: UUID, _ shape: ChartSpec.Shape) {
        guard let chart = document.overlays.first(where: { $0.id == id })?.chart else { return }
        redraw(id, as: chart, size: chart.kind.size(shape))
    }

    /// The same numbers in another kind of chart
    func turnChart(_ id: UUID, into kind: ChartSpec.Kind) {
        guard let clip = document.overlays.first(where: { $0.id == id }), let chart = clip.chart, chart.kind != kind, let item = document.media[clip.mediaID] else { return }
        let new = chart.turned(into: kind)
        let shape = ChartSpec.Shape(ratio: item.width / max(item.height, 1))
        if kind.size(shape) == chart.kind.size(shape) { editChart(id) { $0 = new } } else { redraw(id, as: new, size: kind.size(shape)) }
    }

    private func redraw(_ id: UUID, as chart: ChartSpec, size: (width: Int, height: Int)) {
        guard var clip = document.overlays.first(where: { $0.id == id }), let old = clip.chart, let known = document.media[clip.mediaID] else { return }
        clip.chart = chart
        guard let live = clip.live else { return }
        let growth = chart.kind.usualWidth / old.kind.usualWidth
        let url = AppFolders.media.appendingPathComponent("chart-\(UUID().uuidString.lowercased()).png")
        // Of several quick choices only the last one counts.
        chartTask?.cancel()
        chartTask = Task {
            do {
                try await Self.draw(live, size, to: url)
                // Changed or deleted meanwhile
                guard !Task.isCancelled, document.overlays.first(where: { $0.id == id })?.chart == old else {
                    try? FileManager.default.removeItem(at: url)
                    return
                }
                let item = MediaItem(kind: .image, fileName: url.lastPathComponent, title: known.title, width: Double(size.width), height: Double(size.height))
                let end = edl.duration
                edit { film in
                    film.media[item.id] = item
                    film.overlays.update(id) { clip in
                        (clip.mediaID, clip.crop) = (item.id, nil)
                        clip.frame.scale = min(max(clip.frame.scale * growth, 0.05), max(0.95, clip.frame.scale))
                    }
                    Self.change(&film, id, until: end) { $0 = chart }
                    film.dropReplaced(known.id)
                }
                showGrown(id)
            } catch { message = error.localizedDescription }
        }
    }

    /// Away from the main thread: a large picture takes as long as several frames of the film.
    private nonisolated static func draw(_ live: LiveDrawing, _ size: (width: Int, height: Int), to url: URL) async throws {
        guard let picture = live.image(live.rest, width: size.width, height: size.height) else { throw KadrError.cannotReadFrames }
        try FilmSampler.write(picture, to: url)
    }
}

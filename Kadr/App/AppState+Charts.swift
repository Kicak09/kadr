import Foundation
import ImageIO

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
        guard let clip = document.overlays.first(where: { $0.id == id }), let live = clip.live, let old = document.media[clip.mediaID] else { return }
        do {
            let url = AppFolders.media.appendingPathComponent("chart-\(UUID().uuidString.lowercased()).png")
            guard let picture = live.image(live.rest, width: shape.size.width, height: shape.size.height),
                  let target = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { throw KadrError.cannotReadFrames }
            CGImageDestinationAddImage(target, picture, nil)
            guard CGImageDestinationFinalize(target) else { throw KadrError.cannotReadFrames }
            let item = MediaItem(kind: .image, fileName: url.lastPathComponent, title: old.title, width: Double(shape.size.width), height: Double(shape.size.height))
            edit { film in
                film.media[item.id] = item
                film.overlays.update(id) { ($0.mediaID, $0.crop) = (item.id, nil) }
            }
        } catch { message = error.localizedDescription }
    }
}

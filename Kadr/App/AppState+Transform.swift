import CoreGraphics
import Foundation

/// Placement, keyframes and speed of the selected element.
extension AppState {
    /// `nil` for sounds and without a selection.
    var selectedTransform: TransformTrack? {
        switch placedSelection {
        case .clip(let id): document.clips.first { $0.id == id }?.transform
        case .overlay(let id): document.overlays.first { $0.id == id }?.transform
        case .title(let id): document.titles.first { $0.id == id }?.transform
        case .captions: TransformTrack(base: document.captionTransform ?? .identity)
        case .audio, nil: nil
        }
    }

    /// The playhead in the time of the element's keys, kept inside of the element.
    var transformTime: Double {
        let now = preview.currentTime
        switch selection {
        case .clip(let id):
            guard let clip = document.clips.first(where: { $0.id == id }) else { return 0 }
            let pieces = edl.segments.filter { $0.clipID == id }
            guard let first = pieces.first, let last = pieces.last else { return clip.sourceStart }
            if now <= first.start { return first.sourceStart }
            if now >= last.end { return last.sourceEnd }
            // During a transition the next clip is already on top; the selected one still counts.
            let piece = pieces.last { $0.start <= now } ?? first
            return min(piece.map.source(at: now - piece.start), piece.sourceEnd)
        case .overlay(let id):
            return document.overlays.first { $0.id == id }.map { min(max(now - $0.start, 0), $0.duration) } ?? 0
        case .title(let id):
            return document.titles.first { $0.id == id }.map { min(max(now - $0.start, 0), $0.duration) } ?? 0
        case .audio, .captions, nil: return 0
        }
    }

    func editTransform(_ key: String? = nil, _ change: (inout TransformTrack) -> Void) {
        guard let selection = placedSelection else { return }
        edit(key) { document in
            switch selection {
            case .clip(let id): document.clips.update(id) { change(&$0.transform) }
            case .overlay(let id): document.overlays.update(id) { change(&$0.transform) }
            case .title(let id): document.titles.update(id) { change(&$0.transform) }
            case .captions:
                var track = TransformTrack(base: document.captionTransform ?? .identity)
                change(&track)
                document.captionTransform = track.base == .identity ? nil : track.base
            case .audio: break
            }
        }
    }

    /// Changes the placement at the playhead: the resting one, or the keyframe there.
    func placeSelection(_ key: String, _ change: (inout FrameTransform) -> Void) {
        let time = transformTime
        editTransform(key) { $0.change(at: time, change) }
    }

    func applyCameraMove(_ move: CameraMove) {
        let range: TimeSpan? = switch selection {
        case .clip(let id): document.clips.first { $0.id == id }?.sourceRange
        case .overlay(let id): document.overlays.first { $0.id == id }.map { TimeSpan(start: 0, end: $0.duration) }
        case .title(let id): document.titles.first { $0.id == id }.map { TimeSpan(start: 0, end: $0.duration) }
        case .audio, .captions, nil: nil
        }
        guard let range else { return }
        editTransform { $0 = move.track(from: range.start, to: range.end) }
    }

    /// Moves the playhead to the next or previous keyframe.
    func seekToKey(forward: Bool) {
        guard let track = selectedTransform else { return }
        let now = preview.currentTime
        let times = keyTimes(of: track).sorted()
        let target = forward ? times.first { $0 > now + 0.02 } : times.last { $0 < now - 0.02 }
        if let target { preview.seek(to: target) }
    }

    private func keyTimes(of track: TransformTrack) -> [Double] {
        switch selection {
        case .clip(let id):
            guard let mediaID = document.clips.first(where: { $0.id == id })?.mediaID else { return [] }
            return track.keys.compactMap { edl.timelineTime(of: SourcePosition(mediaID: mediaID, clipID: id, time: $0.time)) }
        case .overlay(let id): return track.keys.map { $0.time + (document.overlays.first { $0.id == id }?.start ?? 0) }
        case .title(let id): return track.keys.map { $0.time + (document.titles.first { $0.id == id }?.start ?? 0) }
        case .audio, .captions, nil: return []
        }
    }

    // MARK: Speed

    func setSpeed(_ speed: ClipSpeed, of id: UUID) {
        edit("speed-\(id)") { document in
            document.editTimeline { $0.clips.update(id) { $0.speed = speed } }
        }
    }

    /// An insert keeps showing the same material, so it gets shorter or longer.
    func setOverlaySpeed(_ rate: Double, of id: UUID) {
        edit("speed-\(id)") { document in
            document.overlays.update(id) { clip in
                clip.duration = max(0.15, clip.duration * clip.speed.rate / rate)
                clip.speed.rate = rate
            }
        }
    }
}

// MARK: - Coloured screen

extension AppState {
    /// Reads the colour of the screen from the border of the frame under the playhead.
    func detectScreenColor(of mediaID: UUID, completion: @escaping @MainActor (RGBAColor) -> Void) {
        guard let item = document.media[mediaID] else { return }
        let position = edl.source(at: preview.currentTime)
        let time = position?.mediaID == mediaID ? position?.time ?? 0 : 0
        Task {
            let picture = try? await FrameGrabber.picture(of: item, at: time, maximumSize: 160)
            let border = picture.map { Self.border(of: $0.value) } ?? []
            if let color = ScreenColor.detect(border: border) { completion(color) } else { message = L.Cutout.notDetected }
        }
    }

    private static func border(of image: CGImage) -> [SIMD3<Float>] {
        let side = 48
        var data = [UInt8](repeating: 0, count: side * side * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }
        data.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return (0..<side * side).compactMap { index in
            // The top and both sides: the speaker usually covers the bottom.
            let (x, y) = (index % side, index / side)
            guard y < 6 || x < 5 || x >= side - 5 else { return nil }
            return SIMD3(Float(data[index * 4]), Float(data[index * 4 + 1]), Float(data[index * 4 + 2])) / 255
        }
    }
}

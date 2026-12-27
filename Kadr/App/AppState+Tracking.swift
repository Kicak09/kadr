import CoreGraphics
import Foundation

/// Following objects and steadying shaky shots.
extension AppState {
    enum TrackingGoal: Equatable {
        /// Title or insert sticks to the object
        case attach(followsSize: Bool)
        /// The crop of the main film keeps the object in the middle
        case reframe
    }

    /// Starts choosing the object in the preview.
    func chooseObject(for goal: TrackingGoal) {
        guard currentVideo != nil else { message = L.Errors.emptyTimeline; return }
        preview.pause()
        tracking = goal
    }

    /// - Parameter box: canvas position 0...1, y down
    func track(_ box: CGRect) {
        guard let goal = tracking else { return }
        tracking = nil
        let now = preview.currentTime
        guard let piece = edl.segments.last(where: { $0.start <= now + 0.001 }), let item = document.media[piece.mediaID],
              let clip = document.clips.first(where: { $0.id == piece.clipID }) else { return }
        let selected = selection
        let aspect = document.aspect.ratio
        let motion = MotionEvaluator(settings: document.motion)
        let url = AppFolders.media.appendingPathComponent(item.fileName)
        run(L.Jobs.tracking) { report in
            let entry = try await MediaAssetCache.shared.entry(for: url)
            var geometry = entry.geometry
            geometry.crop = clip.crop
            geometry.isMirrored = clip.isMirrored == true
            let segment = RenderSnapshot.Segment(timeline: piece, trackID: 0, geometry: geometry, fitsWholeFrame: clip.fitsWholeFrame, reframePath: clip.crop == nil ? item.reframePath : [],
                                                 transform: clip.transform, stabilizer: StabilizerCache.shared.path(for: clip.stabilization))
            let time = piece.map.source(at: max(0, now - piece.start))
            let texture = segment.placement(at: now, aspect: aspect, motion: motion).texture
            let area = Self.bounds(of: box, texture).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard area.width > 0.01, area.height > 0.01 else { self.message = L.Tracking.outside; return }

            var range = goal == .reframe ? clip.sourceRange : TimeSpan(start: piece.sourceStart, end: piece.sourceEnd)
            if case .attach = goal, let element = self.span(of: selected) {
                // Only while the element is visible.
                let first = piece.map.source(at: max(0, element.start - piece.start))
                let last = piece.map.source(at: min(piece.duration, element.end - piece.start))
                range = TimeSpan(start: max(range.start, first), end: min(range.end, last))
            }
            range = TimeSpan(start: max(range.start, time - 75), end: min(range.end, time + 75))
            guard range.duration > 0.2, time >= range.start - 0.05, time <= range.end + 0.05 else { self.message = L.Tracking.notVisible; return }
            let found = try await ObjectTracker.track(area, at: time, in: url, range: range) { report($0, "") }
            guard found.count > 3 else { self.message = L.Tracking.lost; return }

            switch goal {
            case .reframe:
                let keys = found.map { step -> ReframeKey in
                    let point = entry.geometry.displayedPoint(texture: (step.box.midX, step.box.midY))
                    return ReframeKey(time: step.time, x: point.x, y: point.y)
                }
                let calm = AutoReframer.smoothed(keys, deadZone: 0.03)
                self.edit { document in
                    document.clips.update(clip.id) { $0.crop = nil }
                    let rest = document.media[item.id]?.reframePath.filter { $0.time < calm[0].time - 0.05 || $0.time > calm[calm.count - 1].time + 0.05 } ?? []
                    document.media[item.id]?.reframePath = (rest + calm).sorted { $0.time < $1.time }
                }
            case .attach(let followsSize):
                let points = found.compactMap { step -> TrackedPoint? in
                    let local = piece.map.time(ofSource: step.time)
                    let canvas = segment.placement(at: piece.start + local, aspect: aspect, motion: motion).texture.inverse
                    let place = Self.bounds(of: step.box, canvas)
                    return TrackedPoint(time: piece.start + local, x: place.midX, y: place.midY, size: (place.width * place.height).squareRoot())
                }
                guard let element = self.span(of: selected), let track = self.transform(of: selected) else { return }
                let follow = ObjectPath.track(following: ObjectPath.smoothed(points), anchor: now, base: track.value(at: now - element.start), start: element.start, followsSize: followsSize)
                self.selection = selected
                self.editTransform { $0 = follow }
            }
            // Honest about an object that left the picture.
            let covered = found[found.count - 1].time - found[0].time
            self.say(covered < range.duration - 0.5 ? L.Tracking.partly(covered) : L.Tracking.done, undoes: true)
        }
    }

    /// Surrounding box of a mapped box.
    private static func bounds(of box: CGRect, _ map: Affine2D) -> CGRect {
        let corners = [(box.minX, box.minY), (box.maxX, box.minY), (box.minX, box.maxY), (box.maxX, box.maxY)].map { map.apply(Double($0.0), Double($0.1)) }
        let (xs, ys) = (corners.map(\.x), corners.map(\.y))
        guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { return .zero }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    private func span(of selection: TimelineSelection?) -> TimeSpan? {
        switch selection {
        case .overlay(let id): document.overlays.first { $0.id == id }.map { TimeSpan(start: $0.start, end: $0.end) }
        case .title(let id): document.titles.first { $0.id == id }.map { TimeSpan(start: $0.start, end: $0.start + $0.duration) }
        case .clip, .audio, .captions, nil: nil
        }
    }

    private func transform(of selection: TimelineSelection?) -> TransformTrack? {
        switch selection {
        case .overlay(let id): document.overlays.first { $0.id == id }?.transform
        case .title(let id): document.titles.first { $0.id == id }?.transform
        case .clip, .audio, .captions, nil: nil
        }
    }

    // MARK: Stabilization

    /// Measures the camera once; the strength can be changed freely afterwards.
    func stabilize(_ id: UUID, isOn: Bool) {
        guard let clip = document.clips.first(where: { $0.id == id }), let item = document.media[clip.mediaID] else { return }
        let range = clip.sourceRange
        if !isOn || clip.stabilization.motion.map({ $0.range.start <= range.start + 0.1 && $0.range.end >= min(range.end, item.duration) - 0.15 }) ?? false {
            edit { $0.clips.update(id) { $0.stabilization.isOn = isOn } }
            return
        }
        run(L.Jobs.stabilizing) { report in
            let url = AppFolders.media.appendingPathComponent(item.fileName)
            let motion = try await Task.detached(priority: .userInitiated) { try await CameraMotionAnalyzer.analyze(url, range: range) { report($0, "") } }.value
            self.edit { $0.clips.update(id) { $0.stabilization.motion = motion; $0.stabilization.isOn = true } }
        }
    }
}

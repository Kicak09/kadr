import Foundation

/// Tracks that are left out of the film for now, and tracks nothing can move
struct LaneStates: Codable, Sendable, Equatable {
    /// Codes of the tracks as they stand on the timeline: "T1", "A3"
    var off: Set<String> = []
    var locked: Set<String> = []

    var isUsual: Bool { off.isEmpty && locked.isEmpty }
}

/// A second camera that ran at the same time: its time = time of the main recording + offset
struct CameraLink: Codable, Sendable, Equatable {
    var main: UUID
    var offset: Double
    /// Seconds by which its clock gains, per second
    var drift: Double?

    func time(at main: Double) -> Double { main + offset + (drift ?? 0) * main }
}

extension ProjectDocument {
    // MARK: Several elements at once

    /// Moves elements as one block; the first one stops at the beginning of the film.
    mutating func shift(_ ids: Set<UUID>, by seconds: Double) {
        let ids = withPartners(ids)
        let set = elements(ids)
        guard !set.isEmpty else { return }
        let way = max(seconds, -set.start)
        for index in overlays.indices where ids.contains(overlays[index].id) { overlays[index].start += way }
        for index in titles.indices where ids.contains(titles[index].id) { titles[index].start += way }
        for index in audioClips.indices where ids.contains(audioClips[index].id) {
            audioClips[index].start += way
            audioClips[index].isAutomatic = false
        }
    }

    mutating func remove(_ ids: Set<UUID>) {
        let ids = withPartners(ids)
        // Before the shots go: otherwise these would wait for the return of their scene.
        overlays.removeAll { ids.contains($0.id) }
        titles.removeAll { ids.contains($0.id) }
        audioClips.removeAll { ids.contains($0.id) }
        if var list = parked {
            list.removeAll { $0.id.map(ids.contains) ?? false }
            parked = list.isEmpty ? nil : list
        }
        if clips.contains(where: { ids.contains($0.id) }) { editTimeline { $0.clips.removeAll { ids.contains($0.id) } } }
    }

    /// Inserts, texts and sounds that begin at a moment or later
    func elements(from time: Double) -> Set<UUID> {
        Set(overlays.filter { $0.start >= time - 0.01 }.map(\.id) + titles.filter { $0.start >= time - 0.01 }.map(\.id)
            + audioClips.filter { $0.start >= time - 0.01 && !$0.isAutomatic }.map(\.id))
    }

    // MARK: Tracks

    func isOff(_ lane: String) -> Bool { lanes?.off.contains(lane) == true }
    func isLocked(_ lane: String) -> Bool { lanes?.locked.contains(lane) == true }

    mutating func setLane(_ lane: String, isOff: Bool? = nil, isLocked: Bool? = nil) {
        var states = lanes ?? LaneStates()
        if let isOff { if isOff { states.off.insert(lane) } else { states.off.remove(lane) } }
        if let isLocked { if isLocked { states.locked.insert(lane) } else { states.locked.remove(lane) } }
        lanes = states.isUsual ? nil : states
    }

    /// The film without the tracks that are switched off: this is what is seen, heard and exported.
    var shown: ProjectDocument {
        guard let off = lanes?.off, !off.isEmpty else { return self }
        var film = self
        if off.contains("V2") {
            let hidden = Set(film.overlays.filter { $0.effect == nil }.map(\.id))
            film.overlays.removeAll { hidden.contains($0.id) }
            film.titles.removeAll { $0.plate.map { hidden.contains($0.overlay) } ?? false }
        }
        if off.contains("FX") { film.overlays.removeAll { $0.effect != nil } }
        if off.contains("T1") { film.titles = [] }
        if off.contains("T2") { film.captionsVisible = false }
        if off.contains("A1") {
            for index in film.clips.indices { film.clips[index].volume = 0 }
            for index in film.overlays.indices { film.overlays[index].volume = 0 }
        }
        let codes: [AudioLane: String] = [.narration: "A2", .music: "A3", .ambient: "A4", .sfx: "A5"]
        film.audioClips.removeAll { off.contains(codes[$0.lane] ?? "") }
        return film
    }

    // MARK: Cameras

    /// The other cameras of the shot at a moment
    func cameras(at time: Double, edl: EditDecisionList) -> [MediaItem] {
        // Asked again whenever the playhead moves; most films have one camera.
        guard media.values.contains(where: { $0.camera != nil }), let shot = edl.segments.last(where: { $0.start <= time + 0.001 }) else { return [] }
        return media.values.filter { $0.camera?.main == shot.mediaID && !$0.fileName.isEmpty }.sorted { $0.title < $1.title }
    }

    /// `nil` = the main camera
    func cameraShown(at time: Double) -> UUID? {
        overlays.first { $0.isAngle == true && $0.start <= time + 0.001 && $0.end > time + 0.001 }?.mediaID
    }

    /// From a moment on, until the next change, the film shows another camera. The sound stays that of the main one.
    /// - Parameter id: recording of the camera, `nil` = the main one
    mutating func showCamera(_ id: UUID?, from moment: Double) {
        let edl = edl
        let angles = overlays.filter { $0.isAngle == true }
        // A switch right behind another one replaces it.
        let time = angles.flatMap { [$0.start, $0.end] }.filter { $0 <= moment && $0 > moment - 0.15 }.max() ?? moment
        let current = cameraShown(at: time)
        guard current != id else { return }
        let until = angles.flatMap { [$0.start, $0.end] }.filter { $0 > time + 0.05 }.sorted().first { cameraShown(at: $0) != current } ?? edl.duration
        var kept: [OverlayClip] = []
        for clip in overlays {
            guard clip.isAngle == true, clip.end > time + 0.001, clip.start < until - 0.001 else { kept.append(clip); continue }
            if clip.start < time - 0.02 {
                var head = clip
                head.duration = time - clip.start
                kept.append(head)
            }
            if clip.end > until + 0.02 {
                var tail = clip
                tail.id = clip.start < time - 0.02 ? UUID() : clip.id
                tail.sourceStart += (until - clip.start) * clip.speed.rate
                (tail.start, tail.duration) = (until, clip.end - until)
                kept.append(tail)
            }
        }
        overlays = kept
        guard let id, let item = media[id], let link = item.camera else { return }
        for (index, segment) in edl.segments.enumerated() where segment.mediaID == link.main {
            let next = edl.segments.dropFirst(index + 1).first
            // Under a transition the pictures of both shots overlap: the change lies in its middle.
            var from = max(time, segment.start + segment.transition.duration / 2 * (segment.isClipStart && index > 0 && segment.transition.kind != .cut ? 1 : 0))
            var to = min(until, segment.end, next.map { $0.start + ($0.isClipStart && $0.transition.kind != .cut ? $0.transition.duration / 2 : 0) } ?? .infinity)
            guard to > from + 0.03 else { continue }
            let (first, last) = (link.time(at: segment.map.source(at: from - segment.start)), link.time(at: segment.map.source(at: to - segment.start)))
            let rate = (last - first) / (to - from)
            guard rate > 0.01 else { continue }
            // Where this camera was not running, the main one stays.
            let start = max(first, 0)
            let end = min(last, item.duration)
            guard end > start + 0.03 * rate else { continue }
            (from, to) = (from + (start - first) / rate, to - (last - end) / rate)
            var clip = OverlayClip(mediaID: id, start: from, duration: to - from, sourceStart: start, layout: .fullscreen)
            if abs(rate - 1) > 0.002 { clip.speed.rate = rate }
            clip.animation = .off
            clip.isAngle = true
            clip.level = -1
            overlays.append(clip)
        }
    }
}

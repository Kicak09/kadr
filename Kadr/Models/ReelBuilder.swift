import Foundation

extension ProjectDocument {
    /// A new vertical project with one part of a recording and the style of this one.
    func reel(from highlight: Highlight, of item: MediaItem, name: String) -> ProjectDocument {
        var reel = self
        reel.id = UUID()
        reel.name = name
        reel.createdAt = Date()
        reel.modifiedAt = Date()
        reel.aspect = .reels
        reel.media = [item.id: item]
        // A breath before the first word and after the last one.
        // The shot it comes from brings its colour, volume and speed along; frame and movement were made for another format.
        let shots = clips.filter { $0.mediaID == item.id }
        let wanted = TimeSpan(start: max(0, highlight.span.start - 0.12), end: min(item.duration, highlight.span.end + 0.3))
        // Sections that were deleted from the film stay out of the short as well.
        let parts = wanted.subtracting(unusedSpans(of: item.id)).filter { $0.duration > 0.1 }
        reel.clips = (parts.isEmpty ? [wanted] : parts).map { part in
            var clip = shots.first { part.start >= $0.sourceStart - 0.01 && part.start < $0.sourceEnd } ?? VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: item.duration)
            (clip.id, clip.crop, clip.transform, clip.transition, clip.audioOffset) = (UUID(), nil, TransformTrack(), ClipTransition(), 0)
            (clip.sourceStart, clip.sourceEnd) = (part.start, part.end)
            if !clip.speed.curve.isEmpty { clip.speed = ClipSpeed() }
            return clip
        }
        for picture in reel.clips.compactMap(\.backdrop.pictureID) { reel.media[picture] = media[picture] }
        // Photos and films over the sentences that go along stay over them.
        let (old, new) = (edl, reel.edl)
        func place(_ time: Double) -> Double? {
            guard let from = old.source(at: time), from.mediaID == item.id, let clip = reel.clips.first(where: { from.time >= $0.sourceStart - 0.01 && from.time < $0.sourceEnd }) else { return nil }
            return new.timelineTime(of: SourcePosition(mediaID: item.id, clipID: clip.id, time: from.time))
        }
        reel.overlays = overlays.filter { $0.isInsert && $0.needsFilm != true && $0.fillsFilm != true }.compactMap { insert in
            let last = min(insert.end, old.duration) - 0.02
            guard media[insert.mediaID] != nil, let start = place(insert.start), let end = place(last), end - start > 0.4, abs(end - start - (last - insert.start)) < 0.3 else { return nil }
            var copy = insert
            (copy.id, copy.start, copy.duration, copy.isFromTemplate, copy.templatePlace) = (UUID(), start, end - start + 0.02, nil, nil)
            copy.transform = TransformTrack()
            reel.media[insert.mediaID] = media[insert.mediaID]
            return copy
        }
        // A progress bar or the own sign over the whole film belongs to the short as well.
        reel.overlays += overlays.filter { $0.fillsFilm == true && $0.needsFilm != true && media[$0.mediaID] != nil }.map { graphic in
            var copy = graphic
            (copy.id, copy.start, copy.duration, copy.isFromTemplate, copy.templatePlace) = (UUID(), 0, new.duration, nil, nil)
            reel.media[graphic.mediaID] = media[graphic.mediaID]
            if let item = media[graphic.mediaID] { copy.keepClear(of: reel.aspect, item) }
            return copy
        }
        for index in reel.clips.indices { reel.clips[index].templatePlace = nil }
        (reel.templateID, reel.templateCopy) = (nil, nil)
        (reel.textsChecked, reel.shadeTries, reel.shadeColor) = (nil, nil, nil)
        reel.titles = []
        reel.markers = []
        (reel.parked, reel.displaced) = (nil, nil)
        reel.captionsVisible = true
        // One music and one ambience go along. A commentary was spoken for another place.
        let bed = [AudioLane.music, .ambient].compactMap { lane in reel.audioClips.first { $0.lane == lane } }
        reel.audioClips = bed
        for index in reel.audioClips.indices {
            reel.audioClips[index].sourceStart = reel.audioClips[index].loopStart ?? reel.audioClips[index].sourceStart
            reel.audioClips[index].start = 0
            reel.audioClips[index].duration = nil
        }
        for index in reel.slots.indices { reel.slots[index].mediaID = nil }
        return reel
    }
}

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
        reel.overlays = []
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

import Foundation

/// The part of a film that needs new tracks or a new sound mix. Everything else the preview shows by describing the same tracks anew,
/// so a value that is left out here must reach the film through `CompositionBuilder.snapshot`.
struct PreviewStructure: Equatable {
    private var clips: [VideoClip]
    private var media: [UUID: MediaItem]
    /// Follows from the words, which are left out
    private var voices: Set<UUID>
    private var overlays: [OverlayClip]
    private var audio: [AudioClip]
    private var voice: VoiceSettings
    private var ducking: DuckingSettings
    private var ends: FilmEnds?
    private var off: Set<String>?
    private var usesHandles: Bool

    init(_ film: ProjectDocument) {
        clips = film.clips.map { clip in
            var clip = clip
            (clip.transform, clip.fitsWholeFrame, clip.crop, clip.isMirrored, clip.templatePlace) = (TransformTrack(), false, nil, nil, nil)
            (clip.cutout, clip.backdrop, clip.stabilization) = (Cutout(), Backdrop(), Stabilization())
            (clip.color, clip.look, clip.lookIntensity) = (nil, nil, nil)
            return clip
        }
        media = film.media.mapValues { item in
            var item = item
            item.pauseCuts = item.effectiveCuts
            (item.joinCuts, item.keptSilences, item.keptPauses) = (nil, nil, nil)
            (item.transcript, item.title, item.source) = ([], "", nil)
            return item
        }
        voices = Set(film.media.values.filter(\.isVoice).map(\.id))
        overlays = film.overlays.map { clip in
            var clip = clip
            (clip.layout, clip.frame, clip.transform) = (.framed, OverlayFrameStyle(), TransformTrack())
            (clip.crop, clip.isMirrored, clip.cutout) = (nil, nil, Cutout())
            (clip.color, clip.tint, clip.colors, clip.chart) = (nil, nil, nil, nil)
            clip.writing = nil
            clip.effect = clip.effect.map { FilmEffect($0.kind) }
            return clip
        }
        audio = film.audioClips.map(\.withoutID)
        (voice, ducking, ends, off, usesHandles) = (film.voice, film.ducking, film.ends, film.lanes?.off, film.usesHandles == true)
    }
}

extension AudioClip {
    /// For comparing: a planned sound is the same one when it is made again.
    var withoutID: AudioClip {
        var clip = self
        clip.id = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        (clip.transcript, clip.source) = (nil, nil)
        return clip
    }
}

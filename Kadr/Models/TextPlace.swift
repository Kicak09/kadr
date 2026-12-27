import Foundation

/// A text without a contour or a label, with everything that decides whether it can be read.
/// As long as it is equal, nobody has to look at the picture below it again.
struct TextPlace: Sendable {
    /// `nil` = the captions
    var title: UUID?
    var state: State

    struct State: Equatable, Sendable {
        fileprivate var scene: Scene
        fileprivate var texts: [Text]
        fileprivate var words = 0
    }

    fileprivate struct Text: Equatable, Sendable {
        var text: String
        var style: CaptionStyle
        var place: FrameTransform?
        var start = 0.0
        var duration = 0.0
    }

    /// The picture of the whole film, once for all its texts
    fileprivate final class Scene: Equatable, Sendable {
        let look: LookParameters
        let lookIntensity: Double
        let aspect: AspectPreset
        let shots: [VideoClip]
        let reframing: [UUID: Int]
        let inserts: [OverlayClip]

        init(_ film: ProjectDocument) {
            (look, lookIntensity, aspect) = (film.look, film.lookIntensity, film.aspect)
            // What is only heard does not change the picture.
            shots = film.clips.map { clip in
                var clip = clip
                (clip.transition, clip.audioOffset, clip.volume, clip.speed, clip.stabilization, clip.templatePlace) = (ClipTransition(), 0, 1, ClipSpeed(), Stabilization(), nil)
                return clip
            }
            reframing = film.media.mapValues(\.reframePath.count)
            inserts = film.overlays.filter { $0.isGraphic != true && $0.needsFilm != true }
        }

        static func == (a: Scene, b: Scene) -> Bool {
            a === b || a.look == b.look && a.lookIntensity == b.lookIntensity && a.aspect == b.aspect && a.reframing == b.reframing && a.inserts == b.inserts && a.shots == b.shots
        }
    }

    /// Without a label or a contour that already does the work
    private static func isBare(_ style: CaptionStyle) -> Bool { style.boxColor == nil && (style.outline ?? 0) < 0.025 }

    /// What the app itself has added does not ask for another look.
    private static func plain(_ style: CaptionStyle) -> CaptionStyle {
        var style = style
        if style.backing == CaptionStyle.automaticBacking { style.backing = nil }
        return style
    }

    static func all(in film: ProjectDocument) -> [TextPlace] {
        let captions = film.hasWords && film.captionsVisible && isBare(film.captionStyle)
        let open = film.titles.filter { isBare($0.style) && $0.style.animation != .behindSpeakerChapter }
        guard captions || !open.isEmpty else { return [] }
        let scene = Scene(film)
        func text(_ title: TitleClip) -> Text { Text(text: title.text, style: plain(title.style), place: title.transform.base, start: title.start, duration: title.duration) }
        var result = open.map { TextPlace(title: $0.id, state: State(scene: scene, texts: [text($0)])) }
        if captions {
            // Titles push the captions aside.
            let words = film.media.values.reduce(0) { $0 + $1.transcript.count } + film.audioClips.reduce(0) { $0 + ($1.transcript?.count ?? 0) }
            result.append(TextPlace(title: nil, state: State(scene: scene, texts: film.titles.map(text) + [Text(text: "", style: plain(film.captionStyle), place: film.captionTransform)], words: words)))
        }
        return result
    }
}

import Foundation

/// The build of a film without its footage: places for shots, with texts, graphics and a style around them.
/// Everything is measured from the start of a shot, so it also fits shots of another length.
struct FilmTemplate: Codable, Sendable, Equatable, Identifiable {
    struct Scene: Codable, Sendable, Equatable {
        /// What belongs here: "Pokaż efekt końcowy"
        var hint: String
        /// Seconds on the timeline; 0 = the whole shot
        var duration: Double
        var transition: ClipTransition?
    }

    struct TitlePlace: Codable, Sendable, Equatable {
        /// Ready title of the same pack …
        var titleID: String?
        var text: String?
        /// … or a complete one
        var title: TitleClip?
        var scene: Int
        var offset: Double
        var duration: Double
    }

    struct GraphicPlace: Codable, Sendable, Equatable {
        var graphicID: String
        var clip: OverlayClip?
        var scene: Int
        var offset: Double
        /// 0 = until the end of the film
        var duration: Double
    }

    var id: String
    var name: String
    var about: String
    var aspect: AspectPreset?
    var scenes: [Scene]
    var titles: [TitlePlace]
    var graphics: [GraphicPlace]
    /// Style of the same pack …
    var styleID: String?
    /// … or the one of the film it was made from
    var recipe: EditingRecipePreset?
}

extension FilmTemplate {
    /// - Parameter graphicID: name under which the picture of an overlay is kept; `nil` leaves the overlay out
    init(from document: ProjectDocument, name: String, about: String, graphicID: (OverlayClip) -> String?) {
        let edl = document.edl
        let starts = document.clips.compactMap { clip in edl.segments.first { $0.clipID == clip.id }?.start }
        func place(_ time: Double) -> (scene: Int, offset: Double) {
            let scene = starts.lastIndex { $0 <= time + 0.05 } ?? 0
            return (scene, max(0, time - (starts.indices.contains(scene) ? starts[scene] : 0)))
        }
        let lengths = document.clips.map(\.map.duration)
        self.init(
            id: UUID().uuidString.lowercased(), name: name, about: about, aspect: document.aspect,
            scenes: document.clips.indices.map { index in
                // The long main shot may have any length next time.
                Scene(hint: "", duration: lengths[index] > 20 && lengths[index] == lengths.max() ? 0 : lengths[index],
                      transition: index == 0 ? nil : document.clips[index].transition)
            },
            titles: document.titles.map { title in
                let at = place(title.start)
                return TitlePlace(title: title, scene: at.scene, offset: at.offset, duration: title.duration)
            },
            graphics: document.overlays.compactMap { clip in
                guard let id = graphicID(clip) else { return nil }
                let at = place(clip.start)
                return GraphicPlace(graphicID: id, clip: clip, scene: at.scene, offset: at.offset, duration: clip.duration >= edl.duration - 0.2 ? 0 : clip.duration)
            },
            styleID: nil, recipe: document.makeRecipe(named: name))
    }

    /// Fills the shots in, in their order. More shots than places follow whole at the end.
    func clips(for items: [MediaItem]) -> [VideoClip] {
        items.enumerated().map { index, item in
            var clip = VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: item.duration)
            if scenes.indices.contains(index) {
                let scene = scenes[index]
                if scene.duration > 0 { clip.sourceEnd = min(item.duration, scene.duration) }
                if index > 0, let transition = scene.transition { clip.transition = transition }
            }
            return clip
        }
    }

    /// Lays texts and graphics over the shots that are in the document.
    /// - Parameter media: pictures of the graphics by their name
    func decorate(_ document: inout ProjectDocument, pack: AssetPack, media: [String: MediaItem]) {
        let edl = document.edl
        let segments = document.clips.compactMap { clip in edl.segments.first { $0.clipID == clip.id }?.start }
        guard edl.duration > 0 else { return }
        for place in titles where segments.indices.contains(place.scene) {
            let start = segments[place.scene] + place.offset
            guard start < edl.duration - 0.3 else { continue }
            var title: TitleClip
            if let own = place.title { title = own } else {
                guard let ready = pack.titles.first(where: { $0.id == place.titleID }) else { continue }
                title = TitleClip(text: ready.text, start: 0, style: ready.style, loop: ready.loop, countsUp: ready.countsUp)
                title.transform.base.rotation = ready.rotation ?? 0
            }
            title.id = UUID()
            title.text = place.text ?? title.text
            (title.start, title.duration) = (start, min(place.duration, edl.duration - start))
            document.titles.append(title)
        }
        for place in graphics where segments.indices.contains(place.scene) {
            let start = segments[place.scene] + place.offset
            guard start < edl.duration - 0.3, let item = media[place.graphicID], let graphic = pack.graphics.first(where: { $0.id == place.graphicID }) else { continue }
            var clip = place.clip ?? graphic.clip(of: item.id)
            (clip.id, clip.mediaID, clip.start) = (UUID(), item.id, start)
            clip.duration = place.duration == 0 ? edl.duration - start : min(place.duration, edl.duration - start)
            document.media[item.id] = item
            document.overlays.append(clip)
        }
    }
}

extension AssetPack.Graphic {
    /// The graphic at the place and with the movement it was made for.
    func clip(of mediaID: UUID) -> OverlayClip {
        if var clip = template {
            (clip.id, clip.mediaID) = (UUID(), mediaID)
            return clip
        }
        var frame = OverlayFrameStyle()
        (frame.appliesLook, frame.shadow, frame.cornerRadius, frame.scale) = (false, 0, 0, scale ?? 0.4)
        var clip = OverlayClip(mediaID: mediaID, start: 0, duration: 3, layout: isFullscreen == true ? .fullscreen : .framed, frame: frame)
        clip.animation = animation ?? ElementAnimation()
        (clip.transform.base.x, clip.transform.base.y) = (x ?? 0, y ?? 0)
        return clip
    }
}

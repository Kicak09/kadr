import Foundation

/// The build of a film without its footage: places for shots, with texts, graphics and a style around them.
/// Everything is measured from the start of a shot, so it also fits shots of another length.
struct FilmTemplate: Codable, Sendable, Equatable, Identifiable {
    struct Scene: Codable, Sendable, Equatable {
        /// What belongs here: "Pokaż efekt końcowy"
        var hint: String
        /// Seconds on the timeline; 0 = the whole shot
        var duration: Double
        /// How long the whole shot was in the film the template was made from
        var length: Double?
        var transition: ClipTransition?
        /// Movement, speed, crop and volume of the shot; its times and its medium are not used
        var clip: VideoClip?
    }

    struct SoundPlace: Codable, Sendable, Equatable {
        var clip: AudioClip
        var scene: Int
        var offset: Double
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
        /// Another place in the picture than the usual one, so that it does not cover the title
        var x: Double?
        var y: Double?
        var scale: Double?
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
    /// `nil` = only the music of the style
    var sounds: [SoundPlace]?
    var captionTransform: FrameTransform?
    /// The film it was made from had its pauses shortened
    var shortensPauses: Bool?
    /// It had captions
    var showsCaptions: Bool?
}

extension FilmTemplate {
    /// - Parameter graphicID: name under which the picture of an overlay is kept; `nil` leaves the overlay out
    ///   - speech: where somebody speaks in recordings without a text, in the time of the recording
    init(from document: ProjectDocument, name: String, about: String, speech: [UUID: [TimeSpan]] = [:], graphicID: (OverlayClip) -> String?) {
        let edl = document.edl
        /// Somebody speaks for most of the shot. Next week the sentence has another length.
        func isSpoken(_ clips: ArraySlice<VideoClip>, shortest: Double = 4) -> Bool {
            guard let first = clips.first, let item = document.media[first.mediaID] else { return false }
            let ranges = clips.map(\.sourceRange)
            let length = ranges.reduce(0) { $0 + $1.duration }
            func shared(_ span: TimeSpan) -> Double { ranges.reduce(0) { $0 + max(0, min($1.end, span.end) - max($1.start, span.start)) } }
            if item.transcript.isEmpty {
                // A voice somewhere behind a detail of two seconds is not a statement.
                guard item.isVoice, first.volume > 0, length >= shortest else { return false }
                return TimeSpan.union(speech[item.id] ?? []).reduce(0) { $0 + shared($1) } > length * 0.4
            }
            let words = item.transcript.filter { word in !word.isCut && ranges.contains { word.start >= $0.start - 0.05 && word.end <= $0.end + 0.05 } }
            return words.count >= 4 && words.reduce(0) { $0 + $1.end - $1.start } > length * 0.4
        }
        // A statement that was split, for a cut or a step closer, is one recording again next week.
        var groups: [Range<Int>] = []
        for index in document.clips.indices {
            if let last = groups.last, document.clips[index].transition.kind == .cut, document.clips[index].mediaID == document.clips[index - 1].mediaID,
               document.clips[index].sourceStart >= document.clips[index - 1].sourceEnd - 0.05, isSpoken(document.clips[last.lowerBound...index]) {
                groups[groups.count - 1] = last.lowerBound..<(index + 1)
            } else { groups.append(index..<(index + 1)) }
        }
        // A sentence repeated as the opening comes from a later shot; it is not a recording of its own. A look at the finished work is.
        if groups.count > 1, let opening = groups.first.map({ document.clips[$0] }), let start = opening.first, let end = opening.last,
           isSpoken(opening, shortest: 0) || document.media[start.mediaID]?.transcript.contains(where: { !$0.isCut && $0.start >= start.sourceStart - 0.05 && $0.end <= end.sourceEnd + 0.05 }) == true,
           groups.dropFirst().contains(where: { group in
               let shots = document.clips[group]
               return shots.first?.mediaID == start.mediaID && (shots.first?.sourceStart ?? .infinity) <= start.sourceStart + 0.05 && (shots.last?.sourceEnd ?? 0) >= end.sourceEnd - 0.05
           }) { groups.removeFirst() }
        let shots = groups.map { group -> VideoClip in
            var clip = document.clips[group.lowerBound]
            clip.sourceEnd = document.clips[group.upperBound - 1].sourceEnd
            clip.transform = Self.joined(document.clips[group])
            return clip
        }
        let starts = groups.map { group in edl.segments.first { segment in document.clips[group].contains { $0.id == segment.clipID } }?.start ?? 0 }
        func place(_ time: Double) -> (scene: Int, offset: Double) {
            let scene = starts.lastIndex { $0 <= time + 0.05 } ?? 0
            return (scene, max(0, time - (starts.indices.contains(scene) ? starts[scene] : 0)))
        }
        // As long as it is seen: shortened pauses and cut words do not count.
        let lengths = groups.map { group -> Double in
            let pieces = edl.segments.filter { segment in document.clips[group].contains { $0.id == segment.clipID } }
            guard let first = pieces.first, let last = pieces.last else { return document.clips[group.lowerBound].map.duration }
            return last.end - first.start
        }
        self.init(
            id: UUID().uuidString.lowercased(), name: name, about: about, aspect: document.aspect,
            scenes: groups.indices.map { index -> Scene in
                // Next week nobody remembers what stood where.
                let isStatement = isSpoken(document.clips[groups[index]])
                let title = document.titles.filter { place($0.start).scene == index }.min { $0.start < $1.start }?.text.split(whereSeparator: \.isNewline).joined(separator: " ")
                // What to film first, then which text stood there.
                let hint = (isStatement ? L.Templates.speaking : L.Templates.detail) + (title.map { ": " + ($0.count > 28 ? $0.prefix(27) + "…" : $0) } ?? "")
                // The long main shot may have any length next time.
                return Scene(hint: hint, duration: isStatement || lengths[index] > 20 && lengths[index] == lengths.max() ? 0 : lengths[index], length: lengths[index],
                      transition: index == 0 ? nil : shots[index].transition, clip: Self.prototype(shots[index]))
            },
            titles: document.titles.map { title in
                let at = place(title.start)
                return TitlePlace(title: title, scene: at.scene, offset: at.offset, duration: title.duration)
            },
            graphics: document.overlays.compactMap { clip in
                guard let id = graphicID(clip) else { return nil }
                let at = place(clip.start)
                var clip = clip
                // The film of this week is not the one of next week.
                if clip.isInsert, document.media[clip.mediaID]?.kind == .video { (clip.needsFilm, clip.sourceStart, clip.crop, clip.color) = (true, 0, nil, nil) }
                return GraphicPlace(graphicID: id, clip: clip, scene: at.scene, offset: at.offset, duration: clip.duration >= edl.duration - 0.2 ? 0 : clip.duration)
            },
            styleID: nil, recipe: document.makeRecipe(named: name),
            sounds: document.audioClips.filter { $0.lane != .narration && ($0.lane.isBed || !$0.isAutomatic) }.map { sound in
                var sound = sound
                // What plays to the end does so in a longer film as well.
                if sound.lane.isBed, let length = sound.duration, sound.start + length >= edl.duration - 0.3 { sound.duration = nil }
                let at = sound.lane.isBed && sound.start < 0.05 ? (scene: 0, offset: 0) : place(sound.start)
                return SoundPlace(clip: sound, scene: at.scene, offset: at.offset)
            },
            captionTransform: document.captionTransform,
            shortensPauses: document.media.values.contains { !$0.pauseCuts.isEmpty } ? true : nil,
            showsCaptions: document.captionsVisible && document.clips.contains { document.media[$0.mediaID]?.transcript.isEmpty == false } ? true : nil)
    }

    /// A step closer made by splitting and enlarging one half becomes a movement with held keys.
    private static func joined(_ clips: ArraySlice<VideoClip>) -> TransformTrack {
        guard let first = clips.first, clips.contains(where: { $0.transform != first.transform }) else { return clips.first?.transform ?? TransformTrack() }
        var track = TransformTrack(base: first.transform.base)
        for clip in clips where clip.sourceEnd - clip.sourceStart > 0.1 {
            let end = clip.sourceEnd - 0.05
            track.setKey(clip.transform.value(at: clip.sourceStart), at: clip.sourceStart)
            for key in clip.transform.keys where key.time > clip.sourceStart + 0.05 && key.time < end - 0.05 { track.setKey(key.value, at: key.time) }
            track.setKey(clip.transform.value(at: end), at: end)
        }
        return track
    }

    /// Keyframes are counted from the start of the shot. What was made for one recording alone stays out.
    private static func prototype(_ clip: VideoClip) -> VideoClip {
        var result = clip
        result.transform.shiftKeys(by: -clip.sourceStart)
        (result.sourceStart, result.sourceEnd, result.stabilization, result.color, result.backdrop.pictureID) = (0, clip.sourceEnd - clip.sourceStart, Stabilization(), nil, nil)
        return result
    }

    /// The place for a shot: with enough shots the last one closes the film, surplus ones repeat the place before it.
    func scene(ofClip index: Int, count: Int) -> Int {
        guard scenes.count > 1 else { return 0 }
        if count == 1 { return scenes.firstIndex { $0.duration == 0 } ?? 0 }
        return index == count - 1 && count >= scenes.count ? scenes.count - 1 : min(index, scenes.count - 2)
    }

    /// Fills the shots in, in their order.
    /// - Parameter speech: where somebody begins to speak, so that no first word is lost
    func clips(for items: [MediaItem], speech: [UUID: Double] = [:]) -> [VideoClip] {
        items.enumerated().map { index, item in
            var clip = VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: item.duration)
            guard !scenes.isEmpty else { return clip }
            let scene = scenes[scene(ofClip: index, count: items.count)]
            if let made = scene.clip {
                clip = made
                (clip.id, clip.mediaID, clip.sourceStart, clip.sourceEnd) = (UUID(), item.id, 0, item.duration)
                // A slow move over the whole shot takes the whole shot again, a short one stays short.
                if scene.duration == 0, made.sourceEnd > 0.5 { clip.transform.fitKeys(from: made.sourceEnd, to: item.duration) }
            }
            if scene.duration > 0 {
                // Seconds on the timeline that one second of the recording takes, with the whole speed curve.
                let second = TimeSpan(start: 0, end: 1)
                let stretch = (scene.clip?.speed ?? ClipSpeed()).map(second, in: second).duration
                clip.sourceEnd = min(item.duration, scene.duration / max(stretch, 0.01))
                // The first second of a recording is often the hand that has just pressed the button.
                let spare = item.duration - clip.sourceEnd
                let lead = min(spare / 2, 0.8, max(0, (speech[item.id] ?? .infinity) - 0.15))
                if lead > 0.1 {
                    (clip.sourceStart, clip.sourceEnd) = (lead, clip.sourceEnd + lead)
                    clip.transform.shiftKeys(by: lead)
                }
            }
            if index == 0 { clip.transition = ClipTransition() } else if let transition = scene.transition { clip.transition = transition }
            return clip
        }
    }

    /// Lays texts, graphics and sounds over the shots that are in the document. What an earlier template placed goes away.
    /// - Parameters:
    ///   - media: pictures of the graphics by their name
    ///   - hasSound: whether the file of a sound exists on this device
    func decorate(_ document: inout ProjectDocument, pack: AssetPack, media: [String: MediaItem], hasSound: (AudioAssetRef) -> Bool = { _ in true }) {
        document.titles.removeAll { $0.isFromTemplate == true }
        document.overlays.removeAll { $0.isFromTemplate == true }
        document.audioClips.removeAll { $0.isFromTemplate == true }
        let edl = document.edl
        guard edl.duration > 0 else { return }
        // The first shot of every place; surplus shots get no texts of their own.
        var spans: [Int: TimeSpan] = [:]
        for (index, clip) in document.clips.enumerated() {
            let pieces = edl.segments.filter { $0.clipID == clip.id }
            let scene = scene(ofClip: index, count: document.clips.count)
            if let first = pieces.first, let last = pieces.last, spans[scene] == nil { spans[scene] = TimeSpan(start: first.start, end: last.end) }
        }
        // Fewer shots than places: the closing texts still belong to the end of the film.
        if scenes.count > 1, let closing = scenes.last, closing.duration > 0, spans[scenes.count - 1] == nil, let last = document.clips.last,
           let start = edl.segments.first(where: { $0.clipID == last.id })?.start {
            spans[scenes.count - 1] = TimeSpan(start: max(start, edl.duration - closing.duration), end: edl.duration)
        }
        /// What ended with its shot ends with the new one as well, however short that is.
        func time(_ scene: Int, _ offset: Double, _ duration: Double) -> TimeSpan? {
            guard let span = spans[scene], scenes.indices.contains(scene) else { return nil }
            let old = scenes[scene].duration > 0 ? scenes[scene].duration : scenes[scene].length ?? 0
            let isInside = duration > 0 && (scenes[scene].duration == 0 || offset + duration <= scenes[scene].duration + 0.05)
            let limit = isInside ? span.end : edl.duration
            var place = offset
            if isInside, old > 0, abs(old - span.duration) > 0.1 {
                // What opened the shot opens it again, what closed it closes it, and the rest keeps its share.
                let rest = old - offset - duration
                if offset > min(4, old * 0.3) { place = rest < min(4, old * 0.3) ? span.duration - rest - duration : offset * span.duration / old }
            }
            if isInside { place = min(place, max(0, span.duration - duration)) }
            let start = span.start + max(0, place)
            guard limit - start > 0.3 else { return nil }
            return TimeSpan(start: start, end: duration == 0 ? limit : min(start + duration, limit))
        }
        // Sounds set by hand go with the text or picture they belong to.
        var moved: [(scene: Int, offset: Double, start: Double)] = []
        for (number, place) in titles.enumerated() {
            guard let time = time(place.scene, place.offset, place.duration) else { continue }
            moved.append((place.scene, place.offset, time.start))
            var title: TitleClip
            if let own = place.title { title = own } else {
                guard let ready = pack.titles.first(where: { $0.id == place.titleID }) else { continue }
                title = TitleClip(text: ready.text, start: 0, style: ready.style, loop: ready.loop, countsUp: ready.countsUp, motionLength: ready.motionLength)
                title.transform.base.rotation = ready.rotation ?? 0
            }
            (title.id, title.isFromTemplate, title.templatePlace) = (UUID(), true, number)
            title.text = place.text ?? title.text
            (title.start, title.duration) = (time.start, time.duration)
            document.titles.append(title)
        }
        for (number, place) in graphics.enumerated() {
            guard let time = time(place.scene, place.offset, place.duration), let item = media[place.graphicID],
                  let graphic = pack.graphics.first(where: { $0.id == place.graphicID }) else { continue }
            moved.append((place.scene, place.offset, time.start))
            var clip = place.clip ?? graphic.clip(of: item.id)
            if place.clip == nil { clip.isGraphic = true }
            clip.fillsFilm = place.duration == 0 ? true : nil
            if let x = place.x { clip.transform.base.x = x }
            if let y = place.y { clip.transform.base.y = y }
            if let scale = place.scale { clip.frame.scale = scale }
            (clip.id, clip.mediaID, clip.isFromTemplate, clip.templatePlace) = (UUID(), item.id, true, number)
            (clip.start, clip.duration) = (time.start, item.kind == .video ? min(time.duration, item.duration) : time.duration)
            document.media[item.id] = item
            document.overlays.append(clip)
        }
        if let captionTransform { document.captionTransform = captionTransform }
        guard let sounds else { return }
        document.audioClips.removeAll { $0.isAutomatic && $0.lane.isBed }
        for place in sounds where hasSound(place.clip.asset) {
            guard let span = spans[place.scene] else { continue }
            let partner = place.clip.lane == .sfx ? moved.filter { $0.scene == place.scene && abs($0.offset - place.offset) < 0.6 }.min { abs($0.offset - place.offset) < abs($1.offset - place.offset) } : nil
            let start = max(0, partner.map { $0.start + place.offset - $0.offset } ?? time(place.scene, place.offset, place.clip.lane == .sfx ? 0.5 : 0)?.start ?? span.start + place.offset)
            guard start < edl.duration else { continue }
            var clip = place.clip
            (clip.id, clip.start, clip.isAutomatic, clip.isFromTemplate) = (UUID(), start, false, true)
            document.audioClips.append(clip)
        }
    }
}

extension VideoClip {
    /// Another part of the recording; movement stays on the same moments of the shot.
    mutating func show(_ span: TimeSpan) {
        transform.shiftKeys(by: span.start - sourceStart)
        (sourceStart, sourceEnd) = (span.start, span.end)
    }
}

extension FilmTemplate {
    /// Fills the places again after the shots changed. What was typed, exchanged or deleted by hand stays as it is.
    /// - Parameter fill: puts the new shots and the elements of the template into the film
    func refill(_ document: inout ProjectDocument, pack: AssetPack, media: [String: MediaItem], hasSound: (AudioAssetRef) -> Bool = { _ in true }, fill: (inout ProjectDocument) -> Void) {
        // What the template would have made of the old shots shows what was deleted since.
        var plain = document
        decorate(&plain, pack: pack, media: media, hasSound: hasSound)
        let titles = Dictionary(document.titles.compactMap { title in title.templatePlace.map { ($0, title) } }, uniquingKeysWith: { first, _ in first })
        let pictures = Dictionary(document.overlays.compactMap { clip in clip.templatePlace.map { ($0, clip) } }, uniquingKeysWith: { first, _ in first })
        let goneTitles = Set(plain.titles.compactMap(\.templatePlace)).subtracting(titles.keys)
        let gonePictures = Set(plain.overlays.compactMap(\.templatePlace)).subtracting(pictures.keys)
        fill(&document)
        document.titles.removeAll { $0.templatePlace.map(goneTitles.contains) ?? false }
        document.overlays.removeAll { $0.templatePlace.map(gonePictures.contains) ?? false }
        for index in document.titles.indices {
            guard var own = document.titles[index].templatePlace.flatMap({ titles[$0] }) else { continue }
            (own.start, own.duration) = (document.titles[index].start, document.titles[index].duration)
            document.titles[index] = own
        }
        for index in document.overlays.indices {
            guard var own = document.overlays[index].templatePlace.flatMap({ pictures[$0] }) else { continue }
            let item = document.media[own.mediaID]
            own.start = document.overlays[index].start
            own.duration = min(document.overlays[index].duration, item?.kind == .video ? (item?.duration ?? .infinity) - own.sourceStart : .infinity)
            document.overlays[index] = own
        }
    }

    /// Part of a recording for its place: all of it, or as long as the template wants it.
    func range(of item: MediaItem, at index: Int, count: Int, isWhole: Bool, speech: Double?) -> TimeSpan {
        guard !isWhole, !scenes.isEmpty else { return TimeSpan(start: 0, end: item.duration) }
        let place = scenes[scene(ofClip: index, count: count)]
        // A place for a whole statement: as long as last time, when somebody asks for it.
        if place.duration == 0, let length = place.length {
            let from = max(0, min((speech ?? 0) - 0.15, item.duration - length))
            return TimeSpan(start: from, end: min(item.duration, from + length))
        }
        let made = clips(for: Array(repeating: item, count: count), speech: speech.map { [item.id: $0] } ?? [:])[index]
        return TimeSpan(start: made.sourceStart, end: made.sourceEnd)
    }
}

extension AssetPack.Graphic {
    /// The graphic at the place and with the movement it was made for.
    func clip(of mediaID: UUID) -> OverlayClip {
        if var clip = template {
            (clip.id, clip.mediaID, clip.isGraphic) = (UUID(), mediaID, true)
            return clip
        }
        var frame = OverlayFrameStyle()
        (frame.appliesLook, frame.shadow, frame.cornerRadius, frame.scale) = (false, 0, 0, scale ?? 0.4)
        var clip = OverlayClip(mediaID: mediaID, start: 0, duration: 3, layout: isFullscreen == true ? .fullscreen : .framed, frame: frame)
        clip.animation = animation ?? ElementAnimation()
        clip.isGraphic = true
        (clip.transform.base.x, clip.transform.base.y) = (x ?? 0, y ?? 0)
        return clip
    }
}

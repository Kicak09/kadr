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
        /// It stands at the edge of a title: `x` is a part of the shorter side, as the size of the letters is
        var isBesideTitle: Bool?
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
                let title = document.titles.filter { $0.signs == nil && place($0.start).scene == index }.min { $0.start < $1.start }?.text.split(whereSeparator: \.isNewline).joined(separator: " ")
                // What to film first, then which text stood there.
                let hint = (isStatement ? L.Templates.speaking : L.Templates.detail) + (title.map { ": " + ($0.count > 28 ? $0.prefix(27) + "…" : $0) } ?? "")
                // The long main shot may have any length next time.
                return Scene(hint: hint, duration: isStatement || lengths[index] > 20 && lengths[index] == lengths.max() ? 0 : lengths[index], length: lengths[index],
                      transition: index == 0 ? nil : shots[index].transition, clip: Self.prototype(shots[index]))
            },
            // The source belongs to the picture of this film.
            titles: document.titles.filter { $0.signs == nil }.map { title in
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
        (result.sourceStart, result.sourceEnd, result.stabilization, result.color, result.backdrop.pictureID, result.templatePlace) = (0, clip.sourceEnd - clip.sourceStart, Stabilization(), nil, nil, nil)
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
            clip(for: item, in: scene(ofClip: index, count: items.count), isFirst: index == 0, speech: speech[item.id])
        }
    }

    /// One recording in one place.
    func clip(for item: MediaItem, in place: Int, isFirst: Bool = false, speech: Double? = nil) -> VideoClip {
            var clip = VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: item.duration)
            guard scenes.indices.contains(place) else { return clip }
            let scene = scenes[place]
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
                let lead = min(spare / 2, 0.8, max(0, (speech ?? .infinity) - 0.15))
                if lead > 0.1 {
                    (clip.sourceStart, clip.sourceEnd) = (lead, clip.sourceEnd + lead)
                    clip.transform.shiftKeys(by: lead)
                }
            }
            if isFirst { clip.transition = ClipTransition() } else if let transition = scene.transition { clip.transition = transition }
            clip.templatePlace = place
            return clip
    }

    /// One recording in the film, in one piece or cut into several.
    struct Shot: Equatable {
        var pieces: Range<Int>
        /// `nil` = added by hand
        var place: Int?
    }

    func shots(in clips: [VideoClip]) -> [Shot] {
        // Films from before the places were written down count them.
        let isCounted = clips.allSatisfy { $0.templatePlace == nil }
        var result: [Shot] = []
        for (index, clip) in clips.enumerated() {
            let place = isCounted ? scene(ofClip: index, count: clips.count) : clip.templatePlace
            if !isCounted, let last = result.last, place != nil, last.place == place, clips[index - 1].mediaID == clip.mediaID, clip.sourceStart >= clips[index - 1].sourceEnd - 0.05 {
                result[result.count - 1].pieces = last.pieces.lowerBound..<(index + 1)
            } else { result.append(Shot(pieces: index..<(index + 1), place: place)) }
        }
        return result
    }

    /// Two neighbouring recordings change places. What was cut, moved or corrected in them by hand goes along;
    /// a shot nobody touched is taken again as its new place wants it.
    func swapShots(_ first: Int, _ second: Int, in document: inout ProjectDocument, speech: [UUID: Double] = [:]) {
        let shots = shots(in: document.clips)
        guard first + 1 == second, shots.indices.contains(first), shots.indices.contains(second), let place = shots[first].place, let next = shots[second].place else { return }
        func moved(_ shot: Shot, to place: Int) -> [VideoClip] {
            var pieces = Array(document.clips[shot.pieces])
            guard let old = shot.place, let item = document.media[pieces[0].mediaID] else { return pieces }
            var made = clip(for: item, in: old, speech: speech[item.id])
            (made.id, made.transition, made.templatePlace) = (pieces[0].id, pieces[0].transition, pieces[0].templatePlace)
            if pieces == [made] { pieces = [clip(for: item, in: place, speech: speech[item.id])] }
            for index in pieces.indices { pieces[index].templatePlace = place }
            return pieces
        }
        var (left, right) = (moved(shots[second], to: place), moved(shots[first], to: next))
        // Transitions belong to the cuts of the film, not to the recordings.
        left[0].transition = document.clips[shots[first].pieces.lowerBound].transition
        right[0].transition = document.clips[shots[second].pieces.lowerBound].transition
        document.clips.replaceSubrange(shots[first].pieces.lowerBound..<shots[second].pieces.upperBound, with: left + right)
    }

    /// Lays texts, graphics and sounds over the shots that are in the document. What an earlier template placed goes away.
    /// - Parameters:
    ///   - media: pictures of the graphics by their name
    ///   - hasSound: whether the file of a sound exists on this device
    func decorate(_ document: inout ProjectDocument, pack: AssetPack, media: [String: MediaItem], hasSound: (AudioAssetRef) -> Bool = { _ in true }) {
        document.titles.removeAll { $0.isFromTemplate == true }
        // A song or a background chosen by hand stays, and the template lays no second one below it. What stands beside its own sound already goes on standing there.
        let (made, chosen) = (document.audioClips.filter { $0.lane.isBed && $0.isFromTemplate == true }, document.audioClips.filter { $0.lane.isBed && !$0.isAutomatic && $0.isFromTemplate != true })
        let taken = Set(chosen.map(\.lane)).subtracting(made.map(\.lane))
        document.overlays.removeAll { $0.isFromTemplate == true }
        document.audioClips.removeAll { $0.isFromTemplate == true }
        let edl = document.edl
        guard edl.duration > 0 else { return }
        // The first shot of every place; surplus shots get no texts of their own.
        var spans: [Int: TimeSpan] = [:]
        for shot in shots(in: document.clips) {
            guard let scene = shot.place else { continue }
            let ids = Set(document.clips[shot.pieces].map(\.id))
            let pieces = edl.segments.filter { ids.contains($0.clipID) }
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
                title.style.leader?.fit(document.aspect)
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
            // The drawing has learnt to show own numbers since the template was made.
            if clip.chart == nil, let chart = graphic.chart { (clip.chart, clip.object) = (chart, nil) }
            clip.fillsFilm = place.duration == 0 ? true : nil
            if let x = place.x { clip.transform.base.x = place.isBesideTitle == true ? x / max(1, document.aspect.ratio) : x }
            clip.isBesideTitle = clip.isBesideTitle ?? place.isBesideTitle
            if let y = place.y { clip.transform.base.y = y }
            if let scale = place.scale { clip.frame.scale = scale }
            (clip.id, clip.mediaID, clip.isFromTemplate, clip.templatePlace) = (UUID(), item.id, true, number)
            (clip.start, clip.duration) = (time.start, item.kind == .video ? min(time.duration, item.duration) : time.duration)
            clip.keepClear(of: document.aspect, item)
            document.media[item.id] = item
            document.overlays.append(clip)
        }
        if let captionTransform { document.captionTransform = captionTransform }
        guard let sounds else { return }
        document.audioClips.removeAll { $0.isAutomatic && $0.lane.isBed }
        for (number, place) in sounds.enumerated() where hasSound(place.clip.asset) && !taken.contains(place.clip.lane) {
            guard let span = spans[place.scene] else { continue }
            let partner = place.clip.lane == .sfx ? moved.filter { $0.scene == place.scene && abs($0.offset - place.offset) < 0.6 }.min { abs($0.offset - place.offset) < abs($1.offset - place.offset) } : nil
            let start = max(0, partner.map { $0.start + place.offset - $0.offset } ?? time(place.scene, place.offset, place.clip.lane == .sfx ? 0.5 : 0)?.start ?? span.start + place.offset)
            guard start < edl.duration else { continue }
            var clip = place.clip
            (clip.id, clip.start, clip.isAutomatic, clip.isFromTemplate, clip.templatePlace) = (UUID(), start, false, true, number)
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
        // What the template would have made of the old shots shows what was deleted or moved since.
        let old = document
        var plain = document
        decorate(&plain, pack: pack, media: media, hasSound: hasSound)
        fill(&document)
        document.titles = Self.kept(old.titles, plain.titles, document.titles, place: \.templatePlace, start: \.start) { own, was, new in
            own.duration = abs(own.duration - was.duration) > 0.05 ? own.duration : new.duration
        }
        document.overlays = Self.kept(old.overlays, plain.overlays, document.overlays, place: \.templatePlace, start: \.start) { own, was, new in
            let item = document.media[own.mediaID]
            own.duration = min(abs(own.duration - was.duration) > 0.05 && own.fillsFilm != true ? own.duration : new.duration, item?.kind == .video ? (item?.duration ?? .infinity) - own.sourceStart : .infinity)
        }
        // Another song in the place of the one from the template, a changed volume, a deleted sound
        if !old.audioClips.contains(where: { $0.isFromTemplate == true && $0.templatePlace == nil }) {
            document.audioClips = Self.kept(old.audioClips, plain.audioClips, document.audioClips, place: \.templatePlace, start: \.start) { _, _, _ in }
        }
        // Two halves of a song or a text stay together: the first one ends where the second one begins, wherever that is now.
        for index in document.audioClips.indices where document.audioClips[index].lane.isBed && document.audioClips[index].templatePlace != nil {
            let half = document.audioClips[index]
            guard let was = old.audioClips.first(where: { $0.id == half.id }), let length = was.duration,
                  let rest = old.audioClips.first(where: { $0.id != was.id && $0.asset == was.asset && $0.templatePlace == nil && abs($0.start - was.start - length) < 0.02 }),
                  let next = document.audioClips.first(where: { $0.id == rest.id }), next.start > half.start + 0.1 else { continue }
            document.audioClips[index].duration = next.start - half.start
        }
        for index in document.titles.indices where document.titles[index].templatePlace != nil {
            let half = document.titles[index]
            guard let was = old.titles.first(where: { $0.id == half.id }),
                  let rest = old.titles.first(where: { $0.id != was.id && $0.text == was.text && $0.templatePlace == nil && abs($0.start - was.start - was.duration) < 0.02 }),
                  let next = document.titles.first(where: { $0.id == rest.id }), next.start > half.start + 0.1, next.start - half.start < was.duration * 3 else { continue }
            document.titles[index].duration = next.start - half.start
        }
    }

    /// Elements of the template as somebody left them, at their new times.
    private static func kept<Element: Identifiable>(_ old: [Element], _ plain: [Element], _ new: [Element], place: KeyPath<Element, Int?>, start: WritableKeyPath<Element, Double>, fit: (inout Element, Element, Element) -> Void) -> [Element] {
        func byPlace(_ list: [Element]) -> [Int: Element] { Dictionary(list.compactMap { element in element[keyPath: place].map { ($0, element) } }, uniquingKeysWith: { first, _ in first }) }
        let (own, was) = (byPlace(old), byPlace(plain))
        var result: [Element] = []
        for element in new {
            guard let number = element[keyPath: place] else { result.append(element); continue }
            guard var mine = own[number] else {
                // Deleted by hand, or not possible until now
                if was[number] == nil { result.append(element) }
                continue
            }
            let before = was[number] ?? element
            mine[keyPath: start] = max(0, element[keyPath: start] + mine[keyPath: start] - before[keyPath: start])
            fit(&mine, before, element)
            result.append(mine)
        }
        // Nothing disappears only because its shot is gone.
        let made = Set(new.compactMap { $0[keyPath: place] })
        return result + own.filter { !made.contains($0.key) }.sorted { $0.key < $1.key }.map(\.value)
    }

    /// Part of a recording for its place: all of it, or as long as the template wants it.
    func range(of item: MediaItem, in number: Int, isWhole: Bool, speech: Double?) -> TimeSpan {
        guard !isWhole, scenes.indices.contains(number) else { return TimeSpan(start: 0, end: item.duration) }
        let place = scenes[number]
        // A place for a whole statement: as long as last time, when somebody asks for it.
        if place.duration == 0, let length = place.length {
            let from = max(0, min((speech ?? 0) - 0.15, item.duration - length))
            return TimeSpan(start: from, end: min(item.duration, from + length))
        }
        let made = clip(for: item, in: number, speech: speech)
        return TimeSpan(start: made.sourceStart, end: made.sourceEnd)
    }
}

extension OverlayClip {
    /// A small drawing does not stand below the buttons and the name that a phone app shows over the film.
    mutating func keepClear(of aspect: AspectPreset, _ item: MediaItem) {
        guard aspect.isPhoneScreen, layout == .framed, frame.scale < 0.9, item.width > 0, item.height > 0 else { return }
        // The same place as the picture draws it, in parts of the frame
        let (width, height) = size(in: aspect, item)
        let (left, top) = ((1 - width) / 2 + transform.base.x, max(0.42 - height / 2, 0.06) + transform.base.y)
        let insets = aspect.safeInsets
        let old = transform.base
        transform.base.x += max(min(0, 1 - insets.trailing - width - left), 0.02 - left)
        transform.base.y += max(min(0, 1 - insets.bottom - height - top), insets.top - top)
        if transform.base != old { home = [old.x, old.y, transform.base.x, transform.base.y] }
    }

    /// A chart stands whole in the picture and above the captions, so that its labels can be read. It moves first and gets smaller only when that is not enough.
    /// - Parameter captions: upper edge of the captions, when there are any in the lower half
    mutating func keepWhole(in aspect: AspectPreset, _ item: MediaItem, above captions: Double?) {
        guard chart != nil, layout == .framed, item.width > 0, item.height > 0 else { return }
        let insets = aspect.isPhoneScreen ? aspect.safeInsets : SafeInsets(top: 0.03, bottom: 0.03, leading: 0.02, trailing: 0.02)
        let (first, last) = (insets.top, min(captions ?? 1, 1 - insets.bottom))
        let old = transform.base
        if size(in: aspect, item).height > last - first { frame.scale = (last - first) * max(1, item.width / item.height / aspect.ratio) }
        let (width, height) = size(in: aspect, item)
        let (left, top) = ((1 - width) / 2 + old.x, max(0.42 - height / 2, 0.06) + old.y)
        transform.base.x += max(min(0, 0.98 - width - left), 0.02 - left)
        transform.base.y += max(min(0, last - height - top), first - top)
        guard transform.base != old else { return }
        let isMade = home.map { $0.count == 4 && abs($0[2] - old.x) < 0.001 && abs($0[3] - old.y) < 0.001 } ?? false
        home = (isMade ? home.map { Array($0.prefix(2)) } ?? [] : [old.x, old.y]) + [transform.base.x, transform.base.y]
    }

    /// Back to the place before the last format, unless somebody has moved it since.
    mutating func returnHome() {
        defer { home = nil }
        guard let home, home.count == 4, abs(transform.base.x - home[2]) < 0.001, abs(transform.base.y - home[3]) < 0.001 else { return }
        (transform.base.x, transform.base.y) = (home[0], home[1])
    }

    private func size(in aspect: AspectPreset, _ item: MediaItem) -> (width: Double, height: Double) {
        let shape = item.width / item.height / aspect.ratio
        let width = min(frame.scale, min(frame.scale, 0.62) * shape)
        return (width, width / shape)
    }

    func hasRoom(beside text: CGRect, in aspect: AspectPreset, _ item: MediaItem) -> Bool {
        Double(text.minX) - 0.014 / max(1, aspect.ratio) - size(in: aspect, item).width >= 0.02
    }

    /// Before the edge of a text; above it when there is no room, and below it when there is none above either.
    mutating func stand(beside text: CGRect, isLeading: Bool, isApart: Bool = false, in aspect: AspectPreset, _ item: MediaItem) {
        guard layout == .framed, item.width > 0, item.height > 0 else { return }
        let (width, height) = size(in: aspect, item)
        let gap = 0.014 / max(1, aspect.ratio)
        let space = gap * aspect.ratio
        var left = Double(text.minX) - gap - width
        var top = Double(text.midY) - height / 2
        if aspect.isPhoneScreen { top = max(top, aspect.safeInsets.top) }
        if isApart || left < 0.02 {
            left = isLeading ? Double(text.minX) : Double(text.midX) - width / 2
            top = Double(text.minY) - space - height
            if top < (aspect.isPhoneScreen ? aspect.safeInsets.top : 0.03) { top = Double(text.maxY) + space }
        }
        (transform.base.x, transform.base.y) = (left - (1 - width) / 2, top - max(0.42 - height / 2, 0.06))
        home = nil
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
        (clip.object, clip.chart) = (object, chart)
        clip.isGraphic = true
        clip.isFrosted = isFrosted
        (clip.transform.base.x, clip.transform.base.y, clip.transform.base.rotation) = (x ?? 0, y ?? 0, turn ?? 0)
        return clip
    }
}

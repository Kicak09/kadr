import Foundation

/// One caption that was looked at in the finished picture
struct CaptionTry: Codable, Sendable, Equatable {
    /// What it lies on: an insert, a recording, or a shot that looks different from the rest of its recording
    var surface: UUID
    /// Seconds in that insert or recording, so that it stays true when the film before it gets shorter
    var time: Double
    /// Readable without the automatic shade
    var isClear: Bool

    /// Numbers of the captions worth looking at: the first one on every surface, then others spread over the film.
    /// - Parameter surfaces: what every caption lies on
    static func choice(surfaces: [UUID?], usual: Int = 24, most: Int = 60) -> [Int] {
        var seen: Set<UUID> = []
        let firsts = surfaces.indices.filter { index in surfaces[index].map { seen.insert($0).inserted } ?? false }
        guard firsts.count <= most else { return (0..<most).map { firsts[$0 * firsts.count / most] } }
        var chosen = Set(firsts)
        let room = max(0, usual - firsts.count)
        for step in 0..<room where !surfaces.isEmpty { chosen.insert(step * surfaces.count / room) }
        return chosen.sorted()
    }
}

/// The whole project. A value type, so undo is a stack of copies.
struct ProjectDocument: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var createdAt = Date()
    var modifiedAt = Date()
    var aspect: AspectPreset = .reels
    /// The first film decides about the format until the user picks one.
    var aspectIsAutomatic: Bool?
    var frameRate: Int = 30
    var recipeID: String = "igMinimal"

    var media: [UUID: MediaItem] = [:]
    var clips: [VideoClip] = []
    var overlays: [OverlayClip] = []
    var titles: [TitleClip] = []
    var audioClips: [AudioClip] = []
    var markers: [TimelineMarker] = []
    /// Inserts and texts whose whole scene is cut out. They return together with it.
    var parked: [ParkedElement]?
    /// Inserts and texts that lost a part of their scene, with the place they had
    var displaced: [DisplacedElement]?
    var slots: [ReelSlot] = []
    /// Transitions use trimmed picture. Older films keep their length and their timing.
    var usesHandles: Bool? = true
    /// The cuts were moved to the beat; a style made from this film does the same
    var cutsFollowBeat: Bool?

    var look: LookParameters
    /// 0...1, strength of the look as a whole
    var lookIntensity: Double = 1
    var captionStyle: CaptionStyle
    var titleStyle: CaptionStyle
    var captionsVisible = true
    /// Tracks that are switched off or locked
    var lanes: LaneStates?
    /// What is read while a commentary is recorded
    var script: String?
    /// From black and to black
    var ends: FilmEnds?
    /// The app has already looked whether its texts can be read.
    var textsChecked: Bool?
    /// Where captions were tried on the picture. A caption does what the nearest try in its shot says.
    var shadeTries: [CaptionTry]?
    /// The dark colour of the film, for the soft patch behind its texts
    var shadeColor: RGBAColor?
    /// The template it was made from
    var templateID: String?
    /// As it was then: a newer version of the template counts its places in another way.
    var templateCopy: FilmTemplate?
    /// Captions moved by hand
    var captionTransform: FrameTransform?
    var motion: MotionSettings
    var pauses: PauseSettings
    var voice = VoiceSettings()
    var ducking: DuckingSettings
    var sfx: AutoSFXSettings
    var overlayFrame: OverlayFrameStyle
    var overlayLayout: OverlayLayout
    var fillerWords: [String] = FillerDetector.defaultPolishFillers

    /// An empty project that takes the format of its first film.
    static func fresh(name: String) -> ProjectDocument {
        var project = ProjectDocument(name: name)
        project.aspect = .youtube
        project.aspectIsAutomatic = true
        return project
    }

    init(name: String, recipe: EditingRecipePreset = .igMinimal) {
        self.name = name
        look = recipe.look
        captionStyle = recipe.captionStyle
        titleStyle = recipe.titleStyle
        motion = recipe.motion
        pauses = recipe.pauses
        ducking = recipe.ducking
        sfx = recipe.sfx
        overlayFrame = recipe.overlayFrame
        overlayLayout = recipe.overlayLayout
        slots = recipe.slots
        recipeID = recipe.id
    }

    var edl: EditDecisionList { CutMemo.shared.edl(clips: clips, media: media, usesHandles: usesHandles == true) }

    func captionCues(using edl: EditDecisionList) -> [CaptionCue] {
        var cues = CaptionBuilder.cues(from: spokenWords(using: edl), maxWords: captionStyle.maxWordsPerCue,
                                       maxCharacters: aspect.isVertical ? 38 : 64)
        // The last phrase is held a moment, but never longer than the film.
        if let last = cues.indices.last, cues[last].start + 0.05 < edl.duration { cues[last].end = min(cues[last].end, edl.duration) }
        return cues
    }

    /// Upper edge of captions that stand in the lower half, as a part of the picture
    var captionsTop: Double? { captionsVisible && captionStyle.verticalPosition > 0.55 ? captionStyle.verticalPosition - 0.06 : nil }

    /// Words of the film and of the commentaries over it.
    func spokenWords(using edl: EditDecisionList) -> [CaptionWord] {
        let spoken = edl.captionWords(media: media)
        let comments = audioClips.filter { $0.lane == .narration && $0.transcript?.isEmpty == false }
        guard !comments.isEmpty else { return spoken }
        let read = comments.flatMap { clip -> [CaptionWord] in
            let end = clip.sourceStart + min(clip.duration ?? .infinity, edl.duration - clip.start)
            return (clip.transcript ?? []).compactMap { word in
                let middle = (word.start + word.end) / 2
                guard !word.isCut, word.isHidden != true, middle >= clip.sourceStart, middle < end else { return nil }
                let start = clip.start + max(0, word.start - clip.sourceStart)
                return CaptionWord(id: word.id, text: word.text, start: start, end: max(clip.start + min(word.end, end) - clip.sourceStart, start + 0.04), isEmphasized: word.isEmphasized)
            }
        }
        // Under a commentary only the commentary is written.
        let covered = TimeSpan.union(read.map { TimeSpan(start: $0.start, end: $0.end) }, joiningGap: 0.8)
        return (spoken.filter { word in !covered.contains { word.start < $0.end && word.end > $0.start } } + read).sorted { $0.start < $1.start }
    }

    /// New words for one caption or sentence. Only the text changes, never the film.
    mutating func rewrite(_ ids: [UUID], as text: String) {
        for key in Array(media.keys) { if let new = WordRewrite.apply(text, to: ids, in: media[key]?.transcript ?? []) { media[key]?.transcript = new; return } }
        for index in audioClips.indices { if let new = WordRewrite.apply(text, to: ids, in: audioClips[index].transcript ?? []) { audioClips[index].transcript = new; return } }
    }

    /// Changes words wherever they are, in a recording or in a commentary.
    mutating func updateWords(_ ids: Set<UUID>, _ change: (inout TranscriptWord) -> Void) {
        for key in Array(media.keys) where media[key]?.transcript.contains(where: { ids.contains($0.id) }) == true {
            for index in media[key]?.transcript.indices ?? 0..<0 where ids.contains(media[key]?.transcript[index].id ?? UUID()) { if var word = media[key]?.transcript[index] { change(&word); media[key]?.transcript[index] = word } }
        }
        for clip in audioClips.indices where audioClips[clip].transcript?.contains(where: { ids.contains($0.id) }) == true {
            for index in audioClips[clip].transcript?.indices ?? 0..<0 where ids.contains(audioClips[clip].transcript?[index].id ?? UUID()) { if var word = audioClips[clip].transcript?[index] { change(&word); audioClips[clip].transcript?[index] = word } }
        }
    }

    mutating func hideWords(_ ids: Set<UUID>, _ isHidden: Bool) { updateWords(ids) { $0.isHidden = isHidden ? true : nil } }

    // MARK: Recipes

    /// Applies a full recipe. Footage, cuts, overlays and manual sounds stay; sounds suggested by the
    /// previous recipe are replaced.
    mutating func apply(_ recipe: EditingRecipePreset, catalog: [AudioAssetRef.ID: AudioAssetRef]) {
        recipeID = recipe.id
        look = recipe.look
        lookIntensity = 1
        captionStyle = recipe.captionStyle
        titleStyle = recipe.titleStyle
        // Cuts inside of one recording and transitions chosen by hand stay as they are.
        let replaced = motion.defaultTransition
        for index in clips.indices.dropFirst() where clips[index].transition == replaced && clips[index].mediaID != clips[index - 1].mediaID {
            clips[index].transition = recipe.motion.defaultTransition
        }
        motion = recipe.motion
        pauses = recipe.pauses
        ducking = recipe.ducking
        sfx = recipe.sfx
        overlayFrame = recipe.overlayFrame
        overlayLayout = recipe.overlayLayout
        // Photos and screenshots follow the style; light effects and drawings keep their own frame.
        for index in overlays.indices where overlays[index].isInsert && overlays[index].animation == nil { overlays[index].frame = recipe.overlayFrame }

        // Keep the footage already placed in slots.
        let assigned = slots.map(\.mediaID)
        slots = recipe.slots
        for index in slots.indices where index < assigned.count { slots[index].mediaID = assigned[index] }

        audioClips.removeAll { $0.isAutomatic && $0.lane.isBed }
        // Music and ambience chosen by hand are not covered with a second one.
        let chosen = Set(audioClips.filter(\.lane.isBed).map(\.lane))
        if !chosen.contains(.ambient), let id = recipe.ambientSound, let asset = catalog[id] {
            audioClips.append(AudioClip(lane: .ambient, asset: asset, volume: recipe.ambientVolume,
                                        fadeIn: 1.2, fadeOut: 2, loops: true, isAutomatic: true))
        }
        if !chosen.contains(.music), let id = recipe.musicSound, let asset = catalog[id] {
            audioClips.append(AudioClip(lane: .music, asset: asset, volume: recipe.musicVolume,
                                        fadeIn: 1.5, fadeOut: 2.5, loops: true, isAutomatic: true))
        }
    }

    /// Current settings as a reusable recipe.
    func makeRecipe(named name: String) -> EditingRecipePreset {
        let ambient = audioClips.first { $0.lane == .ambient && $0.asset.origin == .bundled }
        let music = audioClips.first { $0.lane == .music && $0.asset.origin == .bundled }
        var emptySlots = slots
        for index in emptySlots.indices { emptySlots[index].mediaID = nil }
        return EditingRecipePreset(
            id: "user-\(UUID().uuidString)", name: name, summary: "Własny preset",
            look: look.scaled(lookIntensity), captionStyle: captionStyle, titleStyle: titleStyle,
            motion: motion, pauses: pauses,
            ambientSound: ambient?.asset.catalogID, ambientVolume: ambient?.volume ?? BedLevel.volume(.ambient, loudness: -22),
            musicSound: music?.asset.catalogID, musicVolume: music?.volume ?? BedLevel.volume(.music, loudness: -18),
            ducking: ducking, sfx: sfx, overlayFrame: overlayFrame, overlayLayout: overlayLayout,
            syncsCutsToBeat: cutsFollowBeat == true, slots: emptySlots)
    }

    /// No cuts, texts or inserts yet: a style may still set the pace.
    var isUntouched: Bool {
        titles.isEmpty && overlays.isEmpty && Set(clips.map(\.mediaID)).count == clips.count
            && !media.values.contains { $0.transcript.contains(where: \.isCut) || !$0.pauseCuts.isEmpty }
    }

    /// Rates of used recordings that do not divide evenly into the rate of the film
    var jerkyRates: [Int] {
        let used = Set(clips.map(\.mediaID) + overlays.map(\.mediaID))
        let rates = media.values.filter { used.contains($0.id) && $0.kind == .video }.map { Int($0.frameRate.rounded()) }
        return Set(rates.filter { $0 > 0 && $0 % frameRate != 0 && frameRate % $0 != 0 }).sorted()
    }

    /// Used anywhere in the film, visible or waiting for its scene
    func isPlaced(_ id: UUID) -> Bool {
        clips.contains { $0.mediaID == id || $0.backdrop.pictureID == id } || overlays.contains { $0.mediaID == id }
            || slots.contains { $0.mediaID == id } || (parked ?? []).contains { $0.overlay?.mediaID == id }
    }

    /// What YouTube would not accept about the chapters
    var chapterProblem: String? {
        let marked = titles.filter { $0.isChapter == true }.isEmpty ? titles.count : titles.filter { $0.isChapter == true }.count
        let written = chapters.isEmpty ? [] : chapters.components(separatedBy: "\n")
        let own = written.filter { !$0.hasSuffix(" " + L.Export.chapterStart) }.count
        if written.count < 3 { return L.Export.fewChapters(written.count) }
        return own < marked ? L.Export.skippedChapters(marked - own) : nil
    }

    /// Chapters for the description on YouTube, from the titles of the film.
    var chapters: String {
        // Titles marked as chapters, or all of them while none is marked.
        let chosen: [TitleClip] = titles.filter { $0.isChapter == true }
        let marked: [TitleClip] = (chosen.isEmpty ? titles : chosen).sorted { $0.start < $1.start }
        var result: [(time: Double, name: String)] = []
        for title in marked where title.start - (result.last?.time ?? -10) >= 10 {
            result.append((title.start, title.text.replacingOccurrences(of: "\n", with: " ")))
        }
        // The list has to begin at zero.
        if let first = result.first { if first.time < 10 { result[0].time = 0 } else { result.insert((0, L.Export.chapterStart), at: 0) } }
        return result.map { chapter in
            let whole = Int(chapter.time)
            let clock = whole >= 3600 ? String(format: "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60) : String(format: "%d:%02d", whole / 60, whole % 60)
            return clock + " " + chapter.name
        }.joined(separator: "\n")
    }

    /// The words of a new transcription, without those that had been cut before.
    static func carryCuts(from old: [TranscriptWord], to new: [TranscriptWord]) -> [TranscriptWord] {
        let cut = old.filter(\.isCut).map { TimeSpan(start: $0.start, end: $0.end) }
        guard !cut.isEmpty else { return new }
        let spans = TimeSpan.union(cut, joiningGap: 0.12)
        return new.map { word in
            var word = word
            let middle = (word.start + word.end) / 2
            if spans.contains(where: { middle >= $0.start && middle < $0.end }) { word.isCut = true }
            return word
        }
    }

    /// Photos and film inserts get the place and frame of one of them. Drawings and light effects keep their own.
    mutating func useLayout(of id: UUID) {
        guard let model = overlays.first(where: { $0.id == id }) else { return }
        for index in overlays.indices where overlays[index].isInsert {
            (overlays[index].layout, overlays[index].frame) = (model.layout, model.frame)
        }
    }

    /// Somebody's words are known, from a recording or from a commentary.
    var hasWords: Bool { media.values.contains { !$0.transcript.isEmpty } || audioClips.contains { $0.transcript?.isEmpty == false } }
    var hidesWords: Bool { media.values.contains { $0.transcript.contains { $0.isHidden == true } } || audioClips.contains { $0.transcript?.contains { $0.isHidden == true } ?? false } }
    var allWords: [TranscriptWord] { media.values.flatMap(\.transcript) + audioClips.flatMap { $0.transcript ?? [] } }

    // MARK: Structural edits

    /// Another picture in shots of the same length: everything above stays where it is.
    mutating func editPicture(_ change: (inout ProjectDocument) -> Void) {
        var copy = self
        change(&copy)
        if abs(copy.edl.duration - edl.duration) < 0.001 { self = copy } else { editTimeline(change) }
    }

    /// Runs an edit that changes the timeline and keeps overlays, titles, sounds and markers attached
    /// to the picture they were placed on.
    mutating func editTimeline(_ change: (inout ProjectDocument) -> Void) {
        let before = edl
        change(&self)
        let after = edl
        guard before != after, before.duration > 0 else { return }
        func moved(_ time: Double) -> Double { before.remap(time, to: after) }
        /// Where the film goes on when a moment is gone together with its shot. A hook taken from the same recording is not that place.
        func later(_ position: SourcePosition) -> Double? { after.keptTime(of: position, before: before) ?? after.place(after: position, in: before) }
        let (back, short) = returned(in: after, from: before, later: later)
        park(from: before, to: after, later: later)
        var known = Dictionary((displaced ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        /// - Parameter shrinks: loses the time that is cut out below it
        func place(_ id: UUID, _ start: Double, _ duration: Double, shrinks: Bool) -> (start: Double, duration: Double) {
            // A place kept from an earlier cut counts as long as nobody has moved the element since.
            let old = known[id].flatMap { abs($0.start - start) < 0.001 && abs($0.duration - duration) < 0.001 ? $0 : nil }
            known[id] = nil
            let length = old?.length ?? duration
            guard let from = old?.from ?? before.source(at: start), start < before.duration else { return (moved(start), duration) }
            let to = old?.to ?? (start + length < before.duration ? before.source(at: start + length) : nil)
            let newStart = after.keptTime(of: from, before: before) ?? (old == nil ? moved(start) : later(from) ?? moved(start))
            var newLength = length
            if shrinks, let to {
                // Without a place for its end it stays as long as it was seen.
                if let end = later(to) { if end > newStart { newLength = min(length, max(end - newStart, min(length, 0.5))) } } else { newLength = min(length, duration) }
            }
            if after.keptTime(of: from, before: before) == nil || newLength < length - 0.001 {
                known[id] = DisplacedElement(id: id, from: from, to: to, length: length, start: newStart, duration: newLength)
            }
            return (newStart, newLength)
        }
        for index in overlays.indices {
            let clip = overlays[index]
            (overlays[index].start, overlays[index].duration) = place(clip.id, clip.start, clip.duration, shrinks: clip.isInsert)
        }
        for index in titles.indices { titles[index].start = place(titles[index].id, titles[index].start, titles[index].duration, shrinks: false).start }

        let songs = audioClips.filter { $0.lane == .music }
        for index in markers.indices {
            guard markers[index].isBeat == true else { markers[index].time = moved(markers[index].time); continue }
            // A beat belongs to its music, wherever that goes.
            guard let song = songs.last(where: { $0.start <= markers[index].time + 0.01 }), song.start > 0.05 else { continue }
            markers[index].time += moved(song.start) - song.start
        }
        // Music from the first frame on stays; what starts later belongs to its scene.
        for index in audioClips.indices {
            let clip = audioClips[index]
            guard clip.lane.isBed, let shown = clip.duration else {
                if !clip.lane.isBed || clip.start > 0.05 { audioClips[index].start = place(clip.id, clip.start, clip.duration ?? 1, shrinks: false).start }
                continue
            }
            // Both ends of a bed belong to a scene, and both remember theirs. Otherwise two halves would play at once.
            let old = known[clip.id].flatMap { abs($0.start - clip.start) < 0.001 && abs($0.duration - shown) < 0.001 ? $0 : nil }
            known[clip.id] = nil
            guard let from = old?.from ?? before.source(at: clip.start) else { continue }
            let last = old?.to ?? (clip.start + shown < before.duration ? before.source(at: clip.start + shown) : nil)
            let length = old?.length ?? shown
            func kept(_ position: SourcePosition, _ time: Double) -> Double { after.keptTime(of: position, before: before) ?? moved(time) }
            let start = clip.start > 0.05 ? kept(from, clip.start) : clip.start
            let end = last.map { kept($0, clip.start + shown) } ?? moved(clip.start + shown)
            // Scenes that changed places can put the end in front of the start; then the length counts.
            (audioClips[index].start, audioClips[index].duration) = (start, end > start + 0.3 ? end - start : length)
            if after.keptTime(of: from, before: before) == nil || last.map({ after.keptTime(of: $0, before: before) == nil }) ?? false || end <= start + 0.3 {
                known[clip.id] = DisplacedElement(id: clip.id, from: from, to: last, length: length, start: start, duration: audioClips[index].duration ?? length)
            }
        }
        for element in short { known[element.id] = element }
        // The shot of a remembered place was deleted: the place is now where the next shot begins. The next edit would not find it any more.
        let shots = Set(clips.map(\.id))
        func settled(_ position: SourcePosition) -> SourcePosition? {
            guard !shots.contains(position.clipID), after.keptTime(of: position, before: before) == nil, let time = after.place(after: position, in: before) else { return position }
            return time < after.duration - 0.001 ? after.source(at: time) : nil
        }
        func settle(_ element: DisplacedElement) -> DisplacedElement {
            var element = element
            if let from = settled(element.from) { element.from = from }
            if let to = element.to {
                element.to = settled(to)
                // It ends with the film now.
                if element.to == nil { element.length = min(element.length, element.duration) }
            }
            return element
        }
        for id in Array(known.keys) { known[id] = known[id].map(settle) }
        displaced = known.isEmpty ? nil : known.values.sorted { $0.id.uuidString < $1.id.uuidString }
        audioClips += back.compactMap(\.audio)
        overlays += back.compactMap(\.overlay)
        titles += back.compactMap(\.title)
    }

    private mutating func park(from before: EditDecisionList, to after: EditDecisionList, later: (SourcePosition) -> Double?) {
        let recordings = Dictionary(clips.map { ($0.id, $0.mediaID) }, uniquingKeysWith: { first, _ in first })
        // Where the element stood in the recording, if nothing of what it covered is left.
        func place(_ start: Double, _ duration: Double) -> SourcePosition? {
            guard start < before.duration else { return nil }
            let end = min(start + duration, before.duration)
            for step in 0...8 {
                guard let position = before.source(at: start + (end - start) * (Double(step) + 0.5) / 9) else { return nil }
                // Another recording in the same shot keeps its texts.
                if let recording = recordings[position.clipID], recording != position.mediaID { return nil }
                if after.keptTime(of: position, before: before) != nil { return nil }
            }
            return before.source(at: (start + end) / 2)
        }
        /// An earlier cut may have moved and shortened it already. Its own place and length come back, not what was left of them.
        func original(_ id: UUID, _ start: Double, _ duration: Double) -> DisplacedElement? {
            displaced?.first { $0.id == id && abs($0.start - start) < 0.001 && abs($0.duration - duration) < 0.001 }
                ?? before.source(at: start).map { DisplacedElement(id: id, from: $0, to: start + duration < before.duration ? before.source(at: start + duration) : nil, length: duration, start: start, duration: duration) }
        }
        /// Cut word by word, an insert hangs over the next sentence with its shortest length. Nothing is left once both of its ends meet.
        func used(_ clip: OverlayClip) -> SourcePosition? {
            guard clip.isInsert, let old = displaced?.first(where: { $0.id == clip.id && abs($0.start - clip.start) < 0.001 && abs($0.duration - clip.duration) < 0.001 }), let to = old.to,
                  after.keptTime(of: old.from, before: before) == nil, let start = later(old.from), let end = later(to), abs(end - start) < 0.08 else { return nil }
            return old.from
        }
        var list = parked ?? []
        for clip in overlays { if let at = place(clip.start, clip.duration) ?? used(clip) { list.append(ParkedElement(place: at, lead: clip.duration / 2, overlay: clip, original: original(clip.id, clip.start, clip.duration))) } }
        // A chapter belongs to the film, not to one sentence: it moves to where the film goes on.
        // With its whole section gone it would lie on top of the next chapter, so it goes as well.
        let chapters = titles.filter { $0.isChapter == true }.sorted { $0.start < $1.start }
        func isWithoutPlace(_ title: TitleClip) -> Bool {
            guard title.isChapter == true, let start = before.source(at: title.start).flatMap(later), start <= after.duration - 1 else { return true }
            guard let next = chapters.first(where: { $0.start > title.start + 0.01 }), let follows = before.source(at: next.start).flatMap(later) else { return false }
            return follows - start < 1
        }
        for title in titles where isWithoutPlace(title) { if let at = place(title.start, title.duration) { list.append(ParkedElement(place: at, lead: title.duration / 2, title: title, original: original(title.id, title.start, title.duration))) } }
        for clip in audioClips where clip.lane == .sfx && !clip.isAutomatic {
            if let at = place(clip.start, clip.duration ?? 0.5) { list.append(ParkedElement(place: at, lead: (clip.duration ?? 0.5) / 2, audio: clip, original: original(clip.id, clip.start, clip.duration ?? 1))) }
        }
        let gone = Set(list.map(\.id))
        audioClips.removeAll { gone.contains($0.id) }
        overlays.removeAll { gone.contains($0.id) }
        titles.removeAll { gone.contains($0.id) }
        parked = list.isEmpty ? nil : list
    }

    /// Takes the elements whose scene is in the film again out of the waiting list.
    /// - Returns: `short` = those of which only a part is back
    private mutating func returned(in after: EditDecisionList, from before: EditDecisionList, later: (SourcePosition) -> Double?) -> (back: [ParkedElement], short: [DisplacedElement]) {
        guard let list = parked else { return ([], []) }
        var back: [ParkedElement] = []
        var short: [DisplacedElement] = []
        var waiting: [ParkedElement] = []
        for var element in list {
            let first = element.original.flatMap { after.keptTime(of: $0.from, before: before) }
            let middle = after.keptTime(of: element.place, before: before)
            // Any part of what it covered brings it back, over that part.
            let hasPart = element.original.map { old -> Bool in
                guard let to = old.to, let first = clips.firstIndex(where: { $0.id == old.from.clipID }), let last = clips.firstIndex(where: { $0.id == to.clipID }), first <= last else { return false }
                // A sentence may go through several shots.
                return clips[first...last].contains { clip in
                    let start = clip.id == old.from.clipID ? old.from.time : clip.sourceStart
                    let end = clip.id == to.clipID ? to.time : clip.sourceEnd
                    guard end > start + 0.05 else { return false }
                    // Dense enough for a single short word
                    let steps = min(max(9, Int((end - start) / 0.12)), 400)
                    return (0..<steps).contains { after.keptTime(of: SourcePosition(mediaID: clip.mediaID, clipID: clip.id, time: start + (end - start) * (Double($0) + 0.5) / Double(steps)), before: before) != nil }
                }
            } ?? false
            // The same test as for hiding: a sliver at its very beginning does not bring it back as a flash.
            guard middle != nil || hasPart || first != nil && element.original?.to == nil else { waiting.append(element); continue }
            let start = max(0, first ?? element.original.flatMap { later($0.from) } ?? (middle ?? 0) - element.lead)
            element.overlay?.start = start
            element.title?.start = start
            element.audio?.start = start
            if var old = element.original {
                var length = old.length
                if element.overlay?.isInsert == true, let to = old.to, let end = later(to), end > start { length = min(length, max(end - start, min(length, 0.5))) }
                element.overlay?.duration = length
                if first == nil || length < old.length - 0.001 {
                    (old.start, old.duration) = (start, length)
                    short.append(old)
                }
            }
            element.original = nil
            back.append(element)
        }
        parked = waiting.isEmpty ? nil : waiting
        return (back, short)
    }

    /// Splits the clip under the playhead. Returns the new right-hand clip.
    @discardableResult
    mutating func split(at time: Double) -> UUID? {
        guard let position = edl.source(at: time),
              let index = clips.firstIndex(where: { $0.id == position.clipID }) else { return nil }
        let clip = clips[index]
        guard clip.map.time(ofSource: position.time) > 0.1, clip.map.duration - clip.map.time(ofSource: position.time) > 0.1 else { return nil }
        var right = clip
        right.id = UUID()
        right.trim(start: position.time)
        right.transition = ClipTransition(kind: .cut, duration: motion.defaultTransition.duration)
        right.audioOffset = 0
        clips[index].trim(end: position.time)
        clips.insert(right, at: index + 1)
        // Places remembered from earlier cuts belong to the shot that shows them now.
        func moved(_ place: SourcePosition) -> SourcePosition {
            place.clipID == clip.id && place.time >= position.time ? SourcePosition(mediaID: place.mediaID, clipID: right.id, time: place.time) : place
        }
        if var list = displaced {
            for place in list.indices { (list[place].from, list[place].to) = (moved(list[place].from), list[place].to.map(moved)) }
            displaced = list
        }
        if var list = parked {
            for place in list.indices {
                list[place].place = moved(list[place].place)
                if var old = list[place].original {
                    (old.from, old.to) = (moved(old.from), old.to.map(moved))
                    list[place].original = old
                }
            }
            parked = list
        }
        return right.id
    }

    /// The quick cut: what lies between a moment and the nearest joint before or behind it goes away. A shortened pause and words cut in the text are joints as well.
    /// - Returns: `false` when the moment stands at the joint already
    mutating func cutToJoint(at time: Double, isStart: Bool) -> Bool {
        guard let place = edl.source(at: time), let shot = clips.first(where: { $0.id == place.clipID }) else { return false }
        let pieces = edl.segments.filter { $0.clipID == shot.id }
        guard let index = pieces.lastIndex(where: { $0.sourceStart <= place.time + 0.001 }) else { return false }
        let edge = isStart ? pieces[index].sourceStart : pieces[index].sourceEnd
        let way = shot.map.time(ofSource: place.time) - shot.map.time(ofSource: edge)
        guard abs(way) > 0.5 / Double(max(1, frameRate)) else { return false }
        if index == (isStart ? 0 : pieces.count - 1) {
            moveEdge(of: shot.id, isStart: isStart, by: way)
            return true
        }
        // The joint lies inside of the shot: what was before it, or comes after it, stays in the film.
        let other = isStart ? pieces[index - 1].sourceEnd : pieces[index + 1].sourceStart
        var isDone = false
        editTimeline { film in
            guard let right = film.split(at: time) else { return }
            film.clips.update(isStart ? shot.id : right) { if isStart { $0.trim(end: other) } else { $0.trim(start: other) } }
            isDone = true
        }
        return isDone
    }

    /// Moves one edge of a shot, counted from the edge that is seen: a shortened pause may hide the real one.
    mutating func moveEdge(of id: UUID, isStart: Bool, by seconds: Double) {
        guard let shot = clips.first(where: { $0.id == id }), let item = media[shot.mediaID] else { return }
        let pieces = edl.segments.filter { $0.clipID == id }
        let (from, to) = (pieces.first?.sourceStart ?? shot.sourceStart, pieces.last?.sourceEnd ?? shot.sourceEnd)
        func moved(_ edge: Double) -> Double { shot.map.source(at: shot.map.time(ofSource: edge) + seconds) }
        let isLonger = isStart ? seconds < 0 : seconds > 0
        var target = isStart ? min(max(0, moved(from)), to - 0.2) : max(min(item.duration, moved(to)), from + 0.2)
        if isLonger {
            // Words that were cut stay cut: the edge steps over them.
            var words = item
            (words.pauseCuts, words.joinCuts) = ([], nil)
            var wanted = abs(target - (isStart ? from : to))
            let free = isStart ? Array(TimeSpan(start: 0, end: from).subtracting(words.effectiveCuts).reversed()) : TimeSpan(start: to, end: item.duration).subtracting(words.effectiveCuts)
            for span in free where wanted > 0.0001 {
                var step = min(wanted, span.duration)
                // Behind a cut the first piece has to be long enough to be shown at all.
                if isStart ? span.end < from - 0.001 : span.start > to + 0.001 { step = max(step, min(span.duration, EditDecisionList.minimumSegment + 0.02)) }
                target = isStart ? span.end - step : span.start + step
                wanted -= step
            }
        }
        editTimeline { document in
            let opened = isStart ? TimeSpan(start: target, end: from) : TimeSpan(start: to, end: target)
            if isLonger, opened.duration > 0 {
                // What comes into the shot is wanted, silent or not.
                document.media[shot.mediaID]?.pauseCuts = item.pauseCuts.flatMap { $0.subtracting([opened]) }
                document.media[shot.mediaID]?.joinCuts = item.joinCuts?.flatMap { $0.subtracting([opened]) }
            }
            // What is only hidden stays in the shot, so that it can come back.
            let edge = isStart ? (isLonger ? min(shot.sourceStart, target) : target) : (isLonger ? max(shot.sourceEnd, target) : target)
            document.clips.update(id) { if isStart { $0.trim(start: edge) } else { $0.trim(end: edge) } }
        }
    }

    mutating func setCut(_ isCut: Bool, words ids: Set<UUID>, in mediaID: UUID, keepsSilence: Bool = false) {
        editTimeline { document in document.media[mediaID]?.setCut(isCut, words: ids, keepsSilence: keepsSilence) }
    }

    /// Recordings whose sound is in the film
    var heardMedia: Set<UUID> { Set(clips.map(\.mediaID)).union(overlays.filter { $0.volume > 0 }.map(\.mediaID)) }

    /// Parts of a recording that no shot shows: they were deleted, or trimmed away
    func unusedSpans(of mediaID: UUID) -> [TimeSpan] {
        guard let item = media[mediaID] else { return [] }
        let shots = clips.filter { $0.mediaID == mediaID }.map(\.sourceRange)
        return shots.isEmpty ? [] : TimeSpan(start: 0, end: item.duration).subtracting(shots)
    }

    /// What was deleted from the film is not offered again.
    func wordsInFilm(of item: MediaItem) -> [TranscriptWord] {
        let unused = unusedSpans(of: item.id)
        return item.transcript.map { word in
            var word = word
            let middle = (word.start + word.end) / 2
            if unused.contains(where: { $0.start <= middle && $0.end > middle }) { word.isCut = true }
            return word
        }
    }

    /// The spoken words once more in front of everything else.
    @discardableResult
    mutating func putFirst(words ids: Set<UUID>, of mediaID: UUID) -> UUID? {
        guard let words = media[mediaID]?.transcript.filter({ ids.contains($0.id) && !$0.isCut }), let first = words.first, let last = words.last else { return nil }
        // A sentence may be split into several shots, for a step closer. The run of shots that shows most of it counts.
        func isShown(_ word: TranscriptWord, _ clip: VideoClip) -> Bool { word.start < clip.sourceEnd - 0.01 && word.end > clip.sourceStart + 0.01 }
        var best: (shots: [VideoClip], count: Int) = ([], 0)
        for index in clips.indices where clips[index].mediaID == mediaID && words.contains(where: { isShown($0, clips[index]) }) {
            var run = [clips[index]]
            for next in clips[(index + 1)...] {
                guard next.mediaID == mediaID, next.sourceStart >= run[run.count - 1].sourceEnd - 0.05, words.contains(where: { isShown($0, next) }) else { break }
                run.append(next)
            }
            let count = words.filter { word in run.contains { isShown(word, $0) } }.count
            if count > best.count { best = (run, count) }
        }
        guard !best.shots.isEmpty else { return nil }
        let new = best.shots.enumerated().map { index, shot -> VideoClip in
            var clip = shot
            clip.id = UUID()
            if index == 0 {
                (clip.transition, clip.audioOffset) = (ClipTransition(), 0)
                clip.trim(start: max(clip.sourceStart, first.start - 0.1))
            }
            if index == best.shots.count - 1 { clip.trim(end: min(clip.sourceEnd, last.end + 0.15)) }
            return clip
        }
        editTimeline { $0.clips.insert(contentsOf: new, at: 0) }
        return new[0].id
    }

    /// Recomputes the sounds that accompany inserts, titles, emphasised words and transitions.
    /// A progress bar or a frame of the picture ends with the film, whatever its length becomes. Somebody who trims it by hand has decided.
    mutating func stretchWholeFilm(since old: ProjectDocument) {
        guard overlays.contains(where: { $0.fillsFilm == true }), overlays != old.overlays || clips != old.clips || media != old.media else { return }
        let length = edl.duration
        let isSame = abs(length - old.edl.duration) < 0.001
        for index in overlays.indices where overlays[index].fillsFilm == true {
            let before = old.overlays.first { $0.id == overlays[index].id }
            // Shortened by hand. Only just switched on, it does change its length.
            if isSame, let before, before.fillsFilm == true, abs(before.duration - overlays[index].duration) > 0.001 || abs(before.start - overlays[index].start) > 0.001 { overlays[index].fillsFilm = nil; continue }
            if let before, before.start < 0.001 { overlays[index].start = 0 }
            overlays[index].duration = max(0.1, length - overlays[index].start)
        }
    }

    /// - Parameter known: loudness and loudest moment of the sounds
    mutating func refreshAutoSFX(catalog: [AudioAssetRef.ID: AudioAssetRef], known: [String: LibrarySound] = [:]) {
        audioClips.removeAll { $0.lane == .sfx && $0.isAutomatic }
        guard sfx.isEnabled else { return }
        let edl = self.edl
        var planned: [(time: Double, sound: String)] = []
        if let sound = sfx.overlaySound { planned += overlays.filter { $0.needsFilm != true && $0.fillsFilm != true }.map { ($0.start, sound) } }
        if let sound = sfx.titleSound { planned += titles.map { ($0.start, sound) } }
        if let sound = sfx.transitionSound {
            planned += edl.segments.filter { $0.transition.kind != .cut }.map { ($0.start, sound) }
        }
        if let sound = sfx.emphasisSound, captionsVisible {
            // Few words are emphasised; the others need no place on the timeline.
            let spoken = media.mapValues { item in
                var item = item
                item.transcript = item.transcript.filter(\.isEmphasized)
                return item
            }
            planned += edl.captionWords(media: spoken).map { ($0.start, sound) }
        }
        var lastTime = -Double.infinity
        var used: [String: Int] = [:]
        for event in planned.sorted(by: { $0.time < $1.time }) where event.time < edl.duration {
            guard event.time - lastTime >= 0.35, let first = catalog[event.sound] else { continue }
            // The same click ten times in a row sounds like a machine.
            let turns = sfx.isVaried == false ? [first] : [first] + (AutoSFXSettings.relatives[event.sound] ?? []).compactMap { catalog[$0] }
            let asset = turns[used[event.sound, default: 0] % turns.count]
            used[event.sound, default: 0] += 1
            let sound = known[asset.id]
            let volume = min(1, sfx.volume * (sound?.effectGain ?? 1))
            var clip = AudioClip.effect(asset, at: event.time, peak: sound?.peak ?? 0, volume: volume)
            clip.isAutomatic = true
            audioClips.append(clip)
            lastTime = event.time
        }
    }

    // MARK: Reel template

    /// Builds the timeline from the filled slots.
    mutating func buildFromSlots() {
        clips = []
        overlays = []
        titles = []
        var pendingInserts: [(clipCount: Int, slot: ReelSlot, item: MediaItem)] = []
        for slot in slots {
            guard let mediaID = slot.mediaID, let item = media[mediaID] else { continue }
            if slot.role == .insert || item.kind == .image {
                pendingInserts.append((clips.count, slot, item))
            } else {
                // Spoken slots keep the whole take: the user trims by transcript later.
                let transition = clips.isEmpty ? ClipTransition(kind: .cut, duration: motion.defaultTransition.duration)
                                               : motion.defaultTransition
                clips.append(VideoClip(mediaID: mediaID, sourceStart: 0, sourceEnd: item.duration, transition: transition))
            }
        }
        // An insert covers the end of the clip before it, so the voice keeps going underneath.
        let edl = self.edl
        for insert in pendingInserts {
            let anchor = clips.indices.contains(insert.clipCount - 1) ? clips[insert.clipCount - 1].id : clips.first?.id
            guard let last = edl.segments.last(where: { $0.clipID == anchor }) else { continue }
            let first = edl.segments.first { $0.clipID == anchor }?.start ?? 0
            var length = min(insert.slot.suggestedDuration, (last.end - first) * 0.6)
            if insert.item.kind == .video { length = min(length, insert.item.duration) }
            overlays.append(OverlayClip(mediaID: insert.item.id, start: max(first, last.end - length - 0.4),
                                        duration: length, layout: overlayLayout, frame: overlayFrame))
        }
    }

    var usedFileNames: Set<String> {
        Set(media.values.map(\.fileName) + media.values.compactMap { $0.externalAudio?.fileName })
    }
}

/// Where an insert or a text stood before a part of its scene was cut.
struct DisplacedElement: Codable, Sendable, Equatable, Identifiable {
    var id: UUID
    var from: SourcePosition
    var to: SourcePosition?
    var length: Double
    /// What the cut made of it. Other values mean that it was moved by hand since.
    var start: Double
    var duration: Double
}

/// An insert or a text that waits for its scene.
struct ParkedElement: Codable, Sendable, Equatable, Identifiable {
    /// Middle of the element in the recording
    var place: SourcePosition
    /// From the start of the element to this place
    var lead: Double
    var overlay: OverlayClip?
    var title: TitleClip?
    var audio: AudioClip?
    /// Its place and length from before earlier cuts
    var original: DisplacedElement?
    var id: UUID? { overlay?.id ?? title?.id ?? audio?.id }
}

extension AudioAssetRef: Identifiable {
    var id: String { catalogID ?? path }
    /// Bundled sounds are named after their catalogue id: "Ambient/soft_rain.wav" -> "soft_rain".
    var catalogID: String? {
        guard origin == .bundled, let file = path.split(separator: "/").last else { return nil }
        return file.split(separator: ".").first.map(String.init)
    }
}

extension Array where Element: Identifiable {
    mutating func update(_ id: Element.ID, _ change: (inout Element) -> Void) {
        guard let index = firstIndex(where: { $0.id == id }) else { return }
        change(&self[index])
    }
}

extension ProjectDocument {
    /// Inserts that hide the shot below them, or a part of it
    var covering: [OverlayClip] { overlays.filter { $0.isGraphic != true && $0.needsFilm != true && $0.blend == nil } }

    /// What lies below the captions at some moments, and where in it.
    func surfaces(at times: [Double], edl: EditDecisionList) -> [(id: UUID, time: Double)?] {
        let inserts = covering
        // One recording cut into many pieces is still one picture. Pieces with something of their own belong together when they have the same.
        var groups: [String: UUID] = [:]
        var owners: [UUID: UUID] = [:]
        for clip in clips where clip.look != nil || clip.color != nil || clip.crop != nil || clip.backdrop != Backdrop() || clip.cutout != Cutout() || clip.transform != TransformTrack() || clip.fitsWholeFrame || clip.isMirrored == true {
            let shape = "\(clip.fitsWholeFrame)\(clip.isMirrored == true)"
            let place = shape + "\(clip.mediaID)\(String(describing: clip.crop))\(clip.transform)\(clip.backdrop)\(clip.cutout)"
            let colour = "\(String(describing: clip.look))\(String(describing: clip.lookIntensity))\(String(describing: clip.color))"
            let group = groups[place + colour] ?? clip.id
            groups[place + colour] = group
            owners[clip.id] = group
        }
        return times.map { time in
            if let insert = inserts.last(where: { time >= $0.start && time < $0.end }) { return (insert.id, time - insert.start) }
            return edl.source(at: time).map { (owners[$0.clipID] ?? $0.mediaID, $0.time) }
        }
    }

    /// Captions that need no automatic shade. On a surface nobody has looked at they keep it.
    /// - Parameter edl: of this film, when it is known already
    func clearCaptions(among cues: [CaptionCue], edl: EditDecisionList? = nil) -> Set<UUID> {
        guard let shadeTries, shadeTries.contains(where: \.isClear) else { return [] }
        let (tries, edl) = (Dictionary(grouping: shadeTries, by: \.surface), edl ?? self.edl)
        // A caption that runs over the edge of an insert has to be readable on both sides.
        let moments = cues.flatMap { cue in [min(cue.start + 0.05, cue.end), (cue.start + cue.end) / 2, max(cue.end - 0.05, cue.start)] }
        let isClear = surfaces(at: moments, edl: edl).map { place -> Bool in
            guard let place, let near = tries[place.id]?.min(by: { abs($0.time - place.time) < abs($1.time - place.time) }) else { return false }
            return near.isClear
        }
        return Set(cues.enumerated().filter { isClear[$0.offset * 3] && isClear[$0.offset * 3 + 1] && isClear[$0.offset * 3 + 2] }.map(\.element.id))
    }
}

extension TitleClip {
    /// Spoken words that are on the screen together with the title and may repeat it
    func wordsBelow(among cues: [CaptionCue]) -> Set<UUID> {
        Set(cues.filter { $0.start < start + duration && $0.end > start }.flatMap(\.words).filter { word in
            let middle = (word.start + word.end) / 2
            return middle >= start && middle < start + duration
        }.map(\.id))
    }
}

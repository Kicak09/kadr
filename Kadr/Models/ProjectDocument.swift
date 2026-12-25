import Foundation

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
    var slots: [ReelSlot] = []

    var look: LookParameters
    /// 0...1, strength of the look as a whole
    var lookIntensity: Double = 1
    var captionStyle: CaptionStyle
    var titleStyle: CaptionStyle
    var captionsVisible = true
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

    var edl: EditDecisionList { EditDecisionList(clips: clips, media: media) }

    func captionCues(using edl: EditDecisionList) -> [CaptionCue] {
        CaptionBuilder.cues(from: edl.captionWords(media: media), maxWords: captionStyle.maxWordsPerCue,
                            maxCharacters: aspect.isVertical ? 38 : 64)
    }

    /// New words for one caption. Only the text changes, never the film.
    mutating func rewrite(_ cue: CaptionCue, as text: String) {
        let ids = cue.words.map(\.id)
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty, let first = ids.first, let mediaID = media.first(where: { $0.value.transcript.contains { $0.id == first } })?.key else { return }
        // More words than before share the time of the last one, fewer leave their time to it.
        if words.count > ids.count { words = Array(words.prefix(ids.count - 1)) + [words.dropFirst(ids.count - 1).joined(separator: " ")] }
        let removed = Set(ids.dropFirst(words.count))
        let end = media[mediaID]?.transcript.first { $0.id == ids.last }?.end
        media[mediaID]?.transcript.removeAll { removed.contains($0.id) }
        for index in media[mediaID]?.transcript.indices ?? 0..<0 {
            guard let place = ids.firstIndex(of: media[mediaID]?.transcript[index].id ?? UUID()) else { continue }
            media[mediaID]?.transcript[index].text = words[place]
            if place == words.count - 1, !removed.isEmpty, let end { media[mediaID]?.transcript[index].end = end }
        }
    }

    mutating func hideWords(_ ids: Set<UUID>, _ isHidden: Bool) {
        for key in Array(media.keys) {
            for index in media[key]?.transcript.indices ?? 0..<0 where ids.contains(media[key]?.transcript[index].id ?? UUID()) {
                media[key]?.transcript[index].isHidden = isHidden ? true : nil
            }
        }
    }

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
        for index in overlays.indices where overlays[index].blend == nil && overlays[index].animation == nil { overlays[index].frame = recipe.overlayFrame }

        // Keep the footage already placed in slots.
        let assigned = slots.map(\.mediaID)
        slots = recipe.slots
        for index in slots.indices where index < assigned.count { slots[index].mediaID = assigned[index] }

        audioClips.removeAll { $0.isAutomatic && $0.lane.isBed }
        if let id = recipe.ambientSound, let asset = catalog[id] {
            audioClips.append(AudioClip(lane: .ambient, asset: asset, volume: recipe.ambientVolume,
                                        fadeIn: 1.2, fadeOut: 2, loops: true, isAutomatic: true))
        }
        if let id = recipe.musicSound, let asset = catalog[id] {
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
            ambientSound: ambient?.asset.catalogID, ambientVolume: ambient?.volume ?? 0.2,
            musicSound: music?.asset.catalogID, musicVolume: music?.volume ?? 0.3,
            ducking: ducking, sfx: sfx, overlayFrame: overlayFrame, overlayLayout: overlayLayout,
            slots: emptySlots)
    }

    /// No cuts, texts or inserts yet: a style may still set the pace.
    var isUntouched: Bool {
        titles.isEmpty && overlays.isEmpty && Set(clips.map(\.mediaID)).count == clips.count
            && !media.values.contains { $0.transcript.contains(where: \.isCut) || !$0.pauseCuts.isEmpty }
    }

    /// Chapters for the description on YouTube, from the titles of the film.
    var chapters: String {
        var result: [(time: Double, name: String)] = []
        for title in titles.sorted(by: { $0.start < $1.start }) where title.start - (result.last?.time ?? -10) >= 10 {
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
        for index in overlays.indices where overlays[index].animation == nil && overlays[index].blend == nil {
            (overlays[index].layout, overlays[index].frame) = (model.layout, model.frame)
        }
    }

    // MARK: Structural edits

    /// Runs an edit that changes the timeline and keeps overlays, titles, sounds and markers attached
    /// to the picture they were placed on.
    mutating func editTimeline(_ change: (inout ProjectDocument) -> Void) {
        let before = edl
        change(&self)
        let after = edl
        guard before != after, before.duration > 0 else { return }
        func moved(_ time: Double) -> Double { before.remap(time, to: after) }
        let back = returned(in: after)
        park(from: before, to: after)
        for index in overlays.indices { overlays[index].start = moved(overlays[index].start) }
        for index in titles.indices { titles[index].start = moved(titles[index].start) }
        for index in markers.indices where markers[index].isBeat != true { markers[index].time = moved(markers[index].time) }
        // Music from the first frame on stays; what starts later belongs to its scene.
        for index in audioClips.indices where !audioClips[index].lane.isBed || audioClips[index].start > 0.05 {
            audioClips[index].start = moved(audioClips[index].start)
        }
        overlays += back.compactMap(\.overlay)
        titles += back.compactMap(\.title)
    }

    private mutating func park(from before: EditDecisionList, to after: EditDecisionList) {
        // Where the element stood in the recording, if nothing of what it covered is left.
        func place(_ start: Double, _ duration: Double) -> SourcePosition? {
            guard start < before.duration else { return nil }
            let end = min(start + duration, before.duration)
            for step in 0...8 {
                guard let position = before.source(at: start + (end - start) * (Double(step) + 0.5) / 9) else { return nil }
                // Another recording in the same shot keeps its texts.
                if let clip = clips.first(where: { $0.id == position.clipID }), clip.mediaID != position.mediaID { return nil }
                if after.keptTime(of: position) != nil { return nil }
            }
            return before.source(at: (start + end) / 2)
        }
        var list = parked ?? []
        for clip in overlays { if let at = place(clip.start, clip.duration) { list.append(ParkedElement(place: at, lead: clip.duration / 2, overlay: clip)) } }
        for title in titles { if let at = place(title.start, title.duration) { list.append(ParkedElement(place: at, lead: title.duration / 2, title: title)) } }
        let gone = Set(list.map(\.id))
        overlays.removeAll { gone.contains($0.id) }
        titles.removeAll { gone.contains($0.id) }
        parked = list.isEmpty ? nil : list
    }

    /// Takes the elements whose scene is in the film again out of the waiting list.
    private mutating func returned(in after: EditDecisionList) -> [ParkedElement] {
        guard let list = parked else { return [] }
        var back: [ParkedElement] = []
        var waiting: [ParkedElement] = []
        for var element in list {
            guard let middle = after.keptTime(of: element.place) else { waiting.append(element); continue }
            element.overlay?.start = max(0, middle - element.lead)
            element.title?.start = max(0, middle - element.lead)
            back.append(element)
        }
        parked = waiting.isEmpty ? nil : waiting
        return back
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
        return right.id
    }

    mutating func setCut(_ isCut: Bool, words ids: Set<UUID>, in mediaID: UUID) {
        editTimeline { document in
            guard var item = document.media[mediaID] else { return }
            for index in item.transcript.indices where ids.contains(item.transcript[index].id) {
                item.transcript[index].isCut = isCut
            }
            document.media[mediaID] = item
        }
    }

    /// Recomputes the sounds that accompany inserts, titles, emphasised words and transitions.
    mutating func refreshAutoSFX(catalog: [AudioAssetRef.ID: AudioAssetRef]) {
        audioClips.removeAll { $0.lane == .sfx && $0.isAutomatic }
        guard sfx.isEnabled else { return }
        let edl = self.edl
        var planned: [(time: Double, sound: String)] = []
        if let sound = sfx.overlaySound { planned += overlays.map { ($0.start, sound) } }
        if let sound = sfx.titleSound { planned += titles.map { ($0.start, sound) } }
        if let sound = sfx.transitionSound {
            planned += edl.segments.filter { $0.transition.kind != .cut }.map { ($0.start, sound) }
        }
        if let sound = sfx.emphasisSound, captionsVisible {
            planned += edl.captionWords(media: media).filter(\.isEmphasized).map { ($0.start, sound) }
        }
        var lastTime = -Double.infinity
        for event in planned.sorted(by: { $0.time < $1.time }) where event.time < edl.duration {
            guard event.time - lastTime >= 0.35, let asset = catalog[event.sound] else { continue }
            audioClips.append(AudioClip(lane: .sfx, asset: asset, start: event.time, volume: sfx.volume, isAutomatic: true))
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

/// An insert or a text that waits for its scene.
struct ParkedElement: Codable, Sendable, Equatable, Identifiable {
    /// Middle of the element in the recording
    var place: SourcePosition
    /// From the start of the element to this place
    var lead: Double
    var overlay: OverlayClip?
    var title: TitleClip?
    var id: UUID? { overlay?.id ?? title?.id }
}

extension AudioAssetRef: Identifiable {
    var id: String { catalogID ?? path }
    /// Bundled sounds are named after their catalogue id: "Ambient/soft_rain.wav" -> "soft_rain".
    var catalogID: String? {
        guard origin == .bundled, let file = path.split(separator: "/").last else { return nil }
        return file.split(separator: ".").first.map(String.init)
    }
}

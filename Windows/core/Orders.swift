import Foundation

// Everything the window can ask for. The work itself is done by the shared code.

extension Session {
    func run(_ name: String, _ order: Order) throws -> Any? {
        switch name {
        // Player
        case "toggle": state.preview.togglePlayback()
        case "pause": state.preview.pause()
        case "seek": state.preview.seek(to: try order.number("time"))
        case "step":
            let rate = Double(max(1, state.document.frameRate))
            state.preview.pause()
            state.preview.seek(to: ((state.preview.currentTime * rate).rounded() + (try order.number("frames"))) / rate)
        case "back": state.preview.jumpBack()
        case "faster": state.preview.playFaster()
        case "tempo": state.preview.tempo = state.preview.tempo.next
        case "jump": state.jumpToCut(try order.number("direction") < 0 ? -1 : 1)
        case "plan":
            // Which part of which file belongs to which moment
            guard let build = state.preview.build else { return nil }
            return try JSONEncoder().encode(Plan(build))
        case "filmPlan":
            guard let build = Films.all[Int(try order.number("film"))]?.build else { return nil }
            return try JSONEncoder().encode(Plan(build))
        case "missingMasks": return missingMasks()
        case "forgetFilm":
            let film = Int(try order.number("film"))
            forget(film: Int32(film))
            Films.release(film)

        // Timeline
        case "select": state.selection = TimelineSelection(order["selection"])
        case "tapBar":
            let selection = TimelineSelection(order["selection"])
            state.selection = selection
            guard let bar = state.timelineContent.bars.first(where: { $0.selection == selection }) else { return nil }
            state.reveal(TimeSpan(start: bar.start, end: bar.end), atRest: bar.lane == .titles || bar.lane == .overlays, tapped: bar.lane == .sfx ? nil : try order.number("time"))
        case "zoom": state.setTimelineZoom(try order.number("value"))
        case "zoomBy": state.zoomTimeline(try order.number("factor"))
        case "showWhole": state.showWholeTimeline()
        case "split": state.splitAtPlayhead()
        case "trimHere": state.trimHere(isStart: order.isOn("isStart"))
        case "trimToPlayhead": state.trimToPlayhead(isStart: order.isOn("isStart"))
        case "delete": state.deleteSelection()
        case "undo": state.undo()
        case "redo": state.redo()
        case "copy": if state.selectedElementID == nil, !state.isPicking { state.copyEverythingHere() } else { state.copySelection() }
        case "paste": state.paste()
        case "pasteLook": state.pasteLook()
        case "duplicate": state.duplicateSelection()
        case "marker": state.addMarker()
        case "moveClip": state.moveClip(try order.id(), to: Int(try order.number("index")))
        case "toggleLane", "toggleLock", "solo":
            let code = try order.text("lane")
            guard let lane = TimelineLane.allCases.first(where: { $0.code == code }) else { return nil }
            if name == "toggleLane" { state.toggleLane(lane) } else if name == "toggleLock" { state.toggleLock(lane) } else { state.listenOnly(to: lane) }
        case "hold": hold = TimelineHold(state, bar: try order.id(), kind: try order.text("kind"))
        case "holdMove":
            guard let now = hold else { return nil }
            now.move(by: try order.number("seconds"), in: state)
            touchTimeline()
            return now.target.map { ["target": $0] } ?? [String: Double]()
        case "holdEnd":
            let last = hold
            hold = nil
            last?.end(in: state)
            // The rows may lie closer again.
            touchTimeline()
        case "pick": state.isPicking || order.isOn("ends") ? state.endPicking() : state.beginPicking(Set(order.ids()))
        case "togglePick": state.togglePick(try order.id())

        // Film
        case "importFiles":
            let target: AppState.ImportTarget = switch order["target"] as? String { case "overlay": .overlay; case "library": .library; default: .mainTrack }
            state.importFiles(order.urls(), to: target)
        case "placeMedia": state.placeMedia(try order.id(), at: order["target"] as? String == "overlay" ? .overlay : .mainTrack)
        case "removeMedia": state.removeMedia(try order.id())
        case "relink": if let url = order.urls().first { state.relink(try order.id(), to: url) }
        case "format": if let aspect = AspectPreset(rawValue: try order.text("aspect")) { state.setFormat(aspect) }
        case "change": try change(order)
        case "cancelImport": state.cancelImport()
        case "cancelJob": state.cancelJob()
        case "crop":
            let selection = state.selection
            state.selection = TimelineSelection(order["selection"]) ?? selection
            state.applyCrop(try order.value("area", as: CropArea.self))
        case "cropTarget":
            state.beginCrop()
            defer { state.sheet = nil }
            guard let target = state.cropTarget else { return nil }
            var value: [String: Any] = ["file": AppFolders.media.appendingPathComponent(target.item.fileName).path, "isImage": target.item.kind == .image, "time": target.time, "width": target.item.width, "height": target.item.height]
            if let area = target.area { value["area"] = ["x": area.x, "y": area.y, "width": area.width, "height": area.height] }
            return value
        case "speed": state.setSpeed(ClipSpeed(rate: min(max(try order.number("rate"), ClipSpeed.range.lowerBound), ClipSpeed.range.upperBound)), of: try order.id())
        case "overlaySpeed": state.setOverlaySpeed(try order.number("rate"), of: try order.id())
        case "autoLook":
            state.run(L.Jobs.colors) { _ in
                let proposal = try await self.state.analyzeLook()
                self.state.edit { ($0.look, $0.lookIntensity) = (proposal.look, 1) }
            }
        case "matchColor": state.matchColor(of: try order.id())

        // Elements
        case "addTitle": state.addTitle(try order.text("text"), behindSpeaker: order.isOn("behind"))
        case "addPackTitle":
            let (pack, id) = (try pack(order), try order.text("title"))
            if let title = pack.titles.first(where: { $0.id == id }) { state.addPackTitle(title) }
        case "addGraphic":
            let (pack, id) = (try pack(order), try order.text("graphic"))
            if let graphic = pack.graphics.first(where: { $0.id == id }) { state.addGraphic(graphic, of: pack) }
        case "addPackEffect":
            let (pack, id) = (try pack(order), try order.text("effect"))
            if let effect = pack.effects.first(where: { $0.id == id }) { state.addEffect(effect, of: pack) }
        case "addEffect": if let kind = FilmEffect.Kind(rawValue: try order.text("kind")) { state.addEffect(kind, area: (order["area"] as? String).flatMap(FilmEffect.Area.init), sparesPerson: order.isOn("sparesPerson")) }
        case "chooseLook": state.choose(look: try order.value("look", as: LookParameters.self))
        case "removeShotLook": state.removeShotLook(try order.id())
        case "applyStyle":
            let id = try order.text("style")
            if let style = state.recipes.first(where: { $0.id == id }) { state.applyRecipe(style) }
        case "saveStyle": state.saveRecipe(named: try order.text("text"))
        case "matchToFilm": state.matchSelectionToFilm()
        case "loadColors": Task { await state.loadFilmColors() }
        case "turn": state.turnSelection()
        case "mirror": state.mirrorSelection()
        case "moveHere": state.moveSelectionHere()
        case "lengthen": state.lengthenSelection(by: try order.number("seconds"))
        case "cameraMove": if let move = CameraMove(rawValue: try order.text("move")) { state.applyCameraMove(move) }
        case "transform":
            // Every step begins with the place the element had when it was taken.
            let (start, key) = (try order.value("start", as: FrameTransform.self), try order.text("key"))
            let value = try order.value("value", as: Shift.self)
            state.placeSelection(key) { $0 = start; value.apply(&$0) }
        case "startTransform":
            state.preview.pause()
            guard let track = state.selectedTransform else { return nil }
            return try JSONEncoder().encode(track.value(at: state.transformTime))
        case "tapCanvas": state.preview.pause(); state.tapCanvas(CGPoint(x: try order.number("x"), y: try order.number("y")))
        case "resetTransform": state.editTransform { $0 = TransformTrack() }

        // Sound
        case "addSound": if let sound = try sound(order) { state.addSound(sound) }
        case "listen": if let sound = try sound(order) { state.listen(to: sound) }
        case "tryUnderVoice": if let sound = try sound(order) { state.tryUnderVoice(sound) }
        case "stopListening": state.stopListening()
        case "soundEnded": AVAudioPlayer.ended()
        case "favorite": if let sound = try sound(order) { state.audioLibrary.toggleFavorite(sound) }
        case "deleteSound": if let sound = try sound(order) { state.audioLibrary.delete(sound) }
        case "voicePreset": if let preset = VoicePreset(rawValue: try order.text("preset")) { state.edit { ($0.voice.preset, $0.voice.mastering) = (preset, preset.settings) } }
        case "importSounds":
            guard let lane = AudioLane(rawValue: order["lane"] as? String ?? "music") else { return nil }
            let sounds = try state.audioLibrary.importSounds(order.urls(), lane: lane)
            if order.isOn("adds"), let first = sounds.first { state.addSound(first) }
        case "externalAudio": if let url = order.urls().first { state.importExternalAudio(url) }

        // Words
        case "importSubtitles": if let url = order.urls().first { state.importTranscript(url) }
        case "pasteText": state.alignPastedText(try order.text("text"), precise: false)
        case "rewriteCue":
            let words = order.ids("words")
            state.edit("rewrite-\(words.first?.uuidString ?? "")") { document in document.rewrite(words, as: (try? order.text("text")) ?? "") }
        case "emphasize": state.emphasize(Set(order.ids()), order.isOn("isOn"))
        case "cutWords": if let media = state.transcriptItem?.id { state.setWordsCut(order.isOn("isCut"), Set(order.ids()), in: media) }

        // Speech
        case "transcribe": state.transcribe(again: order.isOn("again"), all: order.isOn("all"))
        case "closeQuestion": state.asksForNewTranscript = false
        case "deleteModel": Task { do { try await SpeechModel.shared.delete() } catch { state.message = error.localizedDescription } }
        case "textSource":
            let id = try order.id()
            state.narrationTextID = state.document.audioClips.contains { $0.id == id } ? id : nil
            if state.narrationTextID == nil { state.transcriptMediaID = id }
        case "followText": state.followText()
        case "hideWords": state.hideWords(Set(order.ids()), order.isOn("isHidden"))
        case "rewriteWords":
            let ids = Set(order.ids())
            state.rewrite(state.textPage.words.filter { ids.contains($0.id) }, as: try order.text("text"))
        case "replaceEverywhere": state.replaceEverywhere(try order.text("old"), with: try order.text("new"))
        case "seekWord":
            let id = try order.id()
            if let word = state.textPage.words.first(where: { $0.id == id }) { state.seek(toWord: word) }
        case "listenToWords":
            let ids = Set(order.ids())
            state.listen(to: state.textPage.words.filter { ids.contains($0.id) })
        case "nudgeWord": if let media = state.transcriptItem?.id { state.nudge(try order.id(), in: media, start: try order.number("start"), end: try order.number("end")) }
        case "chapterFrom": if let media = state.transcriptItem?.id { let ids = Set(order.ids()); state.addChapter(state.textPage.words.filter { ids.contains($0.id) }, of: media) }
        case "putFirst": if let media = state.transcriptItem?.id { state.putFirst(Set(order.ids()), of: media) }
        case "findPauses": lookForPauses()
        case "pauseLimit":
            if let tempo = order["tempo"] as? String { state.edit { $0.pauses = tempo == "natural" ? .natural : .dynamic } } else {
                let threshold = min(max(try order.number("threshold"), 0.2), 1.5)
                state.edit("pause-limit") { $0.pauses.threshold = threshold }
            }
        case "applyPauses": state.applyPauses()
        case "restorePauses": state.restorePauses()
        case "spokenPause":
            let (media, start) = (try order.id("media"), try order.number("start"))
            guard let pause = state.document.media[media]?.pauses.first(where: { abs($0.span.start - start) < 0.001 }) else { return nil }
            switch try order.text("act") {
            case "restore": state.restorePause(pause)
            case "cut": state.cutPause(pause)
            default: state.listen(to: pause)
            }
        case "cutFillers": state.cutFillers()
        case "fillerWord":
            let (text, isOn) = (try order.text("text"), order.isOn("isOn"))
            guard FillerDetector.phrases.contains(text) else { return nil }
            state.edit { document in
                document.fillerWords.removeAll { $0 == text }
                if isOn { document.fillerWords.append(text) }
            }

        // Projects and files
        case "newProject": state.newProject()
        case "openProject": state.openProject(try order.id())
        case "duplicateProject": state.duplicateProject(try order.id())
        case "deleteProject": state.deleteProject(try order.id())
        case "renameProject": let text = try order.text("text"); state.edit("name") { $0.name = text }
        case "refreshProjects": if state.save() { state.reloadProjects() }
        case "saveAsFile": state.saveAsFile()
        case "open": if let url = order.urls().first { state.open(url) }
        case "importPacks": state.importPacks(order.urls())
        case "deletePack": state.deletePack(try pack(order))
        case "importLUT": if let url = order.urls().first { state.importLUT(url) }
        case "importFonts": state.importFonts(order.urls())
        case "export":
            state.exportVideo(settings(order))
        case "exportSize":
            return Double(settings(order).size(of: state.document))
        case "translate":
            let (cues, language) = (state.sentences, try order.text("language"))
            guard !cues.isEmpty, !findings.isTranslating, L.Languages.all.contains(where: { $0.code == language }) else { return nil }
            findings.isTranslating = true
            Task {
                struct Answer: Decodable { var texts: [String] }
                do { state.saveTranslation(try await Host.ask("translate", ["texts": cues.map(\.text), "to": language], as: Answer.self).texts, of: cues, language: language) } catch { state.message = error.localizedDescription }
                findings.isTranslating = false
            }
        case "exportText": state.exportText(try order.text("extension"))
        case "deleteFinished": state.deleteFinished(try order.id())
        case "hideFinished": state.showsFinished = false
        case "fontsReady": FontLibraryManager.shared.reload()
        case "leave": state.leave(); state.comeBack()

        // Window
        case "page": if let page = WorkspacePage(rawValue: try order.text("page")) { state.page = page }
        case "browser": if let tab = BrowserTab(rawValue: try order.text("tab")) { state.browserTab = tab }
        case "graphics": state.openGraphics(of: order["pack"] as? String)
        case "inspector": if let tab = InspectorTab(rawValue: try order.text("tab")) { state.inspectorTab = tab }
        case "safeZones": state.showsSafeZones.toggle()
        case "dragsShots": state.dragsShots.toggle()
        case "closeMessage": state.message = nil
        case "closeNote": state.note = nil
        case "measureTitle": return try titleTile(order)
        case "lookCard": return try lookCard(order)
        default: return try make(name, order)
        }
        return nil
    }

    private struct Shift: Decodable {
        var x, y, scale, rotation, opacity: Double?
        func apply(_ value: inout FrameTransform) {
            if let x { value.x = x }
            if let y { value.y = y }
            if let scale { value.scale = min(max(scale, 0.1), 4) }
            if let rotation { value.rotation = rotation }
            if let opacity { value.opacity = min(max(opacity, 0), 1) }
        }
    }

    func pack(_ order: Order) throws -> AssetPack {
        let id = try order.text("pack")
        guard let pack = state.packs.first(where: { $0.id == id }) else { throw Order.Failure.missing("pack") }
        return pack
    }

    private func sound(_ order: Order) throws -> LibrarySound? { let id = try order.text("sound"); return state.audioLibrary.sounds.first { $0.id == id } }

    /// Sets one value of an element or of the film. Many steps with the same key are one step back.
    private func change(_ order: Order) throws {
        guard let path = order["path"] as? [Any], !path.isEmpty else { throw Order.Failure.missing("path") }
        let (key, new) = (order["key"] as? String, order["value"])
        func put<Element: Codable & Identifiable>(_ list: WritableKeyPath<ProjectDocument, [Element]>, _ id: UUID) throws where Element.ID == UUID {
            guard let index = state.document[keyPath: list].firstIndex(where: { $0.id == id }) else { return }
            let element = try Patch.apply(state.document[keyPath: list][index], path, new)
            state.edit(key) { document in if let index = document[keyPath: list].firstIndex(where: { $0.id == id }) { document[keyPath: list][index] = element } }
        }
        func set<Value: Codable>(_ place: WritableKeyPath<ProjectDocument, Value>) throws {
            let value = try Patch.apply(state.document[keyPath: place], Array(path.dropFirst()), new)
            state.edit(key) { $0[keyPath: place] = value }
        }
        switch TimelineSelection(order["selection"]) {
        case .clip(let id):
            // Transitions and the ends of a shot move everything behind it.
            guard let first = path[0] as? String, ["transition", "sourceStart", "sourceEnd", "speed"].contains(first) else { try put(\.clips, id); break }
            guard let index = state.document.clips.firstIndex(where: { $0.id == id }) else { break }
            let clip = try Patch.apply(state.document.clips[index], path, new)
            state.edit(key) { $0.editTimeline { document in if let index = document.clips.firstIndex(where: { $0.id == id }) { document.clips[index] = clip } } }
        case .overlay(let id): try put(\.overlays, id)
        case .title(let id): try put(\.titles, id)
        case .audio(let id):
            // A sound somebody has touched is no longer replaced by a style.
            let element = try state.document.audioClips.first { $0.id == id }.map { try Patch.apply($0, path, new) }
            if var element {
                element.isAutomatic = false
                let changed = element
                state.edit(key) { $0.audioClips.update(id) { $0 = changed } }
            }
        case .captions, nil:
            switch path[0] as? String {
            case "name": try set(\.name)
            case "frameRate": try set(\.frameRate)
            case "look": try set(\.look)
            case "lookIntensity": try set(\.lookIntensity)
            case "captionStyle": try set(\.captionStyle)
            case "captionsVisible": try set(\.captionsVisible)
            case "captionTransform": try set(\.captionTransform)
            case "titleStyle": try set(\.titleStyle)
            case "motion": try set(\.motion)
            case "voice": try set(\.voice)
            case "ducking": try set(\.ducking)
            case "sfx": try set(\.sfx)
            case "ends": try set(\.ends)
            case "overlayFrame": try set(\.overlayFrame)
            case "overlayLayout": try set(\.overlayLayout)
            default: throw Order.Failure.unknown("\(path[0])")
            }
        }
    }

    // MARK: Pictures for the library

    /// A title of a pack as it stands in the film, drawn by the renderer of the film
    /// - Returns: name of the picture, its size and the part with something in it
    private func titleTile(_ order: Order) throws -> Any? {
        let title = try pack(order).titles.first { $0.id == (order["title"] as? String) }
        guard let title else { return nil }
        let clip = TitleClip(text: title.text, start: 0, duration: 6, style: title.style)
        let aspect = state.document.aspect
        let film = Self.wordsOnly(clip, aspect)
        let number = Films.keep(film.build, film.snapshot)
        let box = AppState.textBox(clip.cue, clip.style, aspect) ?? CGRect(x: 0, y: 0.3, width: 1, height: 0.4)
        return ["film": Double(number), "time": 2.5, "ratio": aspect.ratio, "box": [Double(box.minX), Double(box.minY), Double(box.width), Double(box.height)]] as [String: Any]
    }

    private static func wordsOnly(_ clip: TitleClip, _ aspect: AspectPreset) -> Films.Film {
        var snapshot = RenderSnapshot()
        snapshot.aspect = aspect
        snapshot.titles = [RenderSnapshot.Text(cue: clip.cue, style: clip.style, transform: clip.transform)]
        return Films.Film(build: nil, snapshot: snapshot)
    }

    /// One frame of the film with another look; the window brings the frame as track 1.
    private func lookCard(_ order: Order) throws -> Any? {
        let number = LookThumbnailer.keep(try order.value("look", as: LookParameters.self), width: try order.number("width"), height: try order.number("height"))
        return Double(number)
    }
}

/// Something of the timeline in the hand: the same steps as `MultiTrackTimelineView` of the iPad
/// A class, because two whole films inside of a value are more than the engine of the window lets a function hand over.
@MainActor
final class TimelineHold {
    enum Kind: String { case move, trimStart, trimEnd }
    let kind: Kind
    let bar: TimelineBar
    let rows: [UUID: Int]
    let moving: Set<UUID>
    private var gesture: EditGesture
    private var targets: [Double]
    /// Distance between the edge of the bar and the visible cut, in the middle of a transition
    private var handle = 0.0
    private(set) var target: Double?

    init?(_ state: AppState, bar id: UUID, kind name: String) {
        let content = state.timelineContent
        guard let kind = Kind(rawValue: name), let bar = content.bars.first(where: { $0.id == id }), !state.document.isLocked(bar.lane.code) else { return nil }
        (self.kind, self.bar) = (kind, bar)
        rows = Dictionary(content.bars.map { ($0.id, $0.line) }, uniquingKeysWith: { first, _ in first })
        moving = state.isPicking ? state.picked : [bar.id]
        state.preview.pause()
        state.isDragging = true
        gesture = EditGesture(state.document)
        targets = [0, state.preview.currentTime, content.edl.duration] + content.edl.segments.map { $0.start + $0.transition.duration / 2 } + content.document.markers.map(\.time)
        for other in content.bars where other.id != bar.id && (other.lane == .overlays || other.lane == .effects || other.lane == .titles) { targets += [other.start, other.end] }
        guard kind != .move else { return }
        var joint: Double?
        if case .clip(let id) = bar.selection, let pieces = content.pieces[id], let first = pieces.first, let last = pieces.last {
            let next = content.edl.segments.first { $0.start > last.start && $0.clipID != id }
            joint = (kind == .trimStart ? first : next).map { $0.start + $0.transition.duration / 2 }
            handle = kind == .trimStart ? first.head : -last.tail
        }
        let own = (kind == .trimStart ? bar.start : bar.end) + handle
        targets.removeAll { abs($0 - own) <= 0.001 || $0 == joint }
    }

    /// Snaps to the playhead, cuts and markers within 8 points, otherwise to whole frames.
    private func snapped(_ time: Double, _ state: AppState) -> Double {
        let rate = Double(max(1, state.document.frameRate))
        target = targets.min { abs($0 - time) < abs($1 - time) }.flatMap { abs($0 - time) * state.pointsPerSecond < 8 ? $0 : nil }
        return target ?? (time * rate).rounded() / rate
    }

    func move(by seconds: Double, in state: AppState) {
        let bar = bar
        if kind == .move {
            let start = max(0, snapped(bar.start + seconds, state))
            let ids = state.isPicking ? state.picked : []
            state.edit(&gesture) { film in
                guard ids.isEmpty else { film.shift(ids, by: start - bar.start); return }
                switch bar.selection {
                case .overlay(let id): film.overlays.update(id) { $0.start = start }
                case .title(let id): film.titles.update(id) { $0.start = start }
                case .audio(let id): film.audioClips.update(id) { $0.start = start; $0.isAutomatic = false }
                case .clip, .captions: break
                }
            }
            return
        }
        let isStart = kind == .trimStart
        let origin = isStart ? bar.start : bar.end
        let edge = snapped(origin + handle + seconds, state) - handle
        let start = isStart ? min(max(0, edge), bar.end - 0.15) : bar.start
        let end = isStart ? bar.end : max(edge, bar.start + 0.15)
        let shift = start - bar.start
        state.edit(&gesture) { film in
            switch bar.selection {
            case .clip(let id): film.moveEdge(of: id, isStart: isStart, by: edge - origin)
            case .overlay(let id):
                guard let original = film.overlays.first(where: { $0.id == id }), let item = film.media[original.mediaID] else { return }
                film.overlays.update(id) { clip in
                    if item.kind == .video {
                        let rate = original.speed.rate
                        let head = max(shift, -original.sourceStart / rate)
                        clip.sourceStart = original.sourceStart + head * rate
                        clip.start = original.start + head
                        clip.duration = min(end - clip.start, (item.duration - clip.sourceStart) / rate)
                    } else {
                        clip.start = start
                        clip.duration = end - start
                    }
                    clip.transform.shiftKeys(by: original.start - clip.start)
                }
            case .title(let id):
                film.titles.update(id) { title in
                    title.transform.shiftKeys(by: title.start - start)
                    title.start = start
                    title.duration = end - start
                }
            case .audio(let id):
                guard let original = film.audioClips.first(where: { $0.id == id }) else { return }
                let room = state.soundRoom(original)
                film.audioClips.update(id) { clip in
                    clip.moveStart(by: max(shift, -original.sourceStart))
                    clip.duration = max(0.1, min(end, original.start + room) - clip.start)
                    clip.isAutomatic = false
                }
            case .captions: break
            }
        }
        showEdge(isStart, state)
    }

    /// The picture at the new edge while it moves; new tracks are only made once it rests.
    private func showEdge(_ isStart: Bool, _ state: AppState) {
        let content = state.timelineContent
        let frame = 1 / Double(max(1, content.document.frameRate))
        if case .clip(let id) = bar.selection {
            guard let pieces = content.pieces[id], let first = pieces.first, let last = pieces.last else { return }
            state.preview.showEdge(of: first.mediaID, at: isStart ? first.sourceStart : max(last.map.sourceStart, last.sourceEnd - frame))
            state.preview.showAfterBuild(isStart ? first.start + first.head : max(first.start, last.end - last.tail - frame))
        }
    }

    func end(in state: AppState) {
        state.isDragging = false
        state.preview.endEdge()
    }
}

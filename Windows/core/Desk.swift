import Foundation
import Observation

// Everything around one chosen element, the cameras, the packs of the person and the room on the disk.
// As in Orders.swift the work itself is done by the shared code.

/// Answers that take a moment; the window shows them when they are there.
@Observable final class Findings {
    var storage: AppState.StorageUse?
    var isCounting = false
    /// Subtitles are being put into another language.
    var isTranslating = false
    /// What would change without a pack, by its identifier
    var consequences: [String: String] = [:]
    /// The check of this computer while it goes on, and what it has found
    var scan: Task<Void, Never>?
    var results: [SelfCheck.Result] = []
}

extension Session {
    func desk(_ name: String, _ order: Order) throws -> Any? {
        switch name {
        // Background behind a person
        case "cutout":
            guard let mode = Cutout.Mode(rawValue: try order.text("mode")), let selection = TimelineSelection(order["selection"]) else { return nil }
            state.edit { document in
                switch selection {
                case .clip(let id):
                    document.clips.update(id) { clip in
                        clip.cutout.mode = mode
                        // Black is rarely what somebody wants to see there.
                        if mode != .none, clip.backdrop.style == .black { clip.backdrop.style = mode == .screen ? .color : .blur }
                    }
                case .overlay(let id): document.overlays.update(id) { $0.cutout.mode = mode }
                case .title, .audio, .captions: break
                }
            }
        case "screenColor":
            guard let selection = TimelineSelection(order["selection"]) else { return nil }
            state.detectScreenColor(of: try order.id("media")) { color in
                self.state.edit { document in
                    switch selection {
                    case .clip(let id): document.clips.update(id) { $0.cutout.key = color }
                    case .overlay(let id): document.overlays.update(id) { $0.cutout.key = color }
                    case .title, .audio, .captions: break
                    }
                }
            }
        case "blurBelow": state.blurBelow(try order.id())

        // Only the sound of the recording under the playhead
        case "swapSound": state.exportPassthrough()

        // What was cut out at a red line of the timeline
        case "seam":
            let (index, segments) = (Int(try order.number("index")), state.edl.segments)
            guard segments.indices.contains(index), index > 0, !segments[index].isClipStart, !state.document.isLocked(TimelineLane.video.code) else { return nil }
            if let pause = state.pause(atJoint: segments[index].start) { return ["kind": "pause", "media": pause.mediaID.uuidString, "start": pause.span.start, "title": L.Timeline.pauseHere(TimeFormat.decimal(pause.span.duration))] as [String: Any] }
            let gap = TimeSpan(start: segments[index - 1].sourceEnd, end: segments[index].sourceStart)
            let words = state.document.media[segments[index].mediaID]?.transcript.filter { $0.isCut && TimeSpan(start: $0.start, end: $0.end).overlaps(gap) } ?? []
            guard !words.isEmpty else { return nil }
            return ["kind": "words", "media": segments[index].mediaID.uuidString, "ids": words.map(\.id.uuidString), "title": L.Timeline.wordsHere(words.map(\.text).joined(separator: " "))] as [String: Any]
        case "cutWordsHere":
            let (media, ids) = (try order.id("media"), Set(order.ids()))
            if try order.text("act") == "restore" { state.setWordsCut(false, ids, in: media) } else if let first = state.document.media[media]?.transcript.first(where: { ids.contains($0.id) }) { state.listen(to: first, of: media) }

        // Following and steadying
        case "chooseObject":
            switch try order.text("goal") {
            case "position": state.chooseObject(for: .attach(followsSize: false))
            case "size": state.chooseObject(for: .attach(followsSize: true))
            case "cover": state.chooseObject(for: .attach(followsSize: true, covers: true))
            default: state.chooseObject(for: .reframe)
            }
        case "cancelObject": state.tracking = nil
        case "track": state.track(CGRect(x: try order.number("x"), y: try order.number("y"), width: try order.number("width"), height: try order.number("height")))
        case "reframe": state.autoReframe()
        case "clearReframe": let id = try order.id(); state.edit { $0.media[id]?.reframePath = [] }
        case "stabilize": state.stabilize(try order.id(), isOn: order.isOn("isOn"))

        // Reel, step by step
        case "slotFiles": if let url = order.urls().first { state.importFiles([url], to: .slot(try order.id())) }
        case "buildReel": state.buildReel()

        // Shots
        case "replaceClip":
            let id = try order.id()
            if let media = try? order.id("media") { state.replaceClip(id, withMedia: media) } else if let url = order.urls().first { state.replaceClip(id, with: PhotosPickerItem(url: url)) }
        case "stepEdge":
            let (isStart, frames) = (order.isOn("isStart"), Int(try order.number("frames")))
            switch state.selection {
            case .clip(let id): state.stepEdge(of: id, isStart: isStart, frames: frames)
            case .overlay(let id): state.stepInsertEdge(of: id, isStart: isStart, frames: frames)
            case .audio(let id): state.stepSound(id, isStart: isStart, frames: frames)
            case .title(let id):
                let seconds = Double(frames) / Double(max(1, state.document.frameRate))
                state.edit("title-edge-\(id)") { document in
                    guard let title = document.titles.first(where: { $0.id == id }) else { return }
                    document.setEdge(of: id, isStart: isStart, to: max(0, (isStart ? title.start : title.start + title.duration) + seconds))
                }
            case .captions, nil: break
            }
        case "speedOf": state.setSpeed(try order.value("speed", as: ClipSpeed.self), of: try order.id())
        case "matchShot": state.matchColor(of: try order.id(), to: try order.id("other"))
        case "matchInsert": state.matchColor(ofInsert: try order.id())
        case "sameRecording":
            let id = try order.id()
            state.edit { document in
                guard let clip = document.clips.first(where: { $0.id == id }) else { return }
                for index in document.clips.indices where document.clips[index].mediaID == clip.mediaID { document.clips[index].color = clip.color }
            }
        case "transitionAll":
            state.edit { document in
                document.editTimeline { document in for index in document.clips.indices.dropFirst() { document.clips[index].transition = document.motion.defaultTransition } }
            }
        case "freezeFrame": state.freezeFrame()

        // Keys of the movement
        case "toggleKey": let time = state.transformTime; state.editTransform { $0.toggleKey(at: time) }
        case "seekKey": state.seekToKey(forward: order.isOn("forward"))
        case "linearKeys": let isOn = order.isOn("isOn"); state.editTransform { $0.isLinear = isOn }

        // Inserts, drawings and titles
        case "layoutForAll": let id = try order.id(); state.edit { $0.useLayout(of: id) }
        case "fillFilm":
            let (id, isOn, length) = (try order.id(), order.isOn("isOn"), state.edl.duration)
            state.edit { $0.overlays.update(id) { if isOn { ($0.start, $0.duration) = (0, length) }; $0.fillsFilm = isOn ? true : nil } }
        case "reorder": let (id, toFront) = (try order.id(), order.isOn("toFront")); state.edit { $0.reorder(id, toFront: toFront) }
        case "replaceGraphic":
            let (pack, id) = (try pack(order), try order.text("graphic"))
            if let graphic = pack.graphics.first(where: { $0.id == id }) { state.replaceGraphic(try order.id(), with: graphic, of: pack) }
        case "writeOn": state.writeOn(try order.id())
        case "playElement": if let start = state.selectedSpan?.start { state.playElement(from: start, seconds: try? order.number("seconds")) }
        case "effectArea": if let area = FilmEffect.Area(rawValue: try order.text("area")) { state.setEffect(try order.id(), "area") { $0.area = area } }
        case "showHidden": state.edit { $0.hideWords(Set($0.allWords.map(\.id)), false) }
        case "leader":
            let (id, isOn) = (try order.id(), order.isOn("isOn"))
            state.edit { document in
                var leader = CalloutLeader()
                leader.fit(document.aspect)
                let line = leader
                document.titles.update(id) { $0.style.leader = isOn ? line : nil }
            }
        case "smallerSecond":
            let (id, isOn) = (try order.id(), order.isOn("isOn"))
            state.edit { $0.titles.update(id) { $0.style.secondLine = isOn ? SecondLineStyle(fontID: $0.style.fontID, weight: min($0.style.weight, 500), textColor: $0.style.textColor) : nil } }
        case "hideUnderTitle":
            let id = try order.id()
            guard let title = state.document.titles.first(where: { $0.id == id }) else { return nil }
            let words = title.wordsBelow(among: state.captionCues)
            state.edit { $0.hideWords(words, true) }

        // Several elements
        case "stretch": state.stretchSelection(order["reach"] as? String == "shot" ? .shot : order["reach"] as? String == "whole" ? .whole : .film)
        case "giveLookToAlike": state.giveLookToAlike()
        case "pasteAtMarkers": state.pasteAtMarkers()
        case "pickEverything": state.pickEverything()
        case "pickFromHere": state.pickFromHere()
        case "givePickedLook": state.givePickedLook()
        case "movePickedHere": state.movePickedHere()
        case "used":
            func list(_ elements: [UsedElement]) -> [[String: Any]] {
                elements.map { element in
                    var value: [String: Any] = ["id": element.id.uuidString, "name": element.name, "count": element.count]
                    if let clip = element.elements.overlays.first, let item = element.elements.media.first {
                        (value["file"], value["isImage"], value["time"], value["isInsert"]) = (AppFolders.media.appendingPathComponent(item.fileName).path, item.kind == .image, clip.sourceStart + 0.3, clip.isInsert)
                    }
                    return value
                }
            }
            return ["overlays": list(state.document.usedOverlays), "titles": list(state.document.usedTitles)]
        case "putUsed", "findUsed", "saveUsed":
            let id = try order.id()
            guard let element = (state.document.usedOverlays + state.document.usedTitles).first(where: { $0.id == id }) else { return nil }
            if name == "findUsed" { state.find(element) } else if name == "putUsed" { state.put(element.elements, at: order.isOn("atMarkers") ? state.pastePlaces : [state.preview.currentTime]) }
            else { try save(element.elements.overlays.first.map { .overlay($0.id) } ?? .title(id), order) }
        case "saveElement": if let selection = state.selection { try save(selection, order) }

        // Sound
        case "volumeChange": state.addVolumeChange(to: try order.id(), gain: try order.number("gain"))
        case "beats": state.detectBeats(snapCuts: order.isOn("snaps"))
        case "strongBeats": UserDefaults.standard.set(order.isOn("isOn"), forKey: AppState.strongBeatsKey)
        case "loudness": state.measureLoudness()
        case "watchMix": mixWatch?.cancel(); mixWatch = Task { await state.watchMix() }
        case "voiceKindPreset":
            guard let kind = Self.voiceKind(try order.text("kind")), let preset = VoicePreset(rawValue: try order.text("preset")) else { return nil }
            state.edit { $0.voice.choose(preset, for: kind) }
        case "voiceKindValue":
            guard let kind = Self.voiceKind(try order.text("kind")), let path = Self.voiceParts[try order.text("part")] else { return nil }
            let value = try order.number("value")
            state.edit("voice-\(kind)-\(try order.text("part"))") { $0.voice.set(path, to: value, for: kind) }
        case "soundKind": let (id, isVoice) = (try order.id(), order.isOn("isVoice")); state.edit { $0.media[id]?.isAmbience = !isVoice }
        case "externalOffset": let (id, value) = (try order.id(), try order.number("value")); state.edit("sync-offset") { $0.media[id]?.externalAudio?.offset = value }
        case "removeExternal": let id = try order.id(); state.edit { $0.media[id]?.externalAudio = nil }
        case "relinkSound": if let url = order.urls().first { state.relinkSound(of: try order.id(), to: url) }

        // Cameras
        case "addCamera": if let url = order.urls().first { state.addCamera { try await MediaImporter.load(url) } }
        case "showCamera": state.showCamera(try? order.id())

        // Words
        case "fillers":
            let words = try order.text("text").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
            state.edit("fillers") { $0.fillerWords = words }
        case "occurrences": return state.occurrences(of: try order.text("text")).map(Double.init)

        // Looking
        case "original": state.setShowsOriginal(order.isOn("isOn"))
        case "compare": state.setCompareSplit(try? order.number("split"))

        // Packs, looks and styles of the person
        case "saveLook": state.saveLook(named: try order.text("text"))
        case "changeOwn":
            let id = try order.text("item")
            let item: AppState.OwnItem = switch try order.text("kind") { case "title": .title(id); case "graphic": .graphic(id); case "look": .look(id); default: .template(id) }
            state.changeOwn(item, name: order["text"] as? String)
        case "ownColor": state.toggleOwnColor(try order.value("color", as: RGBAColor.self))
        case "matchesFilm": state.matchesFilm = order.isOn("isOn")
        case "exportOwnPack":
            state.exportOwnPack()
            if let file = state.ownPackFile { hand(file) }
            state.ownPackFile = nil
        case "importStyle": for url in order.urls() { state.importRecipe(url) }
        case "exportStyle": let id = try order.text("style"); if let file = state.recipes.first(where: { $0.id == id }).flatMap(state.exportRecipe) { hand(file) }
        case "deleteStyle": let id = try order.text("style"); if let style = state.recipes.first(where: { $0.id == id }) { state.deleteRecipe(style) }
        case "removeGraphics": let keys = Set((order["keys"] as? [Any] ?? []).compactMap { $0 as? String }); state.removeGraphics(GraphicItem.every(in: state.packs).filter { keys.contains($0.id) })
        case "undoRemoval": state.undoRemoval()
        case "restoreGraphics": state.restoreGraphics()
        case "restorePacks": state.restorePacks()
        case "consequences":
            let pack = try pack(order)
            findings.consequences[pack.id] = nil
            Task { self.findings.consequences[pack.id] = await self.state.consequences(of: pack) }

        // Room on the disk
        case "storage":
            guard !findings.isCounting else { return nil }
            findings.isCounting = true
            Task {
                self.findings.storage = await self.state.storageUse()
                self.findings.isCounting = false
            }
        case "clean":
            switch try order.text("what") {
            case "unused": state.deleteUnusedFiles()
            case "undo": state.forgetUndo()
            case "exports": state.deleteExports()
            case "voices": state.deleteVoices()
            case "versions": state.deleteVersions()
            default: state.damagedProjects.forEach(state.deleteDamaged)
            }
        case "versions": return state.store.versions(of: try order.id()).map { $0.deletingPathExtension().lastPathComponent }
        case "openVersion":
            let name = try order.text("name")
            if let file = state.store.versions(of: try order.id()).first(where: { $0.deletingPathExtension().lastPathComponent == name }) { state.openVersion(file) }
        case "journal":
            UserDefaults.standard.set((order["text"] as? String) ?? "", forKey: AppState.notesKey)
            Task {
                await self.notes()
                if let file = self.state.writeScan([]) { self.hand(file) }
            }
        case "scan":
            UserDefaults.standard.set((order["text"] as? String) ?? "", forKey: AppState.notesKey)
            scan()
        case "stopScan": findings.scan?.cancel()
        default: throw Order.Failure.unknown(name)
        }
        return nil
    }

    /// Into the folder of the person, as every finished file
    private func hand(_ file: URL) { state.add(finished: file) }

    private func save(_ selection: TimelineSelection, _ order: Order) throws {
        let name = try order.text("text")
        switch selection {
        case .title(let id): if let title = state.document.titles.first(where: { $0.id == id }) { state.saveTemplate(title, named: name) }
        case .overlay(let id): if let clip = state.document.overlays.first(where: { $0.id == id }) { state.saveTemplate(clip, named: name) }
        case .clip, .audio, .captions: break
        }
    }

    private static func voiceKind(_ name: String) -> VoiceKind? { VoiceKind.allCases.first { "\($0)" == name } }
    private static let voiceParts: [String: WritableKeyPath<MasteringSettings, Double>] = [
        "isolation": \.isolation.amount, "noiseReduction": \.noiseReduction, "deEss": \.deEss, "compressorRatio": \.compressorRatio, "presenceDB": \.presenceDB, "highPassHz": \.highPassHz,
    ]

    // MARK: State

    /// What the panels need to know besides the film itself
    func deskState() -> Any {
        let document = state.document
        var value: [String: Any] = [
            "style": state.currentRecipe.id, "markers": state.pastePlaces.count, "removed": state.removedCount, "missingPacks": state.missingPacks.count, "showsOriginal": state.renderOptions.showsOriginal,
            "strongBeats": UserDefaults.standard.bool(forKey: AppState.strongBeatsKey), "isCleaning": state.isCleaning, "consequences": findings.consequences, "isTranslating": findings.isTranslating, "isCounting": findings.isCounting,
            "places": state.places.map { ["id": $0.id.uuidString, "name": $0.name, "time": $0.time] as [String: Any] },
            "voices": VoiceKind.allCases.filter { kind in
                switch kind {
                case .camera: true
                case .recorder: document.media.values.contains { $0.externalAudio != nil }
                case .commentary: document.audioClips.contains { $0.lane == .narration }
                }
            }.map { kind -> [String: Any] in
                let (preset, settings) = document.voice.treatment(kind)
                return ["id": "\(kind)", "name": L.Audio.voiceKind(kind), "preset": preset.rawValue, "values": Self.voiceParts.mapValues { settings[keyPath: $0] }]
            },
        ]
        if let goal = state.tracking { value["tracking"] = goal == .reframe ? "reframe" : "attach" }
        if let split = state.renderOptions.compareSplit { value["split"] = split }
        if let removal = state.panels.removal { value["removal"] = removal.text }
        if let peak = state.mixPeak, peak > 1.12 { value["tooLoud"] = L.Audio.tooLoud(20 * log10(peak) + 1) }
        if let use = findings.storage {
            var parts: [String: Any] = ["versions": Double(use.versions), "undo": Double(use.undo), "exports": Double(use.exports), "voices": Double(use.voices)]
            if let unused = use.unused { parts["unused"] = Double(unused) }
            value["storage"] = parts
        }
        value["selected"] = selected()
        value["isWorking"] = state.isWorking
        value["scan"] = ["isRunning": findings.scan != nil, "results": findings.results.map { ["title": $0.title, "detail": $0.detail, "state": "\($0.state)"] }] as [String: Any]
        value["guide"] = GuideStep.allCases.map { ["name": L.Scan.step($0), "how": L.Scan.how($0), "isDone": Guide.finished.contains($0)] as [String: Any] }
        value["hiddenWords"] = document.allWords.contains { $0.isHidden == true && !$0.isCut }
        value["missingSounds"] = document.media.values.filter { $0.externalAudio.map { !FileManager.default.fileExists(atPath: AppFolders.media.appendingPathComponent($0.fileName).path) } ?? false }.map(\.id.uuidString)
        if let id = state.currentRecipe.ambientSound, let sound = state.audioLibrary.sounds.first(where: { $0.asset.id == id }) { value["styleSound"] = ["id": sound.id, "title": sound.asset.title] }
        value["effectSounds"] = state.audioLibrary.sounds.filter { $0.lane == .sfx }.map { ["id": $0.asset.id, "name": $0.asset.title] }
        if let item = state.currentVideo, let link = item.externalAudio { value["external"] = ["id": item.id.uuidString, "name": link.fileName, "offset": link.offset] as [String: Any] }
        // Music and ambience: how far they are below the voice, where that has been measured
        value["beds"] = document.audioClips.filter { $0.lane.isBed }.map { clip -> [String: Any] in
            var bed: [String: Any] = ["id": clip.id.uuidString, "name": "\(L.Audio.lane(clip.lane)): \(clip.asset.title)", "volume": clip.volume]
            if let loudness = state.audioLibrary.sound(of: clip.asset)?.loudness, let distance = document.distanceToVoice(of: clip, loudness: loudness) {
                (bed["isClose"], bed["below"]) = (distance <= BedLevel.closest, L.Audio.belowVoice(Int(distance.rounded()), isClose: distance <= BedLevel.closest))
            }
            return bed
        }
        return value
    }

    private func selected() -> [String: Any] {
        let document = state.document
        var value: [String: Any] = [:]
        if let id = state.selectedElementID { value["alike"] = document.alike(id).count }
        switch state.selection {
        case .clip(let id):
            value["others"] = state.otherShots(than: id).map { ["id": $0.id.uuidString, "name": $0.name] }
            if let clip = document.clips.first(where: { $0.id == id }) {
                (value["length"], value["slowest"]) = (clip.map.duration, clip.map.slowestRate)
                if let path = StabilizerCache.shared.path(for: clip.stabilization) { value["closer"] = L.Tracking.crop(Int(((path.zoom - 1) * 100).rounded())) }
            }
        case .overlay(let id): value["canWrite"] = document.overlays.contains { $0.id == id && $0.isGraphic == true && $0.effect == nil && $0.chart == nil && $0.writing == nil && $0.blend == nil } && document.words(on: id) == nil
        case .title(let id):
            guard let title = document.titles.first(where: { $0.id == id }) else { break }
            (value["canCount"], value["hasBlur"], value["isOnCard"]) = (title.cue.canCount, document.effect(for: id) != nil, title.plate != nil)
            if let effect = document.effect(for: id) { value["effect"] = effect.id.uuidString }
            value["repeated"] = document.captionsVisible && !title.wordsBelow(among: state.captionCues).isEmpty
        case .audio, .captions, nil: break
        }
        return value
    }

    /// The cameras of the shot under the playhead. Most films have one, and then the playhead does not matter.
    func cameras() -> Any {
        guard state.document.media.values.contains(where: { $0.camera != nil }) else { return ["list": []] as [String: Any] }
        return ["list": state.camerasHere.map { ["id": $0.id.uuidString, "name": $0.title] }, "shown": state.document.cameraShown(at: state.preview.currentTime)?.uuidString ?? NSNull()] as [String: Any]
    }
}

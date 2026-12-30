import Foundation
import Observation

// What is made out of a film: the text and the sources for the page it is published on, reels, films from a template,
// numbers and colours of the drawings, and writing by hand. As in Orders.swift the work itself is done by the shared code.

extension Session {
    func make(_ name: String, _ order: Order) throws -> Any? {
        switch name {
        // Publishing
        case "publishing": return publishing()
        case "intro": let text = try order.text("text"); state.edit("intro") { $0.intro = text.isEmpty ? nil : text }
        case "links": UserDefaults.standard.set(try order.text("text"), forKey: AppState.linksKey)
        case "source":
            let (id, source) = (try order.id(), try order.value("source", as: SourceCredit.self))
            if let clip = state.document.audioClips.first(where: { $0.id == id }) { state.setSource(source, of: clip.asset) } else { state.setSource(source, ofMedia: id) }
        case "sourceOf":
            // What the library knows about a sound belongs to it until somebody writes something else.
            let id = try order.id()
            guard let clip = state.document.audioClips.first(where: { $0.id == id }), let source = clip.source ?? state.audioLibrary.sound(of: clip.asset)?.source else { return nil }
            return try credit(source)
        case "signSource": state.signSource(of: try order.id())
        case "sourceList": state.exportSourceList()
        case "showCheck":
            let id = try order.text("check")
            if let check = state.exportChecks(state.usedSources).first(where: { $0.id == id }) { state.show(check) }
        case "saveFrame": state.saveFrame(withWords: order.isOn("withWords"))

        // Reels
        case "reelLength": if let length = Self.lengths.first(where: { "\($0)" == order["length"] as? String }) { state.panels.reelLength = length }
        case "findReels": findReels()
        case "chooseReel": try changeReels { found, item in let id = try order.number("reel"); if order.isOn("isOn") { found.chosen.insert(id) } else { found.chosen.remove(id) } }
        case "reelTitle": try changeReels { found, item in found.titles[try order.number("reel")] = try order.text("text") }
        case "reelsWithTitle": changeReels { found, item in found.withTitle = order.isOn("isOn") }
        case "moveReel":
            try changeReels { found, item in
                let id = try order.number("reel")
                guard let index = found.list.firstIndex(where: { $0.id == id }) else { return }
                let (phrases, cuts) = self.spoken(in: item)
                if let moved = HighlightFinder.moved(found.list[index], atStart: order.isOn("atStart"), by: try order.number("step") < 0 ? -1 : 1, phrases: phrases, cuts: cuts) { found.list[index] = moved }
            }
        case "createReels":
            guard let item = state.transcriptItem, let found = state.foundReels[item.id] else { return nil }
            state.createReels(found.list.filter { found.chosen.contains($0.id) }, withTitle: found.withTitle, titles: found.titles)
        case "playReel", "playReelEnd":
            let id = try order.number("reel")
            guard let item = state.transcriptItem, let reel = state.foundReels[item.id]?.list.first(where: { $0.id == id }) else { return nil }
            if name == "playReelEnd" { state.playEnd(of: reel.span, in: item.id) } else { state.seek(toSource: reel.span.start, of: item.id); state.preview.play() }
        case "reelFrom": let ids = Set(order.ids()); state.proposeReel(from: state.textPage.words.filter { ids.contains($0.id) })
        case "showReel": state.showReel(try order.id())
        case "leaveReels": state.leaveReels()
        case "hideReels": (state.newReels, state.exportChoice) = ([], [])
        case "chooseExport": let id = try order.id(); if order.isOn("isOn") { state.exportChoice.insert(id) } else { state.exportChoice.remove(id) }
        case "exportFilms": state.exportProjects(state.projectList.map(\.id).filter(state.exportChoice.contains), settings(order))

        // Takes
        case "takes":
            takes = state.repeatedTakes()
            return takes.map { group -> [String: Any] in
                ["id": group.id.uuidString, "best": group.best, "takes": group.takes.map { ["id": $0.id.uuidString, "media": $0.mediaID.uuidString, "text": $0.text, "start": $0.start] as [String: Any] }]
            }
        case "playTake": state.seek(toSource: try order.number("start"), of: try order.id("media")); state.preview.play()
        case "keepTakes":
            let chosen = try order.value("chosen", as: [String: Int].self), skipped = Set(order.ids("skipped"))
            state.preview.pause()
            state.keepTakes(takes.filter { !skipped.contains($0.id) }, chosen: Dictionary(uniqueKeysWithValues: chosen.compactMap { id, take in UUID(uuidString: id).map { ($0, take) } }))
            takes = []

        // A picture over a sentence
        case "coverChoices":
            guard let media = state.transcriptItem?.id else { return nil }
            return state.coverChoices(besides: media).map { ["id": $0.id.uuidString, "name": $0.title, "file": AppFolders.media.appendingPathComponent($0.fileName).path, "isImage": $0.kind == .image] as [String: Any] }
        case "cover":
            guard let media = state.transcriptItem?.id else { return nil }
            if let id = try? order.id("media"), let item = state.document.media[id] { state.cover(order.ids(), of: media, with: item) }
            else if let url = order.urls().first { state.cover(order.ids(), of: media, with: PhotosPickerItem(url: url)) }

        // Templates
        case "newFromTemplate": let (template, pack) = try template(order); state.newFilm(from: template, of: pack, items: order.urls().map(PhotosPickerItem.init))
        case "applyTemplate": let (template, pack) = try template(order); state.applyTemplate(template, of: pack)
        case "saveTemplate": state.saveFilmTemplate(named: try order.text("text"))
        case "changeTemplate": state.changeOwn(.template(try order.text("template")), name: order["text"] as? String)
        case "openTemplate": state.sheet = .templateTexts
        case "closeTemplate": if state.sheet == .templateTexts { state.sheet = nil }
        case "moveShot": state.moveTemplateShot(Int(try order.number("index")), by: try order.number("step") < 0 ? -1 : 1)
        case "wholeShot": state.setWhole(order.isOn("isOn"), try order.id())
        case "slipShot":
            let id = try order.id()
            if let clip = state.document.clips.first(where: { $0.id == id }) { state.slip(clip, to: try order.number("start")) } else { state.slipInsert(id, to: try order.number("start")) }
        case "replaceInsert": if let url = order.urls().first { state.replaceInsert(try order.id(), with: PhotosPickerItem(url: url)) }
        case "templateTexts":
            let texts = try order.value("texts", as: [String: String].self).compactMap { id, text in UUID(uuidString: id).map { ($0, text.trimmingCharacters(in: .whitespacesAndNewlines)) } }
            guard !texts.isEmpty else { return nil }
            state.edit { document in
                for (id, text) in texts { if text.isEmpty { document.titles.removeAll { $0.id == id } } else { document.titles.update(id) { $0.text = text } } }
            }
        case "finishTemplate":
            (state.isTemplateFresh, state.sheet) = (false, nil)
            let (pauses, beat) = (order.isOn("pauses"), order.isOn("beat"))
            if pauses { state.applyPauses() }
            if beat { state.detectBeats(snapCuts: true, isQuiet: true, reports: true) }
            if order.isOn("captions") { state.transcribe(waits: pauses || beat) }

        // Charts and drawings
        case "chart":
            guard let clip = overlay(try order.id()), let chart = clip.chart, let path = order["path"] as? [Any], !path.isEmpty else { return nil }
            let new = try Patch.apply(chart, path, order["value"])
            state.editChart(clip.id, key: order["key"] as? String) { $0 = new }
            if order.isOn("plays") { state.playChart(clip.id) }
        case "chartNumber": return try typeNumber(order)
        case "pasteChart":
            guard let clip = overlay(try order.id()), let chart = clip.chart else { return nil }
            let text = try order.text("text")
            if chart.kind.isScheme { let names = ChartSpec.names(text); if !names.isEmpty { paste(names, from: 0, clip.id, chart) }; return nil }
            guard let values = ChartSpec.values(text) ?? ChartSpec.number(text).map({ [.init($0)] }) else { state.say(L.Charts.noNumbers); return nil }
            paste(values, from: 0, clip.id, chart)
        case "chartRow":
            let id = try order.id()
            guard let index = (try? order.number("remove")).map({ Int($0) }) else {
                state.editChart(id) { $0.values.append(.init(0)); $0.second?.append(0) }
                return nil
            }
            state.editChart(id) { chart in
                guard index < chart.values.count else { return }
                chart.values.remove(at: index)
                if index < chart.second?.count ?? 0 { chart.second?.remove(at: index) }
                // The same value stays highlighted.
                if let place = chart.highlight { chart.highlight = place == index ? nil : place > index ? place - 1 : place }
            }
        case "secondLine": let isOn = order.isOn("isOn"); state.editChart(try order.id()) { $0.second = isOn ? $0.values.map(\.value).map { ($0 * 0.7).rounded() } : nil }
        case "turnChart": if let kind = ChartSpec.Kind(rawValue: try order.text("kind")) { state.turnChart(try order.id(), into: kind) }
        case "shapeChart": if let shape = ChartSpec.Shape.allCases.first(where: { "\($0)" == order["shape"] as? String }) { state.shapeChart(try order.id(), shape) }
        case "playChart": state.playChart(try order.id())
        case "colorPart":
            let (id, index, value) = (try order.id(), Int(try order.number("index")), try order.value("color", as: RGBAColor.self))
            guard let clip = overlay(id) else { return nil }
            var colors = clip.colors ?? ElementColors(drawn.colors[clip.colorSource] ?? [])
            guard colors.to.indices.contains(index), colors.to[index] != value else { return nil }
            colors.to[index] = value
            let fresh = colors
            state.edit("\(id)-color-\(index)") { $0.overlays.update(id) { ($0.colors, $0.tint) = (fresh, nil) } }
        case "originalColors": let id = try order.id(); state.edit { $0.overlays.update(id) { ($0.colors, $0.tint) = (nil, nil) } }
        case "matchEverything": Task { await state.matchEverything() }
        case "playObject":
            guard let clip = overlay(try order.id()), let motion = clip.object else { return nil }
            state.playElement(from: clip.start, seconds: min(clip.duration, motion.play == .whole ? clip.duration : max(1.5, min(motion.length * 2, 5))))

        // The voice of the user
        case "record": state.toggleRecording()
        case "microphoneLost": state.interruptRecording()
        case "script": let text = try order.text("text"); state.edit("script") { $0.script = text.isEmpty ? nil : text }
        case "importNarration": if let url = order.urls().first { state.importNarration(url) }
        case "captionNarration": state.captionNarration(try order.id())

        // Writing by hand
        case "beginInk": state.beginInk(board: order.isOn("board") ? InkBoard() : nil)
        case "editInk": state.editInk(try order.id())
        case "resumeInk": state.note = nil; state.resumeInk(givenUp: true)
        case "endInk": state.endInk(saves: order.isOn("saves"))
        case "inkLive": state.toggleInkLive()
        case "inkDown": if let ink = state.ink { inkMoment = ink.moment(of: try order.number("time")) }
        case "inkStroke":
            guard let ink = state.ink, let moment = inkMoment, let points = order["points"] as? [[Any]], let first = points.first, first.count > 2, let began = Order.number(first[2]) else { return nil }
            var capture = InkCapture(pen: ink.pen, ratio: ink.drawing.ratio, time: began)
            for point in points {
                guard point.count > 3, let x = Order.number(point[0]), let y = Order.number(point[1]), let time = Order.number(point[2]) else { continue }
                capture.add(x: x, y: y, time: time, force: Order.number(point[3]))
            }
            inkMoment = nil
            ink.add(capture, at: moment)
        case "inkErase":
            guard let ink = state.ink else { return nil }
            if order.isOn("begins") { ink.beginErasing() }
            for point in order["points"] as? [[Any]] ?? [] { if point.count > 1, let x = Order.number(point[0]), let y = Order.number(point[1]) { ink.erase(at: x, y) } }
        case "inkUndo": state.ink?.undo()
        case "inkRedo": state.ink?.redo()
        case "inkPen": if let pen = InkPen(rawValue: try order.text("pen")) { state.ink?.pen = pen }
        case "inkWidth": state.ink?.width = min(max(Int(try order.number("width")), 0), InkDrawing.widths.count - 1)
        case "inkColor": state.ink?.color = try order.value("color", as: RGBAColor.self)
        case "inkEraser": state.ink?.erases = order.isOn("isOn")
        case "inkBoard": state.ink?.setBoard(try? order.value("board", as: InkBoard.self))
        case "inkPace": if let pace = InkPace(rawValue: try order.text("pace")) { state.changeInk(try order.id()) { $0.pace = pace } }
        case "inkSeconds": let seconds = min(max(try order.number("seconds"), 0.5), 20); state.changeInk(try order.id(), key: "seconds") { $0.seconds = seconds }
        case "changeBoard":
            let (paper, pattern) = ((order["paper"] as? String).flatMap(InkBoard.Paper.init), (order["pattern"] as? String).flatMap(InkBoard.Pattern.init))
            state.changeBoard(try order.id()) { if let paper { $0.paper = paper }; if let pattern { $0.pattern = pattern } }
        case "playInk": if let clip = overlay(try order.id()) { state.playInk(clip) }
        default: return try desk(name, order)
        }
        return nil
    }

    private func overlay(_ id: UUID) -> OverlayClip? { state.document.overlays.first { $0.id == id } }

    func settings(_ order: Order) -> ExportSettings {
        var settings = ExportSettings(codec: (try? order.text("codec")).flatMap(ExportSettings.Codec.init) ?? .h264, is4K: order.isOn("is4K"), quality: (try? order.number("quality")) ?? 16)
        settings.levelsSound = order.isOn("levelsSound")
        return settings
    }

    // MARK: Publishing

    private func credit(_ source: SourceCredit) throws -> [String: Any] {
        var value = try plain(source) as? [String: Any] ?? [:]
        value["short"] = source.short
        value["isLinkBad"] = !SourceCredit.clean(source.link).isEmpty && source.webLink == nil
        if let link = source.webLink { value["address"] = link.absoluteString }
        return value
    }

    private func publishing() -> Any {
        let (document, used) = (state.document, state.usedSources)
        let links = UserDefaults.standard.string(forKey: AppState.linksKey) ?? ""
        let text = document.publishingText(used, links: links)
        return [
            "text": text, "count": text.count, "links": links, "intro": document.intro ?? "",
            "chapters": document.chapterTitles.count > 1 ? document.chapters : "", "chapterProblem": document.chapterProblem ?? NSNull(),
            "list": document.sourceReport(used).map(\.text).joined(separator: "\n"),
            "sources": used.map { source -> [String: Any] in
                ["id": source.id, "name": source.credit?.short ?? source.name, "clock": source.clock, "hasCredit": source.credit != nil, "link": source.credit?.webLink?.absoluteString ?? NSNull()]
            },
            "checks": state.exportChecks(used).map { ["id": $0.id, "kind": "\($0.problem)", "text": $0.text] },
        ] as [String: Any]
    }

    // MARK: Reels

    private static let lengths: [HighlightsView.Length] = [.short, .medium, .long]
    private typealias Found = (list: [Highlight], chosen: Set<Double>, titles: [Double: String], withTitle: Bool)

    private func changeReels(_ change: (inout Found, MediaItem) throws -> Void) rethrows {
        guard let item = state.transcriptItem, var found = state.foundReels[item.id] else { return }
        try change(&found, item)
        state.foundReels[item.id] = found
    }

    private func spoken(in item: MediaItem) -> ([SpokenPhrase], [TimeSpan]) { (SpokenPhrase.split(state.document.wordsInFilm(of: item)), item.effectiveCuts + state.document.unusedSpans(of: item.id)) }

    private func findReels() {
        guard let item = state.transcriptItem else { return }
        state.findHighlights(length: state.panels.reelLength.range) { found in
            // What was chosen by hand stays in front.
            let known = self.state.foundReels[item.id] ?? (list: [], chosen: [], titles: [:], withTitle: false)
            let own = known.list.filter(\.isOwn)
            let new = found.filter { found in !own.contains { $0.id == found.id } }
            self.state.foundReels[item.id] = (own + new, known.chosen.intersection(own.map(\.id)).union(new.prefix(max(0, 3 - own.count)).map(\.id)), known.titles.filter { entry in own.contains { $0.id == entry.key } }, known.withTitle)
        }
    }

    func reels() -> Any {
        let names = Dictionary(state.projectList.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        var value: [String: Any] = [
            "count": state.exportCount, "length": "\(state.panels.reelLength)", "isOrigin": state.reelOrigin?.film == state.document.id,
            "ready": state.readyReels.map { ["id": $0.uuidString, "name": names[$0] ?? "", "isExported": state.exportChoice.contains($0)] as [String: Any] },
            "films": state.projectList.map { ["id": $0.id.uuidString, "name": $0.name, "isExported": state.exportChoice.contains($0.id)] as [String: Any] },
        ]
        // The cards cost some reading, so they are only made for the page that shows them.
        guard state.page == .reel else { return value }
        guard let item = state.transcriptItem, !item.transcript.isEmpty else { value["needsText"] = true; return value }
        value["name"] = item.title
        guard let found = state.foundReels[item.id] else { return value }
        value["withTitle"] = found.withTitle
        let (phrases, cuts) = spoken(in: item)
        value["cards"] = found.list.map { reel -> [String: Any] in
            let words = phrases.filter { $0.start < reel.span.end && $0.end > reel.span.start }.suffix(6).flatMap(\.words).filter { $0.start < reel.span.end && $0.end > reel.span.start }
            func can(_ atStart: Bool, _ step: Int) -> Bool { HighlightFinder.moved(reel, atStart: atStart, by: step, phrases: phrases, cuts: cuts) != nil }
            return ["id": reel.id, "title": reel.title, "opening": found.titles[reel.id] ?? reel.title, "score": reel.score, "reasons": reel.reasons.map(L.Highlights.reason), "isOwn": reel.isOwn, "start": reel.span.start,
                    "duration": reel.duration, "isChosen": found.chosen.contains(reel.id), "ending": words.suffix(6).map(\.text).joined(separator: " "),
                    "canStart": [can(true, -1), can(true, 1)], "canEnd": [can(false, -1), can(false, 1)]]
        }
        return value
    }

    // MARK: Templates

    private func template(_ order: Order) throws -> (FilmTemplate, AssetPack) {
        let (pack, id) = (try pack(order), try order.text("template"))
        guard let template = pack.templates.first(where: { $0.id == id }) else { throw Order.Failure.missing("template") }
        return (template, pack)
    }

    func templates(of pack: AssetPack) -> [[String: Any]] {
        pack.templates.map { template in
            ["id": template.id, "name": template.name, "about": template.about, "scenes": template.scenes.enumerated().map { index, scene in
                ["hint": scene.hint, "duration": scene.duration, "hasTitle": template.titles.contains { $0.scene == index }] as [String: Any]
            }]
        }
    }

    /// The places of the template, with the recording that stands there. Only while its sheet is open.
    func places() -> Any {
        let document = state.document
        var value: [String: Any] = ["isOpen": state.sheet == .templateTexts, "canReopen": document.titles.contains { $0.isFromTemplate == true } || document.overlays.contains { $0.isFromTemplate == true }]
        guard state.sheet == .templateTexts else { return value }
        func file(_ media: UUID) -> [String: Any] { document.media[media].map { ["file": AppFolders.media.appendingPathComponent($0.fileName).path, "isImage": $0.kind == .image, "length": $0.duration] } ?? [:] }
        if let template = state.usedTemplate {
            let shots = template.shots(in: document.clips)
            value["shots"] = shots.enumerated().map { index, shot -> [String: Any] in
                let scene = shot.place.flatMap { template.scenes.indices.contains($0) ? template.scenes[$0] : nil }
                let (pieces, clip) = (document.clips[shot.pieces], document.clips[shot.pieces.lowerBound])
                let (length, wanted, usual) = (document.media[clip.mediaID]?.duration ?? 0, scene?.duration ?? 0, scene?.length ?? 0)
                let (seen, isOne) = (pieces.reduce(0) { $0 + $1.map.duration }, pieces.count == 1)
                let isWhole = clip.sourceEnd - clip.sourceStart >= length - 0.05
                // Somebody is still talking where the shot ends.
                let isCut = isOne && wanted > 0 && !isWhole && (state.templateSpeech[clip.mediaID] ?? []).contains { $0.start < clip.sourceEnd - 0.05 && $0.end > clip.sourceEnd + 0.2 || $0.start >= clip.sourceEnd && $0.start < clip.sourceEnd + 1 }
                var row: [String: Any] = ["id": clip.id.uuidString, "media": file(clip.mediaID), "hint": scene?.hint ?? "", "seen": seen, "start": clip.sourceStart, "isWhole": isWhole, "isCut": isCut,
                                          "isRepeated": index > 0 && shot.place != nil && shots[index - 1].place == shot.place,
                                          "canMoveUp": index > 0 && shot.place != nil && shots[index - 1].place != nil, "canMoveDown": index < shots.count - 1 && shot.place != nil && shots[index + 1].place != nil,
                                          "canBeWhole": isOne && (wanted > 0 ? !isWhole || clip.map.duration > wanted + 0.05 : usual > 0 && length > usual + 0.5)]
                if isOne, wanted > 0, seen < wanted - 0.15, length < wanted { row["wanted"] = wanted }
                let room = length - (clip.sourceEnd - clip.sourceStart)
                if isOne, !isWhole, room > 0.2 { row["room"] = room }
                return row
            }
        }
        value["photos"] = document.overlays.filter { $0.isFromTemplate == true && $0.isInsert }.sorted { $0.start < $1.start }.map { clip -> [String: Any] in
            var row: [String: Any] = ["id": clip.id.uuidString, "media": file(clip.mediaID), "start": clip.start, "needsFilm": clip.needsFilm == true, "from": clip.sourceStart]
            if let item = document.media[clip.mediaID], item.kind == .video, item.duration - clip.duration * clip.speed.rate > 0.2 { row["room"] = item.duration - clip.duration * clip.speed.rate }
            return row
        }
        value["titles"] = document.titles.filter { $0.isFromTemplate == true }.sorted { $0.start < $1.start }.map { ["id": $0.id.uuidString, "start": $0.start, "text": $0.text] as [String: Any] }
        let (template, isFresh, needsWords) = (state.usedTemplate, state.isTemplateFresh, state.speechSources.contains { $0.transcript.isEmpty })
        value["can"] = ["captions": needsWords, "pauses": !state.speechSources.isEmpty, "beat": document.clips.count > 1 && document.audioClips.contains { $0.lane == .music }]
        value["wants"] = ["captions": template?.showsCaptions == true && needsWords, "pauses": isFresh && template?.shortensPauses == true, "beat": isFresh && template != nil && (state.currentRecipe.syncsCutsToBeat || template?.recipe?.syncsCutsToBeat == true)]
        return value
    }

    // MARK: Charts and drawings

    /// Colours of the drawings as they were made; reading them takes a moment.
    @Observable final class DrawnColors { var colors: [ChartSpec.ColorSource: [RGBAColor]] = [:]; @ObservationIgnored var asked: Set<ChartSpec.ColorSource> = [] }

    func figure() throws -> Any {
        guard case .overlay(let id) = state.selection, let clip = overlay(id), clip.isGraphic == true else { return NSNull() }
        var value: [String: Any] = ["id": id.uuidString]
        let source = clip.colorSource
        if let known = drawn.colors[source] { value["colors"] = try plain(clip.colors?.to ?? known) } else if drawn.asked.insert(source).inserted {
            Task { self.drawn.colors[source] = await self.state.colors(of: clip) }
        }
        guard let chart = clip.chart else { return value }
        let kind = chart.kind
        var facts: [String: Any] = [
            "isScheme": kind.isScheme, "isSingle": kind.isSingle, "hasMaximum": kind.hasMaximum, "least": kind.room.lowerBound, "most": kind.room.upperBound, "accent": chart.accent ?? -1,
            "kinds": chart.fitting.map { ["id": $0.rawValue, "name": L.Charts.kindName($0)] }, "automatic": L.Charts.automatic(ChartSpec.text(chart.top, places: ChartSpec.places(of: [chart.top]))),
            "texts": chart.values.map { ChartSpec.text($0.value, places: ChartSpec.places(of: [$0.value]), isGrouped: false) }, "font": chart.font ?? ChartDrawing.usualFont,
            "names": chart.values.indices.map { place in chart.values[place].label ?? (kind.isScheme ? L.Charts.place(kind, place) : chart.text(chart.values[place].value)) },
        ]
        if kind.isScheme { facts["places"] = chart.values.indices.map { L.Charts.place(kind, $0) } }
        if let second = chart.second { facts["seconds"] = second.map { ChartSpec.text($0, places: ChartSpec.places(of: [$0]), isGrouped: false) } }
        if let maximum = chart.maximum { facts["maximum"] = ChartSpec.text(maximum, places: ChartSpec.places(of: [maximum]), isGrouped: false) }
        if !kind.isSingle, let item = state.document.media[clip.mediaID] { facts["shape"] = "\(ChartSpec.Shape(ratio: item.width / max(item.height, 1)))" }
        value["chart"] = facts
        return value
    }

    /// A number as somebody types it. Several at once fill the rows from here on.
    private func typeNumber(_ order: Order) throws -> Any? {
        guard let clip = overlay(try order.id()), let chart = clip.chart else { return nil }
        let (field, index, text, isDone) = (try order.text("field"), Int((try? order.number("index")) ?? 0), try order.text("text"), order.isOn("isDone"))
        if field == "maximum" {
            let number = ChartSpec.number(text)
            if text.isEmpty || number != nil { state.editChart(clip.id, key: "maximum") { $0.maximum = number } }
            return nil
        }
        if !chart.kind.isSingle, let several = ChartSpec.values(text), several.count > 1 {
            if isDone, field == "value" { paste(several, from: index, clip.id, chart) }
            return nil
        }
        guard let number = ChartSpec.number(text) else { return nil }
        if number < 0, !chart.kind.allowsNegative {
            // Said when the field is left: until then more may be typed.
            if isDone { state.say(L.Charts.noNegative) }
            return nil
        }
        state.editChart(clip.id, key: "\(field)-\(index)") { chart in
            if field == "second" { if index < chart.second?.count ?? 0 { chart.second?[index] = number } } else if index < chart.values.count { chart.values[index].value = number }
        }
        return nil
    }

    private func paste(_ values: [ChartSpec.Value], from place: Int, _ id: UUID, _ chart: ChartSpec) {
        if !chart.kind.allowsNegative, values.contains(where: { $0.value < 0 }) { state.say(L.Charts.noNegative); return }
        state.editChart(id) { chart in
            // Pasted at the beginning they are the whole chart; names stay where the new ones have none.
            let old = chart.values
            let new = values.enumerated().map { offset, value in ChartSpec.Value(value.value, value.label ?? (place + offset < old.count ? old[place + offset].label : nil)) }
            chart.values = Array(old.prefix(place)) + new + (place == 0 ? [] : Array(old.dropFirst(place + new.count)))
        }
        if place + values.count > chart.kind.room.upperBound { state.say(L.Charts.tooMany(chart.kind.room.upperBound)) }
    }

    // MARK: Writing by hand

    func ink() throws -> Any {
        guard let ink = state.ink else { return NSNull() }
        let drawing = ink.drawing
        var value: [String: Any] = [
            "pen": ink.pen.rawValue, "width": ink.width, "color": try plain(ink.color), "erases": ink.erases, "canUndo": ink.canUndo, "canRedo": ink.canRedo, "isLive": ink.isLive, "isSaving": ink.isSaving, "ratio": drawing.ratio,
            "usual": try [RGBAColor.cream, InkDrawing.ink, RGBAColor(hex: 0xE8C15A)].map { try plain($0) },
            "strokes": try drawing.strokes.map { stroke -> [String: Any] in
                ["pen": stroke.pen.rawValue, "color": try plain(drawing.color(of: stroke)), "width": stroke.width, "points": stroke.points.flatMap { [$0.x, $0.y, $0.width] }]
            },
        ]
        if let board = drawing.board { value["board"] = ["paper": board.paper.rawValue, "pattern": board.pattern.rawValue, "color": try plain(board.paper.color), "ruling": try plain(board.paper.ruling)] }
        return value
    }
}

/// Records a commentary with the microphone while the film runs. The window hears it, here it becomes a file.
@MainActor
class NarrationRecorder {
    let start: Double
    private static var current: NarrationRecorder?
    private var samples: [UInt8] = []
    private var isRunning = false

    init(start: Double) { self.start = start }

    /// Opens the microphone, and only that.
    func isAllowed() async -> Bool { await (try? Host.ask("microphone", ["order": "open"])) != nil }

    func begin(onInterruption: @escaping @MainActor () -> Void) throws { (isRunning, Self.current) = (true, self) }

    static func hear(_ piece: UnsafeRawBufferPointer) { if let current, current.isRunning { current.samples += piece } }

    /// - Returns: the finished file
    func stop() -> URL? {
        Task { _ = try? await Host.ask("microphone", ["order": "close"]) }
        if Self.current === self { Self.current = nil }
        guard isRunning, !samples.isEmpty else { return nil }
        isRunning = false
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(L.Audio.narration) \(format.string(from: Date()))").appendingPathExtension("wav")
        func number(_ value: Int, _ size: Int) -> [UInt8] { (0..<size).map { UInt8(value >> ($0 * 8) & 255) } }
        let head = Array("RIFF".utf8) + number(36 + samples.count, 4) + Array("WAVEfmt ".utf8) + number(16, 4) + number(1, 2) + number(1, 2) + number(48_000, 4) + number(96_000, 4) + number(2, 2) + number(16, 2) + Array("data".utf8) + number(samples.count, 4)
        do { try Data(head + samples).write(to: url, isWhole: true) } catch { Host.log("narration: \(error)"); return nil }
        samples = []
        return url
    }
}

/// A piece of the voice: 48 000 whole numbers of two bytes a second
@_cdecl("kadr_voice") public func kadrVoice(_ samples: UnsafeRawPointer, _ size: Int32) { MainActor.assumeIsolated { NarrationRecorder.hear(UnsafeRawBufferPointer(start: samples, count: Int(size))) } }

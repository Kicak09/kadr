import Foundation
import KadrHost
import Observation

// The window talks to the shared code with JSON: a buffer goes in, a buffer comes out.
// Everything is called from one thread, which is the main actor of the shared code.

@_cdecl("kadr_alloc") public func kadrAlloc(_ size: Int32) -> UnsafeMutableRawPointer { .allocate(byteCount: max(1, Int(size)), alignment: 16) }
@_cdecl("kadr_free") public func kadrFree(_ pointer: UnsafeMutableRawPointer) { pointer.deallocate() }

nonisolated(unsafe) private var answer: [UInt8] = []

private func give(_ data: Data) -> Int32 { answer = [UInt8](data); return Int32(answer.count) }

/// Place of the last answer; it stays valid until the next call.
@_cdecl("kadr_answer") public func kadrAnswer() -> UnsafePointer<UInt8>? { answer.withUnsafeBufferPointer { $0.baseAddress } }

@_cdecl("kadr_start") public func kadrStart() -> Int32 {
    kadr_install_queue()
    return MainActor.assumeIsolated {
        Session.shared.state.installBundledPacks()
        Task { await SpeechModel.shared.look() }
        return 1
    }
}

/// - Returns: length of the answer, negative for an error with its text as the answer
@_cdecl("kadr_call") public func kadrCall(_ input: UnsafeMutableRawPointer, _ size: Int32) -> Int32 {
    MainActor.assumeIsolated {
        do {
            guard let order = try JSONSerialization.jsonObject(with: Data(bytes: input, count: Int(size))) as? [String: Any], let name = order["name"] as? String else { throw Order.Failure.unreadable }
            let result = try Session.shared.run(name, Order(order))
            if let data = result as? Data { return give(data) }
            return give(result == nil ? Data("null".utf8) : try JSONSerialization.data(withJSONObject: result ?? NSNull(), options: [.fragmentsAllowed]))
        } catch {
            return -max(1, give(Data(error.localizedDescription.utf8)))
        }
    }
}

/// The parts of the state that have changed since the last time, as one JSON object
@_cdecl("kadr_state") public func kadrState() -> Int32 { MainActor.assumeIsolated { give(Session.shared.news()) } }

@_cdecl("kadr_run") public func kadrRun(_ budget: Double) -> Double { kadr_run_tasks(budget) }

@_cdecl("kadr_resume") public func kadrResume(_ number: Int32, _ data: UnsafeMutableRawPointer, _ size: Int32, _ isError: Int32) { Host.resume(number, Data(bytes: data, count: Int(size)), isError: isError != 0) }

@_cdecl("kadr_progress") public func kadrProgress(_ film: Int32, _ part: Double) { Host.progress[Int(film)]?(part) }

@_cdecl("kadr_tick") public func kadrTick(_ time: Double) { MainActor.assumeIsolated { Session.shared.state.preview.tick(time) } }

// MARK: Pictures

/// A frame that the window has decoded for a track of a film. A frame without a number takes the old one away.
@_cdecl("kadr_frame") public func kadrFrame(_ film: Int32, _ track: Int32, _ frame: Int32, _ width: Int32, _ height: Int32, _ format: Int32, _ colors: Int32) {
    MainActor.assumeIsolated {
        let kinds: [Int32: [String: String]] = [1: ["matrix": "bt2020-ncl", "transfer": "hlg", "primaries": "bt2020"], 2: ["matrix": "bt2020-ncl", "transfer": "pq", "primaries": "bt2020"]]
        Session.shared.frames[film, default: [:]][track] = frame == 0 ? nil : CVPixelBuffer(id: frame, width: Int(width), height: Int(height), format: Int(format), colors: kinds[colors] ?? [:])
    }
}
@_cdecl("kadr_forget_frames") public func kadrForgetFrames(_ film: Int32) { MainActor.assumeIsolated { Session.shared.frames[film] = nil } }

/// Writes one picture of a film on the tape.
/// - Parameter film: 0 = the preview
/// - Returns: 0 when there is nothing to draw
@_cdecl("kadr_render") public func kadrRender(_ film: Int32, _ time: Double, _ output: Int32, _ width: Int32, _ height: Int32) -> Int32 {
    MainActor.assumeIsolated { Session.shared.render(film, time, CVPixelBuffer(id: output, width: Int(width), height: Int(height), format: kCVPixelFormatType_32BGRA)) ? 1 : 0 }
}

@_cdecl("kadr_tape_words") public func kadrTapeWords() -> UnsafePointer<Int32>? { Tape.shared.words.withUnsafeBufferPointer { $0.baseAddress } }
@_cdecl("kadr_tape_word_count") public func kadrTapeWordCount() -> Int32 { Int32(Tape.shared.words.count) }
@_cdecl("kadr_tape_bytes") public func kadrTapeBytes() -> UnsafePointer<UInt8>? { Tape.shared.bytes.withUnsafeBufferPointer { $0.baseAddress } }
@_cdecl("kadr_tape_byte_count") public func kadrTapeByteCount() -> Int32 { Int32(Tape.shared.bytes.count) }
@_cdecl("kadr_tape_clear") public func kadrTapeClear() { Tape.shared.clear() }

// MARK: The end of the sound

nonisolated(unsafe) private var limiter = MasterLimiter()
@_cdecl("kadr_limiter_start") public func kadrLimiterStart(_ gain: Double) { limiter = MasterLimiter(gain: gain) }
/// Interleaved stereo samples, changed in place
@_cdecl("kadr_limiter_process") public func kadrLimiterProcess(_ samples: UnsafeMutablePointer<Float>, _ count: Int32) {
    let piece = CMSampleBuffer(Data(bytes: samples, count: Int(count) * 4))
    limiter.process(piece)
    piece.bytes.copyBytes(to: UnsafeMutableRawBufferPointer(start: samples, count: Int(count) * 4))
}
@_cdecl("kadr_limiter_loudness") public func kadrLimiterLoudness() -> Double { limiter.loudness ?? -1000 }
@_cdecl("kadr_limiter_peak") public func kadrLimiterPeak() -> Double { limiter.highestPeak }

/// What the window wants, with its values
struct Order {
    enum Failure: LocalizedError {
        case unreadable, unknown(String), missing(String)
        var errorDescription: String? {
            switch self {
            case .unreadable: "Unreadable order"
            case .unknown(let name): "Unknown order: \(name)"
            case .missing(let key): "Missing value: \(key)"
            }
        }
    }
    let values: [String: Any]
    init(_ values: [String: Any]) { self.values = values }

    subscript(_ key: String) -> Any? { values[key].flatMap { $0 is NSNull ? nil : $0 } }
    func text(_ key: String) throws -> String { if let text = self[key] as? String { text } else { throw Failure.missing(key) } }
    func number(_ key: String) throws -> Double { if let value = Self.number(self[key]) { value } else { throw Failure.missing(key) } }
    func isOn(_ key: String) -> Bool { self[key] as? Bool ?? false }
    func id(_ key: String = "id") throws -> UUID { if let id = UUID(uuidString: try text(key)) { id } else { throw Failure.missing(key) } }
    func ids(_ key: String = "ids") -> [UUID] { (self[key] as? [Any] ?? []).compactMap { ($0 as? String).flatMap(UUID.init) } }
    func urls(_ key: String = "files") -> [URL] { (self[key] as? [Any] ?? []).compactMap { ($0 as? String).map { URL(fileURLWithPath: $0) } } }
    func value<Value: Decodable>(_ key: String, as: Value.Type) throws -> Value {
        guard let value = self[key] else { throw Failure.missing(key) }
        return try JSONDecoder().decode(Value.self, from: JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]))
    }
    static func number(_ value: Any?) -> Double? { (value as? Double) ?? (value as? Int).map(Double.init) ?? (value as? NSNumber)?.doubleValue }
}

/// Changes one value inside of anything that can be written down: `path` leads through its names and numbers.
enum Patch {
    static func apply<Value: Codable>(_ value: Value, _ path: [Any], _ new: Any?) throws -> Value {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value), options: [.fragmentsAllowed])
        let changed = set(object, path[...], new) ?? NSNull()
        return try JSONDecoder().decode(Value.self, from: JSONSerialization.data(withJSONObject: changed, options: [.fragmentsAllowed]))
    }

    private static func set(_ object: Any?, _ path: ArraySlice<Any>, _ new: Any?) -> Any? {
        guard let step = path.first else { return new }
        let rest = path.dropFirst()
        if let key = step as? String {
            var values = object as? [String: Any] ?? [:]
            values[key] = set(values[key], rest, new)
            return values
        }
        var list = object as? [Any] ?? []
        guard let index = Order.number(step).map({ Int($0) }), list.indices.contains(index) else { return object }
        if let value = set(list[index], rest, new) { list[index] = value } else { list.remove(at: index) }
        return list
    }
}

extension TimelineSelection {
    init?(_ value: Any?) {
        guard let value = value as? [String: Any], let kind = value["kind"] as? String else { return nil }
        if kind == "captions" { self = .captions; return }
        guard let id = (value["id"] as? String).flatMap(UUID.init) else { return nil }
        switch kind {
        case "clip": self = .clip(id)
        case "overlay": self = .overlay(id)
        case "title": self = .title(id)
        case "audio": self = .audio(id)
        default: return nil
        }
    }

    var object: [String: Any] {
        switch self {
        case .clip(let id): ["kind": "clip", "id": id.uuidString]
        case .overlay(let id): ["kind": "overlay", "id": id.uuidString]
        case .title(let id): ["kind": "title", "id": id.uuidString]
        case .audio(let id): ["kind": "audio", "id": id.uuidString]
        case .captions: ["kind": "captions"]
        }
    }
}

@MainActor
final class Session {
    static let shared = Session()
    let state = AppState()
    /// By film and track
    var frames: [Int32: [Int32: CVPixelBuffer]] = [:]
    private var pipelines: [Int32: RenderPipeline] = [:]
    var hold: TimelineHold?

    // MARK: Drawing

    func render(_ film: Int32, _ time: Double, _ output: CVPixelBuffer) -> Bool {
        let snapshot: RenderSnapshot?
        if film == 0 { snapshot = state.preview.snapshot } else { snapshot = Films.all[Int(film)]?.snapshot ?? LookThumbnailer.snapshots[film] }
        guard let snapshot, let context = MetalContext.shared else { return false }
        do {
            if pipelines.count > 3 { pipelines = pipelines.filter { $0.key == 0 } }
            let pipeline = try pipelines[film] ?? RenderPipeline(context: context)
            pipelines[film] = pipeline
            let rate = Double(max(1, state.document.frameRate))
            let sources = frames[film] ?? [:]
            try pipeline.render(snapshot: snapshot, time: time, frameIndex: UInt32(max(0, (time * rate).rounded())), output: output, sourceFrame: { sources[$0] })
            return true
        } catch {
            Host.log("render: \(error)")
            return false
        }
    }
    /// What lies on the disk has changed, but not the film: nobody has told the window yet.
    func touchAll() { dirty.formUnion(sections.map(\.name)) }
    func touchTimeline() { dirty.insert("timeline") }
    func forget(film: Int32) { (pipelines[film], frames[film]) = (nil, nil) }

    // MARK: State

    private struct Section { var name: String; var make: @MainActor () throws -> Any }
    private var dirty: Set<String> = []
    private var isFirst = true
    private lazy var sections: [Section] = [
        Section(name: "film") { try self.film() }, Section(name: "timeline") { self.timeline() }, Section(name: "player") { self.player() }, Section(name: "ui") { self.ui() },
        Section(name: "job") { self.jobs() }, Section(name: "canvas") { self.canvas() }, Section(name: "library") { try self.library() }, Section(name: "sounds") { self.sounds() },
        Section(name: "listening") { self.listening() }, Section(name: "projects") { try self.projects() },
        Section(name: "text") { self.text() }, Section(name: "speech") { self.speech() },
        Section(name: "reels") { self.reels() }, Section(name: "places") { self.places() }, Section(name: "figure") { try self.figure() }, Section(name: "ink") { try self.ink() },
        Section(name: "desk") { self.deskState() }, Section(name: "cameras") { self.cameras() },
    ]

    /// Whatever is finished goes to the folder of the person by itself; there is no other place where they could look for it.
    private var given: Set<UUID> = []
    private func handOver() {
        for file in state.finished where !file.isSaved && file.problem == nil && given.insert(file.id).inserted {
            Task { await state.storeInPhotos(file.id) }
        }
    }

    func news() -> Data {
        handOver()
        if isFirst { (isFirst, dirty) = (false, Set(sections.map(\.name))) }
        var result: [String: Any] = [:]
        for section in sections where dirty.contains(section.name) {
            dirty.remove(section.name)
            withObservationTracking {
                do {
                    result[section.name] = Self.clean(try section.make(), section.name)
                } catch { Host.log("state \(section.name): \(error)") }
            } onChange: { MainActor.assumeIsolated { _ = Session.shared.dirty.insert(section.name) } }
        }
        return (try? JSONSerialization.data(withJSONObject: result)) ?? Data("{}".utf8)
    }

    /// The same value with nothing but the types that can be written as JSON; the writer itself would refuse everything because of one number.
    private static func clean(_ value: Any, _ path: String) -> Any {
        switch value {
        case let value as String: return value
        case let value as NSNumber: return value
        case let value as Bool: return value
        case let value as Int: return value
        case let value as Double: return value.isFinite ? value : 0
        case let value as CGFloat: return value.isFinite ? Double(value) : 0
        case let value as Float: return value.isFinite ? Double(value) : 0
        case let value as Int32: return Int(value)
        case let value as [String: Any]: return Dictionary(uniqueKeysWithValues: value.map { ($0, clean($1, path + "." + $0)) })
        case let value as [Any]: return value.enumerated().map { clean($1, path + "[\($0)]") }
        case is NSNull: return value
        default:
            Host.log("state: \(path) is a \(type(of: value))")
            return NSNull()
        }
    }

    func plain(_ value: some Encodable) throws -> Any { try JSONSerialization.jsonObject(with: JSONEncoder().encode(value), options: [.fragmentsAllowed]) }

    private func film() throws -> Any {
        // The measured path of a steadied shot is long and of no use to the window.
        var document = state.document
        let steadied = Set(document.clips.filter { $0.stabilization.motion != nil }.map(\.id))
        for index in document.clips.indices where steadied.contains(document.clips[index].id) { document.clips[index].stabilization.motion = nil }
        var film = try plain(document) as? [String: Any] ?? [:]
        // Swift writes a dictionary with such keys as a list: key, value, key, value.
        let missing = Set(state.document.media.values.filter(\.isMissing).map(\.id))
        film["media"] = try Dictionary(uniqueKeysWithValues: state.document.media.map { id, item in
            var item = try plain(item) as? [String: Any] ?? [:]
            item["isMissing"] = missing.contains(id)
            return (id.uuidString, item)
        })
        film["canvas"] = ["width": state.document.aspect.canvasWidth, "height": state.document.aspect.canvasHeight]
        let safe = state.document.aspect.safeInsets
        film["safe"] = ["top": safe.top, "bottom": safe.bottom, "leading": safe.leading, "trailing": safe.trailing]
        return film
    }

    private func timeline() -> Any {
        let content = hold.map { state.timelineContent.holding($0.rows, moving: $0.moving) } ?? state.timelineContent
        let film = content.document
        return [
            "duration": content.edl.duration,
            "lanes": TimelineLane.allCases.compactMap { lane -> [String: Any]? in
                guard let lines = content.lines[lane] else { return nil }
                return ["code": lane.code, "title": lane.title, "name": "\(lane)", "lines": lines, "height": lane.baseHeight, "isSound": lane.isSound, "isOff": film.isOff(lane.code), "isLocked": film.isLocked(lane.code)]
            },
            "bars": content.bars.map { bar -> [String: Any] in
                var value: [String: Any] = ["id": bar.id.uuidString, "lane": bar.lane.code, "selection": bar.selection.object, "start": bar.start, "end": bar.end, "title": bar.title, "line": bar.line, "lines": bar.lines]
                if let keys = content.keys[bar.id], !keys.isEmpty { value["keys"] = keys }
                return value
            },
            "segments": content.edl.segments.map { ["clip": $0.clipID.uuidString, "media": $0.mediaID.uuidString, "start": $0.start, "end": $0.end, "sourceStart": $0.sourceStart, "sourceEnd": $0.sourceEnd,
                                                    "head": $0.head, "tail": $0.tail, "transition": $0.transition.duration, "isClipStart": $0.isClipStart] as [String: Any] },
            "voice": content.voice.map { span -> [String: Any] in ["start": span.start, "end": span.end, "sourceStart": span.map.sourceStart, "sourceEnd": span.map.sourceEnd, "media": span.mediaID.uuidString] },
            "cues": content.cues.map { ["start": $0.start, "end": $0.end, "text": $0.text, "words": $0.words.map(\.id.uuidString)] as [String: Any] },
        ] as [String: Any]
    }

    private func player() -> Any {
        let player = state.preview
        var value: [String: Any] = ["time": player.currentTime, "duration": player.duration, "isPlaying": player.isPlaying, "isBuilding": player.isBuilding, "starts": player.starts, "plans": player.plans,
                                    "looks": player.looks, "rate": player.rate, "tempo": player.tempo.name, "hasFilm": player.build != nil,
                                    "isRecording": player.isRecording]
        if let error = player.errorMessage { value["error"] = error }
        if let edge = player.edge, let item = state.document.media[edge.media] { value["edge"] = ["file": AppFolders.media.appendingPathComponent(item.fileName).path, "time": edge.time] as [String: Any] }
        return value
    }

    private func ui() -> Any {
        var value: [String: Any] = [
            "page": state.page.rawValue, "browserTab": state.browserTab.rawValue, "inspectorTab": state.inspectorTab.rawValue, "canUndo": state.canUndo, "canRedo": state.canRedo, "zoom": state.pointsPerSecond,
            "isPicking": state.isPicking, "picked": state.picked.map(\.uuidString), "canPaste": state.clipboard != nil, "canPasteLook": state.canPasteLook, "matchesFilm": state.matchesFilm,
            "graphicPack": state.panels.graphicPack ?? NSNull(), "graphicShelf": "\(state.panels.graphicShelf)", "query": state.panels.libraryQuery, "showsSafeZones": state.showsSafeZones, "dragsShots": state.dragsShots,
            "finished": state.finished.map { file -> [String: Any] in
                var value: [String: Any] = ["id": file.id.uuidString, "path": file.url.path, "name": file.url.lastPathComponent, "isFilm": file.isFilm, "isSaved": file.isSaved]
                if let loudness = file.loudness { value["loudness"] = loudness }
                return value
            },
            "showsFinished": state.showsFinished,
        ]
        if let selection = state.selection { value["selection"] = selection.object }
        if let element = state.selectedElement { value["element"] = ["kind": element.kind, "name": element.name] }
        if let message = state.message { value["message"] = message }
        if let note = state.note { value["note"] = ["text": note.text, "undoes": note.change != nil] as [String: Any] }
        if state.note?.ink != nil { value["canResumeInk"] = true }
        if let recorder = state.recorder { value["recording"] = recorder.start }
        if let sheet = state.sheet { value["sheet"] = sheet.rawValue }
        value["filmColors"] = (try? plain(state.filmColors)) ?? []
        value["ownColors"] = (try? plain(state.ownColors)) ?? []
        return value
    }

    private func jobs() -> Any {
        func value(_ job: RunningJob?) -> Any { job.map { ["title": $0.title, "progress": $0.progress ?? NSNull(), "detail": $0.detail] as [String: Any] } ?? NSNull() }
        var coming = value(state.importJob)
        if state.importJob != nil, let title = Preparing.shared.title { coming = ["title": "Przygotowuję nagranie", "progress": Preparing.shared.part, "detail": "„\(title)” ma format, którego ten komputer nie odtwarza płynnie. Kadr robi z niego własną kopię."] as [String: Any] }
        return ["job": value(state.job), "import": coming]
    }

    /// Frames of everything that can be taken hold of in the picture
    private func canvas() -> Any {
        guard !state.preview.isPlaying else { return ["elements": []] }
        var value: [String: Any] = ["elements": state.canvasElements.map { element in
            ["selection": element.selection.object, "corners": element.corners.map { [$0.x, $0.y] }, "center": [element.center.x, element.center.y],
             "transform": ["x": element.transform.x, "y": element.transform.y, "scale": element.transform.scale, "rotation": element.transform.rotation]] as [String: Any]
        }]
        if let track = state.selectedTransform, state.selection != .captions {
            let time = state.transformTime
            value["key"] = ["isHere": track.key(near: time) != nil, "count": track.keys.count, "isLinear": track.isLinear, "opacity": track.value(at: time).opacity, "time": time] as [String: Any]
        }
        return value
    }

    private func library() throws -> Any {
        var shown: Set<String> = []
        for shelf in [GraphicShelf.everyday, .pictures] { shown.formUnion(GraphicItem.all(in: state.packs, shelf: shelf).map(\.id)) }
        var value: [String: Any] = [:]
        value["packs"] = try state.packs.map { try pack($0, shown) }
        value["categories"] = GraphicCategory.sorted(Set(GraphicItem.every(in: state.packs).map(\.category))).map { category -> [String: Any] in
            ["id": category.rawValue, "name": L.Graphics.category(category), "isPicture": category.isPicture]
        }
        value["looks"] = try LookPreset.allCases.map { preset -> [String: Any] in ["id": preset.rawValue, "name": L.Color.lookName(preset), "look": try plain(preset.parameters)] }
        value["styles"] = try state.recipes.map { style -> [String: Any] in
            ["id": style.id, "name": style.name, "summary": style.summary, "isBuiltIn": style.isBuiltIn, "look": try plain(style.look), "captionStyle": try plain(style.captionStyle)]
        }
        value["fonts"] = state.fonts.map { font -> [String: Any] in ["id": font.id, "file": font.file?.path ?? "", "category": font.category.rawValue] }
        value["aspects"] = AspectPreset.allCases.map { aspect -> [String: Any] in ["id": aspect.rawValue, "title": aspect.title, "ratio": aspect.ratio, "width": aspect.canvasWidth, "height": aspect.canvasHeight] }
        value["names"] = names
        return value
    }

    /// Everything that is chosen from a list, with the words of the iPad
    private var names: [String: Any] {
        func list<Value: RawRepresentable>(_ values: [Value], _ name: (Value) -> String) -> [[String: Any]] where Value.RawValue == String { values.map { ["id": $0.rawValue, "name": name($0)] } }
        return [
            "transitions": list(TransitionKind.allCases, L.Motion.transition), "moves": list(ElementMove.allCases, L.Animation.move), "loops": list(ElementLoop.allCases, L.Animation.loopName),
            "animations": list(CaptionAnimationStyle.allCases, L.Captions.styleName), "layouts": list(OverlayLayout.allCases, L.Timeline.layoutName), "voices": list(VoicePreset.allCases, L.Audio.presetName),
            "effects": list(FilmEffect.Kind.allCases, L.Effects.name), "areas": list(FilmEffect.Area.allCases, L.Effects.areaName), "cameraMoves": list(CameraMove.allCases, L.Transform.move),
            "backdrops": list(Backdrop.Style.allCases, L.Cutout.style), "shelves": list(SoundShelf.allCases, L.Audio.shelf), "fontKinds": list(FontCategory.allCases, L.Captions.category),
            "grounds": list(ChartSpec.Ground.allCases, L.Charts.groundName), "shapes": ChartSpec.Shape.allCases.map { ["id": "\($0)", "name": L.Charts.shape($0)] }, "plays": list(ObjectMotion.Play.allCases, L.Graphics.playName),
            "speeds": SpeedShape.allCases.map { ["id": $0.rawValue, "name": L.Speed.shape($0), "points": $0.points.map { ["position": $0.position, "rate": $0.rate] }] as [String: Any] },
            "springs": SpringPreset.allCases.map { preset -> [String: Any] in ["id": preset.rawValue, "name": preset.title, "path": (0...40).map { preset.solver.value(at: Double($0) / 40 * 1.6) }] },
            "paces": list(InkPace.allCases, L.Ink.pace), "papers": list(InkBoard.Paper.allCases, L.Ink.paper), "patterns": list(InkBoard.Pattern.allCases, L.Ink.pattern), "pens": list(InkPen.allCases, L.Ink.short),
        ]
    }

    private func pack(_ pack: AssetPack, _ shown: Set<String>) throws -> [String: Any] {
        func path(_ file: String) -> String { PackLibrary.effectURL(file, of: pack).path }
        var value: [String: Any] = ["id": pack.id, "name": pack.name, "about": pack.about, "isBundled": PackLibrary.bundled[pack.id] != nil, "isOwn": pack.id == AssetPack.ownID,
                                    "styles": pack.styles.map(\.id), "sounds": pack.sounds.count, "fonts": pack.fonts.map(\.name)]
        value["templates"] = templates(of: pack)
        value["looks"] = try pack.looks.map { look -> [String: Any] in ["id": look.id, "name": look.name, "look": try plain(look.look)] }
        value["titles"] = try pack.titles.map { try plain($0) }
        value["effects"] = pack.effects.map { effect -> [String: Any] in ["id": effect.id, "name": effect.name, "picture": path(effect.picture)] }
        value["graphics"] = GraphicItem.every(in: [pack]).map { item -> [String: Any] in
            var value: [String: Any] = ["id": item.graphic.id, "key": item.id, "name": item.graphic.name, "path": path(item.graphic.file), "category": item.category.rawValue]
            (value["isPicture"], value["moves"], value["isTwin"], value["tags"]) = (item.category.isPicture, item.moves, !shown.contains(item.id), item.graphic.tags ?? [])
            if let look = item.graphic.look { value["look"] = look }
            if let motion = item.motion { value["frames"] = motion.count }
            if let text = item.graphic.text, let sample = try? plain(text) { value["text"] = sample }
            if item.graphic.chart != nil || item.graphic.template?.chart != nil { value["isChart"] = true }
            return value
        }
        return value
    }

    private func sounds() -> Any {
        let library = state.audioLibrary
        return library.sounds.map { sound -> [String: Any] in
            var value: [String: Any] = ["id": sound.id, "title": sound.asset.title, "lane": sound.lane.rawValue, "shelf": sound.shelf.rawValue, "category": sound.category, "license": sound.license, "tags": sound.tags,
                                        "isFavorite": library.favorites.contains(sound.id), "isOwn": sound.asset.origin == .user]
            if let mood = sound.mood { value["mood"] = mood }
            if let length = sound.length { value["length"] = length }
            if let source = sound.source { value["author"] = source.author; value["link"] = source.link }
            return value
        }
    }

    private func listening() -> Any {
        var value: [String: Any] = ["playing": state.audioLibrary.playingID ?? NSNull(), "position": state.audioLibrary.position, "changes": AVAudioPlayer.changes]
        if let player = AVAudioPlayer.current, player.isPlaying { value["sound"] = ["file": player.url.path, "volume": player.volume, "at": player.position] as [String: Any] }
        if let trial = state.trial { value["trying"] = trial.sound.id }
        return value
    }

    private func projects() throws -> Any {
        [
            "current": state.document.id.uuidString,
            "list": state.projectList.map { film -> [String: Any] in
                var value: [String: Any] = ["id": film.id.uuidString, "name": film.name, "modified": film.modifiedAt.timeIntervalSince1970, "duration": film.duration, "bytes": Double(film.bytes)]
                if let item = film.picture { value["picture"] = ["file": AppFolders.media.appendingPathComponent(item.fileName).path, "isImage": item.kind == .image, "ratio": item.width / max(1, item.height)] as [String: Any] }
                return value
            },
            "damaged": state.damagedProjects.map(\.uuidString),
        ] as [String: Any]
    }

    // MARK: What was said

    /// Where somebody speaks in the recordings; `nil` until the pauses are asked for
    @Observable final class Voices { var spans: [UUID: [TimeSpan]]?; var isListening = false }
    let voices = Voices()
    let drawn = DrawnColors()
    let findings = Findings()
    var mixWatch: Task<Void, Never>?
    /// What was said twice, as it was shown last
    var takes: [TakeGroup] = []
    /// When the stroke that is being written has begun
    var inkMoment: Double?

    func lookForPauses() {
        guard !voices.isListening else { return }
        voices.isListening = true
        Task {
            voices.spans = (try? await state.speechOfShots()) ?? [:]
            voices.isListening = false
        }
    }

    /// The text of the shown recording, in short names: a film of an hour has ten thousand words.
    private func text() -> Any {
        let page = state.textPage
        let narration = state.shownNarration
        var value: [String: Any] = ["isNarration": narration != nil, "doubts": page.doubts]
        if let id = narration?.id ?? state.transcriptItem?.id { value["source"] = id.uuidString }
        value["sources"] = state.speechSources.map { ["id": $0.id.uuidString, "name": $0.title] }
            + state.document.audioClips.filter { $0.lane == .narration && $0.transcript?.isEmpty == false }.map { ["id": $0.id.uuidString, "name": "\(L.Audio.narration): \($0.asset.title)"] }
        value["sentences"] = page.sentences.map { sentence -> [String: Any] in
            var row: [String: Any] = ["words": sentence.words.enumerated().map { index, word -> [String: Any] in
                var value: [String: Any] = ["id": word.id.uuidString, "t": word.text, "s": word.start, "e": word.end]
                if word.isCut { value["cut"] = true }
                if word.isHidden == true { value["hidden"] = true }
                if word.isEmphasized { value["strong"] = true }
                if word.isDoubtful { value["doubt"] = true }
                if sentence.outside.contains(index) { value["out"] = true }
                return value
            }]
            if !sentence.pauses.isEmpty {
                row["pauses"] = Dictionary(uniqueKeysWithValues: sentence.pauses.map { place, pauses in
                    (String(place), pauses.map { ["media": $0.mediaID.uuidString, "start": $0.span.start, "end": $0.span.end, "isCut": $0.isCut] as [String: Any] })
                })
            }
            return row
        }
        return value
    }

    /// Everything around the text: the model, the pauses that a limit would cut, and the hesitations
    private func speech() -> Any {
        let document = state.document
        let words = state.transcriptItem?.transcript ?? []
        let fillers = FillerDetector.matches(in: words, fillers: document.fillerWords)
        var value: [String: Any] = [
            "isReady": SpeechModel.shared.isReady, "megabytes": state.whisperModel.megabytes, "words": document.allWords.count, "isWaiting": state.captionsWaitFor == document.id,
            "asksAgain": state.asksForNewTranscript, "sources": state.speechSources.count,
            "threshold": document.pauses.threshold, "tempo": document.pauses == .dynamic ? "dynamic" : document.pauses == .natural ? "natural" : "own",
            "hasPauses": document.media.values.contains { !$0.pauseCuts.isEmpty }, "isListening": voices.isListening,
            "fillers": words.reduce(0) { $0 + (!$1.isCut && fillers.contains($1.id) ? 1 : 0) },
            "phrases": FillerDetector.phrases.map { ["text": $0, "isOn": document.fillerWords.contains($0)] as [String: Any] },
        ]
        if let problem = state.transcriptProblem { value["problem"] = problem }
        if let spans = voices.spans {
            let effect = document.effect(of: document.pauseCuts(speech: spans, settings: document.pauses))
            value["found"] = ["count": effect.count, "seconds": effect.seconds] as [String: Any]
        }
        return value
    }
}

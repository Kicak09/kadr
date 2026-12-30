import Foundation

/// Lays an effect upon the thing that was outlined.
extension AppState {
    /// Gives the area of the effect the shape of the thing, a little larger. -> `nil` when this is no effect with an area
    /// - Parameter box: what was outlined, as shares of the canvas
    func lay(_ selection: TimelineSelection?, on points: [TrackedPoint], _ box: CGRect, at time: Double) -> (clip: OverlayClip, place: FrameTransform)? {
        guard case .overlay(let id) = selection, var clip = document.overlays.first(where: { $0.id == id }), var effect = clip.effect, effect.area != .whole,
              let here = points.min(by: { abs($0.time - time) < abs($1.time - time) }) else { return nil }
        let ratio = document.aspect.ratio
        // An oval reaches the corners of a box only when it is larger, and a soft edge covers nothing.
        let room = (effect.area == .oval ? 1.38 : 1.14) + 0.35 * effect.softness
        let (width, height) = (max(Double(box.width) * room, 0.012), max(Double(box.height) * room, 0.012))
        effect.proportion = min(max(width * ratio / height, 0.3), 3)
        clip.effect = effect
        clip.layout = .framed
        clip.frame.scale = min(max(width, height, 0.05), 1)
        let rest = Self.restingBox(clip, MediaItem(kind: .image, fileName: "", title: "", width: effect.proportion * 1000, height: 1000), document.aspect)
        let place = FrameTransform(x: here.x - Double(rest.midX), y: here.y - Double(rest.midY), scale: max(width / Double(rest.width), height / Double(rest.height)))
        return (clip, place)
    }
}

/// Tries every part of the program on this computer and says in plain words what works. Nothing leaves it.
extension SelfCheck {
    private struct Failure: Error { var text: String }
    private struct Machine: Decodable { var system: String; var memory, free: Double; var graphics: String; var hevc, hevc10, writesHEVC, hasTool: Bool }
    private struct Share: Decodable { var share: Double? }
    private static let sampleName = "kadr-check.mp4"

    /// - Parameter document: the open project; its first seconds are used, so the check covers real footage
    @MainActor static func run(_ document: ProjectDocument, speechModel: WhisperModel, onResult: @escaping @MainActor (Result) -> Void) async {
        func step(_ title: String, _ body: () async throws -> String?) async {
            guard !Task.isCancelled else { return }
            do {
                let detail = try await body()
                onResult(Result(title: title, state: detail == nil ? .skipped : .passed, detail: detail ?? "Pominięte: potrzebny jest film z głosem do 3 minut i pobrany model mowy"))
            } catch let failure as Failure { onResult(Result(title: title, state: .failed, detail: failure.text)) } catch {
                guard !Task.isCancelled else { return }
                onResult(Result(title: title, state: .failed, detail: error.localizedDescription))
            }
        }

        let machine = try? await Host.ask("machine", [:], as: Machine.self)
        await step(L.Check.device) {
            guard let machine else { throw Failure(text: L.Check.notAvailable) }
            return "\(machine.system), \(String(format: "%.0f GB RAM", machine.memory / 1_073_741_824)), \(L.Check.free(machine.free / 1e9))"
        }
        await step(L.Check.graphics) {
            guard let machine else { throw Failure(text: L.Check.noGraphics) }
            return machine.graphics
        }
        await step("Nagrania HEVC z iPhone’a") {
            guard let machine else { return nil }
            switch (machine.hevc, machine.hevc10) {
            case (true, true): return "Karta graficzna je czyta, także HDR"
            case (true, false): return "Karta graficzna czyta zwykłe, a HDR nie. Nagrywaj bez HDR albo zaktualizuj sterownik karty"
            default: return "Karta graficzna ich nie czyta, więc Kadr przygotuje własną kopię każdego nagrania. Szybciej będzie z nowszym sterownikiem (Windows Update albo Lenovo Vantage)"
            }
        }
        await step("Zapis HEVC i ProRes") {
            guard let machine else { return nil }
            guard machine.hasTool else { throw Failure(text: "Brakuje części Kadru, która je zapisuje. Zainstaluj Kadr jeszcze raz") }
            return machine.writesHEVC ? "HEVC zapisuje karta graficzna, ProRes procesor" : "Oba zapisuje procesor, więc eksport trwa dłużej"
        }
        await step("Tłumaczenie napisów") {
            struct Answer: Decodable { var texts: [String] }
            let started = Date()
            let text = try await Host.ask("translate", ["texts": ["Dzisiaj pokażę wam, jak zmontować film."], "to": "en"], as: Answer.self).texts.first ?? ""
            guard text.lowercased().contains("today") else { throw Failure(text: text) }
            return "\(text) (\(String(format: "%.1f", Date().timeIntervalSince(started))) s)"
        }
        await step(L.Check.fonts) {
            let fonts = FontLibraryManager.shared.entries
            let missing = fonts.filter { font in font.file.map { !FileManager.default.fileExists(atPath: $0.path) } ?? true }.map(\.id)
            guard missing.isEmpty else { throw Failure(text: L.Check.missing(missing.joined(separator: ", "))) }
            return "\(fonts.count)"
        }
        await step(L.Check.sounds) {
            let assets = Array(Session.shared.state.audioLibrary.catalog.values)
            let broken = assets.filter { asset in AudioLibraryManager.url(for: asset).flatMap { FileManager.default.sizeAndDate(of: $0)?.0 } ?? 0 < 100 }
            guard broken.isEmpty, !assets.isEmpty else { throw Failure(text: L.Check.missing(broken.map(\.title).joined(separator: ", "))) }
            return "\(assets.count)"
        }

        var found: ProjectDocument?
        await step(L.Check.film) {
            found = try await shortFilm(document)
            return found?.name
        }
        guard let film = found, let clip = film.clips.first, let item = film.media[clip.mediaID] else { return }
        let source = AppFolders.media.appendingPathComponent(item.fileName)
        let isSample = item.fileName == sampleName
        defer { if isSample { try? FileManager.default.removeItem(at: source) } }

        for is4K in [false, true] {
            await step(is4K ? L.Check.export4K : L.Check.export) {
                // Four times the picture, so a third of the time says as much.
                var film = film
                if is4K { film.clips[0].sourceEnd = min(clip.sourceEnd, clip.sourceStart + 2) }
                return try await export(film, is4K: is4K)
            }
        }
        await step(L.Tracking.stabilization) {
            let started = Date()
            let motion = try await CameraMotionAnalyzer.analyze(source, range: clip.sourceRange) { _ in }
            let path = StabilizedPath(motion, strength: 0.5)
            return L.Check.motion(motion.times.count, Date().timeIntervalSince(started), Int(((path.zoom - 1) * 100).rounded()))
        }
        await step(L.Check.person) {
            guard !isSample else { return nil }
            let share = try await Host.ask("personShare", ["file": source.path, "time": clip.sourceStart + 0.3], as: Share.self).share
            return share.map { L.Check.personShare(Int(($0 * 100).rounded())) } ?? "Działa, na pierwszej klatce nikogo nie widać"
        }
        await step(L.Audio.isolation) {
            guard item.hasAudio, item.duration <= 180 else { return nil }
            let started = Date()
            let made = try await VoiceIsolator.isolate(source, amount: 1, sampleRate: 48_000)
            defer { try? FileManager.default.removeItem(at: made) }
            guard try await abs(MediaAssetCache.shared.entry(for: made).audioEnd - MediaAssetCache.shared.entry(for: source).audioEnd) < 0.1 else { throw Failure(text: L.Check.notAvailable) }
            return "\(String(format: "%.0f", item.duration)) s nagrania w \(String(format: "%.1f", Date().timeIntervalSince(started))) s"
        }
        await step(L.Settings.transcription) {
            guard !isSample, item.hasAudio, item.duration <= 180, WhisperKitService.downloadedFolder(speechModel) != nil else { return nil }
            let started = Date()
            let words = try await TranscriptEngine.transcribe(item, model: speechModel) { _ in }
            return L.Check.words(words.count, Date().timeIntervalSince(started))
        }
    }

    private static func export(_ film: ProjectDocument, is4K: Bool) async throws -> String {
        // A name with an identifier is taken away with the next start, should Kadr be ended in the middle.
        let url = AppFolders.exports.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let started = Date()
        try await VideoExporter.export(film, lut: nil, settings: ExportSettings(is4K: is4K), to: url) { _ in }
        let elapsed = Date().timeIntervalSince(started)
        let made = try await MediaImporter.inspect(url)
        let planned = film.edl.duration
        guard abs(made.duration - planned) < 0.2 else { throw Failure(text: L.Check.wrongLength(made.duration, planned)) }
        // The sound has to be in the file, not only its track.
        guard made.hasAudio, try await AudioAnalyzer.shared.envelope(of: url).percentile(0.9) > -60 else { throw Failure(text: L.Check.silent) }
        return L.Check.speed(Int(made.width), Int(made.height), made.duration / max(elapsed, 0.01))
    }

    /// Six seconds of the open project with a title and rain, or of a generated film when the project is empty
    @MainActor private static func shortFilm(_ document: ProjectDocument) async throws -> ProjectDocument {
        var film = document
        film.name = L.Check.yourFilm
        if let clip = film.clips.first(where: { document.media[$0.mediaID].map { $0.kind == .video && FileManager.default.fileExists(atPath: AppFolders.media.appendingPathComponent($0.fileName).path) } ?? false }) {
            var short = clip
            short.sourceEnd = min(clip.sourceEnd, clip.sourceStart + 6)
            film.clips = [short]
        } else {
            let url = AppFolders.media.appendingPathComponent(sampleName)
            try? FileManager.default.removeItem(at: url)
            _ = try await Host.ask("sampleFilm", ["file": url.path, "seconds": 3])
            let item = try await MediaImporter.inspect(url)
            film = ProjectDocument(name: L.Check.sampleFilm, recipe: .essay)
            film.media[item.id] = item
            film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 3)]
        }
        film.overlays = []
        film.titles = [TitleClip(text: "Zażółć gęślą jaźń", start: 0.2, duration: 2, style: film.titleStyle)]
        film.audioClips = [AudioClip(lane: .ambient, asset: AudioAssetRef(origin: .bundled, path: "Ambient/soft_rain.m4a", title: ""), loops: true)]
        return film
    }
}

extension Session {
    /// What went wrong outside of the window belongs into the journal as well.
    func notes() async {
        guard let data = try? await Host.ask("notes", [:]), !data.isEmpty else { return }
        state.note(problem: String(decoding: data, as: UTF8.self))
    }

    func scan() {
        guard findings.scan == nil, !state.isWorking else { return }
        findings.results = []
        state.preview.pause()
        let (document, model) = (state.document, state.whisperModel)
        findings.scan = Task {
            DiagnosticLog.shared.add("SCAN", "started")
            await SelfCheck.run(document, speechModel: model) { result in
                self.findings.results.append(result)
                DiagnosticLog.shared.add("SCAN", "\(result.state) \(result.title): \(result.detail)")
            }
            await self.notes()
            if !Task.isCancelled, let file = self.state.writeScan(self.findings.results) { self.state.add(finished: file) }
            self.findings.scan = nil
        }
    }
}

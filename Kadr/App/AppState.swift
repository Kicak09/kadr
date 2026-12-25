import Foundation
import Observation
import PhotosUI
import SwiftUI
import UIKit

enum TimelineSelection: Equatable, Sendable {
    case clip(UUID), overlay(UUID), title(UUID), audio(UUID), captions
}

enum BottomMode: String, CaseIterable, Identifiable {
    case timeline, transcript, reel
    var id: String { rawValue }
}

enum InspectorTab: String, CaseIterable, Identifiable {
    case color, captions, motion, audio
    var id: String { rawValue }
}

enum ActiveSheet: String, Identifiable {
    case autoLook, transcriptImport, takes, export, settings, crop, scan
    var id: String { rawValue }
}

/// Long-running work shown in the progress capsule.
struct RunningJob: Equatable {
    var id = UUID()
    var title: String
    /// `nil` = unknown length
    var progress: Double?
    var detail = ""
}

@MainActor @Observable
final class AppState {
    // MARK: State

    private(set) var document: ProjectDocument {
        didSet { (cachedEDL, cachedCues) = (nil, nil) }
    }
    @ObservationIgnored private var cachedEDL: EditDecisionList?
    @ObservationIgnored private var cachedCues: [CaptionCue]?
    let preview = PreviewEngine()
    let audioLibrary = AudioLibraryManager()

    var selection: TimelineSelection? {
        didSet {
            guard selection != oldValue else { return }
            // The matching settings open by themselves.
            switch selection {
            case .title, .captions: inspectorTab = .captions
            case .audio: inspectorTab = .audio
            case .clip, .overlay, nil: break
            }
        }
    }
    /// Only the picture, without the panels
    var isPreviewLarge = false
    /// Set while the user draws a box around an object in the preview.
    var tracking: TrackingGoal?
    var page = WorkspacePage.edit {
        didSet {
            guard page != oldValue else { return }
            arrangePanels()
            DiagnosticLog.shared.add("PAGE", page.rawValue)
        }
    }
    var inspectorTab = InspectorTab.color
    var browserTab = BrowserTab.looks
    /// The pack that the panel "Paczki" shows; the first one when `nil`.
    var openPackID: String?
    /// Colours found in the film, the strongest first
    var filmColors: [RGBAColor] = []
    @ObservationIgnored var loadedColorsKey = ""
    @ObservationIgnored var matchIndex = 0
    /// Fixed colours of the user, offered next to those of the film
    var ownColors = UserDefaults.standard.data(forKey: "ownColors").flatMap { try? JSONDecoder().decode([RGBAColor].self, from: $0) } ?? []
    var ownPackFile: URL?
    /// New shapes and texts from packs take a colour from the film.
    var matchesFilm = UserDefaults.standard.bool(forKey: "matchesFilm") { didSet { UserDefaults.standard.set(matchesFilm, forKey: "matchesFilm") } }
    var openPack: AssetPack? { packs.first { $0.id == openPackID } ?? packs.first }
    /// Narrow windows have room for one side panel; this one puts the browser there.
    var showsBrowser = false
    var pointsPerSecond = 60.0
    var sheet: ActiveSheet? {
        didSet { if let sheet, sheet != oldValue { DiagnosticLog.shared.add("SHEET", sheet.rawValue) } }
    }
    var showsSafeZones = false
    var transcriptMediaID: UUID?
    /// Why the last captions did not work; stays visible until the next try
    var transcriptProblem: String?
    var whisperModel: WhisperModel {
        didSet { UserDefaults.standard.set(whisperModel.rawValue, forKey: "whisper.model") }
    }

    private(set) var renderOptions = RenderOptions()
    private(set) var job: RunningJob?
    private(set) var userRecipes: [EditingRecipePreset] = []
    private(set) var packs: [AssetPack] = PackLibrary.installed()
    private(set) var fonts: [FontEntry] = FontLibraryManager.shared.entries
    private(set) var projectList: [ProjectSummary] = []
    var message: String? {
        didSet { if let message { note(problem: message) } }
    }

    private(set) var canUndo = false
    private(set) var canRedo = false

    @ObservationIgnored private var undoStack: [ProjectDocument] = []
    @ObservationIgnored private var redoStack: [ProjectDocument] = []
    @ObservationIgnored private var lastEdit: (key: String, time: Date)?
    @ObservationIgnored private var jobTask: Task<Void, Never>?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var masteringTask: Task<Void, Never>?
    @ObservationIgnored private var lut: (name: String, value: CubeLUT)?

    struct ProjectSummary: Identifiable, Equatable {
        var id: UUID
        var name: String
        var modifiedAt: Date
    }

    init() {
        whisperModel = UserDefaults.standard.string(forKey: "whisper.model").flatMap(WhisperModel.init) ?? .accurate
        document = ProjectDocument.fresh(name: L.Project.untitled)
        reloadProjects()
        if let last = UserDefaults.standard.string(forKey: "project.last").flatMap(UUID.init), let saved = Self.loadProject(last) {
            document = saved
        } else {
            document.apply(.igMinimal, catalog: audioLibrary.catalog)
        }
        reloadRecipes()
        loadLUT()
        rebuildPreview()
    }

    /// Read many times per second while the film runs, so it is computed once per change.
    var edl: EditDecisionList {
        let document = self.document
        if let cachedEDL { return cachedEDL }
        let edl = document.edl
        cachedEDL = edl
        return edl
    }

    var captionCues: [CaptionCue] {
        let document = self.document
        if let cachedCues { return cachedCues }
        let cues = document.captionsVisible ? document.captionCues(using: edl) : []
        cachedCues = cues
        return cues
    }

    var recipes: [EditingRecipePreset] { EditingRecipePreset.builtIn + packs.flatMap(\.styles) + userRecipes }

    func reloadPacks() {
        packs = PackLibrary.installed()
        FontLibraryManager.shared.reload()
        fonts = FontLibraryManager.shared.entries
        audioLibrary.reload()
        lut = nil
        loadLUT()
    }
    var currentRecipe: EditingRecipePreset { recipes.first { $0.id == document.recipeID } ?? .igMinimal }

    // MARK: Panels

    var bottomMode: BottomMode {
        get {
            switch page {
            case .text: .transcript
            case .reel: .reel
            default: .timeline
            }
        }
        set {
            guard newValue != bottomMode else { return }
            page = switch newValue {
            case .timeline: .edit
            case .transcript: .text
            case .reel: .reel
            }
        }
    }

    private func arrangePanels() {
        switch page {
        case .edit: break
        case .text: inspectorTab = .captions
        case .color: (inspectorTab, browserTab) = (.color, .looks)
        case .sound: (inspectorTab, browserTab) = (.audio, .sounds)
        case .reel: browserTab = .styles
        }
        showsBrowser = false
    }

    func showBrowser(_ tab: BrowserTab) {
        browserTab = tab
        showsBrowser = true
    }

    func zoomTimeline(_ factor: Double) { setTimelineZoom(pointsPerSecond * factor) }
    func setTimelineZoom(_ value: Double) { pointsPerSecond = min(max(value, 6), 400) }

    // MARK: Editing and undo

    /// Every change goes through here.
    /// - Parameter key: edits with the same key in quick succession (a slider) form one undo step
    func edit(_ key: String? = nil, _ change: (inout ProjectDocument) -> Void) {
        let before = document
        var after = document
        change(&after)
        syncAutoSFX(&after)
        guard after != before else { return }
        let isContinuation = key != nil && lastEdit?.key == key && Date().timeIntervalSince(lastEdit?.time ?? .distantPast) < 0.9
        if !isContinuation {
            undoStack.append(before)
            if undoStack.count > 80 { undoStack.removeFirst() }
        }
        redoStack.removeAll()
        lastEdit = key.map { ($0, Date()) }
        if !isContinuation {
            DiagnosticLog.shared.add("EDIT", ChangeSummary.areas(from: before, to: after))
            Guide.mark(GuideStep.finished(from: before, to: after))
        }
        commit(after, from: before)
    }

    /// Two-way binding into the document for controls.
    func binding<Value>(_ path: WritableKeyPath<ProjectDocument, Value>, key: String? = nil) -> Binding<Value> {
        let name = key ?? String(describing: path)
        return Binding(get: { self.document[keyPath: path] }, set: { value in self.edit(name) { $0[keyPath: path] = value } })
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        DiagnosticLog.shared.add("UNDO", ChangeSummary.areas(from: document, to: previous))
        redoStack.append(document)
        lastEdit = nil
        commit(previous, from: document)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(document)
        lastEdit = nil
        commit(next, from: document)
    }

    private func commit(_ after: ProjectDocument, from before: ProjectDocument) {
        document = after
        document.modifiedAt = Date()
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
        if after.look.lutFileName != before.look.lutFileName { loadLUT() }
        if Self.structure(after) != Self.structure(before) { rebuildPreview() } else { refreshPreview() }
        scheduleSave()
    }

    /// The part of a project that needs new tracks or a new audio mix.
    private struct Structure: Equatable {
        var clips: [VideoClip]
        var media: [UUID: MediaItem]
        var overlays: [OverlayClip]
        var audio: [AudioClip]
        var voice: VoiceSettings
        var ducking: DuckingSettings
    }

    private static func structure(_ document: ProjectDocument) -> Structure {
        Structure(
            clips: document.clips.map { var clip = $0; clip.transform = TransformTrack(); clip.fitsWholeFrame = false; clip.crop = nil; clip.isMirrored = nil; clip.cutout = Cutout(); clip.backdrop = Backdrop(); clip.stabilization = Stabilization(); return clip },
            media: document.media.mapValues { item in
                var item = item
                item.pauseCuts = item.effectiveCuts
                item.transcript = []
                item.title = ""
                return item
            },
            overlays: document.overlays.map { var clip = $0; clip.layout = .framed; clip.frame = OverlayFrameStyle(); clip.transform = TransformTrack(); clip.crop = nil; clip.isMirrored = nil; clip.cutout = Cutout(); return clip },
            audio: document.audioClips.map(stripped), voice: document.voice, ducking: document.ducking)
    }

    private static func stripped(_ clip: AudioClip) -> AudioClip {
        var clip = clip
        clip.id = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        return clip
    }

    /// Automatic sounds follow their events; an unchanged plan keeps its identifiers.
    private func syncAutoSFX(_ document: inout ProjectDocument) {
        let before = document.audioClips
        document.refreshAutoSFX(catalog: audioLibrary.catalog)
        if document.audioClips.map(Self.stripped) == before.map(Self.stripped) { document.audioClips = before }
    }

    // MARK: Preview

    private func rebuildPreview() {
        preview.rebuild(document, lut: lut?.value) { [weak self] in self?.renderOptions ?? RenderOptions() }
        startMastering()
    }

    private func refreshPreview() { preview.refresh(document, lut: lut?.value, options: renderOptions) }

    func setShowsOriginal(_ value: Bool) {
        guard renderOptions.showsOriginal != value else { return }
        renderOptions.showsOriginal = value
        refreshPreview()
    }

    func setCompareSplit(_ value: Double?) {
        renderOptions.compareSplit = value
        refreshPreview()
    }

    /// Masters the voice in the background and swaps it in when it is ready.
    private func startMastering() {
        masteringTask?.cancel()
        let pending = CompositionBuilder.pendingMastering(document)
        guard !pending.isEmpty else { return }
        let voice = document.voice
        masteringTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            var hasNewFiles = false
            for url in pending where (try? await AudioMasteringEngine.shared.master(url, preset: voice.preset, settings: voice.mastering)) != nil {
                hasNewFiles = true
            }
            guard !Task.isCancelled, hasNewFiles, let self else { return }
            self.preview.rebuild(self.document, lut: self.lut?.value) { [weak self] in self?.renderOptions ?? RenderOptions() }
        }
    }

    // MARK: Jobs

    /// Runs one long operation at a time with progress, cancellation and error reporting.
    func run(_ title: String, _ operation: @escaping @MainActor (@escaping @Sendable (Double?, String) -> Void) async throws -> Void) {
        guard job == nil else { return }
        let running = RunningJob(title: title)
        job = running
        let started = Date()
        DiagnosticLog.shared.add("JOB", "started: \(title)")
        jobTask = Task { [weak self] in
            // A locked iPad stops downloads and exports.
            UIApplication.shared.isIdleTimerDisabled = true
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            var ending = "finished"
            do {
                try await operation { progress, detail in
                    Task { @MainActor in
                        guard let self, self.job?.id == running.id else { return }
                        self.job?.progress = progress
                        self.job?.detail = detail
                    }
                }
            } catch is CancellationError {
                // The user knows that they cancelled.
                ending = "cancelled"
            } catch {
                ending = "FAILED"
                DiagnosticLog.shared.add("ERROR", ScanReport.redacted(String(describing: error), names: self?.privateNames ?? []))
                self?.message = error.localizedDescription
            }
            DiagnosticLog.shared.add("JOB", "\(ending) after \(String(format: "%.1f", Date().timeIntervalSince(started))) s: \(title)")
            self?.job = nil
        }
    }

    func cancelJob() { jobTask?.cancel() }

    // MARK: Media

    enum ImportTarget: Sendable { case mainTrack, overlay, slot(UUID) }

    func importPhotos(_ items: [PhotosPickerItem], to target: ImportTarget) {
        guard !items.isEmpty else { return }
        run(L.Jobs.importing) { report in
            for (index, item) in items.enumerated() {
                report(Double(index) / Double(items.count), "")
                self.place(try await MediaImporter.load(item), at: target)
            }
        }
    }

    func importFiles(_ urls: [URL], to target: ImportTarget) {
        guard !urls.isEmpty else { return }
        run(L.Jobs.importing) { report in
            for (index, url) in urls.enumerated() {
                report(Double(index) / Double(urls.count), url.lastPathComponent)
                self.place(try await MediaImporter.load(url), at: target)
            }
        }
    }

    /// Uses a film or photo of the project once more.
    func placeMedia(_ id: UUID, at target: ImportTarget) {
        if let item = document.media[id] { place(item, at: target) }
    }

    private func place(_ item: MediaItem, at target: ImportTarget) {
        edit { document in
            document.media[item.id] = item
            if document.aspectIsAutomatic == true {
                switch target {
                case .slot: document.aspect = .reels
                default: document.aspect = .matching(width: item.width, height: item.height)
                }
                document.aspectIsAutomatic = nil
            }
            switch target {
            case .slot(let id):
                if let index = document.slots.firstIndex(where: { $0.id == id }) { document.slots[index].mediaID = item.id }
            case .mainTrack where item.kind == .video:
                document.clips.append(VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: item.duration,
                                                transition: document.clips.isEmpty ? ClipTransition() : document.motion.defaultTransition))
            default:
                document.overlays.append(OverlayClip(mediaID: item.id, start: min(self.preview.currentTime, max(0, document.edl.duration - 1)),
                                                     duration: item.kind == .image ? 4 : min(item.duration, 6),
                                                     layout: document.overlayLayout, frame: document.overlayFrame))
            }
        }
        if transcriptMediaID == nil, item.kind == .video { transcriptMediaID = item.id }
    }

    // MARK: Timeline commands

    func splitAtPlayhead() {
        let time = preview.currentTime
        edit { document in _ = document.split(at: time) }
    }

    func deleteSelection() {
        guard let selection else { return }
        edit { document in
            switch selection {
            case .clip(let id): document.editTimeline { $0.clips.removeAll { $0.id == id } }
            case .overlay(let id): document.overlays.removeAll { $0.id == id }
            case .title(let id): document.titles.removeAll { $0.id == id }
            case .audio(let id): document.audioClips.removeAll { $0.id == id }
            case .captions: document.captionsVisible = false
            }
        }
        self.selection = nil
    }

    func addMarker() {
        let time = preview.currentTime
        edit { document in
            if let index = document.markers.firstIndex(where: { abs($0.time - time) < 0.1 }) {
                document.markers.remove(at: index)
            } else {
                document.markers.append(TimelineMarker(time: time))
            }
        }
    }

    func addTitle(_ text: String, behindSpeaker: Bool) {
        let time = preview.currentTime
        var title = TitleClip(text: text, start: time, style: document.titleStyle)
        if behindSpeaker {
            title.style.animation = .behindSpeakerChapter
            title.style.size = max(title.style.size, 0.16)
        }
        edit { $0.titles.append(title) }
        selection = .title(title.id)
        showElement(startingAt: time, duration: title.duration)
    }

    func moveClip(_ id: UUID, by offset: Int) {
        edit { document in
            document.editTimeline { document in
                guard let index = document.clips.firstIndex(where: { $0.id == id }), document.clips.indices.contains(index + offset) else { return }
                document.clips.swapAt(index, index + offset)
            }
        }
    }

    func addSound(_ sound: LibrarySound) {
        var clip = AudioClip(lane: sound.lane, asset: sound.asset)
        switch sound.lane {
        case .sfx:
            clip.start = preview.currentTime
            clip.volume = 0.4
        case .ambient:
            (clip.volume, clip.loops, clip.fadeIn, clip.fadeOut) = (0.25, true, 1.2, 2)
        case .music:
            (clip.volume, clip.loops, clip.fadeIn, clip.fadeOut) = (0.35, true, 1, 2.5)
        }
        edit { document in
            // One bed per lane is the common case: a new one replaces the sound suggested by the recipe.
            if sound.lane != .sfx { document.audioClips.removeAll { $0.lane == sound.lane && $0.isAutomatic } }
            document.audioClips.append(clip)
        }
        selection = .audio(clip.id)
    }

    // MARK: Recipes

    func applyRecipe(_ recipe: EditingRecipePreset) {
        edit { document in
            document.apply(recipe, catalog: self.audioLibrary.catalog)
        }
        applyPauses()
    }

    func saveRecipe(named name: String) {
        let recipe = document.makeRecipe(named: name)
        do {
            try Self.encoder.encode(recipe).write(to: recipeURL(recipe))
            reloadRecipes()
            edit { $0.recipeID = recipe.id }
            message = L.Presets.saved(name)
        } catch { message = error.localizedDescription }
    }

    func importRecipe(_ url: URL) {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        do {
            var recipe = try JSONDecoder().decode(EditingRecipePreset.self, from: Data(contentsOf: url))
            recipe.isBuiltIn = false
            if recipes.contains(where: { $0.id == recipe.id }) { recipe.id = "user-\(UUID().uuidString)" }
            try Self.encoder.encode(recipe).write(to: recipeURL(recipe))
            reloadRecipes()
        } catch { message = L.Presets.importFailed }
    }

    /// Temporary .kadrpreset file for the share sheet.
    func exportRecipe(_ recipe: EditingRecipePreset) -> URL? {
        let url = AppFolders.exports.appendingPathComponent(AppFolders.fileName(recipe.name)).appendingPathExtension(EditingRecipePreset.fileExtension)
        return (try? Self.encoder.encode(recipe).write(to: url)) == nil ? nil : url
    }

    func deleteRecipe(_ recipe: EditingRecipePreset) {
        guard !recipe.isBuiltIn else { return }
        try? FileManager.default.removeItem(at: recipeURL(recipe))
        reloadRecipes()
    }

    private func recipeURL(_ recipe: EditingRecipePreset) -> URL {
        AppFolders.presets.appendingPathComponent(AppFolders.fileName(recipe.id)).appendingPathExtension(EditingRecipePreset.fileExtension)
    }

    private func reloadRecipes() {
        let files = (try? FileManager.default.contentsOfDirectory(at: AppFolders.presets, includingPropertiesForKeys: nil)) ?? []
        userRecipes = files.compactMap { try? JSONDecoder().decode(EditingRecipePreset.self, from: Data(contentsOf: $0)) }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    // MARK: Look

    func importLUT(_ url: URL) {
        do {
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            _ = try CubeLUTParser.parse(SubtitleParser.decodeText(Data(contentsOf: url)))
            let file = try AppFolders.importFile(url, to: AppFolders.luts)
            edit { $0.look.lutFileName = file.lastPathComponent; $0.look.lutMix = 1 }
        } catch { message = error.localizedDescription }
    }

    private func loadLUT() {
        guard let name = document.look.lutFileName else { lut = nil; return }
        guard lut?.name != name else { return }
        lut = PackLibrary.lut(named: name).map { (name, $0) }
    }

    /// Clip under the playhead, or the first one.
    var currentVideo: MediaItem? {
        let id = edl.source(at: preview.currentTime)?.mediaID ?? document.clips.first?.mediaID
        return id.flatMap { document.media[$0] }
    }

    func analyzeLook() async throws -> AutoLookProposal {
        guard let item = currentVideo else { throw KadrError.emptyTimeline }
        return try await AutoLookAnalyzer().analyze(url: AppFolders.media.appendingPathComponent(item.fileName), range: TimeSpan(start: 0, end: item.duration),
                                                    colorFormat: item.colorFormat, isCinematic: item.isCinematic)
    }

    // MARK: Transcript

    var transcriptItem: MediaItem? {
        let id = transcriptMediaID.flatMap { document.media[$0] } != nil ? transcriptMediaID : document.clips.first?.mediaID
        return id.flatMap { document.media[$0] }
    }

    private func setTranscript(_ words: [TranscriptWord], for id: UUID) {
        edit { $0.editTimeline { $0.media[id]?.transcript = TranscriptEngine.markKeywords(words) } }
        bottomMode = .transcript
    }

    /// Recordings on the main track that can be listened to, in the order of the film.
    var speechSources: [MediaItem] {
        var seen = Set<UUID>()
        return document.clips.compactMap { seen.insert($0.mediaID).inserted ? document.media[$0.mediaID] : nil }.filter { $0.hasAudio || $0.externalAudio != nil }
    }

    /// Every recording without a text; when all of them have one, the chosen recording again.
    func transcribe() {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        let missing = speechSources.filter(\.transcript.isEmpty)
        let items = missing.isEmpty ? [transcriptItem].compactMap { $0 }.filter { $0.hasAudio || $0.externalAudio != nil } : missing
        guard !items.isEmpty else { message = KadrError.noAudioTrack.localizedDescription; return }
        let model = whisperModel
        transcriptProblem = nil
        run(L.Jobs.transcribing) { report in
            do {
                if WhisperKitService.downloadedFolder(model) == nil {
                    try await WhisperKitService.shared.download(model) { progress in
                        if progress < 1 { report(progress, "\(L.Jobs.downloadingModel): \(Int(progress * 100))%") } else { report(nil, L.Jobs.preparingModel) }
                    }
                } else {
                    report(nil, L.Jobs.preparingModel)
                }
                var found = 0
                for (index, item) in items.enumerated() {
                    let prefix = items.count > 1 ? "\(index + 1)/\(items.count) " : ""
                    do {
                        let words = try await TranscriptEngine.transcribe(item, model: model) { report(nil, prefix + String($0.suffix(60))) }
                        self.setTranscript(words, for: item.id)
                        self.transcriptMediaID = item.id
                        found += words.count
                    } catch KadrError.noSpeech {
                        // A recording without speech must not stop the others.
                        continue
                    }
                }
                guard found > 0 else { throw KadrError.noSpeech }
                DiagnosticLog.shared.add("SPEECH", "words: \(found), recordings: \(items.count)")
                self.edit { $0.captionsVisible = true }
            } catch {
                if !(error is CancellationError), !Task.isCancelled { self.transcriptProblem = error.localizedDescription }
                throw error
            }
        }
    }

    func importTranscript(_ url: URL) {
        guard let item = transcriptItem else { message = L.Errors.emptyTimeline; return }
        do { setTranscript(try TranscriptEngine.importFile(url, limit: item.duration), for: item.id) } catch { message = error.localizedDescription }
    }

    func alignPastedText(_ text: String, precise: Bool) {
        guard let item = transcriptItem else { message = L.Errors.emptyTimeline; return }
        let model = whisperModel
        run(L.Jobs.aligning) { report in
            let words = precise ? try await TranscriptEngine.refine(text, item: item, model: model) { report(nil, String($0.suffix(60))) }
                                : try await TranscriptEngine.align(text, to: item)
            self.setTranscript(words, for: item.id)
        }
    }

    func setWordsCut(_ isCut: Bool, _ ids: Set<UUID>, in mediaID: UUID) { edit { $0.setCut(isCut, words: ids, in: mediaID) } }

    func cutFillers() {
        guard let item = transcriptItem else { return }
        let ids = FillerDetector.matches(in: item.transcript, fillers: document.fillerWords)
        setWordsCut(true, ids, in: item.id)
        message = L.Transcript.fillersCut(ids.count)
    }

    /// Finds pauses in every clip on the main track and shortens those over the limit.
    func applyPauses() {
        let used = Set(document.clips.map(\.mediaID))
        let items = document.media.values.filter { used.contains($0.id) && ($0.hasAudio || $0.externalAudio != nil) }
        guard !items.isEmpty else { return }
        let settings = document.pauses
        run(L.Jobs.pauses) { _ in
            var cuts: [UUID: [TimeSpan]] = [:]
            for item in items {
                let source = TranscriptEngine.audioSource(of: item)
                let speech = try await AudioAnalyzer.shared.speech(in: source.url).map { TimeSpan(start: $0.start - source.offset, end: $0.end - source.offset) }
                cuts[item.id] = SilenceDetector.pauseCuts(speech: speech, duration: item.duration, settings: settings)
            }
            self.edit("pauses") { document in
                document.editTimeline { document in
                    for (id, spans) in cuts { document.media[id]?.pauseCuts = spans }
                }
            }
        }
    }

    func restorePauses() {
        edit { document in
            document.editTimeline { document in for id in document.media.keys { document.media[id]?.pauseCuts = [] } }
        }
    }

    // MARK: Motion and sound analysis

    func autoReframe() {
        guard let item = currentVideo else { message = L.Errors.emptyTimeline; return }
        run(L.Jobs.reframing) { report in
            let keys = try await AutoReframer().analyze(url: AppFolders.media.appendingPathComponent(item.fileName), duration: item.duration) { report($0, "") }
            self.edit { document in
                document.media[item.id]?.reframePath = keys
                guard !keys.isEmpty else { return }
                for index in document.clips.indices where document.clips[index].mediaID == item.id { document.clips[index].crop = nil }
            }
            self.message = keys.isEmpty ? L.Motion.noSubject : L.Motion.reframed
        }
    }

    func importExternalAudio(_ url: URL) {
        guard let item = currentVideo else { message = L.Errors.emptyTimeline; return }
        run(L.Jobs.syncing) { _ in
            let file = try AppFolders.importFile(url, to: AppFolders.media)
            let external = try await AudioAnalyzer.shared.envelope(of: file)
            let camera = try await AudioAnalyzer.shared.envelope(of: AppFolders.media.appendingPathComponent(item.fileName))
            let result = await Task.detached { AudioWaveformSync.align(camera: camera, external: external) }.value
            guard let result, result.confidence > 0.35 else {
                try? FileManager.default.removeItem(at: file)
                throw KadrError.syncFailed
            }
            self.edit { document in
                document.media[item.id]?.externalAudio = ExternalAudioLink(fileName: file.lastPathComponent, offset: result.offset, confidence: result.confidence)
                document.voice.preset = .externalMic
                document.voice.mastering = VoicePreset.externalMic.settings
            }
            self.message = L.Audio.synced(result.offset, Int(result.confidence * 100))
        }
    }

    func detectBeats(snapCuts: Bool) {
        guard let clip = document.audioClips.first(where: { $0.lane == .music }), let url = AudioLibraryManager.url(for: clip.asset) else {
            message = L.Audio.needsMusic
            return
        }
        run(L.Jobs.beats) { _ in
            let envelope = try await AudioAnalyzer.shared.envelope(of: url)
            let source = BeatDetector.beats(in: envelope).filter { $0 >= clip.sourceStart }
            let length = envelope.duration - clip.sourceStart
            // The same passes as in the mix, so beats stay right after the loop point.
            let passes = LoopPlanner.passes(start: clip.start, end: self.edl.duration, sourceStart: clip.sourceStart,
                                            sourceDuration: envelope.duration, loops: clip.loops)
            let beats = passes.flatMap { pass in source.filter { $0 - clip.sourceStart < min(pass.duration, length) }.map { pass.start + $0 - clip.sourceStart } }.sorted()
            self.edit { document in
                if snapCuts {
                    document.editTimeline { $0.clips = BeatDetector.snap(clips: $0.clips, media: $0.media, beats: beats) }
                } else {
                    document.markers.removeAll { $0.title == L.Audio.beat }
                    document.markers += beats.map { TimelineMarker(time: $0, title: L.Audio.beat) }
                }
            }
            self.message = L.Audio.beatsFound(beats.count)
        }
    }

    // MARK: Fonts

    func importFonts(_ urls: [URL]) {
        for url in urls {
            do {
                let result = try FontLibraryManager.shared.importFont(from: url)
                if !result.missingPolish.isEmpty { message = L.Errors.fontPolish(result.missingPolish) }
                edit { $0.captionStyle.fontID = result.name }
            } catch { message = error.localizedDescription }
        }
        fonts = FontLibraryManager.shared.entries
    }

    // MARK: Reel template

    func buildReel() {
        guard document.slots.contains(where: { $0.role == .main && $0.mediaID.flatMap { document.media[$0] }?.kind == .video }) else {
            message = L.Reel.needsVideo
            return
        }
        edit { $0.buildFromSlots() }
        preview.seek(to: 0)
        applyPauses()
    }

    // MARK: Export

    func exportVideo(_ settings: ExportSettings, completion: @escaping @MainActor (URL) -> Void) {
        preview.pause()
        let document = self.document
        let lut = lut?.value
        let url = AppFolders.exports.appendingPathComponent(AppFolders.fileName(document.name)).appendingPathExtension("mp4")
        run(L.Jobs.exporting) { report in
            DiagnosticLog.shared.add("EXPORT", "4K \(settings.is4K), film \(String(format: "%.1f", document.edl.duration)) s")
            try await VideoExporter.export(document, lut: lut, settings: settings, to: url) { report($0, "") }
            Guide.mark([.export])
            completion(url)
        }
    }

    func exportPassthrough(completion: @escaping @MainActor (URL) -> Void) {
        guard let item = currentVideo else { message = L.Errors.emptyTimeline; return }
        let voice = document.voice
        let url = AppFolders.exports.appendingPathComponent(AppFolders.fileName(item.title) + "-audio").appendingPathExtension("mov")
        run(L.Jobs.exporting) { _ in
            try await PassthroughRemuxer.remux(item: item, voice: voice, to: url)
            completion(url)
        }
    }

    /// Writes .srt, .vtt or .fcpxml and returns the file for the share sheet.
    func exportText(_ fileExtension: String) -> URL? {
        let text: String
        switch fileExtension {
        case "srt": text = SubtitleExporter.export(document.captionCues(using: edl), format: .srt)
        case "vtt": text = SubtitleExporter.export(document.captionCues(using: edl), format: .vtt)
        default: text = FCPXMLExporter.export(document) { URL(fileURLWithPath: "/Kadr/Media").appendingPathComponent($0) }
        }
        let url = AppFolders.exports.appendingPathComponent(AppFolders.fileName(document.name)).appendingPathExtension(fileExtension)
        do {
            try Data(text.utf8).write(to: url)
            return url
        } catch {
            message = error.localizedDescription
            return nil
        }
    }

    // MARK: Projects

    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    static func projectURL(_ id: UUID) -> URL { AppFolders.projects.appendingPathComponent(id.uuidString + ".json") }

    private static func loadProject(_ id: UUID) -> ProjectDocument? {
        try? JSONDecoder().decode(ProjectDocument.self, from: Data(contentsOf: projectURL(id)))
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.save() }
        }
    }

    func save() {
        do {
            try Self.encoder.encode(document).write(to: Self.projectURL(document.id), options: .atomic)
            UserDefaults.standard.set(document.id.uuidString, forKey: "project.last")
        } catch { message = error.localizedDescription }
    }

    func reloadProjects() {
        let files = (try? FileManager.default.contentsOfDirectory(at: AppFolders.projects, includingPropertiesForKeys: nil)) ?? []
        projectList = files.compactMap { try? JSONDecoder().decode(ProjectDocument.self, from: Data(contentsOf: $0)) }
            .map { ProjectSummary(id: $0.id, name: $0.name, modifiedAt: $0.modifiedAt) }.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    func newProject() {
        save()
        var fresh = ProjectDocument.fresh(name: L.Project.untitled)
        fresh.apply(.igMinimal, catalog: audioLibrary.catalog)
        open(fresh)
    }

    func openProject(_ id: UUID) {
        guard id != document.id else { return }
        save()
        guard let saved = Self.loadProject(id) else { message = L.Project.cannotOpen; return }
        open(saved)
    }

    /// Saves the open film and shows a new one.
    func openNew(_ project: ProjectDocument) {
        save()
        // The running import made this film, so it must not be cancelled.
        jobTask = nil
        open(project)
    }

    private func open(_ project: ProjectDocument) {
        cancelJob()
        preview.pause()
        undoStack.removeAll()
        redoStack.removeAll()
        canUndo = false
        canRedo = false
        selection = nil
        transcriptMediaID = nil
        transcriptProblem = nil
        document = project
        DiagnosticLog.shared.add("OPEN", ScanReport.describe(project))
        loadLUT()
        preview.seek(to: 0)
        rebuildPreview()
        save()
        reloadProjects()
    }

    /// Removes a project and the media no other project uses.
    func deleteProject(_ id: UUID) {
        let files = Self.loadProject(id)?.usedFileNames ?? []
        try? FileManager.default.removeItem(at: Self.projectURL(id))
        if id == document.id {
            var fresh = ProjectDocument.fresh(name: L.Project.untitled)
            fresh.apply(.igMinimal, catalog: audioLibrary.catalog)
            open(fresh)
        }
        reloadProjects()
        let stillUsed = projectList.compactMap { Self.loadProject($0.id)?.usedFileNames }.reduce(into: Set<String>()) { $0.formUnion($1) }
        for name in files.subtracting(stillUsed) { try? FileManager.default.removeItem(at: AppFolders.media.appendingPathComponent(name)) }
    }
}

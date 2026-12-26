import AVFoundation
import Foundation
import Observation
import PhotosUI
import SwiftUI
import UIKit

enum TimelineSelection: Hashable, Sendable {
    case clip(UUID), overlay(UUID), title(UUID), audio(UUID), captions

    var isShot: Bool { if case .clip = self { true } else { false } }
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
    case autoLook, transcriptImport, takes, export, settings, crop, scan, templateTexts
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

/// Some seconds of work after the app has left the screen. iPadOS wants it to be given back in time.
@MainActor
private final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init() {
        id = UIApplication.shared.beginBackgroundTask { [weak self] in MainActor.assumeIsolated { self?.end() } }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

struct PanelState {
    var libraryQuery = ""
    /// `nil` = all kinds of graphics
    var graphicCategory: GraphicCategory?
    var graphicPack: String?
    var showsMovingOnly = false
    /// Only what is already in the film, as it looks there
    var graphicShelf = GraphicShelf.everyday
    var graphicLook: String?
    /// Looks go to the chosen shot instead of the film.
    var looksOnShot = false
    var textQuery = ""
    var textTool = TranscriptCutEditorView.Tool.fix
    var rangeStart: UUID?
    var soundShelf = SoundShelf.music
    var soundCategory: String?
    var soundMood: String?
    var onlyFavorites = false
    var reelMode = ReelPageView.Mode.highlights
    var reelLength = HighlightsView.Length.medium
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
    /// Several elements are being chosen on the timeline.
    var isPicking = false
    var picked: Set<UUID> = []
    /// Only the picture, without the panels
    var isPreviewLarge = false
    /// Set while the user draws a box around an object in the preview.
    var tracking: TrackingGoal?
    var page = WorkspacePage.edit {
        didSet {
            // A page opens panels, so they must be there to be seen.
            isPreviewLarge = false
            guard page != oldValue else { return }
            if oldValue == .edit { editTab = browserTab }
            arrangePanels()
            DiagnosticLog.shared.add("PAGE", page.rawValue)
        }
    }
    var inspectorTab = InspectorTab.color
    var browserTab = BrowserTab.graphics
    /// The pack that the panel "Paczki" shows; the first one when `nil`.
    var openPackID: String?
    /// The graphics used last, the newest first
    var recentGraphics = UserDefaults.standard.stringArray(forKey: "recentGraphics") ?? []
    /// Panel of the editing page, which the other pages leave as it was
    @ObservationIgnored private var editTab = BrowserTab.graphics
    @ObservationIgnored var elementStop: Task<Void, Never>?
    static let clipboardKey = "clipboard"
    /// Elements that were copied; kept for the next film
    var clipboard = UserDefaults.standard.data(forKey: AppState.clipboardKey).flatMap { try? JSONDecoder().decode(ElementSet.self, from: $0) }
    /// Short news over the picture
    var note: String?
    @ObservationIgnored var noteTask: Task<Void, Never>?
    /// Name of the settings somebody searched for
    var wantedSection: String?
    /// Which elements the last change has hidden
    @ObservationIgnored private var hiddenNote: String?
    @ObservationIgnored private var dragNote: String?
    @ObservationIgnored private var saveFailed = false
    @ObservationIgnored var soundLengths: [URL: Double] = [:]
    @ObservationIgnored private var dragNoteTask: Task<Void, Never>?
    /// A finger holds something on the timeline; the whole movement is one step back.
    @ObservationIgnored var isDragging = false {
        didSet { if oldValue, !isDragging { showDragNote() } }
    }
    /// Colours found in the film, the strongest first
    var filmColors: [RGBAColor] = []
    @ObservationIgnored var loadedColorsKey = ""
    @ObservationIgnored var matchIndex = 0
    /// Fixed colours of the user, offered next to those of the film
    var ownColors = UserDefaults.standard.data(forKey: "ownColors").flatMap { try? JSONDecoder().decode([RGBAColor].self, from: $0) } ?? []
    var ownPackFile: URL?
    /// New shapes and texts from packs take a colour from the film.
    /// Main colours of the drawings, found once
    var drawnColors: [UUID: [RGBAColor]] = [:]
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

    /// Finished films and text files of this session. Each one stays until it is put away.
    var finished: [FinishedFile] = []
    /// `false` while the note about finished files is put away
    var showsFinished = false
    /// Reels made a moment ago, already chosen in the export
    var newReels: Set<UUID> = []
    @ObservationIgnored private var hasWarnedAboutTwoShots = false
    @ObservationIgnored private var hasWarnedAboutRates = false
    @ObservationIgnored private var hasWarnedAboutLog = false
    @ObservationIgnored private var pausesWait = false
    /// Texts whose contrast was already looked at, and those that got their contour once
    @ObservationIgnored var checkedTexts: [TimelineSelection: CheckedText] = [:]
    @ObservationIgnored var textCheck: Task<Void, Never>?
    @ObservationIgnored private var lastCopy: (id: UUID, day: Date)?
    /// Where somebody speaks in the shots of the template
    var templateSpeech: [UUID: [TimeSpan]] = [:]
    /// The template the open film was just made from
    var usedTemplate: FilmTemplate?
    /// Its finishing steps, like shorter pauses, have not been done yet.
    var isTemplateFresh = false
    /// Film whose captions are made when the last recording has arrived
    var captionsWaitFor: UUID?
    var narrationTextID: UUID?
    /// One finger moves the picture of a chosen shot.
    var dragsShots = false
    /// A field below the picture is being written in.
    var writesBelow = false
    /// What was open in the panels; turning the iPad builds them again.
    var panels = PanelState()
    /// Commentary whose corrected captions would be made again
    var asksAboutNarration: UUID?
    @ObservationIgnored var templateSource: (pack: AssetPack, pictures: [String: MediaItem])?
    /// Proposed reels of every recording, with the opening texts written for them
    var foundReels: [UUID: (list: [Highlight], chosen: Set<Double>, titles: [Double: String], withTitle: Bool)] = [:]
    /// Asks before a text that has already been worked on is made again.
    var asksForNewTranscript = false
    var recorder: NarrationRecorder?
    /// Files that come in beside the other work
    private(set) var importJob: RunningJob?
    @ObservationIgnored private var importTask: Task<Void, Never>?
    @ObservationIgnored private var importsLeft = 0
    private(set) var canUndo = false
    private(set) var canRedo = false

    @ObservationIgnored private var undoStack: [ProjectDocument] = []
    @ObservationIgnored private var redoStack: [ProjectDocument] = []
    @ObservationIgnored private var lastEdit: (key: String, time: Date)?
    @ObservationIgnored private var jobTask: Task<Void, Never>?
    /// Imports chosen while something else was running
    @ObservationIgnored private var waitingJobs: [() -> Void] = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var masteringTask: Task<Void, Never>?
    @ObservationIgnored private(set) var lut: (name: String, value: CubeLUT)?

    struct ProjectSummary: Identifiable, Equatable {
        var id: UUID
        var name: String
        var modifiedAt: Date
        var duration = 0.0
        var bytes = 0
        var picture: MediaItem?
    }

    init() {
        whisperModel = UserDefaults.standard.string(forKey: "whisper.model").flatMap(WhisperModel.init) ?? .accurate
        document = ProjectDocument.fresh(name: L.Project.untitled)
        reloadProjects()
        // A film that closes the app right after every start must not lock everybody out of the other films.
        let failedStarts = UserDefaults.standard.integer(forKey: Self.startsKey)
        UserDefaults.standard.set(failedStarts + 1, forKey: Self.startsKey)
        Task {
            try? await Task.sleep(for: .seconds(15))
            Self.startWorked()
        }
        if failedStarts < 2, let last = UserDefaults.standard.string(forKey: "project.last").flatMap(UUID.init), let saved = Self.loadProject(last) {
            document = saved
            undoStack = Self.savedUndo(saved)
            canUndo = !undoStack.isEmpty
            keepDailyCopy(of: saved)
            if let missing = saved.missingMedia.first { message = KadrError.missingFile(missing.title).localizedDescription }
        } else {
            if let last = UserDefaults.standard.string(forKey: "project.last"), Self.damagedProjects().contains(where: { $0.uuidString == last }) { message = L.Project.lastDamaged } else if failedStarts >= 2 { message = L.Project.lastSkipped }
            document.apply(.igMinimal, catalog: audioLibrary.catalog)
        }
        Self.removeOldExports()
        finished = Self.keptExports()
        reloadRecipes()
        loadLUT()
        rebuildPreview()
        rememberTexts()
    }

    private static let startsKey = "app.unfinishedStarts"
    static func startWorked() { UserDefaults.standard.set(0, forKey: startsKey) }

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
        // The settings of the new page would stay hidden behind those of an element that does not belong to it.
        switch (page, selection) {
        case (.text, .clip), (.text, .overlay), (.text, .audio), (.sound, .clip), (.sound, .overlay), (.sound, .title), (.sound, .captions): selection = nil
        case (.reel, _): selection = nil
        case (.color, .title), (.color, .overlay), (.color, .audio), (.color, .captions): selection = nil
        default: break
        }
        switch page {
        case .edit: browserTab = editTab
        case .text: (inspectorTab, browserTab) = (.captions, .media)
        case .color: (inspectorTab, browserTab) = (.color, .looks)
        case .sound: (inspectorTab, browserTab) = (.audio, .sounds)
        case .reel: (inspectorTab, browserTab) = (.captions, .styles)
        }
        // Otherwise the results of an old search would lie over the panel.
        panels.libraryQuery = ""
        showsBrowser = false
    }

    func showBrowser(_ tab: BrowserTab) {
        panels.libraryQuery = ""
        browserTab = tab
        showsBrowser = true
        isPreviewLarge = false
    }

    /// - Parameter pack: only those of one pack
    func openGraphics(of pack: String? = nil) {
        showBrowser(.graphics)
        if let pack { 
            let isEveryday = packs.first { $0.id == pack }?.visibleGraphics.contains { $0.text != nil } == true
            (panels.graphicPack, panels.graphicCategory, panels.graphicLook, panels.graphicShelf) = (pack, nil, nil, isEveryday ? .everyday : .pictures)
        }
    }

    /// Remembered beyond this film
    func noteGraphic(_ id: String) {
        recentGraphics = Array(([id] + recentGraphics.filter { $0 != id }).prefix(12))
        UserDefaults.standard.set(recentGraphics, forKey: "recentGraphics")
    }

    /// Film templates of all packs in one list
    func openTemplates() {
        showBrowser(.packs)
        panels.libraryQuery = L.Templates.title
    }

    func zoomTimeline(_ factor: Double) { setTimelineZoom(pointsPerSecond * factor) }
    /// Zoom at which the whole film fits, wherever the playhead stands: it stays in the middle.
    private var fittingZoom: Double { 340 / max(preview.currentTime, edl.duration - preview.currentTime, 0.5) }
    func setTimelineZoom(_ value: Double) { pointsPerSecond = min(max(value, min(6, fittingZoom)), 400) }
    /// The whole film at once
    func showWholeTimeline() { setTimelineZoom(fittingZoom) }

    // MARK: Editing and undo

    /// Every change goes through here.
    /// - Parameter key: edits with the same key in quick succession (a slider) form one undo step
    private static let importKey = "import-"

    func edit(_ key: String? = nil, _ change: (inout ProjectDocument) -> Void) {
        let before = document
        var after = document
        change(&after)
        after.stretchWholeFilm(since: before)
        Self.settleBadges(in: &after, since: before)
        Self.settleWords(in: &after, since: before)
        after.settleEffects(since: before)
        syncAutoSFX(&after)
        hiddenNote = nil
        guard after != before else { return }
        // All files of one import are one step back.
        let isImport = key?.hasPrefix(Self.importKey) == true
        let isContinuation = key != nil && lastEdit?.key == key && (isImport || isDragging || Date().timeIntervalSince(lastEdit?.time ?? .distantPast) < 0.9)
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
        let hidden = (after.parked?.count ?? 0) - (before.parked?.count ?? 0)
        hiddenNote = hidden > 0 ? L.Timeline.parked(hidden) : nil
        if hidden > 0, key == nil { message = hiddenNote }
        // A drag hides and brings back on its way: what counts is the difference to its beginning.
        if key != nil, let start = undoStack.last {
            let sum = (after.parked?.count ?? 0) - (start.parked?.count ?? 0)
            hiddenNote = sum > 0 ? L.Timeline.parked(sum) : nil
            dragNote = hiddenNote
            dragNoteTask?.cancel()
            if dragNote != nil, !isDragging { dragNoteTask = Task { try? await Task.sleep(for: .seconds(1)); if !Task.isCancelled { showDragNote() } } }
        }
    }

    /// Said when the finger is off the screen, not over the picture that somebody is trimming by.
    private func showDragNote() {
        if let dragNote { message = dragNote }
        dragNote = nil
    }

    /// Two-way binding into the document for controls.
    func binding<Value>(_ path: WritableKeyPath<ProjectDocument, Value>, key: String? = nil) -> Binding<Value> {
        let name = key ?? String(describing: path)
        return Binding(get: { self.document[keyPath: path] }, set: { value in self.edit(name) { $0[keyPath: path] = value } })
    }

    /// Added to what a tool reports about itself
    func report(_ text: String) { message = [text, hiddenNote].compactMap { $0 }.joined(separator: "\n") }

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
        let old = edl
        keepDailyCopy(of: before)
        document = after
        document.modifiedAt = Date()
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
        if after.look.lutFileName != before.look.lutFileName { loadLUT() }
        if Self.structure(after) != Self.structure(before) { rebuildPreview() } else { refreshPreview() }
        // The same picture stays under the playhead when something in front of it is cut or comes back.
        if abs(old.duration - edl.duration) > 0.001, old.duration > 0 {
            let place = old.remap(preview.currentTime, to: edl)
            if abs(place - preview.currentTime) > 0.02 { preview.follow(place) }
        }
        scheduleSave()
        scheduleTextCheck()
    }

    /// A change the app makes by itself: it belongs to the step before it.
    func amend(_ change: (inout ProjectDocument) -> Void) {
        var after = document
        change(&after)
        if after != document { commit(after, from: document) }
    }

    /// The part of a project that needs new tracks or a new audio mix.
    private struct Structure: Equatable {
        var clips: [VideoClip]
        var media: [UUID: MediaItem]
        var overlays: [OverlayClip]
        var audio: [AudioClip]
        var voice: VoiceSettings
        var ducking: DuckingSettings
        var ends: FilmEnds?
        var off: Set<String>?
    }

    private static func structure(_ document: ProjectDocument) -> Structure {
        Structure(
            clips: document.clips.map { var clip = $0; clip.transform = TransformTrack(); clip.fitsWholeFrame = false; clip.crop = nil; clip.isMirrored = nil; clip.cutout = Cutout(); clip.backdrop = Backdrop(); clip.stabilization = Stabilization(); clip.color = nil; clip.look = nil; clip.lookIntensity = nil; return clip },
            media: document.media.mapValues { item in
                var item = item
                item.pauseCuts = item.effectiveCuts
                item.transcript = []
                item.title = ""
                return item
            },
            overlays: document.overlays.map { var clip = $0; clip.layout = .framed; clip.frame = OverlayFrameStyle(); clip.transform = TransformTrack(); clip.crop = nil; clip.isMirrored = nil; clip.cutout = Cutout(); clip.color = nil; clip.tint = nil; clip.colors = nil; clip.effect = clip.effect.map { FilmEffect($0.kind) }; return clip },
            audio: document.audioClips.map(stripped), voice: document.voice, ducking: document.ducking, ends: document.ends, off: document.lanes?.off)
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
        let unheard = unheardMedia
        guard !CompositionBuilder.pendingMastering(document).isEmpty || !unheard.isEmpty else { return }
        let voice = document.voice
        masteringTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            var hasNewFiles = false
            // First of all: is this a voice at all? The sound of a place is left as it is.
            if await self?.listen(for: unheard) == true { hasNewFiles = true }
            guard !Task.isCancelled else { return }
            guard let document = self?.document else { return }
            let pending = CompositionBuilder.pendingMastering(document)
            for (url, kind) in pending where (try? await AudioMasteringEngine.shared.master(url, preset: voice.treatment(kind).preset, settings: voice.treatment(kind).settings)) != nil {
                hasNewFiles = true
            }
            guard !Task.isCancelled, hasNewFiles, let self else { return }
            self.preview.rebuild(self.document, lut: self.lut?.value) { [weak self] in self?.renderOptions ?? RenderOptions() }
        }
    }

    /// Recordings nobody has listened to yet
    private var unheardMedia: [MediaItem] {
        let used = document.heardMedia
        return document.media.values.filter { used.contains($0.id) && $0.kind == .video && $0.hasAudio && !$0.isMissing && $0.externalAudio == nil && $0.transcript.isEmpty && $0.soundsLikePlace == nil && $0.isAmbience == nil }
    }

    /// - Returns: `true` when a recording turned out to be the sound of a place
    @discardableResult
    private func listen(for items: [MediaItem]) async -> Bool {
        var hasPlace = false
        for item in items {
            guard let isSpoken = await SpeechPresence.shared.isSpoken(AppFolders.media.appendingPathComponent(item.fileName), duration: item.duration) else { continue }
            // Another film may be open by now, or another file in this place.
            guard document.media[item.id]?.fileName == item.fileName else { continue }
            document.media[item.id]?.soundsLikePlace = !isSpoken
            hasPlace = hasPlace || !isSpoken
            scheduleSave()
        }
        return hasPlace
    }

    // MARK: Jobs

    /// Runs one long operation at a time with progress, cancellation and error reporting.
    /// - Parameter waits: starts later when something else is running; everything else says that it has to wait
    func run(_ title: String, waits: Bool = false, isQuiet: Bool = false, _ operation: @escaping @MainActor (@escaping @Sendable (Double?, String) -> Void) async throws -> Void) {
        if let job {
            if waits {
                let film = document.id
                waitingJobs.append { [weak self] in if self?.document.id == film { self?.run(title, operation) } }
                if !isQuiet { message = L.Jobs.queued(job.title) }
            } else {
                message = L.Jobs.busy(job.title)
            }
            return
        }
        let running = RunningJob(title: title)
        job = running
        let started = Date()
        DiagnosticLog.shared.add("JOB", "started: \(title)")
        jobTask = Task { [weak self] in
            // A locked iPad stops downloads and exports.
            UIApplication.shared.isIdleTimerDisabled = true
            // A short look at another app does not stop the work yet.
            let background = BackgroundTime()
            defer { background.end() }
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
            if self?.importJob == nil { UIApplication.shared.isIdleTimerDisabled = false }
            if let self, !self.waitingJobs.isEmpty { self.waitingJobs.removeFirst()() }
        }
    }

    /// Files come in while captions or an export are being made. Several imports follow one another.
    private func importBeside(_ operation: @escaping @MainActor (@escaping @MainActor (Double, String) -> Void) async throws -> Void) {
        let earlier = importTask
        let film = document.id
        importsLeft += 1
        if importJob == nil { importJob = RunningJob(title: L.Jobs.importing) }
        importTask = Task { [weak self] in
            await withTaskCancellationHandler { await earlier?.value } onCancel: { earlier?.cancel() }
            // A locked iPad stops the copying.
            UIApplication.shared.isIdleTimerDisabled = true
            let background = BackgroundTime()
            defer { background.end(); if self?.job == nil { UIApplication.shared.isIdleTimerDisabled = false } }
            if !Task.isCancelled, self?.document.id == film {
                do { try await operation { progress, detail in 
                    self?.importJob?.progress = progress
                    self?.importJob?.detail = detail
                } }
                catch is CancellationError {} catch { self?.message = error.localizedDescription }
            }
            guard let self else { return }
            self.importsLeft -= 1
            if self.importsLeft == 0 { (self.importJob, self.importTask) = (nil, nil) }
        }
    }

    func cancelImport() { importTask?.cancel() }

    /// Something runs that needs the files of this film.
    var isWorking: Bool { job != nil || importJob != nil }

    /// `true` while something runs that opening another film would destroy.
    func isBusy() -> Bool {
        // A commentary that is still being recorded belongs to the open film.
        finishRecording()
        guard let job = job ?? importJob else { return false }
        message = L.Jobs.busy(job.title)
        return true
    }

    func cancelJob() { jobTask?.cancel() }

    // MARK: Media

    enum ImportTarget: Sendable { case mainTrack, overlay, library, slot(UUID) }

    func importPhotos(_ items: [PhotosPickerItem], to target: ImportTarget) {
        importAll(items, to: target, name: { _ in "" }) { try await MediaImporter.load($0) }
    }

    func importFiles(_ urls: [URL], to target: ImportTarget) {
        importAll(urls, to: target, name: \.lastPathComponent) { try await MediaImporter.load($0) }
    }

    /// One unreadable file does not stop the others. Inserts follow one another.
    private func importAll<Source>(_ sources: [Source], to target: ImportTarget, name: @escaping (Source) -> String, load: @escaping @MainActor (Source) async throws -> MediaItem) {
        guard !sources.isEmpty else { return }
        // The place that was on screen when the files were chosen
        let chosen = preview.currentTime
        let film = document.id
        let step = Self.importKey + UUID().uuidString
        importBeside { report in
            var time = chosen
            var failed: [String] = []
            var reason = ""
            for (index, source) in sources.enumerated() {
                let title = name(source)
                report(Double(index) / Double(sources.count), sources.count > 1 ? L.Jobs.oneOf(index + 1, sources.count) : title)
                do {
                    try Task.checkCancellation()
                    let item = try await load(source)
                    guard self.document.id == film else { throw CancellationError() }
                    try Task.checkCancellation()
                    time = self.place(item, at: target, time: time, step: step)
                } catch is CancellationError { throw CancellationError() } catch {
                    DiagnosticLog.shared.add("ERROR", "import: \((error as NSError).domain) \((error as NSError).code)")
                    failed.append(title.isEmpty ? L.Jobs.file(index + 1) : title)
                    if reason.isEmpty { reason = L.Jobs.reason(error) }
                }
            }
            if !failed.isEmpty { self.message = L.Jobs.notImported(failed.joined(separator: ", "), reason, all: failed.count == sources.count) }
        }
    }

    /// Uses a film or photo of the project once more.
    func placeMedia(_ id: UUID, at target: ImportTarget) {
        if let item = document.media[id] { place(item, at: target, time: preview.currentTime) }
    }

    /// - Returns: where the next insert can start
    @discardableResult
    private func place(_ new: MediaItem, at target: ImportTarget, time: Double, step: String? = nil) -> Double {
        var next = time
        var item = new
        // A photo from the library has no name anybody could recognise.
        if item.title.hasPrefix(MediaImporter.photoPrefix) { item.title = L.Jobs.photo(document.media.values.filter { $0.kind == .image }.count + 1) }
        let name = document.clips.isEmpty && document.name == L.Project.untitled ? freeName(L.Project.dated(Date())) : document.name
        edit(step) { document in
            if document.clips.isEmpty, item.kind == .video, !document.media.values.contains(where: { $0.kind == .video }) {
                // Frames of the footage are shown as they are, none twice.
                document.frameRate = item.filmRate
            }
            // "Nowy film" ten times over says nothing in the list of projects.
            if document.clips.isEmpty, document.name == L.Project.untitled { document.name = name }
            document.media[item.id] = item
            // Kept for later. Without a film the first recording starts it.
            if case .library = target, !document.clips.isEmpty { return }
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
                let clip = OverlayClip(mediaID: item.id, start: min(time, max(0, document.edl.duration - 1)),
                                       duration: item.kind == .image ? 4 : min(item.duration, 6),
                                       layout: document.overlayLayout, frame: document.overlayFrame)
                document.overlays.append(clip)
                next = clip.end
            }
        }
        if transcriptMediaID == nil, item.kind == .video { transcriptMediaID = item.id }
        if item.isLog == true, !hasWarnedAboutLog { hasWarnedAboutLog = true; message = L.Jobs.logFootage(item.title) }
        if item.kind == .video, !hasWarnedAboutRates {
            let rate = Int(item.frameRate.rounded())
            // 60 in a film with 30 loses every second frame evenly. 24 in one with 30 stutters.
            if rate > 0, rate % document.frameRate != 0, document.frameRate % rate != 0 {
                hasWarnedAboutRates = true
                message = [item.isLog == true ? message : nil, L.Timeline.rates(rate, document.frameRate)].compactMap { $0 }.joined(separator: "\n\n")
            }
        }
        return next
    }

    // MARK: Timeline commands

    func splitAtPlayhead() {
        let time = preview.currentTime
        guard let selection else { edit { document in _ = document.split(at: time) }; return }
        edit { document in if !document.split(selection, at: time) { _ = document.split(at: time) } }
    }

    func deleteSelection() {
        if isPicking { deletePicked(); return }
        guard let selection else { return }
        if selection == .captions {
            // The tapped phrase, never all captions at once.
            let time = preview.currentTime
            guard let cue = captionCues.first(where: { time >= $0.start - 0.01 && time < $0.end }) else { return }
            let ids = Set(cue.words.map(\.id))
            edit { document in document.hideWords(ids, true) }
            message = L.Captions.phraseHidden
            return
        }
        edit { document in
            switch selection {
            case .clip(let id): document.editTimeline { $0.clips.removeAll { $0.id == id } }
            case .overlay(let id): document.overlays.removeAll { $0.id == id }
            case .title(let id): document.titles.removeAll { $0.id == id }
            case .audio(let id): document.audioClips.removeAll { $0.id == id }
            case .captions: break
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

    /// A chapter for YouTube where a sentence begins, named with its first words
    func addChapter(_ words: [TranscriptWord], of mediaID: UUID) {
        guard let first = words.first(where: { !$0.isCut }) else { return }
        // A sentence that also opens the film: the chapter belongs to the place where it is told.
        let shot = shot(with: first, of: mediaID, prefersLongest: true) ?? UUID()
        guard let time = edl.timelineTime(of: SourcePosition(mediaID: mediaID, clipID: shot, time: first.start)) else { return }
        let text = words.filter { !$0.isCut }.prefix(5).map(\.text).joined(separator: " ").trimmingCharacters(in: .punctuationCharacters)
        var title = TitleClip(text: text, start: time, style: document.titleStyle)
        title.isChapter = true
        edit { $0.titles.append(title) }
        selection = .title(title.id)
        inspectorTab = .captions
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

    /// Straight to its new place; with many shots faster than one step at a time.
    func moveClip(_ id: UUID, to index: Int) {
        edit { document in
            document.editTimeline { document in
                guard let from = document.clips.firstIndex(where: { $0.id == id }), document.clips.indices.contains(index) else { return }
                document.clips.insert(document.clips.remove(at: from), at: index)
            }
        }
    }

    func addSound(_ sound: LibrarySound) {
        var clip = AudioClip(lane: sound.lane, asset: sound.asset)
        var replaced: UUID?
        switch sound.lane {
        case .sfx:
            clip.start = preview.currentTime
            clip.volume = 0.4
        case .ambient:
            (clip.volume, clip.loops, clip.fadeIn, clip.fadeOut) = (0.25, true, 1.2, 2)
        case .music:
            (clip.volume, clip.loops, clip.fadeIn, clip.fadeOut) = (0.35, true, 1, 2.5)
        case .narration:
            (clip.start, clip.volume) = (preview.currentTime, 1)
        }
        if sound.lane.isBed {
            // Trying one song after another: the new one takes the place of the one that fills the film. Songs with an end follow each other.
            let others = document.audioClips.filter { $0.lane == sound.lane }
            if let old = others.first(where: { $0.duration == nil }) ?? others.first(where: { preview.currentTime >= $0.start && preview.currentTime < $0.start + ($0.duration ?? 0) }) {
                (clip.start, clip.duration, clip.volume, clip.fadeIn, clip.fadeOut) = (old.start, old.duration, old.volume, old.fadeIn, old.fadeOut)
                (clip.isFromTemplate, clip.templatePlace) = (old.isFromTemplate, old.templatePlace)
                replaced = old.id
            } else if let end = others.map({ $0.start + ($0.duration ?? 0) }).max(), end < edl.duration - 1 { clip.start = end }
        }
        edit { document in
            document.audioClips.removeAll { $0.id == replaced }
            document.audioClips.append(clip)
        }
        selection = .audio(clip.id)
    }

    // MARK: Recipes

    func applyRecipe(_ recipe: EditingRecipePreset) {
        // Pauses are only part of the style while nothing has been cut or placed yet.
        let isUntouched = document.isUntouched
        edit { document in document.editTimeline { $0.apply(recipe, catalog: self.audioLibrary.catalog) } }
        guard isUntouched else { return }
        // The recordings that are still coming get the same treatment.
        if importTask != nil { afterImport { if self.document.isUntouched, self.document.recipeID == recipe.id { self.finishStyle(recipe) } } } else if !isWorking { finishStyle(recipe) }
    }

    /// Does something with all recordings, not only with the first ones that arrived.
    private func afterImport(always: @escaping @MainActor () -> Void = {}, _ action: @escaping @MainActor () -> Void) {
        guard let importTask else { always(); action(); return }
        let film = document.id
        Task {
            await importTask.value
            always()
            if document.id == film, !document.clips.isEmpty { action() }
        }
    }

    private func finishStyle(_ recipe: EditingRecipePreset) {
        // Both belong to choosing the style, so one step back undoes everything.
        applyPauses(isPartOfStyle: true)
        if recipe.syncsCutsToBeat, document.clips.count > 1 { detectBeats(snapCuts: true, isQuiet: true) }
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
        let url = AppFolders.shared.appendingPathComponent(AppFolders.fileName(recipe.name)).appendingPathExtension(EditingRecipePreset.fileExtension)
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
                                                    colorFormat: item.colorFormat, isCinematic: item.isCinematic, isLog: item.isLog == true)
    }

    /// The shot in which a word is heard: the one under the playhead, or the first one.
    func shot(with word: TranscriptWord, of media: UUID, prefersLongest: Bool = false) -> UUID? {
        let shots = document.clips.filter { $0.mediaID == media && word.start >= $0.sourceStart - 0.01 && word.start < $0.sourceEnd }
        let current = edl.source(at: preview.currentTime)?.clipID
        let other = prefersLongest ? shots.max { $0.sourceEnd - $0.sourceStart < $1.sourceEnd - $1.sourceStart } : shots.first
        return prefersLongest ? other?.id : (shots.first { $0.id == current } ?? other)?.id
    }

    /// To the joint before or after the playhead
    func jumpToCut(_ direction: Int) {
        let now = preview.currentTime
        let joints = edl.segments.map { $0.start + $0.transition.duration / 2 } + [edl.duration]
        if let target = direction > 0 ? joints.first(where: { $0 > now + 0.02 }) : joints.last(where: { $0 < now - 0.02 }) { preview.seek(to: target) }
    }

    /// Named places of the film for the way there: chapters, or all titles while none is marked, and markers
    var places: [(id: UUID, name: String, time: Double)] {
        let marked = document.titles.contains { $0.isChapter == true }
        let titles = document.titles.filter { !marked || $0.isChapter == true }.map { (id: $0.id, name: $0.text.replacingOccurrences(of: "\n", with: " "), time: $0.start) }
        let markers = document.markers.filter { $0.isBeat != true }.map { (id: $0.id, name: $0.title.isEmpty ? L.Tool.marker : $0.title, time: $0.time) }
        return Array((titles + markers).sorted { $0.time < $1.time }.prefix(60))
    }

    // MARK: Transcript

    /// The commentary whose words are on the text page: the chosen one, or the first one when the recordings say nothing.
    var shownNarration: AudioClip? {
        let spoken = document.audioClips.filter { $0.lane == .narration && $0.transcript?.isEmpty == false }.sorted { $0.start < $1.start }
        if let chosen = spoken.first(where: { $0.id == narrationTextID }) { return chosen }
        guard let item = transcriptItem else { return nil }
        return item.transcript.isEmpty && (transcriptMediaID == nil || item.hasNoSpeech == true || !item.isVoice || !item.hasAudio) ? spoken.first : nil
    }

    /// The text page shows what is being looked at.
    func followText() {
        guard bottomMode == .transcript, narrationTextID == nil else { return }
        var id = edl.source(at: preview.currentTime)?.mediaID
        if case .clip(let clip) = selection { id = document.clips.first { $0.id == clip }?.mediaID ?? id }
        if let id, id != transcriptMediaID, document.media[id]?.transcript.isEmpty == false { transcriptMediaID = id }
    }

    var transcriptItem: MediaItem? {
        let id = transcriptMediaID.flatMap { document.media[$0] } != nil ? transcriptMediaID : document.clips.first?.mediaID
        return id.flatMap { document.media[$0] }
    }

    private func setTranscript(_ words: [TranscriptWord], for id: UUID, key: String? = nil) {
        edit(key) { document in
            let kept = ProjectDocument.carryCuts(from: document.media[id]?.transcript ?? [], to: TranscriptEngine.markKeywords(words))
            document.editTimeline { document in
                document.media[id]?.transcript = kept
                document.media[id]?.closeJoints()
            }
        }
    }

    /// Recordings on the main track that can be listened to, in the order of the film.
    var speechSources: [MediaItem] {
        var seen = Set<UUID>()
        return document.clips.compactMap { seen.insert($0.mediaID).inserted ? document.media[$0.mediaID] : nil }.filter { $0.hasAudio || $0.externalAudio != nil }
    }

    /// Every recording and commentary without a text; when all of them have one, the chosen recording again.
    func transcribe(again: Bool = false, all: Bool = false, waits: Bool = false) { transcribe(again: again, all: all, waits: waits, only: nil) }
    /// Listens to one commentary again.
    func captionNarration(_ id: UUID, again: Bool = false) {
        if !again, document.audioClips.first(where: { $0.id == id })?.transcript?.isEmpty == false { asksAboutNarration = id; return }
        transcribe(again: true, all: false, waits: false, only: id)
    }

    private func transcribe(again: Bool, all: Bool, waits: Bool, only narration: UUID?) {
        if importTask != nil, narration == nil {
            // Otherwise only the first recordings would get captions. A second tap does not ask for them twice.
            guard captionsWaitFor != document.id else { return }
            captionsWaitFor = document.id
            message = L.Jobs.captionsWait
            afterImport(always: { self.captionsWaitFor = nil }) { self.transcribe(again: again, all: all, waits: true, only: nil) }
            return
        }
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        let missing = narration != nil ? [] : speechSources.filter { all || $0.transcript.isEmpty && $0.hasNoSpeech != true }.filter { !$0.isMissing }
        let comments = document.audioClips.filter { narration == nil ? $0.lane == .narration && (all || $0.transcript == nil) : $0.id == narration }
        if missing.isEmpty, comments.isEmpty, !again, !speechSources.isEmpty { asksForNewTranscript = true; return }
        let isNew = !missing.isEmpty || !comments.isEmpty
        let items = isNew ? missing : [transcriptItem].compactMap { $0 }.filter { ($0.hasAudio || $0.externalAudio != nil) && !$0.isMissing }
        guard !items.isEmpty || !comments.isEmpty else { message = KadrError.noAudioTrack.localizedDescription; return }
        let model = whisperModel
        // The texts of all recordings are one step back.
        let step = Self.importKey + UUID().uuidString
        transcriptProblem = nil
        // Once at the beginning, not after every recording.
        if job == nil { bottomMode = .transcript }
        run(L.Jobs.transcribing, waits: waits, isQuiet: waits) { report in
            do {
                if WhisperKitService.downloadedFolder(model) == nil {
                    try await WhisperKitService.shared.download(model) { progress in
                        if progress < 1 { report(progress, "\(L.Jobs.downloadingModel): \(Int(progress * 100))%") } else { report(nil, L.Jobs.preparingModel) }
                    }
                } else {
                    report(nil, L.Jobs.preparingModel)
                }
                // One recorder file can belong to many shots, but it is listened to once.
                var heard: [URL: [TranscriptWord]] = [:]
                let sounds = Set(items.map { TranscriptEngine.audioSource(of: $0).url } + comments.compactMap { AudioLibraryManager.url(for: $0.asset) }).count
                func listen(_ url: URL) async throws -> [TranscriptWord] {
                    if let known = heard[url] { return known }
                    let prefix = sounds > 1 ? "\(heard.count + 1)/\(sounds) " : ""
                    do {
                        heard[url] = try await TranscriptEngine.listen(to: url, model: model) { report(nil, prefix + String($0.suffix(60))) }
                    } catch KadrError.noSpeech { heard[url] = [] }
                    return heard[url] ?? []
                }
                var found = 0
                for item in items {
                    // A recording without speech must not stop the others, and is not asked again.
                    let words = TranscriptEngine.place(try await listen(TranscriptEngine.audioSource(of: item).url), in: item)
                    guard !words.isEmpty else { self.edit(step) { $0.media[item.id]?.hasNoSpeech = true }; continue }
                    self.setTranscript(words, for: item.id, key: step)
                    if found == 0 { self.transcriptMediaID = item.id }
                    found += words.count
                }
                for clip in comments {
                    guard let url = AudioLibraryManager.url(for: clip.asset) else { continue }
                    let words = TranscriptEngine.markKeywords(try await listen(url))
                    self.edit(step) { $0.audioClips.update(clip.id) { $0.transcript = words } }
                    found += words.count
                }
                guard found > 0 else { throw KadrError.noSpeech }
                DiagnosticLog.shared.add("SPEECH", "words: \(found), recordings: \(items.count), commentaries: \(comments.count)")
                self.edit(step) { $0.captionsVisible = true }
            } catch {
                if !(error is CancellationError), !Task.isCancelled {
                    self.transcriptProblem = UIApplication.shared.applicationState == .active ? error.localizedDescription : KadrError.interruptedCaptions.localizedDescription
                    if UIApplication.shared.applicationState != .active { throw KadrError.interruptedCaptions }
                }
                throw error
            }
        }
    }

    func importTranscript(_ url: URL) {
        guard let item = transcriptItem else { message = L.Errors.emptyTimeline; return }
        do {
            let words = try TranscriptEngine.importFile(url, limit: item.duration)
            setTranscript(words, for: item.id)
        } catch { message = error.localizedDescription }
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

    func setWordsCut(_ isCut: Bool, _ ids: Set<UUID>, in mediaID: UUID, keepsSilence: Bool = false) {
        edit { $0.setCut(isCut, words: ids, in: mediaID, keepsSilence: keepsSilence) }
        // The text belongs to the recording, so a shot that is used twice changes twice.
        let words = document.media[mediaID]?.transcript.filter { ids.contains($0.id) } ?? []
        let shots = document.clips.filter { clip in clip.mediaID == mediaID && words.contains { $0.start < clip.sourceEnd && $0.end > clip.sourceStart } }
        let isTwice = words.contains { word in shots.filter { word.start >= $0.sourceStart && word.end <= $0.sourceEnd }.count > 1 }
        if isTwice, !hasWarnedAboutTwoShots {
            hasWarnedAboutTwoShots = true
            message = L.Transcript.usedTwice
        }
    }

    func cutFillers() {
        guard let item = transcriptItem else { return }
        let ids = FillerDetector.matches(in: item.transcript, fillers: document.fillerWords)
        setWordsCut(true, ids, in: item.id, keepsSilence: true)
        report(L.Transcript.fillersCut(ids.count))
    }

    /// Finds pauses in every clip on the main track and shortens those over the limit.
    func applyPauses(isPartOfStyle: Bool = false) {
        if importTask != nil, !isPartOfStyle { 
            message = L.Jobs.pausesWait
            guard !pausesWait else { return }
            pausesWait = true
            afterImport(always: { self.pausesWait = false }) { self.applyPauses() }
            return
        }
        let used = Set(document.clips.map(\.mediaID))
        let items = document.media.values.filter { used.contains($0.id) && ($0.hasAudio || $0.externalAudio != nil) }
        guard !items.isEmpty else { return }
        let settings = document.pauses
        run(L.Jobs.pauses, waits: true) { _ in
            var cuts: [UUID: [TimeSpan]] = [:]
            // The gaps between two blows of a hammer are not pauses.
            await self.listen(for: self.unheardMedia)
            let voices = items.filter { self.document.media[$0.id]?.isVoice == true }
            if voices.isEmpty, !isPartOfStyle { self.message = L.Audio.nobodySpeaks }
            for item in voices {
                let source = TranscriptEngine.audioSource(of: item)
                let speech = try await AudioAnalyzer.shared.speech(in: source.url).map { item.cameraSpan(of: $0) }
                cuts[item.id] = SilenceDetector.pauseCuts(speech: speech, duration: item.duration, settings: settings)
            }
            if isPartOfStyle { self.lastEdit = ("pauses", Date()) }
            self.edit("pauses") { document in
                document.editTimeline { document in
                    for (id, spans) in cuts { document.media[id]?.pauseCuts = spans }
                }
            }
            if !isPartOfStyle, !voices.isEmpty {
                let count = cuts.values.reduce(0) { $0 + $1.count }
                self.report(count == 0 ? L.Transcript.noPauses : L.Transcript.pausesCut(count))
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
        guard let current = currentVideo else { message = L.Errors.emptyTimeline; return }
        // The other recordings that are too wide for this film as well
        var seen: Set<UUID> = [current.id]
        let widest = document.aspect.ratio * 1.2
        var items: [MediaItem] = [current]
        for clip in document.clips where seen.insert(clip.mediaID).inserted {
            guard let item = document.media[clip.mediaID], item.kind == .video, !item.isMissing, item.reframePath.isEmpty,
                  !document.clips.contains(where: { $0.mediaID == item.id && $0.crop != nil }) else { continue }
            let shape: Double = item.width / max(item.height, 1)
            if shape > widest { items.append(item) }
        }
        // A few seconds more on both sides, for a shot that is made longer later.
        var heard: [UUID: TimeSpan] = [:]
        for item in items {
            let shots = document.clips.filter { $0.mediaID == item.id }
            guard let from = shots.map(\.sourceStart).min(), let to = shots.map(\.sourceEnd).max() else { continue }
            heard[item.id] = TimeSpan(start: max(0, from - 10), end: min(to + 10, max(0.1, item.duration - 0.05)))
        }
        // A crop made by hand stays, except for the shot that is being looked at.
        let looked: UUID? = if case .clip(let id) = selection { id } else { edl.source(at: preview.currentTime)?.clipID }
        run(L.Jobs.reframing) { [heard] report in
            var paths: [UUID: [ReframeKey]] = [:]
            for (index, item) in items.enumerated() {
                let (before, count) = (Double(index), Double(items.count))
                paths[item.id] = try await AutoReframer().analyze(url: AppFolders.media.appendingPathComponent(item.fileName), range: heard[item.id] ?? TimeSpan(start: 0, end: item.duration)) { part in report((before + part) / count, item.title) }
            }
            let found = paths.filter { !$0.value.isEmpty }
            self.edit { document in
                for (id, keys) in found { document.media[id]?.reframePath = keys }
                for index in document.clips.indices where found[document.clips[index].mediaID] != nil && document.clips[index].id == looked { document.clips[index].crop = nil }
            }
            self.message = found.isEmpty ? L.Motion.noSubject : L.Motion.reframed
        }
    }

    func importExternalAudio(_ url: URL) {
        guard let current = currentVideo else { message = L.Errors.emptyTimeline; return }
        // One recording usually belongs to all shots of the day: every shot looks for its place in it.
        var seen: Set<UUID> = [current.id]
        let others = document.clips.compactMap { seen.insert($0.mediaID).inserted ? document.media[$0.mediaID] : nil }.filter { $0.externalAudio == nil }
        let items = ([current] + others).filter { $0.hasAudio && !$0.isMissing }
        run(L.Jobs.syncing) { report in
            let file = try AppFolders.importFile(url, to: AppFolders.media)
            var links: [UUID: ExternalAudioLink] = [:]
            do {
                let external = try await AudioAnalyzer.shared.envelope(of: file)
                for (index, item) in items.enumerated() {
                    try Task.checkCancellation()
                    report(Double(index) / Double(items.count), item.title)
                    guard let camera = try? await AudioAnalyzer.shared.envelope(of: AppFolders.media.appendingPathComponent(item.fileName)) else { continue }
                    let result = await Task.detached { AudioWaveformSync.align(camera: camera, external: external) }.value
                    // Shots that were not chosen by hand need a clearer match.
                    guard let result, result.confidence > (item.id == current.id ? 0.35 : 0.55) else { continue }
                    let clocks = await Task.detached { AudioWaveformSync.drift(camera: camera, external: external, offset: result.offset) }.value
                    links[item.id] = ExternalAudioLink(fileName: file.lastPathComponent, offset: clocks?.offset ?? result.offset, confidence: result.confidence, drift: clocks?.drift, duration: external.duration)
                }
                if links.isEmpty { throw KadrError.syncFailed }
            } catch {
                try? FileManager.default.removeItem(at: file)
                throw error
            }
            self.edit { document in
                for (id, link) in links {
                    document.media[id]?.externalAudio = link
                    document.media[id]?.hasNoSpeech = nil
                    document.media[id]?.soundsLikePlace = nil
                }
            }
            if items.count > 1 { self.message = L.Audio.syncedSeveral(links.count, items.count) } else if let link = links.values.first {
                self.message = L.Audio.synced(link.offset, Int(link.confidence * 100))
                let covered = link.covered
                let length = self.document.media[links.keys.first ?? UUID()]?.duration ?? 0
                if covered.start > 0.5 || covered.end < length - 0.5 { self.message = L.Audio.syncedPart(TimeFormat.ruler(covered.start), TimeFormat.ruler(min(covered.end, length))) }
            }
        }
    }

    /// How loud the export will be, known before it is made.
    func measureLoudness() {
        let film = document
        run(L.Jobs.loudness) { _ in
            let result = try await VideoExporter.loudness(of: CompositionBuilder.build(film, requiresMastering: true))
            guard let loudness = result.loudness else { throw KadrError.noAudioTrack }
            self.message = L.Export.loudness(loudness) + "\n" + (result.peak > 1.12 ? L.Audio.tooLoud(20 * log10(result.peak) + 1) : L.Audio.peaksFine)
        }
    }

    static let strongBeatsKey = "beats.onlyStrong"

    /// - Parameter isQuiet: part of a style, so nothing is reported
    ///   - reports: says how many cuts were moved, although it waited its turn
    func detectBeats(snapCuts: Bool, isQuiet: Bool = false, reports: Bool = false) {
        func currentSongs() -> [AudioClip] { document.audioClips.filter { $0.lane == .music && AudioLibraryManager.url(for: $0.asset) != nil }.sorted { $0.start < $1.start } }
        guard !currentSongs().isEmpty else {
            if !isQuiet { message = L.Audio.needsMusic }
            return
        }
        run(L.Jobs.beats, waits: isQuiet, isQuiet: isQuiet) { _ in
            // Read now: earlier work may have moved the music.
            let songs = currentSongs()
            var beats: [Beat] = []
            for (index, clip) in songs.enumerated() {
            guard let url = AudioLibraryManager.url(for: clip.asset) else { continue }
            let envelope = try await AudioAnalyzer.shared.envelope(of: url)
            var source = BeatDetector.beats(in: envelope)
            // Strong for this song: a quiet one keeps its beats beside a loud one.
            if UserDefaults.standard.bool(forKey: Self.strongBeatsKey), !source.isEmpty {
                let levels = source.map(\.strength).sorted()
                source.removeAll { $0.strength < levels[levels.count / 2] }
            }
            // Each song counts for as long as it is heard and no other one has begun.
            let next = index + 1 < songs.count ? songs[index + 1].start : self.edl.duration
            let end = min(clip.duration.map { clip.start + $0 } ?? self.edl.duration, next, self.edl.duration)
            guard end > clip.start + 0.1 else { continue }
            // The same passes as in the mix, so beats stay right after the loop point.
            let passes = LoopPlanner.passes(start: clip.start, end: end, sourceStart: clip.sourceStart,
                                            sourceDuration: envelope.duration, loops: clip.loops, loopStart: clip.loopStart)
            beats += passes.flatMap { pass in source.filter { $0.time >= pass.sourceStart && $0.time < pass.sourceStart + pass.duration }.map { Beat(time: pass.start + $0.time - pass.sourceStart, strength: $0.strength) } }.filter { $0.time < end }
            }
            beats.sort { $0.time < $1.time }
            let found = beats
            // Somebody speaks, with or without a text: then no cut may touch a word.
            if snapCuts { await self.listen(for: self.unheardMedia) }
            var speech: [UUID: [TimeSpan]] = [:]
            for item in self.speechSources where snapCuts && item.transcript.isEmpty && item.isVoice {
                speech[item.id] = try? await AudioAnalyzer.shared.speech(in: TranscriptEngine.audioSource(of: item).url).map { item.cameraSpan(of: $0) }
            }
            let spoken = speech
            var note = L.Audio.beatsFound(found.count)
            self.edit { document in
                if snapCuts {
                    let before = document.clips
                    let markers = document.markers
                    document.editTimeline { $0.clips = BeatDetector.snap(clips: $0.clips, media: $0.media, beats: found, usesHandles: $0.usesHandles == true, speech: spoken) }
                    document.cutsFollowBeat = true
                    // The cuts come to the music, so the music and its beats stay.
                    for song in songs { document.audioClips.update(song.id) { ($0.start, $0.duration) = (song.start, song.duration) } }
                    document.markers = document.markers.map { marker in marker.isBeat == true ? markers.first { $0.id == marker.id } ?? marker : marker }
                    note = L.Audio.cutsMoved(zip(before, document.clips).filter { $0 != $1 }.count, max(before.count - 1, 0))
                } else {
                    document.markers.removeAll { $0.title == L.Audio.beat }
                    document.markers += found.map { TimelineMarker(time: $0.time, title: L.Audio.beat, isBeat: true) }
                }
            }
            if !isQuiet || reports { self.message = note }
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

    func exportVideo(_ settings: ExportSettings) {
        guard importJob == nil else { message = L.Jobs.importFirst; return }
        finishRecording()
        preview.pause()
        run(L.Jobs.exporting) { report in
            // The last change may not have been looked at yet.
            await self.protectTexts()
            _ = try await self.export(self.document, settings) { report($0, "") }
        }
    }

    /// Several films one after another, for example all reels of one recording.
    func exportProjects(_ ids: [UUID], _ settings: ExportSettings) {
        guard importJob == nil else { message = L.Jobs.importFirst; return }
        preview.pause()
        save()
        let films = ids.compactMap(Self.loadProject)
        guard !films.isEmpty else { return }
        run(L.Jobs.exporting) { report in
            var problems: [String] = []
            for (index, film) in films.enumerated() {
                let share = Double(index) / Double(films.count)
                do {
                    _ = try await self.export(film, settings) { report(share + $0 / Double(films.count), "\(index + 1)/\(films.count) \(film.name)") }
                } catch let error where !(error is CancellationError) && !Task.isCancelled && error as? KadrError != .interrupted {
                    problems.append("\(film.name): \(error.localizedDescription)")
                }
            }
            if !problems.isEmpty { self.message = L.Export.someFailed(problems.count, films.count, problems.joined(separator: "\n")) }
        }
    }

    private func export(_ film: ProjectDocument, _ settings: ExportSettings, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let lut = film.look.lutFileName.flatMap(PackLibrary.lut)
        let document = await Self.protected(film, lut)
        try Task.checkCancellation()
        let name = AppFolders.fileName(document.name) + (settings.is4K ? " 4K" : "")
        let type = settings.codec.fileExtension
        DiagnosticLog.shared.add("EXPORT", "\(settings.codec.rawValue), 4K \(settings.is4K), film \(String(format: "%.1f", document.edl.duration)) s")
        // An unfinished film never replaces a finished one.
        let partial = AppFolders.exports.appendingPathComponent(UUID().uuidString).appendingPathExtension(type)
        defer { try? FileManager.default.removeItem(at: partial) }
        if let sound = document.missingSounds.first { throw KadrError.missingSound(sound) }
        let loudness: Double?
        do {
            loudness = try await VideoExporter.export(document, lut: lut, settings: settings, to: partial, progress: progress)
        } catch {
            if !(error is CancellationError), !Task.isCancelled, UIApplication.shared.applicationState != .active { throw KadrError.interrupted }
            throw error
        }
        let url = AppFolders.free(name, type, in: AppFolders.exports)
        try FileManager.default.moveItem(at: partial, to: url)
        Guide.mark([.export])
        add(finished: url, loudness: loudness)
        return url
    }

    /// Deletes one finished file.
    func deleteFinished(_ id: UUID) {
        guard let file = finished.first(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: file.url)
        finished.removeAll { $0.id == id }
    }

    func add(finished url: URL, loudness: Double? = nil) {
        // A new film under an old name is not in Photos yet.
        let saved = (UserDefaults.standard.stringArray(forKey: "exports.saved") ?? []).filter { $0 != url.lastPathComponent }
        UserDefaults.standard.set(saved, forKey: "exports.saved")
        finished.removeAll { $0.url == url }
        finished.insert(FinishedFile(url: url, loudness: loudness), at: 0)
        showsFinished = true
    }

    /// Copies a film to Photos and remembers that it is there.
    func storeInPhotos(_ id: UUID) async {
        guard let file = finished.first(where: { $0.id == id }) else { return }
        let problem = await PhotoSaver.store(file.url)
        guard let index = finished.firstIndex(where: { $0.id == id }) else { return }
        (finished[index].isSaved, finished[index].problem) = (problem == nil, problem)
        if let problem { message = problem }
        if problem == nil {
            let names = Self.exportedFiles().map(\.lastPathComponent)
            let saved = Set((UserDefaults.standard.stringArray(forKey: "exports.saved") ?? []) + [file.url.lastPathComponent]).intersection(names)
            UserDefaults.standard.set(saved.sorted(), forKey: "exports.saved")
        }
    }

    func storeAllInPhotos() {
        let files = finished.filter { $0.isFilm && !$0.isSaved }.map(\.id)
        Task { for id in files { await storeInPhotos(id) } }
    }

    func exportPassthrough() {
        guard let item = currentVideo else { message = L.Errors.emptyTimeline; return }
        let voice = document.voice
        let url = AppFolders.exports.appendingPathComponent(AppFolders.fileName(item.title) + "-audio").appendingPathExtension("mov")
        run(L.Jobs.exporting) { _ in
            try await PassthroughRemuxer.remux(item: item, voice: voice, to: url)
            self.add(finished: url)
        }
    }

    /// Writes .srt, .vtt or .fcpxml next to the finished films.
    func exportText(_ fileExtension: String) {
        let text: String
        switch fileExtension {
        case "srt": text = SubtitleExporter.export(document.captionCues(using: edl), format: .srt)
        case "vtt": text = SubtitleExporter.export(document.captionCues(using: edl), format: .vtt)
        default:
            // Sounds of the library live inside of the app: copies next to the recordings go along.
            for clip in document.audioClips {
                guard let source = AudioLibraryManager.url(for: clip.asset) else { continue }
                let target = AppFolders.media.appendingPathComponent(clip.asset.exportName)
                if !FileManager.default.fileExists(atPath: target.path) { try? FileManager.default.copyItem(at: source, to: target) }
            }
            text = FCPXMLExporter.export(document, soundLength: { name in
                (try? AVAudioFile(forReading: AppFolders.media.appendingPathComponent(name))).map { Double($0.length) / $0.fileFormat.sampleRate }
            }) { URL(fileURLWithPath: "/Kadr/Media").appendingPathComponent($0) }
        }
        let url = AppFolders.exports.appendingPathComponent(AppFolders.fileName(document.name)).appendingPathExtension(fileExtension)
        do {
            try Data(text.utf8).write(to: url)
            add(finished: url)
        } catch { message = error.localizedDescription }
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

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.save(isAutomatic: true) }
        }
    }

    /// The last steps back, for tomorrow. Written when the film is put away, because every step holds the whole project.
    private struct SavedUndo: Codable, Sendable {
        var modifiedAt: Date
        var steps: [ProjectDocument]
    }

    func saveUndo() {
        let file = AppFolders.undo.appendingPathComponent(document.id.uuidString).appendingPathExtension("json")
        let steps = SavedUndo(modifiedAt: document.modifiedAt, steps: Array(undoStack.suffix(10)))
        guard !steps.steps.isEmpty else { try? FileManager.default.removeItem(at: file); return }
        let background = BackgroundTime()
        Task.detached(priority: .utility) {
            if let data = try? JSONEncoder().encode(steps) { try? data.write(to: file, options: .atomic) }
            await background.end()
        }
    }

    /// Steps whose recordings are all still there
    private static func savedUndo(_ film: ProjectDocument) -> [ProjectDocument] {
        let file = AppFolders.undo.appendingPathComponent(film.id.uuidString).appendingPathExtension("json")
        guard let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(SavedUndo.self, from: data),
              // After a crash the film is newer than its steps: going back would jump over work.
              abs(saved.modifiedAt.timeIntervalSince(film.modifiedAt)) < 0.01 else { return [] }
        return saved.steps.filter { step in step.id == film.id && step.missingMedia.count <= film.missingMedia.count }
    }

    /// - Returns: `false` when the film is not on disk; then it has to stay open
    @discardableResult
    func save(isAutomatic: Bool = false) -> Bool {
        do {
            var film = document
            if film.textsChecked == true, hasOpenTexts { film.textsChecked = nil }
            try Self.encoder.encode(film).write(to: Self.projectURL(document.id), options: .atomic)
            UserDefaults.standard.set(document.id.uuidString, forKey: "project.last")
            saveFailed = false
            return true
        } catch {
            // Every edit saves the film; the same sentence after each of them would only be in the way.
            if !isAutomatic || !saveFailed { message = L.Errors.notSaved }
            saveFailed = true
            return false
        }
    }

    func reloadProjects() {
        let files = (try? FileManager.default.contentsOfDirectory(at: AppFolders.projects, includingPropertiesForKeys: nil)) ?? []
        projectList = files.compactMap { try? JSONDecoder().decode(ProjectDocument.self, from: Data(contentsOf: $0)) }
            .map { film in ProjectSummary(id: film.id, name: film.name, modifiedAt: film.modifiedAt, duration: film.edl.duration, bytes: Self.size(of: film.usedFileNames.map { AppFolders.media.appendingPathComponent($0) }), picture: film.clips.first.flatMap { film.media[$0.mediaID] }) }.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    func newProject() {
        if isBusy() { return }
        guard save() else { return }
        var fresh = ProjectDocument.fresh(name: L.Project.untitled)
        fresh.apply(.igMinimal, catalog: audioLibrary.catalog)
        open(fresh)
    }

    func openProject(_ id: UUID) {
        guard id != document.id, !isBusy() else { return }
        guard save() else { return }
        guard let saved = Self.loadProject(id) else { message = L.Project.cannotOpen; return }
        open(saved)
    }

    /// A second version to try something out; the recordings are shared.
    func duplicateProject(_ id: UUID) {
        if isBusy() { return }
        guard save() else { return }
        guard var copy = Self.loadProject(id) else { message = L.Project.cannotOpen; return }
        copy.id = UUID()
        copy.name = L.Project.copy(copy.name)
        (copy.createdAt, copy.modifiedAt) = (Date(), Date())
        open(copy)
    }

    /// Another file takes the place of a recording that is gone. Cuts and texts stay.
    func relink(_ id: UUID, to url: URL) { relink(id) { try await MediaImporter.load(url) } }
    func relink(_ id: UUID, to photo: PhotosPickerItem) { relink(id) { try await MediaImporter.load(photo) } }

    private func relink(_ id: UUID, load: @escaping @MainActor () async throws -> MediaItem) {
        run(L.Jobs.importing, waits: true) { _ in
            let new = try await load()
            guard let old = self.document.media[id] else { return }
            guard new.kind == old.kind else { throw KadrError.otherKind }
            // Half a second less is another copy of the same recording, more is another recording.
            if new.kind == .video, new.duration < old.duration - 0.5 { self.message = L.Browser.relinkShorter(TimeFormat.short(new.duration), TimeFormat.short(old.duration)) }
            self.edit { document in
                guard var item = document.media[id] else { return }
                (item.fileName, item.duration, item.width, item.height, item.hasAudio) = (new.fileName, new.duration, new.width, new.height, new.hasAudio)
                (item.frameRate, item.colorFormat, item.isLog, item.hasNoSpeech, item.soundsLikePlace) = (new.frameRate, new.colorFormat, new.isLog, nil, nil)
                document.media[id] = item
            }
            self.rebuildPreview()
        }
    }

    /// Saves the open film and shows a new one.
    @discardableResult
    func openNew(_ project: ProjectDocument) -> Bool {
        finishRecording()
        guard save() else { return false }
        // The running import made this film, so it must not be cancelled.
        jobTask = nil
        open(project)
        return true
    }

    private func open(_ project: ProjectDocument) {
        cancelJob()
        cancelImport()
        waitingJobs.removeAll()
        narrationTextID = nil
        (usedTemplate, templateSource, templateSpeech) = (nil, nil, [:])
        preview.player.isMuted = false
        preview.pause()
        saveUndo()
        undoStack = Self.savedUndo(project)
        redoStack.removeAll()
        canUndo = !undoStack.isEmpty
        canRedo = false
        selection = nil
        endPicking()
        keepDailyCopy(of: project)
        transcriptMediaID = nil
        transcriptProblem = nil
        document = project
        rememberTexts()
        findTemplate()
        DiagnosticLog.shared.add("OPEN", ScanReport.describe(project))
        loadLUT()
        preview.seek(to: 0)
        rebuildPreview()
        if let missing = project.missingMedia.first { message = KadrError.missingFile(missing.title).localizedDescription }
        save()
        reloadProjects()
    }

    /// Removes a project and the media no other project uses.
    func deleteProject(_ id: UUID) {
        if id == document.id, isBusy() { return }
        let files = Self.loadProject(id)?.usedFileNames ?? []
        try? FileManager.default.removeItem(at: Self.projectURL(id))
        try? FileManager.default.removeItem(at: Self.versionFolder(id))
        try? FileManager.default.removeItem(at: AppFolders.undo.appendingPathComponent(id.uuidString).appendingPathExtension("json"))
        if id == document.id {
            var fresh = ProjectDocument.fresh(name: L.Project.untitled)
            fresh.apply(.igMinimal, catalog: audioLibrary.catalog)
            open(fresh)
        }
        reloadProjects()
        guard let stillUsed = Self.filesInUse() else { return }
        for name in files.subtracting(stillUsed) { try? FileManager.default.removeItem(at: AppFolders.media.appendingPathComponent(name)) }
    }

    // MARK: Storage

    /// Films and texts from earlier days, the newest first.
    private static func keptExports() -> [FinishedFile] {
        let saved = Set(UserDefaults.standard.stringArray(forKey: "exports.saved") ?? [])
        // A file with an identifier for a name is a film that was never finished.
        let files = exportedFiles().filter { file in
            guard UUID(uuidString: file.deletingPathExtension().lastPathComponent) != nil else { return true }
            try? FileManager.default.removeItem(at: file)
            return false
        }
        func date(_ file: URL) -> Date { (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
        return files.filter { ["mp4", "mov", "srt", "vtt", "fcpxml"].contains($0.pathExtension) }.sorted { date($0) > date($1) }.map { FinishedFile(url: $0, isSaved: saved.contains($0.lastPathComponent)) }
    }

    /// Films that are in Photos are kept here for one more day. Everything else stays until it is deleted by hand.
    static func removeOldExports() {
        let saved = Set(UserDefaults.standard.stringArray(forKey: "exports.saved") ?? [])
        let files = (try? FileManager.default.contentsOfDirectory(at: AppFolders.exports, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files where saved.contains(file.lastPathComponent) {
            let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            if Date().timeIntervalSince(date) > 86_400 { try? FileManager.default.removeItem(at: file) }
        }
    }

    /// `nil` when a film cannot be read: then nobody knows what it needs, and nothing may be deleted.
    private static func filesInUse(withVersions: Bool = true) -> Set<String>? {
        let files = (try? FileManager.default.contentsOfDirectory(at: AppFolders.projects, includingPropertiesForKeys: nil)) ?? []
        var result = Set<String>()
        for file in files where file.pathExtension == "json" {
            guard let project = try? JSONDecoder().decode(ProjectDocument.self, from: Data(contentsOf: file)) else { return nil }
            result.formUnion(project.usedFileNames)
            for version in withVersions ? versions(of: project.id) : [] { if let old = try? JSONDecoder().decode(ProjectDocument.self, from: Data(contentsOf: version)) { result.formUnion(old.usedFileNames) } }
        }
        return result
    }

    /// Recordings that no film uses any more, for example after an undone import. `nil` = nobody can tell now
    func unusedFiles() -> (files: [URL], bytes: Int)? {
        save()
        guard !isWorking, var used = Self.filesInUse() else { return nil }
        for step in undoStack + redoStack { used.formUnion(step.usedFileNames) }
        let files = ((try? FileManager.default.contentsOfDirectory(at: AppFolders.media, includingPropertiesForKeys: [.fileSizeKey])) ?? []).filter { !used.contains($0.lastPathComponent) }
        return (files, Self.size(of: files))
    }

    static func size(of files: [URL]) -> Int { files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) } }

    static func exportedFiles() -> [URL] { (try? FileManager.default.contentsOfDirectory(at: AppFolders.exports, includingPropertiesForKeys: [.fileSizeKey])) ?? [] }

    func deleteExports() {
        guard job == nil else { return }
        for file in Self.exportedFiles() { try? FileManager.default.removeItem(at: file) }
        finished = []
    }

    /// Recordings that only the copies of earlier days still need.
    func bytesOfVersions() -> Int {
        guard let used = Self.filesInUse(withVersions: false), let all = Self.filesInUse() else { return 0 }
        return Self.size(of: all.subtracting(used).map { AppFolders.media.appendingPathComponent($0) })
    }

    /// Deletes the copies of earlier days and what only they needed.
    func deleteVersions() {
        guard !isWorking, let used = Self.filesInUse(withVersions: false), let all = Self.filesInUse() else { return }
        for folder in (try? FileManager.default.contentsOfDirectory(at: AppFolders.versions, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: folder) }
        var kept = used
        for step in undoStack + redoStack { kept.formUnion(step.usedFileNames) }
        for name in all.subtracting(kept) { try? FileManager.default.removeItem(at: AppFolders.media.appendingPathComponent(name)) }
    }

    /// What only "Cofnij" still needs
    func bytesOfUndo() -> Int {
        guard var used = Self.filesInUse() else { return 0 }
        used.formUnion(document.usedFileNames)
        let old = (undoStack + redoStack).reduce(into: Set<String>()) { $0.formUnion($1.usedFileNames) }.subtracting(used)
        return Self.size(of: old.map { AppFolders.media.appendingPathComponent($0) })
    }

    func forgetUndo() {
        guard !isWorking else { return }
        (undoStack, redoStack, canUndo, canRedo) = ([], [], false, false)
        deleteUnusedFiles()
    }

    /// A film whose file cannot be read. Its older copies go too.
    func deleteDamaged(_ id: UUID) {
        try? FileManager.default.removeItem(at: Self.projectURL(id))
        try? FileManager.default.removeItem(at: Self.versionFolder(id))
        reloadProjects()
    }

    /// Takes a recording that is on no track out of the project.
    func removeMedia(_ id: UUID) { edit { document in if !document.isPlaced(id) { document.media[id] = nil } } }

    func deleteUnusedFiles() { for file in unusedFiles()?.files ?? [] { try? FileManager.default.removeItem(at: file) } }

    // MARK: Versions

    static func versionFolder(_ id: UUID) -> URL { AppFolders.versions.appendingPathComponent(id.uuidString, isDirectory: true) }

    /// Copies of the last days, the newest first.
    static func versions(of id: UUID) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: versionFolder(id), includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// The film as it was when it was opened for the first time that day. Seven of them are kept.
    private func keepDailyCopy(of project: ProjectDocument) {
        guard !project.clips.isEmpty, lastCopy?.id != project.id || !Calendar.current.isDateInToday(lastCopy?.day ?? .distantPast) else { return }
        lastCopy = (project.id, Date())
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        let folder = Self.versionFolder(project.id)
        let file = folder.appendingPathComponent(format.string(from: Date()) + ".json")
        guard !FileManager.default.fileExists(atPath: file.path) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Self.encoder.encode(project).write(to: file, options: .atomic)
        for old in Self.versions(of: project.id).dropFirst(7) { try? FileManager.default.removeItem(at: old) }
    }

    /// Opens an older version as a film of its own, so the current one stays.
    func openVersion(_ file: URL) {
        if isBusy() { return }
        guard save() else { return }
        guard var old = try? JSONDecoder().decode(ProjectDocument.self, from: Data(contentsOf: file)) else { message = L.Project.cannotOpen; return }
        old.id = UUID()
        old.name = "\(old.name) (\(file.deletingPathExtension().lastPathComponent))"
        old.modifiedAt = Date()
        open(old)
    }

    /// Films whose file is damaged. They stay on the iPad, visible under Pliki → Kadr → Projects.
    static func damagedProjects() -> [UUID] {
        let files = (try? FileManager.default.contentsOfDirectory(at: AppFolders.projects, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" && (try? JSONDecoder().decode(ProjectDocument.self, from: Data(contentsOf: $0))) == nil }.compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) }
    }
}

/// A film or a text file that has been written, until it is put away.
struct FinishedFile: Identifiable, Equatable {
    let id = UUID()
    var url: URL
    /// LUFS
    var loudness: Double?
    var isSaved = false
    var problem: String?

    var isFilm: Bool { ["mp4", "mov"].contains(url.pathExtension) }
}

import AVFoundation
import Foundation
import Observation
import PhotosUI
import SwiftUI
import UIKit

enum BottomMode: String, CaseIterable, Identifiable {
    case timeline, transcript, reel
    var id: String { rawValue }
}

enum InspectorTab: String, CaseIterable, Identifiable {
    case color, captions, motion, audio
    var id: String { rawValue }
}

enum ActiveSheet: String, Identifiable {
    case autoLook, transcriptImport, takes, export, settings, crop, scan, templateTexts, licences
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
    /// Graphics marked to be taken out of the library; `nil` = a tap adds them to the film
    var pickedGraphics: Set<String>?
    /// What was taken out a moment ago
    var removal: Removal?
    struct Removal: Equatable {
        var text: String
        var ids: Set<String>
    }
    /// Looks go to the chosen shot instead of the film.
    var looksOnShot = false
    var textQuery = ""
    var searchesText = false
    var textTool = TranscriptCutEditorView.Tool.fix
    var soundShelf = SoundShelf.music
    var soundCategory: String?
    var soundMood: String?
    var onlyFavorites = false
    /// A tap on a sound plays the film with it instead of the sound alone.
    var triesUnderVoice = false
    var reelMode = ReelPageView.Mode.highlights
    var reelLength = HighlightsView.Length.medium
}

@MainActor @Observable
final class AppState {
    // MARK: State

    private(set) var document: ProjectDocument {
        didSet {
            (cachedEDL, cachedCues, cachedTimeline, structure) = (nil, nil, nil, nil)
            followAspect()
        }
    }
    /// The format by itself: a view that needs nothing else of the film is not made anew with every edit.
    private(set) var filmAspect = AspectPreset.youtube
    /// Tracks of the present film
    @ObservationIgnored private var structure: PreviewStructure?
    @ObservationIgnored private var timelineDrawing: TimelineDrawing?
    @ObservationIgnored private var cachedEDL: EditDecisionList?
    @ObservationIgnored private var cachedCues: [CaptionCue]?
    @ObservationIgnored private var cachedTimeline: TimelineContent?
    @ObservationIgnored private var timelineRevision = 0
    let preview = PreviewEngine()
    let audioLibrary = AudioLibraryManager()
    /// Heard under the film before it is added
    private(set) var trial: SoundTrial?
    /// Loudest value of the whole mix, once it has been heard in the background, and the film it belongs to
    var mixPeak: Double?
    @ObservationIgnored var measuredMix: PreviewStructure?
    /// Sources that are about to be remembered
    @ObservationIgnored var sourceTasks: [String: Task<Void, Never>] = [:]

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
    /// Sizes of the panels, and which of them are put away
    var layout = DeskLayout.saved()
    /// Set while somebody writes on the film.
    var ink: InkSession? { didSet { if oldValue !== ink { refreshPreview() } } }
    /// Set while the user draws a box around an object in the preview.
    var tracking: TrackingGoal?
    var page = WorkspacePage.edit {
        didSet {
            // A page opens panels, so they must be there to be seen.
            isPreviewLarge = false
            // The words and the steps of a reel stand in the place of the timeline.
            if page != oldValue, page == .text || page == .reel { reveal(.timeline) }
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
    static let clipboardKey = "clipboard"
    /// Elements that were copied; kept for the next film
    var clipboard = UserDefaults.standard.data(forKey: AppState.clipboardKey).flatMap { try? JSONDecoder().decode(ElementSet.self, from: $0) }
    /// Short news over the picture
    var note: StudioNote?
    @ObservationIgnored var noteTask: Task<Void, Never>?
    /// Name of the settings somebody searched for
    var wantedSection: String? { didSet { if let wantedSection, wantedSection != L.Effects.title { reveal(.settings) } } }
    /// Element whose first field gets the keyboard: it was tapped twice in the picture.
    var wantedField: UUID?
    @ObservationIgnored var lastTap: (date: Date, element: TimelineSelection)?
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
    private(set) var packs: [AssetPack] = AppState.readPacks()
    /// Graphics that the user does not want to see in the library, by pack and name
    var removedGraphics = AppState.savedRemovals { didSet { packs = packs.map { $0.hiding(removedGraphics) } } }
    private(set) var fonts: [FontEntry] = FontLibraryManager.shared.entries
    private(set) var projectList: [ProjectSummary] = []
    /// Films whose file cannot be read. They stay on the iPad, visible under Pliki → Kadr → Projects.
    private(set) var damagedProjects: [UUID] = []
    @ObservationIgnored private var listTask: Task<Void, Never>?
    var message: String? {
        didSet { if let message { note(problem: message) } }
    }

    /// Finished films and text files of this session. Each one stays until it is put away.
    var finished: [FinishedFile] = []
    /// `false` while the note about finished files is put away
    var showsFinished = false
    /// Reels made a moment ago, in their order in the film
    var newReels: [UUID] = []
    /// The film and the recording they were made from
    @ObservationIgnored var reelOrigin: (film: UUID, media: UUID)?
    /// Films that go into the export together. Kept while the reels are looked at.
    var exportChoice: Set<UUID> = []
    /// Words chosen on the text page
    var textSelection: Set<UUID> = [] {
        // Backspace belongs to the words now, never to something that was chosen on another page.
        didSet { if !textSelection.isEmpty, selection != nil { selection = nil } }
    }
    /// The export was opened for the whole series of reels.
    var exportsSeries = false
    @ObservationIgnored let textMemo = TranscriptPageMemo()
    @ObservationIgnored private var hasWarnedAboutTwoShots = false
    @ObservationIgnored private var hasWarnedAboutRates = false
    @ObservationIgnored private var hasWarnedAboutLog = false
    @ObservationIgnored private var pausesWait = false
    @ObservationIgnored var textMemory = TextMemory()
    @ObservationIgnored var textCheck: Task<Void, Never>?
    @ObservationIgnored let store = ProjectStore.shared
    /// Since when something is not on disk
    @ObservationIgnored private var unsavedSince: Date?
    /// The steps of earlier days are still being read.
    @ObservationIgnored private var undoLoad: Task<Void, Never>?
    /// Films still to be exported, for the case that iPadOS closes the app meanwhile
    @ObservationIgnored private var exportsLeft: WaitingExport? { didSet { if isAway { keepExportsLeft() } } }
    /// Off the screen: what is noted now is what the next start will find.
    @ObservationIgnored private var isAway = false
    /// Recordings of the films that are being exported
    @ObservationIgnored private var exportFiles: Set<String> = []
    /// Voices whose cleaning has failed
    @ObservationIgnored private var uncleaned: Set<URL> = []
    @ObservationIgnored private var cleaning: Task<Void, Never>?
    private var cleanings = 0
    /// Space is being freed.
    var isCleaning: Bool { cleanings > 0 }
    /// How often the app has left the screen
    @ObservationIgnored private var leavings = 0
    @ObservationIgnored var makeFilm: @MainActor (ProjectDocument, CubeLUT?, ExportSettings, URL, @escaping @Sendable (Double) -> Void) async throws -> Double? = {
        try await VideoExporter.export($0, lut: $1, settings: $2, to: $3, progress: $4)
    }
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
    @ObservationIgnored var makeRecorder: @MainActor (Double) -> NarrationRecorder = { NarrationRecorder(start: $0) }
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
    /// A chart that gets another shape
    @ObservationIgnored var chartTask: Task<Void, Never>?
    @ObservationIgnored private var masteringTask: Task<Void, Never>?
    @ObservationIgnored private(set) var lut: (name: String, value: CubeLUT)?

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
        let last = UserDefaults.standard.string(forKey: "project.last").flatMap(UUID.init)
        if failedStarts < 2, let last, let saved = store.load(last) {
            document = saved
            loadUndo(of: saved)
            keepDailyCopy(of: saved)
            if let missing = saved.missingMedia.first { message = KadrError.missingFile(missing.title).localizedDescription }
        } else {
            // A film that is there and was not opened is damaged, or it closed the app before.
            if let last, FileManager.default.fileExists(atPath: store.url(last).path) { message = failedStarts < 2 ? L.Project.lastDamaged : L.Project.lastSkipped }
            document.apply(.igMinimal, catalog: audioLibrary.catalog)
        }
        preview.onRecordingStop = { [weak self] in if $0 { self?.interruptRecording() } else { self?.finishRecording() } }
        Self.removeOldExports()
        finished = Self.keptExports()
        reloadRecipes()
        loadLUT()
        followAspect()
        rebuildPreview()
        rememberTexts()
        if failedStarts < 2 { continueExports() }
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

    private func followAspect() { if filmAspect != document.aspect { filmAspect = document.aspect } }

    private var cutFilm: CutFilm { CutFilm(edl: edl, cues: captionCues) }

    var captionCues: [CaptionCue] {
        let document = self.document
        if let cachedCues { return cachedCues }
        let cues = document.captionsVisible ? document.captionCues(using: edl) : []
        cachedCues = cues
        return cues
    }

    /// Bars, voices and rows of the timeline, also once per change
    var timelineContent: TimelineContent {
        let document = self.document
        if let cachedTimeline { return cachedTimeline }
        var content = TimelineContent(revision: timelineRevision, document: document, edl: edl, cues: captionCues, soundLength: soundRoom)
        // A colour or a volume leaves the picture of the timeline as it is.
        let drawing = TimelineDrawing(content)
        if drawing != timelineDrawing {
            timelineRevision += 1
            (timelineDrawing, content.revision) = (drawing, timelineRevision)
        }
        cachedTimeline = content
        return content
    }

    var recipes: [EditingRecipePreset] { EditingRecipePreset.builtIn + packs.flatMap(\.styles) + userRecipes }

    func reloadPacks() {
        packs = Self.readPacks()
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
        case (.text, .clip), (.text, .overlay), (.text, .title), (.text, .audio), (.sound, .clip), (.sound, .overlay), (.sound, .title), (.sound, .captions): selection = nil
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
        reveal(.library)
    }

    /// Changes the arrangement of the panels and keeps it for the next start.
    func arrange(_ change: (inout DeskLayout) -> Void) {
        change(&layout)
        layout.save()
    }

    /// Somebody asked for something in this panel, so it must be there to be seen.
    func reveal(_ part: DeskLayout.Part) { if !layout.shows(part) { arrange { $0.hidden.remove(part) } } }

    /// - Parameter pack: only those of one pack
    func openGraphics(of pack: String? = nil) {
        showBrowser(.graphics)
        if let pack = packs.first(where: { $0.id == pack }) {
            (panels.graphicPack, panels.graphicCategory, panels.graphicLook, panels.showsMovingOnly) = (pack.id, nil, nil, false)
            panels.graphicShelf = .start(of: pack)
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
    /// Points on each side of the playhead for "Całość"
    var fittingRoom: Double { 340 }
    /// Zoom at which the whole film fits, wherever the playhead stands: it stays in the middle.
    private var fittingZoom: Double { fittingRoom / max(preview.currentTime, edl.duration - preview.currentTime, 0.5) }
    func setTimelineZoom(_ value: Double) { pointsPerSecond = min(max(value, min(6, fittingZoom)), 400) }
    /// The whole film at once
    func showWholeTimeline() { setTimelineZoom(fittingZoom) }

    // MARK: Editing and undo

    /// Every change goes through here.
    /// - Parameter key: edits with the same key in quick succession (a slider) form one undo step
    private static let importKey = "import-"

    /// - Parameter origin: the film that `change` starts from when it is not the present one, as in every step of a gesture
    /// - Parameter continues: a gesture goes on, however long the hand has rested
    func edit(_ key: String? = nil, since origin: ProjectDocument? = nil, continues: Bool = false, _ change: (inout ProjectDocument) -> Void) {
        let before = document
        var after = document
        change(&after)
        let origin = origin ?? before
        after.stretchWholeFilm(since: origin)
        Self.settleBadges(in: &after, since: origin)
        Self.settleWords(in: &after, since: origin)
        after.settleEffects(since: origin)
        syncAutoSFX(&after)
        hiddenNote = nil
        guard after != before else { return }
        // All files of one import are one step back.
        let isImport = key?.hasPrefix(Self.importKey) == true
        let isContinuation = key != nil && lastEdit?.key == key && (isImport || isDragging || continues || Date().timeIntervalSince(lastEdit?.time ?? .distantPast) < 0.9)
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
        if key == nil, let hiddenNote { say(hiddenNote, undoes: true) }
        // A drag hides and brings back on its way: what counts is the difference to its beginning.
        if key != nil, let start = undoStack.last {
            let sum = (after.parked?.count ?? 0) - (start.parked?.count ?? 0)
            hiddenNote = sum > 0 ? L.Timeline.parked(sum) : nil
            dragNote = hiddenNote
            dragNoteTask?.cancel()
            if dragNote != nil, !isDragging { dragNoteTask = Task { try? await Task.sleep(for: .seconds(1)); if !Task.isCancelled { showDragNote() } } }
        }
    }

    /// One step of a gesture. `change` gets the film before the gesture; what other work brings in meanwhile stays and is a step back of its own.
    func edit(_ gesture: inout EditGesture, _ change: (inout ProjectDocument) -> Void) {
        if gesture.takeIn(document), let depth = gesture.depth, undoStack.count > depth {
            // As if the import had been finished before the finger came down.
            undoStack.removeSubrange(depth...)
            undoStack.append(gesture.base)
            gesture.depth = undoStack.count
            lastEdit = (gesture.key, Date())
        }
        let (base, date) = (gesture.base, document.modifiedAt)
        edit(gesture.key, since: base, continues: gesture.depth == undoStack.count) { film in
            film = base
            film.modifiedAt = date
            change(&film)
        }
        if gesture.depth == nil, lastEdit?.key == gesture.key { gesture.depth = undoStack.count }
        gesture.last = document
    }

    /// Said when the finger is off the screen, not over the picture that somebody is trimming by.
    private func showDragNote() {
        if let dragNote { say(dragNote, undoes: true) }
        dragNote = nil
    }

    /// Two-way binding into the document for controls.
    func binding<Value>(_ path: WritableKeyPath<ProjectDocument, Value>, key: String? = nil) -> Binding<Value> {
        let name = key ?? String(describing: path)
        return Binding(get: { self.document[keyPath: path] }, set: { value in self.edit(name) { $0[keyPath: path] = value } })
    }

    /// Added to what a tool reports about itself
    func report(_ text: String, undoes: Bool = true) { say([text, hiddenNote].compactMap { $0 }.joined(separator: "\n"), undoes: undoes) }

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
        let (tracks, new) = (structure ?? PreviewStructure(before), PreviewStructure(after))
        document = after
        document.modifiedAt = Date()
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
        if after.look.lutFileName != before.look.lutFileName { loadLUT() }
        structure = new
        if new != tracks { rebuildPreview() } else { refreshPreview() }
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
        guard after != document else { return }
        // "Cofnij" beside a note still takes back the same step.
        let isNoted = note?.change == document.modifiedAt
        commit(after, from: document)
        if isNoted { note?.change = document.modifiedAt }
    }

    /// Automatic sounds follow their events; an unchanged plan keeps its identifiers.
    private func syncAutoSFX(_ document: inout ProjectDocument) {
        let before = document.audioClips
        document.refreshAutoSFX(catalog: audioLibrary.catalog, known: audioLibrary.known)
        if document.audioClips.map(\.withoutID) == before.map(\.withoutID) { document.audioClips = before }
    }

    // MARK: Preview

    private func rebuildPreview() {
        preview.rebuild(heard, cut: cutFilm, lut: lut?.value) { [weak self] in self?.renderOptions ?? RenderOptions() }
        startMastering()
    }

    private func refreshPreview() { preview.refresh(heard, cut: cutFilm, lut: lut?.value, options: renderOptions) }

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
        // A pass for a setting that is not wanted any more would only take time and space.
        let wanted = CompositionBuilder.masteredFiles(document)
        Task { await AudioMasteringEngine.shared.keep(only: wanted) }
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
            for (url, kind) in pending where !Task.isCancelled {
                let (preset, settings) = voice.treatment(kind)
                do {
                    _ = try await AudioMasteringEngine.shared.master(url, preset: preset, settings: settings, isNeeded: false)
                    hasNewFiles = true
                } catch { if !(error is CancellationError), !Task.isCancelled { self?.noteUncleaned(url, error) } }
            }
            guard !Task.isCancelled, hasNewFiles, let self else { return }
            self.preview.rebuild(self.heard, cut: self.cutFilm, lut: self.lut?.value) { [weak self] in self?.renderOptions ?? RenderOptions() }
        }
    }

    /// Said once for every recording, not after every change of the film
    private func noteUncleaned(_ url: URL, _ error: any Error) {
        DiagnosticLog.shared.add("ERROR", "voice not mastered: \((error as NSError).domain) \((error as NSError).code)")
        // A recording that is gone has a message of its own.
        guard FileManager.default.fileExists(atPath: url.path), uncleaned.insert(url).inserted else { return }
        let name = url.lastPathComponent
        let item = document.media.values.first { $0.fileName == name || $0.externalAudio?.fileName == name }
        message = L.Errors.notCleaned(item?.title ?? document.audioClips.first { $0.asset.path.hasSuffix(name) }?.asset.title ?? name)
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
                if !isQuiet { say(L.Jobs.queued(job.title)) }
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
        var isCut = false
        edit { document in isCut = selection.map { document.split($0, at: time) } == true || document.split(at: time) != nil }
        // At a cut there is nothing to split, and without the timeline the new cut is not seen.
        if !isCut { say(L.Timeline.noSplit) } else if !showsTimeline { say(L.Timeline.splitDone, undoes: true) }
    }

    func deleteSelection() {
        if isPicking { deletePicked(); return }
        if deleteChosenWords() { return }
        guard let selection else { return }
        if selection == .captions {
            // The tapped phrase, never all captions at once.
            let time = preview.currentTime
            guard let cue = captionCues.first(where: { time >= $0.start - 0.01 && time < $0.end }) else { say(L.Captions.noneHere); return }
            let ids = Set(cue.words.map(\.id))
            edit { document in document.hideWords(ids, true) }
            say(L.Captions.phraseHidden, undoes: true)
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
        let old = document.markers.firstIndex { abs($0.time - time) < 0.1 }
        edit { document in
            if let old { document.markers.remove(at: old) } else { document.markers.append(TimelineMarker(time: time)) }
        }
        if !showsTimeline { say(old == nil ? L.Timeline.markerSet : L.Timeline.markerGone, undoes: true) }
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
        // A bed that was just heard under the film stays as it was heard, and the film goes on. An effect goes to the red line, wherever that is now.
        let tried = sound.lane.isBed && trial?.sound.id == sound.id && trial?.film == document.id ? trial : nil
        let place = tried?.place ?? place(for: sound, at: redLine)
        let loudness = tried == nil ? sound.loudness : tried?.sound.loudness
        trial = nil
        audioLibrary.stopPlayback()
        edit { $0.put(place) }
        selection = .audio(place.clip.id)
        if loudness == nil, sound.lane != .narration { settleVolume(of: place.clip) }
    }

    /// A file that was added before it had been measured gets its level afterwards, unless somebody has moved the slider.
    private func settleVolume(of clip: AudioClip) {
        let film = document.id
        Task {
            guard let loudness = await audioLibrary.measuredLoudness(of: clip.asset), document.id == film else { return }
            let change = BedLevel.volume(clip.lane, loudness: loudness) / BedLevel.volume(clip.lane, loudness: nil)
            amend { film in
                film.audioClips.update(clip.id) { if $0.volume == clip.volume { $0.volume = min(clip.volume * change, 1) } }
            }
        }
    }

    /// While an effect is tried the film only runs past the red line and comes back to it.
    private var redLine: Double {
        guard let trial, trial.isStarting || preview.isPlaying, let span = trial.span(film: preview.duration), span.contains(preview.currentTime) else { return preview.currentTime }
        return trial.moment
    }

    /// Where a new sound comes to lie, and the one that makes room for it
    private func place(for sound: LibrarySound, at now: Double) -> SoundPlace {
        var clip = AudioClip(lane: sound.lane, asset: sound.asset, volume: sound.volume)
        var replaced: UUID?
        switch sound.lane {
        case .sfx: clip = .effect(sound.asset, at: now, peak: sound.peak ?? 0, volume: sound.volume)
        case .ambient: (clip.loops, clip.fadeIn, clip.fadeOut) = (true, 1.2, 2)
        case .music: (clip.loops, clip.fadeIn, clip.fadeOut) = (true, 1, 2.5)
        case .narration: clip.start = now
        }
        if sound.lane.isBed {
            // Trying one song after another: the new one takes the place of the one that fills the film. Songs with an end follow each other.
            let others = document.audioClips.filter { $0.lane == sound.lane }
            if let old = others.first(where: { $0.duration == nil }) ?? others.first(where: { now >= $0.start && now < $0.start + ($0.duration ?? 0) }) {
                (clip.start, clip.duration, clip.fadeIn, clip.fadeOut) = (old.start, old.duration, old.fadeIn, old.fadeOut)
                (clip.isFromTemplate, clip.templatePlace) = (old.isFromTemplate, old.templatePlace)
                // As loud as the old one was, also when its file is louder.
                clip.volume = min(max(old.volume * clip.volume / BedLevel.volume(sound.lane, loudness: audioLibrary.sound(of: old.asset)?.loudness), 0), 1)
                replaced = old.id
            } else if let end = others.map({ $0.start + ($0.duration ?? 0) }).max(), end < edl.duration - 1 { clip.start = end }
        }
        return SoundPlace(clip: clip, replaced: replaced)
    }

    // MARK: Listening

    /// Alone, instead of the film
    func listen(to sound: LibrarySound) {
        guard recorder == nil else { return }
        endTrial()
        preview.pause()
        audioLibrary.togglePlayback(sound) { [preview] in !preview.isPlaying }
    }

    /// The film with this sound in it is being heard, or will be in a moment.
    func isTrying(_ sound: LibrarySound) -> Bool {
        guard let trial, trial.sound.id == sound.id else { return false }
        return trial.isStarting || preview.isPlaying
    }

    /// The film with this sound under the voice, exactly as it would be after adding it: a bed from the red line on, an effect with the seconds around it.
    /// The film itself stays as it is.
    func tryUnderVoice(_ sound: LibrarySound) {
        guard recorder == nil, !document.clips.isEmpty else { return }
        let isEffect = sound.lane == .sfx
        if isTrying(sound), !isEffect { endTrial(); return }
        audioLibrary.stopPlayback()
        // A film that runs goes on with the next song.
        let goesOn = preview.isPlaying && !isEffect && trial?.sound.lane != .sfx
        let now = redLine
        var place = place(for: sound, at: now)
        let old = trial?.film == document.id ? trial?.place : nil
        // The same again needs no new tracks.
        if let old { place.clip.id = old.clip.id }
        let isThere = place == old && !preview.isBuilding
        place.clip.id = isThere ? place.clip.id : UUID()
        trial = SoundTrial(film: document.id, sound: sound, place: place, moment: now, isStarting: !goesOn)
        if !goesOn { preview.pause() }
        if !isThere { rebuildPreview() }
        guard !goesOn else { return }
        let id = place.clip.id
        if isThere { playTrial(id); return }
        Task {
            while preview.isBuilding, trial?.place.clip.id == id { try? await Task.sleep(for: .milliseconds(50)) }
            playTrial(id)
        }
    }

    /// Always at the speed of the film: a song is judged as it will sound.
    private func playTrial(_ id: UUID) {
        guard let trial, trial.place.clip.id == id else { return }
        self.trial?.isStarting = false
        if let span = trial.span(film: preview.duration) {
            preview.play(from: span.start, to: span.end, asFilmed: true, returningTo: trial.moment)
        } else {
            preview.play(from: trial.moment, to: preview.duration, asFilmed: true)
        }
    }

    func stopListening() {
        audioLibrary.stopPlayback()
        endTrial()
    }

    private func endTrial() {
        guard let trial else { return }
        let place = trial.film == document.id ? redLine : preview.currentTime
        self.trial = nil
        preview.pause()
        rebuildPreview()
        if abs(place - preview.currentTime) > 0.01 { preview.showAfterBuild(place) }
    }

    /// What the preview plays: the film, and a sound that is only being tried
    private var heard: ProjectDocument {
        var film = document
        if let trial, trial.film == document.id { film.put(trial.place) }
        // What is being written on lies on the glass, not in the film.
        if let ink, ink.film == document.id, let id = ink.clip { film.overlays.update(id) { $0.transform = TransformTrack(base: FrameTransform(opacity: 0)) } }
        return film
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
            say(L.Presets.saved(name))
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
        return document.clips.compactMap { seen.insert($0.mediaID).inserted ? document.media[$0.mediaID]?.playable : nil }.filter { $0.hasAudio || $0.externalAudio != nil }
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
            say(L.Jobs.captionsWait)
            afterImport(always: { self.captionsWaitFor = nil }) { self.transcribe(again: again, all: all, waits: true, only: nil) }
            return
        }
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        let missing = narration != nil ? [] : speechSources.filter { all || $0.transcript.isEmpty && $0.hasNoSpeech != true }.filter { !$0.isMissing }
        let comments = document.audioClips.filter { narration == nil ? $0.lane == .narration && (all || $0.transcript == nil) : $0.id == narration }
        if missing.isEmpty, comments.isEmpty, !again, !speechSources.isEmpty { asksForNewTranscript = true; return }
        let isNew = !missing.isEmpty || !comments.isEmpty
        let items = isNew ? missing : [transcriptItem].compactMap { $0?.playable }.filter { ($0.hasAudio || $0.externalAudio != nil) && !$0.isMissing }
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
            say(L.Transcript.usedTwice, undoes: true)
        }
    }

    func cutFillers() {
        guard let item = transcriptItem else { return }
        let ids = FillerDetector.matches(in: item.transcript, fillers: document.fillerWords)
        setWordsCut(true, ids, in: item.id, keepsSilence: true)
        report(L.Transcript.fillersCut(ids.count), undoes: !ids.isEmpty)
    }

    /// Finds pauses in every clip on the main track and shortens those over the limit.
    func applyPauses(isPartOfStyle: Bool = false) {
        if importTask != nil, !isPartOfStyle { 
            say(L.Jobs.pausesWait)
            guard !pausesWait else { return }
            pausesWait = true
            afterImport(always: { self.pausesWait = false }) { self.applyPauses() }
            return
        }
        guard !speechSources.isEmpty else { return }
        let settings = document.pauses
        run(L.Jobs.pauses, waits: true) { _ in
            let speech = try await self.speechOfShots()
            if speech.isEmpty, !isPartOfStyle { self.message = L.Audio.nobodySpeaks }
            let cuts = self.document.pauseCuts(speech: speech, settings: settings)
            if isPartOfStyle { self.lastEdit = ("pauses", Date()) }
            self.edit("pauses") { document in
                document.editTimeline { document in
                    for (id, spans) in cuts { document.media[id]?.pauseCuts = spans }
                }
            }
            if !isPartOfStyle, !speech.isEmpty {
                let count = self.document.effect(of: cuts).count
                self.report(count == 0 ? L.Transcript.noPauses : L.Transcript.pausesCut(count), undoes: count > 0)
            }
        }
    }

    /// When somebody speaks in the recordings of the film. The gaps between two blows of a hammer are not pauses.
    func speechOfShots() async throws -> [UUID: [TimeSpan]] {
        await listen(for: unheardMedia)
        var speech: [UUID: [TimeSpan]] = [:]
        for item in speechSources where item.isVoice && !item.isMissing {
            speech[item.id] = try await AudioAnalyzer.shared.speech(in: TranscriptEngine.audioSource(of: item).url).map { item.cameraSpan(of: $0) }
        }
        return speech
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
            if found.isEmpty { self.message = L.Motion.noSubject } else { self.say(L.Motion.reframed, undoes: true) }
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
            if items.count > 1 { self.say(L.Audio.syncedSeveral(links.count, items.count), undoes: true) } else if let link = links.values.first {
                let covered = link.covered
                let length = self.document.media[links.keys.first ?? UUID()]?.duration ?? 0
                let isPart = covered.start > 0.5 || covered.end < length - 0.5
                self.say(isPart ? L.Audio.syncedPart(TimeFormat.ruler(covered.start), TimeFormat.ruler(min(covered.end, length))) : L.Audio.synced(link.offset, Int(link.confidence * 100)), undoes: true)
            }
        }
    }

    /// How loud the export will be, known before it is made.
    func measureLoudness() {
        let film = document
        run(L.Jobs.loudness) { _ in
            let result = try await VideoExporter.loudness(of: CompositionBuilder.build(film, requiresMastering: true))
            guard let loudness = result.loudness else { throw KadrError.noAudioTrack }
            if result.peak > 1.12 { self.message = L.Export.loudness(loudness) + "\n" + L.Audio.tooLoud(20 * log10(result.peak) + 1) } else { self.say(L.Export.loudness(loudness) + "\n" + L.Audio.peaksFine) }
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
                                            sourceDuration: envelope.duration, loops: clip.loops, loopStart: clip.loopStart, seam: await AudioAnalyzer.shared.seam(of: url))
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
            if !isQuiet || reports { self.report(note, undoes: !found.isEmpty) }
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
            if let problem = try await self.export([self.document], settings, report).first?.problem { throw problem }
        }
    }

    /// Several films one after another, for example all reels of one recording.
    func exportProjects(_ ids: [UUID], _ settings: ExportSettings) {
        guard importJob == nil else { message = L.Jobs.importFirst; return }
        preview.pause()
        save()
        let films = ids.compactMap(store.load)
        guard !films.isEmpty else { return }
        run(L.Jobs.exporting) { report in
            let problems = try await self.export(films, settings, report).map { "\(films[$0.film].name): \($0.problem.localizedDescription)" }
            if !problems.isEmpty { self.message = L.Export.someFailed(problems.count, films.count, problems.joined(separator: "\n")) }
        }
    }

    /// Starts the interrupted film again after the return to the app, and goes on with the others.
    private func export(_ films: [ProjectDocument], _ settings: ExportSettings, _ report: @escaping @Sendable (Double?, String) -> Void) async throws -> [(film: Int, problem: any Error)] {
        exportFiles = films.reduce(into: []) { $0.formUnion($1.usedFileNames) }
        defer { (exportsLeft, exportFiles) = (nil, []) }
        var isAgain = false
        return try await ExportSeries.run(films.count) { index in
            self.exportsLeft = WaitingExport(films: films[index...].map(\.id), settings: settings)
            let (count, share) = (Double(films.count), Double(index) / Double(films.count))
            let detail = [films.count > 1 ? "\(index + 1)/\(films.count) \(films[index].name)" : nil, isAgain ? L.Export.again : nil].compactMap { $0 }.joined(separator: " · ")
            _ = try await self.export(films[index], settings) { report(share + $0 / count, detail) }
            isAgain = false
        } comeBack: {
            isAgain = true
            DiagnosticLog.shared.add("EXPORT", "interrupted, waits for the return")
            report(nil, L.Errors.interrupted)
            while UIApplication.shared.applicationState != .active { try await Task.sleep(for: .milliseconds(300)) }
        }
    }

    private struct WaitingExport: Codable {
        static let key = "exports.waiting"
        var films: [UUID]
        var settings: ExportSettings
    }

    /// iPadOS may close an app that is away. What it was exporting then starts with the next start, once.
    private func continueExports() {
        guard let data = UserDefaults.standard.data(forKey: WaitingExport.key) else { return }
        UserDefaults.standard.removeObject(forKey: WaitingExport.key)
        guard let waiting = try? JSONDecoder().decode(WaitingExport.self, from: data) else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, self.job == nil else { return }
            self.exportProjects(waiting.films, waiting.settings)
            if self.job != nil { self.message = L.Export.goesOn }
        }
    }

    /// The app goes to the background, from where it may never come back: everything is put on the disk.
    func leave() {
        leavings += 1
        ink?.keepDraft()
        interruptRecording()
        save()
        saveUndo()
        reloadProjects()
        Self.startWorked()
        isAway = true
        keepExportsLeft()
    }

    /// An export that ends while the app is away leaves no note, so the next start does not make the same film again.
    private func keepExportsLeft() {
        if let exportsLeft { UserDefaults.standard.set(try? JSONEncoder().encode(exportsLeft), forKey: WaitingExport.key) } else { UserDefaults.standard.removeObject(forKey: WaitingExport.key) }
    }

    func comeBack() {
        isAway = false
        UserDefaults.standard.removeObject(forKey: WaitingExport.key)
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
        let before = leavings
        // Every try gets its own time after leaving the screen.
        let background = BackgroundTime()
        defer { background.end() }
        do {
            loudness = try await makeFilm(document, lut, settings, partial, progress)
        } catch {
            // The failure often arrives only after the return. What Kadr itself has found, like a missing file, stays true.
            let isOwn = switch error as? KadrError { case nil, .exportFailed: false; default: true }
            if !isOwn, !(error is CancellationError), !Task.isCancelled, leavings != before || UIApplication.shared.applicationState != .active { throw KadrError.interrupted }
            throw error
        }
        // The name may be taken all the same, for example by one that differs only in capital letters: a finished film is never lost to that.
        var url = AppFolders.free(name, type, in: AppFolders.exports)
        for number in 2... {
            do { try FileManager.default.moveItem(at: partial, to: url) } catch CocoaError.fileWriteFileExists where number < 100 {
                url = AppFolders.free("\(name)-\(number)", type, in: AppFolders.exports)
                continue
            }
            break
        }
        Guide.mark([.export])
        add(finished: url, loudness: loudness)
        if settings.savesToPhotos == true, let file = finished.first { await storeInPhotos(file.id) }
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
        switch fileExtension {
        case "srt": store(SubtitleExporter.export(document.captionCues(using: edl), format: .srt), as: fileExtension)
        case "vtt": store(SubtitleExporter.export(document.captionCues(using: edl), format: .vtt), as: fileExtension)
        default:
            // Sounds of the library live inside of the app: copies next to the recordings go along.
            for clip in document.audioClips {
                guard let source = AudioLibraryManager.url(for: clip.asset) else { continue }
                let target = AppFolders.media.appendingPathComponent(clip.asset.exportName)
                if !FileManager.default.fileExists(atPath: target.path) { try? FileManager.default.copyItem(at: source, to: target) }
            }
            let original = document
            Task {
                let film = await Self.withDrawnCharts(original)
                // Songs go round at the same bars as in the app.
                var seams: [String: LoopSeam] = [:]
                for clip in film.audioClips where clip.lane == .music && clip.loops {
                    if let url = AudioLibraryManager.url(for: clip.asset) { seams[clip.asset.exportName] = await AudioAnalyzer.shared.seam(of: url) }
                }
                store(FCPXMLExporter.export(film, soundLength: { name in
                    (try? AVAudioFile(forReading: AppFolders.media.appendingPathComponent(name))).map { Double($0.length) / $0.fileFormat.sampleRate }
                }, seam: { seams[$0] }) { URL(fileURLWithPath: "/Kadr/Media").appendingPathComponent($0) }, as: fileExtension)
            }
        }
    }

    /// Other programs get every chart as a picture with its real values instead of the example of the pack.
    private static func withDrawnCharts(_ film: ProjectDocument) async -> ProjectDocument {
        var film = film
        for index in film.overlays.indices where film.overlays[index].chart != nil {
            let clip = film.overlays[index]
            guard var item = film.media[clip.mediaID], let live = clip.live, item.width > 0, item.height > 0 else { continue }
            let scale = 1600 / max(item.width, item.height)
            let (width, height) = (Int((item.width * scale).rounded()), Int((item.height * scale).rounded()))
            let url = AppFolders.media.appendingPathComponent("chart-\(clip.id.uuidString.lowercased()).png")
            let isDrawn = await Task.detached(priority: .userInitiated) {
                guard let picture = live.image(live.rest, width: width, height: height) else { return false }
                return (try? FilmSampler.write(picture, to: url)) != nil
            }.value
            guard isDrawn else { continue }
            (item.id, item.fileName, item.width, item.height) = (UUID(), url.lastPathComponent, Double(width), Double(height))
            film.media[item.id] = item
            film.overlays[index].mediaID = item.id
        }
        return film
    }

    private func store(_ text: String, as fileExtension: String) {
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

    /// A second after the hand rests, and every few seconds while it does not.
    func scheduleSave() {
        let since = unsavedSince ?? Date()
        unsavedSince = since
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, min(1, 5 - Date().timeIntervalSince(since)))))
            if !Task.isCancelled { self?.saveSoon() }
        }
    }

    /// Written beside the work. Whoever needs to know that the film is on disk calls `save`.
    func saveSoon() {
        unsavedSince = nil
        let (id, memory) = (document.id, textMemory)
        store.save(document, prepare: { Self.markOpenTexts(in: &$0, memory) }) { error in
            Task { @MainActor [weak self] in self?.noteSave(of: id, error, isAutomatic: true) }
        }
    }

    /// Waits until the film is on disk.
    /// - Returns: `false` when it is not; then it has to stay open
    @discardableResult
    func save() -> Bool {
        saveTask?.cancel()
        unsavedSince = nil
        let memory = textMemory
        let error = store.saveAndWait(document) { Self.markOpenTexts(in: &$0, memory) }
        noteSave(of: document.id, error, isAutomatic: false)
        return error == nil
    }

    private func noteSave(of id: UUID, _ error: (any Error)?, isAutomatic: Bool) {
        if let error = error as NSError? { DiagnosticLog.shared.add("ERROR", "film not saved: \(error.domain) \(error.code)") }
        let isSaved = error == nil
        // Another film may be open by now.
        guard id == document.id else { return }
        if isSaved { UserDefaults.standard.set(id.uuidString, forKey: "project.last") }
        // Every edit saves the film; the same sentence after each of them would only be in the way.
        if !isSaved, !isAutomatic || !saveFailed { message = L.Errors.notSaved }
        saveFailed = !isSaved
    }

    /// The last steps back, for tomorrow
    private func saveUndo() {
        // Those of earlier days are not here yet, so the file is still the best there is.
        guard undoLoad == nil || !undoStack.isEmpty else { return }
        let background = BackgroundTime()
        store.saveSteps(Array(undoStack.suffix(10)), of: document) { Task { @MainActor in background.end() } }
    }

    /// Every step is a whole film, so they come after the first picture. They lie below everything that was done meanwhile.
    private func loadUndo(of film: ProjectDocument) {
        undoLoad?.cancel()
        undoLoad = Task { [weak self] in
            guard let saved = await self?.store.steps(of: film) else { return }
            // A gesture counts the steps from its beginning.
            while self?.isDragging == true { try? await Task.sleep(for: .milliseconds(200)) }
            guard !Task.isCancelled, let self else { return }
            self.undoLoad = nil
            self.undoStack = Array((saved + self.undoStack).suffix(80))
            self.canUndo = !self.undoStack.isEmpty
        }
    }

    func reloadProjects() {
        listTask?.cancel()
        listTask = Task { [weak self] in
            guard let list = await self?.store.all(), !Task.isCancelled, let self else { return }
            (self.projectList, self.damagedProjects) = (list.films, list.damaged)
        }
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
        guard let saved = store.load(id) else { message = L.Project.cannotOpen; return }
        open(saved)
    }

    /// A second version to try something out; the recordings are shared.
    func duplicateProject(_ id: UUID) {
        if isBusy() { return }
        guard save() else { return }
        guard var copy = store.load(id) else { message = L.Project.cannotOpen; return }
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
                item.source = item.source ?? new.source
                document.media[id] = item
            }
            self.rebuildPreview()
        }
    }

    /// Another copy of a lost recorder sound. It keeps its place against the picture.
    func relinkSound(of id: UUID, to url: URL) {
        guard let old = document.media[id]?.externalAudio?.fileName else { return }
        run(L.Jobs.importing, waits: true) { _ in
            let file = try AppFolders.importFile(url, to: AppFolders.media)
            guard let length = (try? await AudioAnalyzer.shared.envelope(of: file))?.duration, length > 0 else {
                try? FileManager.default.removeItem(at: file)
                throw KadrError.noAudioTrack
            }
            self.edit { $0.replaceSound(old, with: file.lastPathComponent, duration: length) }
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
        (narrationTextID, textSelection) = (nil, [])
        (usedTemplate, templateSource, templateSpeech) = (nil, nil, [:])
        preview.player.isMuted = false
        preview.pause()
        saveUndo()
        (undoStack, redoStack, canUndo, canRedo) = ([], [], false, false)
        loadUndo(of: project)
        selection = nil
        endPicking()
        keepDailyCopy(of: project)
        transcriptMediaID = nil
        transcriptProblem = nil
        // Unfinished writing waits in its film.
        let leftInk = leaveInk()
        document = project
        rememberTexts()
        findTemplate()
        DiagnosticLog.shared.add("OPEN", ScanReport.describe(project))
        loadLUT()
        preview.seek(to: 0)
        rebuildPreview()
        if let missing = project.missingMedia.first { message = KadrError.missingFile(missing.title).localizedDescription }
        saveSoon()
        reloadProjects()
        if leftInk { say(L.Ink.waits) }
        resumeInk()
    }

    /// Removes a project and the media no other project uses.
    func deleteProject(_ id: UUID) {
        if id == document.id, isBusy() { return }
        // The open film may know recordings that its file does not have yet.
        let files = (id == document.id ? document : store.load(id))?.usedFileNames ?? []
        if id == document.id {
            undoLoad?.cancel()
            (undoLoad, undoStack) = (nil, [])
            leaveInk()
            var fresh = ProjectDocument.fresh(name: L.Project.untitled)
            fresh.apply(.igMinimal, catalog: audioLibrary.catalog)
            open(fresh)
        }
        store.delete(id)
        UserDefaults.standard.removeObject(forKey: InkSession.draftKey(id))
        reloadProjects()
        clean { store in store.filesInUse().map { files.subtracting($0) } } finish: { self.remove($0.subtracting(self.openFiles)) }
    }

    // MARK: Storage

    /// Reading every film, copy and step takes a while, so it happens beside the work. If anything was saved meanwhile, it is read again:
    /// what is deleted was in use nowhere at the moment of deleting.
    /// - Parameter find: names that may go, or `nil` when nobody can tell
    private func clean(_ find: @escaping @Sendable (ProjectStore) -> Set<String>?, finish: @escaping @MainActor (Set<String>) -> Void) {
        let (earlier, store) = (cleaning, store)
        cleanings += 1
        cleaning = Task {
            await earlier?.value
            for _ in 0..<10 {
                let revision = store.revision
                guard let names = await Task.detached(priority: .userInitiated, operation: { find(store) }).value else { break }
                guard store.revision == revision else { continue }
                finish(names)
                break
            }
            cleanings -= 1
        }
    }

    /// Recordings of a running export, and everything that written projects for other programs point to
    private func filesOutside() -> Set<String> { exportFiles.union(Self.filesOfProjects()) }

    private nonisolated static func filesOfProjects() -> Set<String> {
        exportedFiles().filter { $0.pathExtension == "fcpxml" }.reduce(into: []) { names, file in
            if let text = try? String(contentsOf: file, encoding: .utf8) { names.formUnion(FCPXMLExporter.files(in: text)) }
        }
    }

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

    /// Recordings that the open film, its steps back and the clipboard need, whether that is on disk already or not
    private var openFiles: Set<String> {
        var used = Set((clipboard?.media ?? []).map(\.fileName)).union(document.usedFileNames)
        for step in undoStack + redoStack { used.formUnion(step.usedFileNames) }
        return used
    }

    /// Bytes that could be freed
    struct StorageUse: Sendable, Equatable {
        /// Recordings that no film uses any more, for example after an undone import. `nil` = nobody can tell now
        var unused: Int?
        /// Recordings that only the copies of earlier days still need
        var versions = 0
        /// What only "Cofnij" still needs, in any film
        var undo = 0
        var exports = 0
        /// Cleaned voices and stretched sounds; they are made again when a film needs them
        var voices = 0
    }

    /// Looks through all films and their copies, which takes a moment the first time.
    func storageUse() async -> StorageUse {
        saveSoon()
        let (store, open, film, isWorking, exported) = (store, openFiles, document.usedFileNames, isWorking, exportFiles)
        return await Task.detached(priority: .userInitiated) {
            var use = StorageUse(exports: Self.size(of: Self.exportedFiles()), voices: Self.size(of: Self.preparedVoices()))
            guard let all = store.filesInUse(), let withoutVersions = store.filesInUse(withVersions: false), let withoutSteps = store.filesInUse(withSteps: false) else { return use }
            let outside = Self.filesOfProjects().union(exported)
            use.versions = store.size(of: all.subtracting(withoutVersions).subtracting(open).subtracting(outside))
            use.undo = store.size(of: all.union(open).subtracting(withoutSteps).subtracting(film).subtracting(outside))
            if !isWorking { use.unused = Self.size(of: Self.recordings(without: all.union(open).union(outside))) }
            return use
        }.value
    }

    private nonisolated static func recordings(without used: Set<String>) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: AppFolders.media, includingPropertiesForKeys: [.fileSizeKey])) ?? []).filter { !used.contains($0.lastPathComponent) }
    }

    private nonisolated static func preparedVoices() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: AppFolders.audioCache, includingPropertiesForKeys: [.fileSizeKey])) ?? []).filter { $0.pathExtension == "caf" }
    }

    /// Everything that is in use is worked out at the moment of deleting, never taken from what a list has shown.
    func deleteUnusedFiles() {
        guard !isWorking, save() else { return }
        clean { store in store.filesInUse().map { Set(Self.recordings(without: $0).map(\.lastPathComponent)) } } finish: { names in
            // An import that began meanwhile has a file that no film knows yet.
            if !self.isWorking { self.remove(names.subtracting(self.openFiles)) }
        }
    }

    private func remove(_ names: Set<String>) {
        guard !names.isEmpty else { return }
        for name in names.subtracting(filesOutside()) { try? FileManager.default.removeItem(at: AppFolders.media.appendingPathComponent(name)) }
    }

    func deleteVoices() {
        guard !isWorking else { return }
        masteringTask?.cancel()
        for file in Self.preparedVoices() { try? FileManager.default.removeItem(at: file) }
        rebuildPreview()
    }

    nonisolated static func size(of files: [URL]) -> Int { files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) } }

    nonisolated static func exportedFiles() -> [URL] { (try? FileManager.default.contentsOfDirectory(at: AppFolders.exports, includingPropertiesForKeys: [.fileSizeKey])) ?? [] }

    func deleteExports() {
        guard job == nil else { return }
        for file in Self.exportedFiles() { try? FileManager.default.removeItem(at: file) }
        finished = []
    }

    /// Deletes the copies of earlier days and what only they needed.
    func deleteVersions() {
        guard !isWorking else { return }
        clean { store in
            guard let all = store.filesInUse(), let used = store.filesInUse(withVersions: false) else { return nil }
            return all.subtracting(used)
        } finish: { names in
            guard !self.isWorking else { return }
            self.store.deleteVersions()
            self.remove(names.subtracting(self.openFiles))
        }
    }

    /// The steps back of all films, and what only they needed
    func forgetUndo() {
        guard !isWorking, save() else { return }
        let steps = openFiles
        clean { store in
            guard let all = store.filesInUse(), let used = store.filesInUse(withSteps: false) else { return nil }
            return all.union(steps).subtracting(used)
        } finish: { names in
            guard !self.isWorking else { return }
            self.undoLoad?.cancel()
            (self.undoLoad, self.undoStack, self.redoStack, self.canUndo, self.canRedo) = (nil, [], [], false, false)
            self.store.deleteSteps()
            self.remove(names.subtracting(self.openFiles))
        }
    }

    /// A film whose file cannot be read. Its older copies go too.
    func deleteDamaged(_ id: UUID) {
        store.delete(id)
        reloadProjects()
    }

    /// Takes a recording that is on no track out of the project.
    func removeMedia(_ id: UUID) { edit { document in if !document.isPlaced(id) { document.media[id] = nil } } }

    // MARK: Versions

    /// The film as it was when it was opened for the first time that day
    private func keepDailyCopy(of project: ProjectDocument) {
        guard !project.clips.isEmpty, lastCopy?.id != project.id || !Calendar.current.isDateInToday(lastCopy?.day ?? .distantPast) else { return }
        lastCopy = (project.id, Date())
        store.keepCopy(of: project)
    }

    /// Opens an older version as a film of its own, so the current one stays.
    func openVersion(_ file: URL) {
        if isBusy() { return }
        guard save() else { return }
        guard var old = store.read(file) else { message = L.Project.cannotOpen; return }
        old.id = UUID()
        old.name = "\(old.name) (\(file.deletingPathExtension().lastPathComponent))"
        old.modifiedAt = Date()
        open(old)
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

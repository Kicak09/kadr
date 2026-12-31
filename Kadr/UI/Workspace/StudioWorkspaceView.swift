import PhotosUI
import SwiftUI

struct StudioWorkspaceView: View {
    @Environment(AppState.self) private var state
    /// Height of the keyboard on the screen. A hardware keyboard only shows a thin bar.
    @State private var keyboard: CGFloat = 0

    var body: some View {
        @Bindable var state = state
        GeometryReader { proxy in
            let size = proxy.size
            // The keyboard takes the room of the timeline, or that of the picture while something is written below it.
            let isTyping = keyboard > 200 && state.sheet == nil
            // Upright there is room below the timeline for both panels.
            let isUpright = size.height > size.width * 1.1
            if isUpright { upright(size, isTyping) } else { wide(size, isTyping) }
        }
        .ignoresSafeArea(.keyboard)
        .modifier(KeyboardReader(height: $keyboard))
        .background(StudioTheme.background.ignoresSafeArea())
        .foregroundStyle(StudioTheme.text)
        .background { if let ink = state.ink { InkShortcuts(session: ink) } else { KeyboardShortcuts() } }
        .overlay(alignment: .top) {
            VStack(spacing: 8) { JobCapsule(); RecordingCapsule(); FinishedExportCapsule(); NoteCapsule() }.padding(.top, 56)
        }
        .sheet(item: $state.sheet) { sheet in
            Group {
                switch sheet {
                case .autoLook: AutoLookSheet()
                case .transcriptImport: TranscriptImportSheet()
                case .takes: TakesSheet()
                case .export: ExportSheet()
                case .settings: SettingsSheet()
                case .crop: CropSheet()
                case .scan: ScanSheet()
                case .templateTexts: TemplateTextsSheet()
                case .licences: LicencesSheet()
                }
            }
            .preferredColorScheme(.dark)
        }
        .alert(state.message ?? "", isPresented: Binding(get: { state.message != nil && state.sheet == nil }, set: { if !$0 { state.message = nil } })) {
            Button(L.Common.done) { state.message = nil }
            if state.message == L.Audio.noMicrophone || state.message == L.Export.photosDenied { OpenSettingsButton() }
        }
        .confirmationDialog(state.document.hasWords ? L.Transcript.againTitle : L.Transcript.noSpeechTitle, isPresented: $state.asksForNewTranscript, titleVisibility: .visible) {
            Button(L.Transcript.againAll, role: .destructive) { state.transcribe(again: true, all: true) }
            if state.speechSources.count > 1, let item = state.transcriptItem { Button(L.Transcript.againOne(item.title), role: .destructive) { state.transcribe(again: true) } }
        } message: { if state.document.hasWords { Text(L.Transcript.againText) } }
        .background {
            Color.clear.confirmationDialog(L.Transcript.againNarration, isPresented: Binding(get: { state.asksAboutNarration != nil }, set: { if !$0 { state.asksAboutNarration = nil } }), titleVisibility: .visible) {
                if let id = state.asksAboutNarration { Button(L.Transcript.againNarrationYes, role: .destructive) { state.captionNarration(id, again: true) } }
            }
        }
    }

    private var layout: DeskLayout { state.layout }
    /// The words and the timeline have heights of their own.
    private var bottomPath: WritableKeyPath<DeskLayout, Double?> { state.bottomMode == .transcript ? \.words : \.timeline }

    /// Library, picture and settings side by side, and the timeline below them
    private func wide(_ size: CGSize, _ isTyping: Bool) -> some View {
        let isWide = size.width >= 1000
        // A tall film leaves room beside it: the panels take it.
        let usual = PanelWidths.fitting(width: size.width, height: size.height, ratio: state.document.aspect.ratio, hasLibrary: isWide)
        var layout = layout
        // The one panel of a narrow window
        if !isWide, state.showsBrowser { layout.hidden.remove(.settings) }
        let panels = layout.widths(size.width, usual: usual, hasLibrary: isWide)
        let hasLibrary = isWide && !state.isPreviewLarge
        let isTall = hasLibrary && layout.isTall && layout.shows(.library)
        let bar = TransportBar.plan(isTall ? size.width - panels.left - 1 : size.width, state)
        // Before the first recording there is nothing to set.
        let isEmpty = state.document.clips.isEmpty
        let hasRight = !state.isPreviewLarge && (!isEmpty || (!isWide && state.showsBrowser))
        let hasBottom = !state.isPreviewLarge && (!isEmpty || state.showsTimeline)
        let bottom = bottomHeight(size, isTyping, bars: 48 + bar.height)
        return VStack(spacing: 0) {
            if state.ink == nil { TopBar(isWide: isWide) }
            HStack(spacing: 0) {
                if isTall { library(panels.left) }
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        if hasLibrary, !isTall { library(panels.left) }
                        PreviewArea()
                            .overlay(alignment: .leading) {
                                if hasLibrary { PanelBorder(part: .library, path: \.library, size: panels.left, least: DeskLayout.least.library, edge: .leading).offset(x: -6) }
                            }
                            .overlay(alignment: .trailing) {
                                if hasRight { PanelBorder(part: .settings, path: \.settings, size: panels.right, least: DeskLayout.least.settings, edge: .trailing).offset(x: 6) }
                            }
                            .overlay(alignment: .bottom) { if hasBottom, !isTyping { bottomBorder(bottom) } }
                            .zIndex(1)
                        if hasRight {
                            StudioTheme.separator.frame(width: 1)
                            Group {
                                if !layout.shows(.settings) { PanelStrip(part: .settings, edge: .trailing) } else if isWide || !state.showsBrowser { InspectorPanelView() } else { BrowserPanelView().environment(\.panelWidth, panels.right) }
                            }
                            .frame(width: panels.right)
                        }
                    }
                    .animation(StudioTheme.spring, value: state.document.aspect)
                    .zIndex(1)
                    if let ink = state.ink { InkBar(session: ink) } else { TransportBar(plan: bar) }
                    if hasBottom { bottomPanel(bottom) }
                }
            }
        }
        .padding(.bottom, isTyping ? keyboard : 0)
    }

    @ViewBuilder private func library(_ width: Double) -> some View {
        Group {
            if layout.shows(.library) { BrowserPanelView().environment(\.panelWidth, width) } else { PanelStrip(part: .library, edge: .leading) }
        }
        .frame(width: width)
        StudioTheme.separator.frame(width: 1)
    }

    @ViewBuilder private func bottomPanel(_ height: Double) -> some View {
        if layout.shows(.timeline) { BottomPanel().frame(height: height).clipped() } else { PanelStrip(part: .timeline, edge: .bottom).frame(height: height).clipped() }
    }

    /// Lies in the empty edge around the picture, so it takes nothing from it.
    /// It stays when the panel goes away: the finger that took it there may come back.
    private func bottomBorder(_ height: Double, path: WritableKeyPath<DeskLayout, Double?>? = nil) -> some View {
        PanelBorder(part: .timeline, path: path ?? bottomPath, size: height, least: DeskLayout.least.timeline, edge: .bottom).frame(height: DeskLayout.grip)
    }

    private func bottomHeight(_ size: CGSize, _ isTyping: Bool, bars: Double) -> Double {
        if isTyping { return state.writesBelow ? max(160, size.height - keyboard - 108) : 0 }
        return layout.height(size.height, own: layout[keyPath: bottomPath], usual: state.bottomMode == .transcript ? max(size.height * 0.5, 300) : PanelWidths.timelineHeight(size.height), bars: bars)
    }

    /// Picture, timeline, and below them both panels side by side
    private func upright(_ size: CGSize, _ isTyping: Bool) -> some View {
        let plan = TransportBar.plan(size.width, state)
        let path: WritableKeyPath<DeskLayout, Double?> = state.bottomMode == .transcript ? \.uprightWords : \.uprightTimeline
        let isEmpty = state.document.clips.isEmpty
        let hasBottom = !isEmpty || state.showsTimeline
        let usual = size.height * (state.bottomMode == .transcript ? 0.32 : 0.25)
        let panels = layout.panels(size.height, bars: 48 + plan.height + DeskLayout.grip + (hasBottom ? layout.shows(.timeline) ? DeskLayout.least.timeline : DeskLayout.strip : 0))
        let bottom = isTyping && !state.writesBelow ? 0 : layout.height(size.height, own: layout[keyPath: path], usual: usual, bars: 48 + plan.height + DeskLayout.grip + panels)
        let hasPanels = layout.shows(.library) || layout.shows(.settings)
        let share = min(max(layout.share ?? 0.5, 0.25), 0.75)
        let left = isEmpty ? size.width : !layout.shows(.library) ? DeskLayout.strip : !layout.shows(.settings) ? size.width - DeskLayout.strip - 1 : (size.width * share).rounded()
        return VStack(spacing: 0) {
            if state.ink == nil { TopBar(isWide: false, isUpright: true) }
            PreviewArea()
                .overlay(alignment: .bottom) { if !state.isPreviewLarge, hasBottom, !isTyping { bottomBorder(bottom, path: path) } }
            if let ink = state.ink { InkBar(session: ink) } else { TransportBar(plan: plan) }
            if !state.isPreviewLarge {
                if hasBottom { bottomPanel(bottom) }
                if hasPanels, !isTyping {
                    PanelBorder(part: .library, path: \.uprightPanels, size: panels, least: 140, edge: .bottom, hides: false)
                        .frame(height: DeskLayout.grip).background(StudioTheme.bar)
                } else { StudioTheme.separator.frame(height: 1) }
                HStack(spacing: 0) {
                    if !hasPanels {
                        PanelStrip(part: .library, edge: .bottom)
                        PanelStrip(part: .settings, edge: .bottom)
                    } else {
                        Group {
                            if layout.shows(.library) { BrowserPanelView().environment(\.panelWidth, left) } else { PanelStrip(part: .library, edge: .leading) }
                        }
                        .frame(width: left)
                        if !isEmpty {
                            StudioTheme.separator.frame(width: 1)
                                .overlay { if layout.shows(.settings) { PanelBorder(part: .library, path: \.share, size: left, least: size.width * 0.25, edge: .leading, whole: size.width).frame(width: 20) } }
                                .zIndex(1)
                            if layout.shows(.settings) { InspectorPanelView() } else { PanelStrip(part: .settings, edge: .trailing) }
                        }
                    }
                }
                .frame(height: isTyping && state.writesBelow ? 0 : panels).clipped()
            }
        }
        .padding(.bottom, isTyping ? keyboard : 0)
    }
}

/// The picture, or the empty state.
private struct PreviewArea: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            if state.document.clips.isEmpty {
                EmptyProjectView()
            } else {
                ZStack {
                    MetalPreviewView(engine: state.preview)
                    if state.showsSafeZones { SafeZoneOverlay(aspect: state.document.aspect) }
                    if let ink = state.ink { InkSurface(session: ink) } else {
                        CanvasLayer()
                        CompareSplitHandle()
                        ObjectSelectionLayer()
                    }
                    if state.preview.isSlow { ProgressView().controlSize(.large) }
                    if let error = state.preview.errorMessage {
                        Text(error).font(StudioTheme.ui(14)).padding(16).background(StudioTheme.panel, in: RoundedRectangle(cornerRadius: StudioTheme.radius)).padding()
                    }
                }
                .coordinateSpace(.named("canvas"))
                .aspectRatio(state.document.aspect.ratio, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct EmptyProjectView: View {
    @Environment(AppState.self) private var state
    @State private var picked: [PhotosPickerItem] = []
    @State private var isImportingFiles = false

    var body: some View {
        VStack(spacing: 14) {
            Text(L.Preview.empty).font(StudioTheme.ui(22, weight: .semibold))
            Text(L.Preview.emptyHint).font(StudioTheme.ui(14)).foregroundStyle(StudioTheme.secondary)
            FormatPicker().padding(.vertical, 6)
            HStack(spacing: 10) {
                PhotosPicker(selection: $picked, selectionBehavior: .ordered, matching: .videos, preferredItemEncoding: .current) { Label(L.Preview.addVideo, systemImage: "plus") }
                    .buttonStyle(.studioPrimary)
                Button { isImportingFiles = true } label: { Label(L.Common.fromFiles, systemImage: "folder") }.buttonStyle(.studio)
                Button { state.openTemplates() } label: { Label(L.Preview.useTemplate, systemImage: "rectangle.stack") }.buttonStyle(.studio)
            }
            .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            state.importPhotos(items, to: .mainTrack)
            picked = []
        }
        .fileImporter(isPresented: $isImportingFiles, allowedContentTypes: [.movie], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { state.importFiles(urls, to: .mainTrack) }
        }
    }
}

private struct BottomPanel: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            ReelStepBar()
            switch state.bottomMode {
            case .timeline: MultiTrackTimelineView()
            case .transcript: TranscriptCutEditorView()
            case .reel: ReelPageView()
            }
        }
        .background(StudioTheme.panel)
    }
}

/// Progress of the running job.
private struct JobCapsule: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let job = state.job { row(job) { state.cancelJob() } }
        if let job = state.importJob { row(job) { state.cancelImport() } }
    }

    private func row(_ job: RunningJob, cancel: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            if let progress = job.progress { ProgressView(value: progress).frame(width: 130) } else { ProgressView() }
            VStack(alignment: .leading, spacing: 1) {
                Text(job.title).font(StudioTheme.ui(14, weight: .medium))
                if job.title == L.Jobs.exporting { Text(L.Export.keepOpen).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
                if !job.detail.isEmpty { Text(job.detail).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).lineLimit(1).frame(maxWidth: 320, alignment: .leading) }
            }
            Button(action: cancel) { Image(systemName: "xmark").frame(width: 44, height: 44) }
                .foregroundStyle(StudioTheme.secondary)
                .accessibilityLabel(L.Common.cancel + ": " + job.title)
        }
        .capsulePanel()
        .transition(.opacity)
    }
}

/// One sentence that goes away by itself, with the way back beside it
private struct NoteCapsule: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let note = state.note {
            // Another change came in between: "Cofnij" would take back the wrong one.
            let canUndo = note.change != nil && note.change == state.document.modifiedAt && state.canUndo
            let canResume = note.ink == state.document.id && state.ink == nil
            HStack(spacing: 12) {
                Text(note.text).font(StudioTheme.ui(13, weight: .medium)).multilineTextAlignment(.leading).lineLimit(4).fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, canUndo || canResume ? 0 : 10).frame(maxWidth: 420, minHeight: 30, alignment: .leading)
                    .fixedSize(horizontal: note.text.count < 60, vertical: false)
                if canUndo {
                    Button(L.Bar.undo) { state.undo(); state.note = nil }.buttonStyle(.studio).frame(minHeight: 44)
                }
                if canResume {
                    Button(L.Ink.resume) { state.note = nil; state.resumeInk(givenUp: true) }.buttonStyle(.studio).frame(minHeight: 44)
                }
            }
            .capsulePanel()
            // Without the button the picture below can still be touched.
            .allowsHitTesting(canUndo || canResume).transition(.opacity)
        }
    }
}

private struct FinishedExportCapsule: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if state.showsFinished, state.sheet == nil, let file = state.finished.first {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(L.Export.ready).font(StudioTheme.ui(14, weight: .medium))
                    Text(note(file)).font(StudioTheme.ui(12)).foregroundStyle(file.problem == nil ? StudioTheme.secondary : StudioTheme.danger).lineLimit(2)
                }
                if file.isFilm, !file.isSaved { Button(L.Export.saveToPhotos) { Task { await state.storeInPhotos(file.id) } }.buttonStyle(.studioPrimary) }
                ShareLink(item: file.url) { Text(L.Common.share) }.buttonStyle(.studio)
                Button { state.showsFinished = false } label: { Image(systemName: "xmark") }.buttonStyle(.tool).accessibilityLabel(L.Export.dismiss)
            }
            .capsulePanel()
        }
    }

    private func note(_ file: FinishedFile) -> String {
        let name = file.problem ?? (file.isSaved ? L.Export.savedToPhotos : file.url.lastPathComponent)
        return state.finished.count > 1 ? name + ", " + L.Export.more(state.finished.count - 1) : name
    }
}

private struct RecordingCapsule: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let recorder = state.recorder {
            HStack(spacing: 12) {
                Circle().fill(StudioTheme.playhead).frame(width: 10, height: 10)
                Text(TimeFormat.short(max(0, state.preview.currentTime - recorder.start))).font(StudioTheme.number(15))
                Button(L.Audio.stopRecording) { state.toggleRecording() }.buttonStyle(.studioPrimary)
            }
            .capsulePanel()
            if let script = state.document.script, !script.isEmpty { PrompterView(script: script, time: max(0, state.preview.currentTime - recorder.start)) }
        }
    }
}

/// Straight to the permissions of Kadr
struct OpenSettingsButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(L.Settings.openSystem) { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
    }
}

private extension View {
    func capsulePanel() -> some View {
        padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 6)
            .background(StudioTheme.raised, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            .overlay(RoundedRectangle(cornerRadius: StudioTheme.radius).strokeBorder(StudioTheme.hairline))
            .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
    }
}

/// Invisible buttons: SwiftUI gives text fields priority over shortcuts without modifiers.
private struct KeyboardShortcuts: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            Button("") { state.preview.togglePlayback() }.keyboardShortcut(.space, modifiers: [])
            Button("") { state.preview.jumpBack() }.keyboardShortcut("j", modifiers: [])
            Button("") { state.preview.pause() }.keyboardShortcut("k", modifiers: [])
            Button("") { state.preview.playFaster() }.keyboardShortcut("l", modifiers: [])
            Button("") { state.splitAtPlayhead() }.keyboardShortcut("s", modifiers: [])
            Button("") { state.trimHere(isStart: true) }.keyboardShortcut("q", modifiers: [])
            Button("") { state.trimHere(isStart: false) }.keyboardShortcut("w", modifiers: [])
            Button("") { state.deleteSelection() }.keyboardShortcut("x", modifiers: [])
            Button("") { state.deleteSelection() }.keyboardShortcut(.delete, modifiers: [])
            Button("") { if state.selectedElementID == nil { state.copyEverythingHere() } else { state.copySelection() } }.keyboardShortcut("c", modifiers: .command)
            Button("") { state.paste() }.keyboardShortcut("v", modifiers: .command)
            Button("") { state.pasteLook() }.keyboardShortcut("v", modifiers: [.command, .shift])
            Button("") { state.pickEverything() }.keyboardShortcut("a", modifiers: .command)
            Button("") { state.endPicking() }.keyboardShortcut(.escape, modifiers: [])
            Button("") { state.addMarker() }.keyboardShortcut("m", modifiers: [])
            ForEach(Array(zip(DeskLayout.Part.allCases, ["b", "i", "t"] as [Character])), id: \.0) { part, key in
                Button("") { withAnimation(StudioTheme.spring) { state.arrange { $0.turn(part) } } }.keyboardShortcut(KeyEquivalent(key), modifiers: [])
            }
            Button("") { state.undo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { state.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { state.jumpToCut(-1) }.keyboardShortcut(.upArrow, modifiers: [])
            Button("") { state.jumpToCut(1) }.keyboardShortcut(.downArrow, modifiers: [])
            Button("") { state.preview.seek(to: state.preview.currentTime - 1 / Double(state.document.frameRate)) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { state.preview.seek(to: state.preview.currentTime + 1 / Double(state.document.frameRate)) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("") { state.preview.seek(to: state.preview.currentTime - 1) }.keyboardShortcut(.leftArrow, modifiers: .shift)
            Button("") { state.preview.seek(to: state.preview.currentTime + 1) }.keyboardShortcut(.rightArrow, modifiers: .shift)
            Button("") { state.zoomTimeline(0.7) }.keyboardShortcut("[", modifiers: [])
            Button("") { state.zoomTimeline(1.4) }.keyboardShortcut("]", modifiers: [])
            Button("") { if !state.document.clips.isEmpty { state.sheet = .export } }.keyboardShortcut("e", modifiers: .command)
            ForEach(Array(WorkspacePage.allCases.enumerated()), id: \.element) { index, page in
                Button("") { state.page = page }.keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
        }
        .opacity(0)
        .accessibilityHidden(true)
    }
}

/// How much of the screen the keyboard covers
private struct KeyboardReader: ViewModifier {
    @Binding var height: CGFloat

    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            // A dialog with a text field makes its own room; the studio behind it stays as it is.
            // The same for a popover: the button it hangs on must not move.
            let isDialog = Self.isCovered
            // A floating keyboard covers nothing on purpose.
            let screen = UIScreen.main.bounds
            let covered = !isDialog && frame.width >= screen.width - 1 ? max(0, screen.height - frame.minY) : 0
            withAnimation(StudioTheme.spring) { height = covered }
        }
    }

    /// Whether something lies over the studio
    private static var isCovered: Bool {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController?.presentedViewController != nil
    }
}

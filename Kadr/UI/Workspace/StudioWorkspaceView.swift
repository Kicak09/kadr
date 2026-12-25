import PhotosUI
import SwiftUI

struct StudioWorkspaceView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        GeometryReader { proxy in
            VStack(spacing: 0) {
                TopTransportBar()
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        PreviewArea()
                        BottomPanel()
                            .frame(height: min(max(proxy.size.height * 0.40, 270), 380))
                    }
                    StudioTheme.separator.frame(width: 1)
                    InspectorPanelView()
                        .frame(width: min(max(proxy.size.width * 0.28, 290), 360))
                }
            }
        }
        .background(StudioTheme.background.ignoresSafeArea())
        .foregroundStyle(StudioTheme.text)
        .background { KeyboardShortcuts() }
        .overlay(alignment: .top) { JobCapsule().padding(.top, 64) }
        .sheet(item: $state.sheet) { sheet in
            Group {
                switch sheet {
                case .autoLook: AutoLookSheet()
                case .audioLibrary: AudioLibrarySheet()
                case .transcriptImport: TranscriptImportSheet()
                case .export: ExportSheet()
                case .settings: SettingsSheet()
                }
            }
            .preferredColorScheme(.dark)
        }
        .alert(state.message ?? "", isPresented: Binding(get: { state.message != nil && state.sheet == nil }, set: { if !$0 { state.message = nil } })) {
            Button(L.Common.done) { state.message = nil }
        }
    }
}

/// Preview, transport and the empty state.
private struct PreviewArea: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 8) {
            if state.document.clips.isEmpty {
                EmptyProjectView()
            } else {
                ZStack {
                    MetalPreviewView(engine: state.preview)
                    if state.showsSafeZones { SafeZoneOverlay(aspect: state.document.aspect) }
                    CompareSplitHandle()
                    if state.preview.isBuilding { ProgressView().controlSize(.large) }
                    if let error = state.preview.errorMessage {
                        Text(error).font(.callout).padding(16).background(StudioTheme.panel, in: RoundedRectangle(cornerRadius: StudioTheme.radius)).padding()
                    }
                }
                .aspectRatio(state.document.aspect.ratio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                TransportControls()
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
            Image(systemName: "film.stack").font(.system(size: 44, weight: .light)).foregroundStyle(StudioTheme.cream)
            Text(L.Preview.empty).font(.title2.weight(.semibold))
            Text(L.Preview.emptyHint).font(.callout).foregroundStyle(StudioTheme.secondary)
            HStack(spacing: 10) {
                PhotosPicker(selection: $picked, matching: .videos, preferredItemEncoding: .current) { Label(L.Preview.addVideo, systemImage: "plus") }
                    .buttonStyle(.studioPrimary)
                Button { isImportingFiles = true } label: { Label(L.Common.fromFiles, systemImage: "folder") }.buttonStyle(.studio)
                Button { state.bottomMode = .reel } label: { Label(L.Preview.useTemplate, systemImage: "rectangle.stack") }.buttonStyle(.studio)
            }
            .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: picked) { _, items in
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
            StudioTheme.separator.frame(height: 1)
            switch state.bottomMode {
            case .timeline: MultiTrackTimelineView()
            case .transcript: TranscriptCutEditorView()
            case .reel: ReelTemplateBuilderView()
            }
        }
        .background(StudioTheme.panel)
    }
}

/// Progress of the running job.
private struct JobCapsule: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let job = state.job {
            HStack(spacing: 12) {
                if let progress = job.progress { ProgressView(value: progress).frame(width: 130) } else { ProgressView() }
                VStack(alignment: .leading, spacing: 1) {
                    Text(job.title).font(.subheadline.weight(.medium))
                    if !job.detail.isEmpty { Text(job.detail).font(.caption).foregroundStyle(StudioTheme.secondary).lineLimit(1).frame(maxWidth: 320, alignment: .leading) }
                }
                Button { state.cancelJob() } label: { Image(systemName: "xmark").frame(width: 32, height: 32) }
                    .foregroundStyle(StudioTheme.secondary)
                    .accessibilityLabel(L.Common.cancel)
            }
            .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 6)
            .background(StudioTheme.raised, in: Capsule())
            .overlay(Capsule().strokeBorder(StudioTheme.separator))
            .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
            .transition(.opacity)
        }
    }
}

/// Invisible buttons: SwiftUI gives text fields priority over shortcuts without modifiers.
private struct KeyboardShortcuts: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            Button("") { state.preview.togglePlayback() }.keyboardShortcut(.space, modifiers: [])
            Button("") { state.splitAtPlayhead() }.keyboardShortcut("s", modifiers: [])
            Button("") { state.deleteSelection() }.keyboardShortcut("x", modifiers: [])
            Button("") { state.deleteSelection() }.keyboardShortcut(.delete, modifiers: [])
            Button("") { state.addMarker() }.keyboardShortcut("m", modifiers: [])
            Button("") { state.undo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { state.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { state.preview.seek(to: state.preview.currentTime - 1 / Double(state.document.frameRate)) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { state.preview.seek(to: state.preview.currentTime + 1 / Double(state.document.frameRate)) }.keyboardShortcut(.rightArrow, modifiers: [])
        }
        .opacity(0)
        .accessibilityHidden(true)
    }
}

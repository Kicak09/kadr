import SwiftUI

struct TopTransportBar: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        HStack(spacing: 8) {
            Button { state.sheet = .settings } label: { Image(systemName: "square.grid.2x2") }
                .buttonStyle(.studio)
                .accessibilityLabel(L.Bar.settings)
            TextField(L.Project.name, text: state.binding(\.name, key: "name"))
                .font(.headline)
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .frame(minWidth: 80, maxWidth: 200)
            Picker(L.Bar.format, selection: state.binding(\.aspect)) {
                ForEach(AspectPreset.allCases) { Text($0.title).tag($0) }
            }
            .fixedSize()

            Spacer(minLength: 4)
            Picker("", selection: $state.bottomMode) {
                Text(L.Bar.timeline).tag(BottomMode.timeline)
                Text(L.Bar.transcript).tag(BottomMode.transcript)
                Text(L.Bar.reel).tag(BottomMode.reel)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 380)
            Spacer(minLength: 4)

            Button { state.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .buttonStyle(.studio).disabled(!state.canUndo).accessibilityLabel(L.Bar.undo)
            Button { state.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .buttonStyle(.studio).disabled(!state.canRedo).accessibilityLabel(L.Bar.redo)
            Button { state.showsSafeZones.toggle() } label: { Image(systemName: "rectangle.dashed") }
                .buttonStyle(.studio(active: state.showsSafeZones)).accessibilityLabel(L.Bar.safeZones)
            Button { state.sheet = .autoLook } label: { Label(L.Bar.autoLook, systemImage: "wand.and.stars") }
                .buttonStyle(.studio).disabled(state.document.clips.isEmpty)
            Button { state.sheet = .export } label: { Text(L.Bar.export) }
                .buttonStyle(.studioPrimary).disabled(state.document.clips.isEmpty)
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(StudioTheme.panel)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }
}

struct TransportControls: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let preview = state.preview
        HStack(spacing: 14) {
            Text("\(TimeFormat.short(preview.currentTime)) / \(TimeFormat.short(preview.duration))")
                .font(.footnote).monospacedDigit().foregroundStyle(StudioTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { preview.togglePlayback() } label: {
                Image(systemName: preview.isPlaying ? "pause.fill" : "play.fill").font(.title3).frame(width: 46, height: 40)
            }
            .foregroundStyle(StudioTheme.text)
            .hoverEffect()
            .accessibilityLabel(L.Preview.play)
            BeforeAfterCompareView().frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: 40)
    }
}

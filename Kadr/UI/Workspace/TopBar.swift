import SwiftUI

struct TopBar: View {
    let isWide: Bool
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Button { state.sheet = .settings } label: { Image(systemName: "square.grid.2x2") }
                    .buttonStyle(.tool)
                    .accessibilityLabel(L.Bar.settings)
                TextField(L.Project.name, text: state.binding(\.name, key: "name"))
                    .font(.system(size: 14, weight: .semibold))
                    .textFieldStyle(.plain)
                    .submitLabel(.done)
                    .frame(minWidth: 60, maxWidth: 170)
                Menu {
                    Picker(L.Bar.format, selection: state.binding(\.aspect)) {
                        ForEach(AspectPreset.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Text(isWide ? "\(state.document.aspect.title) · \(L.Bar.frameRate(state.document.frameRate))" : state.document.aspect.title)
                        .font(.system(size: 12)).foregroundStyle(StudioTheme.secondary).lineLimit(1)
                        .frame(minHeight: 40).contentShape(Rectangle())
                }
                .accessibilityLabel(L.Bar.format)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 0) { ForEach(WorkspacePage.allCases) { page in tab(page) } }

            HStack(spacing: 2) {
                if !isWide {
                    Button { state.showsBrowser.toggle() } label: { Image(systemName: "sidebar.left") }
                        .buttonStyle(.tool(active: state.showsBrowser)).accessibilityLabel(L.Bar.browser)
                }
                Button { state.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.tool).disabled(!state.canUndo).accessibilityLabel(L.Bar.undo)
                Button { state.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .buttonStyle(.tool).disabled(!state.canRedo).accessibilityLabel(L.Bar.redo)
                Button { state.sheet = .export } label: { Text(L.Bar.export) }
                    .buttonStyle(.studioPrimary).disabled(state.document.clips.isEmpty)
                    .padding(.leading, 6)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
        .background(StudioTheme.bar)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }

    private func tab(_ page: WorkspacePage) -> some View {
        let isActive = state.page == page
        return Button { state.page = page } label: {
            Text(L.Bar.page(page))
                .font(.system(size: 14, weight: isActive ? .medium : .regular))
                .foregroundStyle(isActive ? StudioTheme.text : StudioTheme.secondary)
                .fixedSize()
                .padding(.horizontal, isWide ? 16 : 9)
                .frame(maxHeight: .infinity)
                .overlay(alignment: .bottom) { (isActive ? StudioTheme.playhead : .clear).frame(height: 2) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

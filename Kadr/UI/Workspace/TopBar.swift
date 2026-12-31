import SwiftUI

struct TopBar: View {
    let isWide: Bool
    var isUpright = false
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Button { state.sheet = .settings } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.grid.2x2")
                        if isWide { Text(L.Project.list).font(StudioTheme.ui(13)).fixedSize() }
                    }
                    .padding(.horizontal, 6)
                }
                    .buttonStyle(.tool)
                    .accessibilityLabel(L.Bar.settings)
                TextField(L.Project.name, text: state.binding(\.name, key: "name"))
                    .font(StudioTheme.ui(14, weight: .semibold))
                    .textFieldStyle(.plain)
                    .submitLabel(.done)
                    .frame(minWidth: 60, maxWidth: 170)
                FormatButton(isShort: !isWide)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 0) { ForEach(WorkspacePage.allCases) { page in tab(page) } }

            HStack(spacing: 2) {
                if !isWide, !isUpright {
                    Button {
                        // Behind the large preview there would be nothing to see of it.
                        if state.isPreviewLarge { (state.isPreviewLarge, state.showsBrowser) = (false, true) } else { state.showsBrowser.toggle() }
                        state.reveal(.settings)
                    } label: { Image(systemName: "sidebar.left") }
                        .buttonStyle(.tool(active: state.showsBrowser)).accessibilityLabel(L.Bar.browser)
                }
                LayoutMenu(isWide: isWide, isUpright: isUpright)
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
        .frame(height: 48)
        .background(StudioTheme.bar)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }

    private func tab(_ page: WorkspacePage) -> some View {
        let isActive = state.page == page
        return Button { state.page = page } label: {
            Text(L.Bar.page(page))
                .font(StudioTheme.ui(14, weight: isActive ? .medium : .regular))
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

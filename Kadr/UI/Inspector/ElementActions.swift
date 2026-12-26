import SwiftUI

/// What an insert, a title or a sound needs most often: longer, copied, brought here.
/// The same buttons stand in the panel and open where the element was held on the timeline.
struct ElementActions: View {
    /// The popover closes, the panel stays.
    var done: (() -> Void)?
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 6) {
            if let span = state.selectedSpan {
                HStack(spacing: 6) {
                    Button { state.lengthenSelection(by: -1) } label: { Text("−1 s" as String).frame(width: 44) }.accessibilityLabel(L.Again.shorter)
                    Text(L.Again.span(TimeFormat.short(span.start), TimeFormat.short(span.end), TimeFormat.decimal(span.duration)))
                        .font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.text).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    Button { state.lengthenSelection(by: 1) } label: { Text("+1 s" as String).frame(width: 44) }.accessibilityLabel(L.Again.longer)
                }
            }
            HStack(spacing: 6) {
                button(L.Again.toShot, "arrow.right.to.line.compact") { state.stretchSelection(.shot) }
                button(L.Again.toFilm, "arrow.right.to.line") { state.stretchSelection(.film) }
            }
            HStack(spacing: 6) {
                button(L.Again.copy, "doc.on.doc") { state.copySelection() }
                button(L.Again.moveHere, "arrow.down.to.line") { state.moveSelectionHere() }
            }
            HStack(spacing: 6) {
                if state.canPasteLook { button(L.Again.pasteLook, "paintbrush") { state.pasteLook() } }
                button(L.Again.beside, "plus.square.on.square") { state.duplicateSelection() }
            }
            if let id = state.selectedElementID {
                let alike = state.document.alike(id).count
                if alike > 0 { button(L.Again.toAlike(alike), "paintbrush.pointed") { state.giveLookToAlike() } }
            }
            if done != nil {
                button(L.Desk.pickMore, "checklist") { state.beginPicking() }
                button(L.Tool.delete, "trash") { state.deleteSelection() }
            }
        }
        .buttonStyle(.studio)
    }

    private func button(_ name: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button { action(); done?() } label: { Label(name, systemImage: symbol).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity) }
    }
}

/// Opens where an empty place of the timeline was held.
struct PlaceActions: View {
    let done: () -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 6) {
            if state.clipboard != nil {
                button(L.Again.pasteHere, "doc.on.clipboard") { state.paste() }
                if !state.pastePlaces.isEmpty { button(L.Again.atMarkers(state.pastePlaces.count), "bookmark") { state.pasteAtMarkers() } }
            }
            button(L.Again.everythingHere, "square.on.square.dashed") { state.copyEverythingHere() }
            button(L.Desk.pickSeveral, "checklist") { state.beginPicking() }
            button(L.Desk.pickFromHere, "arrow.right.to.line") { state.pickFromHere() }
            button(L.Timeline.marker, "bookmark") { state.addMarker() }
        }
        .buttonStyle(.studio)
    }

    private func button(_ name: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button { action(); done() } label: { Label(name, systemImage: symbol).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity) }
    }
}

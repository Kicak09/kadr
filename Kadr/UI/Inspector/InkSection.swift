import SwiftUI

/// Handwriting: writing on, how it comes, and the page below
struct InkSection: View {
    let clip: OverlayClip
    let ink: InkDrawing
    @Environment(AppState.self) private var state

    var body: some View {
        InspectorSection(title: ink.board == nil ? L.Ink.writing : L.Ink.board) {
            Button { state.editInk(clip.id) } label: { Label(L.Ink.edit, systemImage: "pencil.and.scribble").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            if !ink.strokes.isEmpty {
                // What was not written to the running film has no moments there.
                MenuRow(title: L.Ink.pace, selection: Binding(get: { ink.pace }, set: { pace in state.changeInk(clip.id) { $0.pace = pace } }),
                        options: InkPace.allCases.filter { $0 != .live || ink.pace == .live }, label: L.Ink.pace)
                if ink.pace == .timed {
                    ParameterSlider(title: L.Ink.seconds, value: Binding(get: { ink.seconds }, set: { seconds in state.changeInk(clip.id, key: "seconds") { $0.seconds = seconds } }), range: 0.5...20, neutral: 3, format: ParameterSlider.seconds)
                }
                if ink.pace != .still {
                    Button { state.playInk(clip) } label: { Label(L.Ink.watch, systemImage: "play").frame(maxWidth: .infinity) }.buttonStyle(.studio)
                }
            }
            if let board = ink.board {
                MenuRow(title: L.Ink.paper, selection: Binding(get: { board.paper }, set: { paper in state.changeBoard(clip.id) { $0.paper = paper } }), options: InkBoard.Paper.allCases, label: L.Ink.paper)
                MenuRow(title: L.Ink.pattern, selection: Binding(get: { board.pattern }, set: { pattern in state.changeBoard(clip.id) { $0.pattern = pattern } }), options: InkBoard.Pattern.allCases, label: L.Ink.pattern)
            }
        }
    }
}

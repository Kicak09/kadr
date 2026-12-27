import SwiftUI
import UIKit

/// Everything for writing on the film, below the picture. It takes the place of the playback bar, so nothing covers the film.
struct InkBar: View {
    let session: InkSession
    @Environment(AppState.self) private var state

    var body: some View {
        // One row where everything fits, however large the letters are; otherwise two.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                cancel
                Spacer(minLength: 4)
                tools
                divider
                steps
                divider
                film
                Spacer(minLength: 4)
                finish
            }
            .frame(height: 52)
            VStack(spacing: 0) {
                HStack(spacing: 0) { cancel; Spacer(minLength: 4); steps; divider; film; Spacer(minLength: 4); finish }.frame(height: 52)
                StudioTheme.separator.frame(height: 1)
                ViewThatFits(in: .horizontal) {
                    tools
                    ScrollView(.horizontal) { tools }.scrollIndicators(.hidden)
                }
                .frame(height: 50)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .background(StudioTheme.bar)
        .overlay(alignment: .top) { StudioTheme.separator.frame(height: 1) }
        .disabled(session.isSaving)
    }

    private var divider: some View { StudioTheme.hairline.frame(width: 1, height: 20).padding(.horizontal, 4) }

    private var cancel: some View { Button(L.Common.cancel) { state.endInk(saves: false) }.buttonStyle(.studio) }

    private var finish: some View {
        Button { state.endInk(saves: true) } label: {
            if session.isSaving { ProgressView().controlSize(.small).frame(minWidth: 52) } else { Text(L.Common.done).frame(minWidth: 52) }
        }
        .buttonStyle(.studioPrimary)
    }

    private var tools: some View {
        HStack(spacing: 0) {
            ForEach(InkPen.allCases) { pen in
                tool(Self.symbol(pen), L.Ink.pen(pen), short: L.Ink.short(pen), isOn: session.pen == pen && !session.erases) { session.pen = pen }
            }
            tool("eraser", L.Ink.eraser, isOn: session.erases) { session.erases = true }
            divider
            ForEach(InkDrawing.widths.indices, id: \.self) { number in
                Button { session.width = number } label: {
                    Capsule().fill(session.width == number ? StudioTheme.accent : StudioTheme.text).frame(width: 20, height: [2, 4, 8][number]).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.tool(active: session.width == number))
                .accessibilityLabel(L.Ink.width(number)).accessibilityAddTraits(session.width == number ? .isSelected : [])
            }
            divider
            ForEach(colors, id: \.self) { color in swatch(color) }
            ColorRow(title: L.Colors.mine, color: Binding(get: { session.color }, set: { session.color = $0 })).labelsHidden().frame(width: 44, height: 44)
                // An own colour is seen in the button itself, so the row keeps its width.
                .overlay { if !colors.contains(session.color) { Circle().strokeBorder(StudioTheme.accent, lineWidth: 2).frame(width: 40, height: 40).allowsHitTesting(false) } }
        }
        .fixedSize()
    }

    private var steps: some View {
        HStack(spacing: 0) {
            tool("arrow.uturn.backward", L.Bar.undo, isOn: false) { session.undo() }.disabled(!session.canUndo)
            tool("arrow.uturn.forward", L.Bar.redo, isOn: false) { session.redo() }.disabled(!session.canRedo)
        }
    }

    /// The page below, and the film that runs while somebody writes
    private var film: some View {
        HStack(spacing: 4) {
            Menu {
                let board = session.drawing.board
                Picker(L.Ink.paper, selection: Binding(get: { board?.paper }, set: { paper in session.setBoard(paper.map { InkBoard(paper: $0, pattern: board?.pattern ?? .plain) }) })) {
                    Text(L.Ink.noBoard).tag(InkBoard.Paper?.none)
                    ForEach(InkBoard.Paper.allCases) { Text(L.Ink.paper($0)).tag(InkBoard.Paper?.some($0)) }
                }
                if let board {
                    Picker(L.Ink.pattern, selection: Binding(get: { board.pattern }, set: { session.setBoard(InkBoard(paper: board.paper, pattern: $0)) })) {
                        ForEach(InkBoard.Pattern.allCases) { Text(L.Ink.pattern($0)).tag($0) }
                    }
                }
            } label: { ToolIcon(symbol: "note", name: L.Ink.board, room: 44).frame(height: 44) }
                .menuStyle(.button).buttonStyle(.tool(active: session.drawing.board != nil)).accessibilityLabel(L.Ink.board)
            Button { state.toggleInkLive() } label: {
                Label(session.isLive ? L.Ink.stopLive : L.Ink.live, systemImage: session.isLive ? "stop.fill" : "play.fill").lineLimit(1).fixedSize()
            }
            .buttonStyle(.studio)
        }
        .fixedSize()
    }

    private func tool(_ symbol: String, _ name: String, short: String? = nil, isOn: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { ToolIcon(symbol: symbol, name: short ?? name, room: 44).frame(height: 44) }
            .buttonStyle(.tool(active: isOn)).accessibilityLabel(name).help(name).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private static func symbol(_ pen: InkPen) -> String {
        switch pen {
        case .pen: "paintbrush.pointed"
        case .fineliner: "pencil"
        case .highlighter: "highlighter"
        }
    }

    private static let usual = [RGBAColor.cream, InkDrawing.ink, RGBAColor(hex: 0xE8C15A)]

    /// The three usual ones and those of the film
    private var colors: [RGBAColor] {
        var colors = Self.usual
        // Two that look the same are one choice too many.
        for color in state.filmColors.prefix(3) where !colors.contains(where: { FilmPalette.lab($0).distance(FilmPalette.lab(color)) < 0.08 }) { colors.append(color) }
        return colors
    }

    private func swatch(_ color: RGBAColor) -> some View {
        let isOn = session.color == color
        return Button { session.color = color } label: {
            Circle().fill(Color(color)).frame(width: 26, height: 26)
                .overlay { Circle().strokeBorder(isOn ? StudioTheme.accent : StudioTheme.edge, lineWidth: isOn ? 3 : 1) }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.Ink.color(L.Colors.name(color))).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Keys while somebody writes; those of the film would change what lies below.
struct InkShortcuts: View {
    let session: InkSession
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            Button("") { state.toggleInkLive() }.keyboardShortcut(.space, modifiers: [])
            Button("") { session.undo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { session.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { state.endInk(saves: true) }.keyboardShortcut(.return, modifiers: [])
        }
        .opacity(0)
        .accessibilityHidden(true)
    }
}

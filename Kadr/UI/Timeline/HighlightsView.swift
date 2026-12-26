import SwiftUI

/// "Rolka" page: fill a template, or let the app pick parts of a long recording.
struct ReelPageView: View {
    enum Mode: Hashable { case highlights, template }
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        VStack(spacing: 0) {
            HStack {
                Segments(selection: $state.panels.reelMode, options: [Mode.highlights, .template]) { $0 == .highlights ? L.Highlights.title : L.Reel.title }.frame(width: 330)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.top, 8)
            switch state.panels.reelMode {
            case .highlights: HighlightsView()
            case .template: ReelTemplateBuilderView()
            }
        }
    }
}

struct HighlightsView: View {
    enum Length: Hashable {
        case short, medium, long
        var range: ClosedRange<Double> {
            switch self {
            case .short: 12...30
            case .medium: 28...60
            case .long: 55...90
            }
        }
    }

    @Environment(AppState.self) private var state
    @State private var highlights: [Highlight] = []
    @State private var selected: Set<Double> = []
    @State private var withTitle = false
    /// Opening texts written by hand
    @State private var titles: [Double: String] = [:]

    var body: some View {
        @Bindable var state = state
        let item = state.transcriptItem
        let hasWords = !(item?.transcript.isEmpty ?? true)
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Segments(selection: $state.panels.reelLength, options: [.short, .medium, .long]) { L.Highlights.range(Int($0.range.lowerBound), Int($0.range.upperBound)) }.frame(width: 270)
                Button { find() } label: { Text(L.Highlights.find) }.buttonStyle(StudioButtonStyle(kind: highlights.isEmpty ? .primary : .quiet)).disabled(!hasWords)
                Spacer(minLength: 4)
                ToggleRow(title: L.Highlights.withTitle, isOn: $withTitle).fixedSize()
                Button { state.createReels(highlights.filter { selected.contains($0.id) }, withTitle: withTitle, titles: titles) { state.sheet = .export } } label: { Text(L.Highlights.create(selected.count)) }
                    .buttonStyle(.studioPrimary).disabled(selected.isEmpty)
            }
            if !hasWords {
                message(L.Highlights.needsText) {
                    Button { state.transcribe() } label: { Text(L.Transcript.transcribe) }.buttonStyle(.studio).disabled(item == nil)
                }
            } else if highlights.isEmpty {
                message(L.Highlights.hint) { EmptyView() }
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) { ForEach(highlights) { card($0, item) } }
                }
            }
        }
        .padding(12)
        .onAppear { load(item) }
        .onChange(of: item?.id) { load(item) }
        .onChange(of: titles) { keep(item) }
        .onChange(of: selected) { keep(item) }
        .onChange(of: withTitle) { keep(item) }
        .onChange(of: state.panels.reelLength) { if !highlights.isEmpty { find() } }
    }

    /// Another page and back: nothing that was written is lost.
    private func load(_ item: MediaItem?) {
        let known = item.flatMap { state.foundReels[$0.id] }
        (highlights, selected, titles, withTitle) = (known?.list ?? [], known?.chosen ?? [], known?.titles ?? [:], known?.withTitle ?? withTitle)
    }

    private func keep(_ item: MediaItem?) {
        if let item, !highlights.isEmpty { state.foundReels[item.id] = (highlights, selected, titles, withTitle) }
    }

    private func find() {
        state.findHighlights(length: state.panels.reelLength.range) { found in
            highlights = found
            titles = [:]
            selected = Set(found.prefix(3).map(\.id))
        }
    }

    private func message(_ text: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: 10) {
            Text(text).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
            action()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func edge(_ name: String, _ highlight: Highlight, _ item: MediaItem, atStart: Bool, by step: Int) -> some View {
        let words = state.wordsInFilm(of: item)
        if let moved = HighlightFinder.moved(highlight, atStart: atStart, by: step, in: words, cuts: item.effectiveCuts + state.document.unusedSpans(of: item.id)) {
            Button("\(name) (\(Int(moved.duration.rounded())) s)") {
                if let index = highlights.firstIndex(where: { $0.id == highlight.id }) { highlights[index] = moved }
                keep(item)
            }
        }
    }

    /// The last words, because a short is won or lost there as well
    private func ending(of highlight: Highlight, _ item: MediaItem) -> String {
        item.transcript.filter { !$0.isCut && $0.start < highlight.span.end && $0.end > highlight.span.start }.suffix(6).map(\.text).joined(separator: " ")
    }

    private func card(_ highlight: Highlight, _ item: MediaItem?) -> some View {
        let isSelected = selected.contains(highlight.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("\(highlight.score)").font(StudioTheme.number(18)).foregroundStyle(StudioTheme.text)
                Text(highlight.reasons.map(L.Highlights.reason).joined(separator: ", ")).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary).lineLimit(1)
                Spacer(minLength: 0)
                Text("\(TimeFormat.ruler(highlight.span.start)) · \(Int(highlight.duration.rounded())) s").font(StudioTheme.number(11)).foregroundStyle(StudioTheme.secondary).fixedSize()
            }
            if withTitle, isSelected {
                TextField(L.Highlights.opening, text: Binding(get: { titles[highlight.id] ?? highlight.title }, set: { titles[highlight.id] = $0 }), axis: .vertical)
                    .font(StudioTheme.ui(14, weight: .medium)).lineLimit(1...3).padding(6).writesBelow()
                    .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: 2))
            } else {
                Text(highlight.title).font(StudioTheme.ui(14, weight: .medium)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let item { Text("… " + ending(of: highlight, item)).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).lineLimit(1).truncationMode(.head).frame(maxWidth: .infinity, alignment: .leading) }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Button { if let item { state.seek(toSource: highlight.span.start, of: item.id); state.preview.play() } } label: { Image(systemName: "play.fill").frame(width: 20) }
                    .accessibilityLabel(L.Preview.play)
                if let item {
                    Menu {
                        Button(L.Highlights.playEnd, systemImage: "play.fill") { state.playEnd(of: highlight.span, in: item.id) }
                        edge(L.Highlights.startEarlier, highlight, item, atStart: true, by: -1)
                        edge(L.Highlights.startLater, highlight, item, atStart: true, by: 1)
                        edge(L.Highlights.endEarlier, highlight, item, atStart: false, by: -1)
                        edge(L.Highlights.endLater, highlight, item, atStart: false, by: 1)
                    } label: { Image(systemName: "arrow.left.and.right").frame(width: 20) }
                    .menuStyle(.button).accessibilityLabel(L.Highlights.edges)
                }
                Button { if isSelected { selected.remove(highlight.id) } else { selected.insert(highlight.id) } } label: {
                    Label(L.Highlights.select, systemImage: isSelected ? "checkmark.square.fill" : "square").frame(maxWidth: .infinity)
                }
                .buttonStyle(.studio(active: isSelected))
            }
            .buttonStyle(.studio)
        }
        .padding(10)
        .frame(width: 220)
        .frame(maxHeight: .infinity)
        .background(StudioTheme.bar, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
        .overlay(RoundedRectangle(cornerRadius: StudioTheme.radius).strokeBorder(isSelected ? StudioTheme.accent : StudioTheme.hairline))
    }
}

/// Repeated sentences with the suggested take marked.
struct TakesSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [TakeGroup] = []
    @State private var chosen: [UUID: Int] = [:]
    @State private var skipped: Set<UUID> = []

    var body: some View {
        StudioSheet(title: L.Takes.title, cancel: (L.Common.cancel, { dismiss() }), done: (L.Takes.apply, {
            state.keepTakes(groups.filter { !skipped.contains($0.id) }, chosen: chosen)
            dismiss()
        }), isReady: groups.count != skipped.count) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(groups.isEmpty ? L.Takes.none : L.Takes.hint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                    ForEach(groups) { group($0) }
                }
                .padding(20)
            }
            .background(StudioTheme.panel)
        }
        .onAppear { groups = state.repeatedTakes() }
        .onDisappear { state.preview.pause() }
    }

    private func group(_ group: TakeGroup) -> some View {
        let isSkipped = skipped.contains(group.id)
        return VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(group.takes.enumerated()), id: \.element.id) { index, take in
                let isKept = (chosen[group.id] ?? group.best) == index
                HStack(spacing: 10) {
                    Button { state.seek(toSource: take.start, of: take.mediaID); state.preview.play() } label: { Image(systemName: "play.fill") }
                        .buttonStyle(.tool).accessibilityLabel(L.Preview.play)
                    Button { chosen[group.id] = index } label: {
                        HStack {
                            Text(take.text).font(StudioTheme.ui(14)).strikethrough(!isKept && !isSkipped, color: StudioTheme.danger)
                                .multilineTextAlignment(.leading)
                                .foregroundStyle(isKept || isSkipped ? StudioTheme.text : StudioTheme.secondary)
                            Spacer(minLength: 8)
                            Text(TimeFormat.ruler(take.start)).font(StudioTheme.number(11)).foregroundStyle(StudioTheme.secondary)
                            Image(systemName: isKept ? "largecircle.fill.circle" : "circle").foregroundStyle(isKept ? StudioTheme.accent : StudioTheme.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isKept ? .isSelected : [])
                }
                .padding(.horizontal, 8).frame(minHeight: 44)
                .background(StudioTheme.bar)
            }
            ToggleRow(title: L.Takes.keepAll, isOn: Binding(get: { isSkipped }, set: { value in if value { skipped.insert(group.id) } else { skipped.remove(group.id) } }))
                .padding(.horizontal, 10).background(StudioTheme.bar)
        }
        .clipShape(RoundedRectangle(cornerRadius: StudioTheme.radius))
    }
}

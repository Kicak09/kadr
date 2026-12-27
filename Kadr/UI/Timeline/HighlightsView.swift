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
    /// What is spoken in the film, for moving the edges of a card. Worked out once per change, not with every letter of a title.
    @State private var sentences: [SpokenPhrase] = []
    @State private var cuts: [TimeSpan] = []

    private struct Speech: Equatable {
        var item: MediaItem?
        var clips: [VideoClip]
    }

    var body: some View {
        let item = state.transcriptItem
        let hasWords = !(item?.transcript.isEmpty ?? true)
        VStack(spacing: 8) {
            if state.reelOrigin?.film == state.document.id, !state.readyReels.isEmpty { ready } else { tools(hasWords) }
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
        .task(id: Speech(item: item, clips: state.document.clips)) {
            guard let item else { (sentences, cuts) = ([], []); return }
            let film = state.document
            let found = await Task.detached(priority: .userInitiated) {
                (SpokenPhrase.split(film.wordsInFilm(of: item)), item.effectiveCuts + film.unusedSpans(of: item.id))
            }.value
            if !Task.isCancelled { (sentences, cuts) = found }
        }
        .onAppear { load(item) }
        .onChange(of: item?.id) { load(item) }
        .onChange(of: titles) { keep(item) }
        .onChange(of: selected) { keep(item) }
        .onChange(of: withTitle) { keep(item) }
        .onChange(of: state.panels.reelLength) { if highlights.contains(where: { !$0.isOwn }) { find() } }
    }

    private func tools(_ hasWords: Bool) -> some View {
        @Bindable var state = state
        return HStack(spacing: 8) {
            Segments(selection: $state.panels.reelLength, options: [.short, .medium, .long]) { L.Highlights.range(Int($0.range.lowerBound), Int($0.range.upperBound)) }.frame(width: 240)
            Button { find() } label: { Text(L.Highlights.find) }.buttonStyle(StudioButtonStyle(kind: highlights.isEmpty ? .primary : .quiet)).disabled(!hasWords)
            Spacer(minLength: 4)
            ToggleRow(title: L.Highlights.withTitle, isOn: $withTitle).fixedSize()
            Button { state.createReels(highlights.filter { selected.contains($0.id) }, withTitle: withTitle, titles: titles) } label: { Text(L.Highlights.create(selected.count)) }
                .buttonStyle(.studioPrimary).disabled(selected.isEmpty)
        }
    }

    /// Nobody has seen them yet: looking comes before exporting.
    private var ready: some View {
        HStack(spacing: 8) {
            Text(L.Highlights.ready(state.readyReels.count)).font(StudioTheme.ui(14, weight: .medium)).lineLimit(1)
            Spacer(minLength: 4)
            Button(L.Highlights.look) { if let first = state.readyReels.first { state.showReel(first) } }.buttonStyle(.studioPrimary)
            Button(L.Highlights.export(state.exportCount)) { (state.exportsSeries, state.sheet) = (true, .export) }.buttonStyle(.studio)
            Button { (state.newReels, state.exportChoice) = ([], []) } label: { Image(systemName: "xmark") }.buttonStyle(.tool).accessibilityLabel(L.Highlights.moreReels)
        }
        .frame(height: 44)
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
            // What was chosen by hand stays in front.
            let own = highlights.filter(\.isOwn)
            let new = found.filter { found in !own.contains { $0.id == found.id } }
            highlights = own + new
            titles = titles.filter { entry in own.contains { $0.id == entry.key } }
            selected = selected.intersection(own.map(\.id)).union(new.prefix(max(0, 3 - own.count)).map(\.id))
        }
    }

    private func message(_ text: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: 10) {
            Text(text).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
            action()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// One sentence more or less, right beside the words it changes
    private func edge(_ name: String, _ icon: String, _ moved: Highlight?, _ item: MediaItem?) -> some View {
        Button {
            guard let moved, let index = highlights.firstIndex(where: { $0.id == moved.id }) else { return }
            highlights[index] = moved
            keep(item)
        } label: { Image(systemName: icon).frame(width: 44) }
            .buttonStyle(.tool).disabled(moved == nil)
            .accessibilityLabel(name).accessibilityValue(moved.map { "\(Int($0.duration.rounded())) s" } ?? "")
    }

    /// The last words, because a short is won or lost there as well
    private func ending(of highlight: Highlight) -> String {
        let span = highlight.span
        let words = sentences.filter { $0.start < span.end && $0.end > span.start }.suffix(6).flatMap(\.words)
        return words.filter { $0.start < span.end && $0.end > span.start }.suffix(6).map(\.text).joined(separator: " ")
    }

    private func card(_ highlight: Highlight, _ item: MediaItem?) -> some View {
        let isSelected = selected.contains(highlight.id)
        func moved(_ atStart: Bool, _ step: Int) -> Highlight? { HighlightFinder.moved(highlight, atStart: atStart, by: step, phrases: sentences, cuts: cuts) }
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Button { if isSelected { selected.remove(highlight.id) } else { selected.insert(highlight.id) } } label: { Image(systemName: isSelected ? "checkmark.square.fill" : "square").frame(width: 44) }
                    .buttonStyle(.tool(active: isSelected)).accessibilityLabel(L.Highlights.select).accessibilityAddTraits(isSelected ? .isSelected : [])
                VStack(alignment: .leading, spacing: 1) {
                    Text(highlight.isOwn ? L.Highlights.own : "\(highlight.score)  " + highlight.reasons.map(L.Highlights.reason).joined(separator: ", ")).font(StudioTheme.ui(12, weight: .medium)).foregroundStyle(StudioTheme.text).lineLimit(1)
                    Text("\(TimeFormat.ruler(highlight.span.start)) · \(Int(highlight.duration.rounded())) s").font(StudioTheme.number(11)).foregroundStyle(StudioTheme.secondary)
                }
                Spacer(minLength: 0)
                Button { if let item { state.seek(toSource: highlight.span.start, of: item.id); state.preview.play() } } label: { Image(systemName: "play.fill").frame(width: 44) }
                    .buttonStyle(.tool).accessibilityLabel(L.Preview.play)
            }
            HStack(spacing: 0) {
                edge(L.Highlights.startEarlier, "chevron.left", moved(true, -1), item)
                edge(L.Highlights.startLater, "chevron.right", moved(true, 1), item)
                if withTitle, isSelected {
                    TextField(L.Highlights.opening, text: Binding(get: { titles[highlight.id] ?? highlight.title }, set: { titles[highlight.id] = $0 }))
                        .font(StudioTheme.ui(13, weight: .medium)).padding(.horizontal, 6).frame(minHeight: 36).writesBelow()
                        .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: 2))
                } else {
                    Text(highlight.title).font(StudioTheme.ui(13, weight: .medium)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            HStack(spacing: 0) {
                edge(L.Highlights.endEarlier, "chevron.left", moved(false, -1), item)
                edge(L.Highlights.endLater, "chevron.right", moved(false, 1), item)
                if let item {
                    Text("… " + ending(of: highlight)).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    Button { state.playEnd(of: highlight.span, in: item.id) } label: { Image(systemName: "forward.end").frame(width: 44) }
                        .buttonStyle(.tool).accessibilityLabel(L.Highlights.playEnd)
                }
            }
        }
        .padding(6)
        .frame(width: 340)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(StudioTheme.bar, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
        .overlay(RoundedRectangle(cornerRadius: StudioTheme.radius).strokeBorder(isSelected ? StudioTheme.accent : StudioTheme.hairline))
    }
}

/// From one new reel to the next without the list of projects, and back to the film
struct ReelStepBar: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let reels = state.readyReels
        if let place = reels.firstIndex(of: state.document.id) {
            HStack(spacing: 6) {
                Button { state.leaveReels() } label: { Label(L.Highlights.back, systemImage: "chevron.backward") }.buttonStyle(.studio)
                Spacer(minLength: 4)
                Button { state.showReel(reels[place - 1]) } label: { Image(systemName: "backward.end").frame(width: 44) }.buttonStyle(.tool).disabled(place == 0).accessibilityLabel(L.Highlights.before)
                Text(L.Highlights.number(place + 1, reels.count)).font(StudioTheme.ui(13, weight: .medium)).foregroundStyle(StudioTheme.text).lineLimit(1).fixedSize()
                Button { state.showReel(reels[place + 1]) } label: { Image(systemName: "forward.end").frame(width: 44) }.buttonStyle(.tool).disabled(place == reels.count - 1).accessibilityLabel(L.Highlights.after)
                Spacer(minLength: 4)
                ToggleRow(title: L.Highlights.isExported, isOn: state.isExported(state.document.id)).fixedSize()
                Button(L.Highlights.export(state.exportCount)) { (state.exportsSeries, state.sheet) = (true, .export) }.buttonStyle(.studioPrimary).disabled(state.exportCount == 0)
            }
            .labelStyle(.compact)
            .padding(.horizontal, 10).frame(height: 46)
            .background(StudioTheme.panel)
            .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
        }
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

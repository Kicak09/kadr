import PhotosUI
import SwiftUI

/// Text-based editing: words are corrected, taken out of the captions, or cut out of the film.
struct TranscriptCutEditorView: View {
    /// What a tap does. Everything else is offered for words that were chosen by holding and dragging.
    enum Tool: Hashable { case fix, cut, seek }

    @Environment(AppState.self) private var state
    @State private var desk = TextDesk()
    /// Number of the shown search result
    @State private var match = 0
    /// Words that wait for a picture over them
    @State private var covered: [UUID] = []
    @State private var picksCover = false
    @State private var asksForCover = false
    @State private var cover: PhotosPickerItem?

    var body: some View {
        let page = state.textPage
        let hits = state.textMemo.hits(state.panels.textQuery)
        let found = hits.isEmpty ? nil : hits[match % hits.count]
        VStack(spacing: 0) {
            FilmStrip(isLarge: true)
            if let edit = desk.editing {
                SentenceEditor(edit: edit, desk: desk)
            } else if state.panels.searchesText {
                TextSearchRow(match: $match, count: hits.count)
            } else {
                TextToolRow(desk: desk, doubts: page.doubts)
            }
            if page.words.isEmpty { empty } else { TextPageView(page: page, found: found, desk: desk, cover: chooseCover) }
        }
        .onAppear { desk.state = state }
        .onDisappear { desk.close() }
        .background(ReadingFollower(desk: desk))
        .onChange(of: state.selection) { state.followText() }
        .onChange(of: state.preview.isPlaying) { _, isPlaying in if !isPlaying { state.followText() } }
        .onChange(of: state.shownNarration?.id ?? state.transcriptItem?.id) { desk.close(); desk.drop() }
        .onChange(of: state.panels.textQuery) { match = 0 }
        .photosPicker(isPresented: $picksCover, selection: $cover, matching: .any(of: [.images, .videos]), preferredItemEncoding: .current)
        .sheet(isPresented: $asksForCover) {
            if let item = state.transcriptItem {
                CoverPicker(choices: state.coverChoices(besides: item.id)) { choice in state.cover(covered, of: item.id, with: choice) } pickPhoto: { picksCover = true }
            }
        }
        .onChange(of: cover) { _, photo in
            if let photo, let item = state.transcriptItem { state.cover(covered, of: item.id, with: photo) }
            cover = nil
        }
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Text(L.Transcript.empty).font(StudioTheme.ui(15))
            Text(L.Transcript.emptyHint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.center)
            CaptionGenerator().frame(maxWidth: 420).padding(.top, 6)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Material of the project first; the same photo does not have to be copied twice.
    private func chooseCover(for words: [UUID]) {
        guard let item = state.transcriptItem else { return }
        covered = words
        if state.coverChoices(besides: item.id).isEmpty { picksCover = true } else { asksForCover = true }
    }
}

// MARK: - Rows above the text

/// Everything in one row, so the words get the room
private struct TextToolRow: View {
    let desk: TextDesk
    let doubts: Int
    @Environment(AppState.self) private var state
    @State private var showsPauses = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal) { row }.scrollIndicators(.hidden)
        }
        .frame(height: 48)
    }

    private var row: some View {
        @Bindable var state = state
        let isRecording = state.shownNarration == nil
        return HStack(spacing: 6) {
            if isRecording {
                Segments(selection: $state.panels.textTool, options: [.fix, .cut, .seek]) { tool in
                    switch tool {
                    case .fix: L.Transcript.toolFix
                    case .cut: L.Transcript.toolCut
                    case .seek: L.Transcript.toolSeek
                    }
                }
                .frame(width: 258)
            }
            SourcePicker()
            Button { state.panels.searchesText = true } label: { Image(systemName: "magnifyingglass") }.buttonStyle(.tool).accessibilityLabel(L.Transcript.search)
            Spacer(minLength: 4)
            if doubts > 0 { Button(L.Transcript.doubts(doubts)) { desk.nextDoubt() }.accessibilityHint(L.Transcript.nextDoubt) }
            // These work on a recording, not on a commentary.
            if isRecording {
                Button(L.Transcript.pausesShort) { showsPauses = true }
                    .popover(isPresented: $showsPauses) { PausePopover().presentationCompactAdaptation(.popover) }
                CleanMenu()
            }
            CaptionMenu()
        }
        .buttonStyle(.studio)
        .disabled(state.document.clips.isEmpty)
        .padding(.horizontal, 10)
    }
}

private struct TextSearchRow: View {
    @Binding var match: Int
    let count: Int
    @Environment(AppState.self) private var state
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var state = state
        HStack(spacing: 6) {
            TextField("", text: $state.panels.textQuery, prompt: Text(L.Transcript.search).foregroundStyle(StudioTheme.secondary)).accessibilityLabel(L.Transcript.search).writesBelow().focused($isFocused)
                .textFieldStyle(.plain).font(StudioTheme.ui(14)).submitLabel(.search).autocorrectionDisabled()
                .padding(.horizontal, 8).frame(maxWidth: 360, minHeight: 40)
                .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                .onSubmit { match += 1 }
            if !state.panels.textQuery.isEmpty {
                Text(L.Transcript.matches(count == 0 ? 0 : match % count + 1, count)).font(StudioTheme.number(12)).foregroundStyle(StudioTheme.secondary)
                Button { match = (match + count - 1) % count } label: { Image(systemName: "chevron.up") }.buttonStyle(.tool).disabled(count == 0).accessibilityLabel(L.Transcript.matchBefore)
                Button { match = (match + 1) % count } label: { Image(systemName: "chevron.down") }.buttonStyle(.tool).disabled(count == 0).accessibilityLabel(L.Transcript.matchAfter)
            }
            Spacer(minLength: 0)
            Button(L.Common.done) { state.panels.searchesText = false; state.panels.textQuery = "" }.buttonStyle(.studio)
        }
        .padding(.horizontal, 10).frame(height: 48)
        .onAppear { isFocused = state.panels.textQuery.isEmpty }
    }
}

/// Stands where the tools were, so the text below does not jump. Return goes on to the next sentence.
private struct SentenceEditor: View {
    let edit: SentenceEdit
    @Bindable var desk: TextDesk
    @Environment(AppState.self) private var state
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        let layout = width == .compact ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 2)) : AnyLayout(HStackLayout(alignment: .top, spacing: 6))
        layout {
            RunningField(text: $desk.editedText, turn: edit.turn, chosen: edit.chosen, isEager: true, onFocus: { isFocused in
                state.writesBelow = isFocused
                if !isFocused { desk.close() }
            }, onReturn: desk.next)
                .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                .accessibilityLabel(L.Transcript.fixSentence)
            HStack(spacing: 6) {
                if let pair = desk.exchanged { Button(L.Transcript.everywhere(pair.count)) { desk.correctEverywhere() } }
                Button { state.listen(to: edit.words) } label: { Image(systemName: "speaker.wave.2").frame(width: 22) }.accessibilityLabel(L.Transcript.listen)
                if state.textPage.doubts > 0 { Button(L.Transcript.nextDoubt) { desk.nextDoubt() } }
                Button(L.Common.done) { desk.close() }
            }
            .buttonStyle(.studio)
        }
        .padding(.horizontal, 10).padding(.vertical, 2)
        .onDisappear { state.writesBelow = false }
    }
}

// MARK: - The text

/// Notices which word is spoken. Only this view hears every tick; the sentences hear when their word changes.
private struct ReadingFollower: View {
    let desk: TextDesk
    @Environment(AppState.self) private var state
    /// The picture stands on a frame, which can lie a little before the word that was asked for.
    private static let reach = 0.02

    var body: some View {
        let time = state.preview.currentTime
        Color.clear.accessibilityHidden(true)
            .onChange(of: time, initial: true) { desk.read(state.textTime(at: time).flatMap { state.textMemo.page.reading(at: $0 + Self.reach) }) }
    }
}

private struct TextPageView: View {
    let page: TranscriptPage
    let found: UUID?
    let desk: TextDesk
    let cover: ([UUID]) -> Void
    @Environment(AppState.self) private var state
    @AppStorage(TextDesk.knowsKey) private var knowsHolding = false

    var body: some View {
        let isNarration = state.shownNarration != nil
        let foundSentence = found.flatMap { page.sentence(with: $0)?.id }
        GeometryReader { proxy in
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        if isNarration || !knowsHolding {
                            Text(isNarration ? L.Transcript.narrationHint : L.Transcript.holdHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                        }
                        ForEach(page.sentences) { sentence in
                            SentenceRow(sentence: sentence, found: sentence.id == foundSentence ? found : nil, isNarration: isNarration, desk: desk, cover: cover).equatable()
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(GeometryReader { text in Color.clear.onChange(of: text.frame(in: .named("text")).minY) { desk.placeTools() } })
                }
                .coordinateSpace(.named("text"))
                .background(TextScroller(reader: reader, desk: desk, found: foundSentence, height: proxy.size.height))
            }
            .overlay(alignment: .top) {
                if !desk.isSelecting, desk.pause != nil || !state.textSelection.isEmpty {
                    WordTools(desk: desk, cover: cover)
                        .offset(y: WordLines.barPlace(for: desk.chosenPlace, page: proxy.size.height, bar: WordTools.height))
                }
            }
        }
    }
}

/// Keeps the spoken, found or corrected sentence in sight.
private struct TextScroller: View {
    let reader: ScrollViewProxy
    let desk: TextDesk
    let found: UUID?
    let height: CGFloat
    @Environment(AppState.self) private var state

    var body: some View {
        Color.clear
            .onChange(of: desk.sentence) { _, id in
                // Under a finger, and beside open tools, the text stays where it is.
                if !desk.isSelecting, desk.pause == nil, state.textSelection.isEmpty, desk.editing == nil, id != desk.touched { show(id) }
            }
            .onChange(of: found) { _, id in show(id) }
            .onChange(of: desk.editing?.sentence) { _, id in if id != desk.touched { show(id) } }
            // The keyboard has come or gone.
            .onChange(of: height) { show(desk.editing?.sentence) }
    }

    private func show(_ id: UUID?) {
        if let id { withAnimation(StudioTheme.spring) { reader.scrollTo(id, anchor: .center) } }
    }
}

private struct SentenceRow: View, Equatable {
    let sentence: TranscriptPage.Sentence
    let found: UUID?
    let isNarration: Bool
    let desk: TextDesk
    let cover: ([UUID]) -> Void
    @Environment(AppState.self) private var state

    nonisolated static func == (a: Self, b: Self) -> Bool { a.sentence == b.sentence && a.found == b.found && a.isNarration == b.isNarration }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if isNarration {
                SentenceTime(sentence: sentence).frame(width: 52, height: 44, alignment: .leading)
            } else {
                SentenceMenu(sentence: sentence, desk: desk, cover: cover)
            }
            SentenceText(face: face, desk: desk)
        }
        .background(desk.editing?.sentence == sentence.id ? StudioTheme.bar : .clear, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
    }

    private var face: SentenceTextView.Face {
        let selection = state.textSelection
        return SentenceTextView.Face(
            sentence: sentence,
            // Another word of another sentence is nothing to this one.
            active: desk.sentence == sentence.id ? desk.word : nil, found: found,
            chosen: selection.isEmpty ? [] : Set(sentence.words.lazy.map(\.id).filter(selection.contains)),
            pause: sentence.pauses.isEmpty ? nil : desk.pause)
    }
}

private struct SentenceTime: View {
    let sentence: TranscriptPage.Sentence
    var body: some View { Text(TimeFormat.short(sentence.words[0].start)).font(StudioTheme.number(11)).foregroundStyle(StudioTheme.secondary) }
}

private struct SentenceMenu: View {
    let sentence: TranscriptPage.Sentence
    let desk: TextDesk
    let cover: ([UUID]) -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        let ids = Set(sentence.words.map(\.id))
        Menu {
            Button(L.Transcript.chooseSentence, systemImage: "selection.pin.in.out") { desk.choose(sentence.words) }
            if sentence.words.allSatisfy(\.isCut) {
                Button(L.Transcript.restoreSentence, systemImage: "arrow.uturn.backward") { state.cutWords(ids, false) }
            } else {
                Button(L.Transcript.cutSentence, systemImage: "scissors") { state.cutWords(ids, true) }
            }
            Button(L.Transcript.cutFromHere, systemImage: "scissors.badge.ellipsis") { state.cutWords(Set(state.textPage.words.prefix { $0.id != sentence.id }.map(\.id)), true) }
            if sentence.words.allSatisfy({ $0.isHidden == true }) {
                Button(L.Transcript.showSentence, systemImage: "eye") { state.hideWords(ids, false) }
            } else {
                Button(L.Transcript.hideSentence, systemImage: "eye.slash") { state.hideWords(ids, true) }
            }
            Button(L.Transcript.coverSentence, systemImage: "photo.on.rectangle") { cover(sentence.words.map(\.id)) }
            Button(L.Transcript.reelOfSentence, systemImage: "rectangle.portrait") { state.proposeReel(from: sentence.words) }
            if let item = state.transcriptItem {
                Button(L.Transcript.chapterHere, systemImage: "bookmark") { state.addChapter(sentence.words, of: item.id) }
                Button(L.Transcript.putFirst, systemImage: "text.line.first.and.arrowtriangle.forward") { state.putFirst(ids, of: item.id) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "ellipsis").font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text).frame(width: 26, height: 26).background(StudioTheme.raised, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                SentenceTime(sentence: sentence)
            }
            .frame(width: 84, height: 44, alignment: .leading).contentShape(Rectangle())
        }
        .accessibilityLabel(L.Transcript.sentenceActions + " " + TimeFormat.short(sentence.words[0].start))
    }
}

/// What can be done with the chosen words, or with one pause, right beside them
private struct WordTools: View {
    static let height: CGFloat = 52
    let desk: TextDesk
    let cover: ([UUID]) -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        ViewThatFits(in: .horizontal) {
            tools
            ScrollView(.horizontal) { tools }.scrollIndicators(.hidden)
        }
        .frame(height: Self.height)
        .background(StudioTheme.bar, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
        .overlay(RoundedRectangle(cornerRadius: StudioTheme.radius).strokeBorder(StudioTheme.edge))
        .padding(.horizontal, 10)
    }

    private var tools: some View {
        HStack(spacing: 6) {
            if let pause = desk.pause { tools(for: pause) } else { tools(for: state.chosenWords) }
            Button { desk.drop() } label: { Image(systemName: "xmark") }.buttonStyle(.tool).accessibilityLabel(L.Transcript.dropChoice)
        }
        .buttonStyle(.studio)
        .padding(.horizontal, 8)
    }

    @ViewBuilder private func tools(for pause: SpokenPause) -> some View {
        Text(L.Transcript.pause(TimeFormat.decimal(pause.span.duration), isCut: pause.isCut)).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text).lineLimit(1).padding(.horizontal, 4)
        Button(L.Transcript.listenShort) { state.listen(to: pause) }
        Button(pause.isCut ? L.Transcript.restoreShort : L.Transcript.cutPause) {
            if pause.isCut { state.restorePause(pause) } else { state.cutPause(pause) }
            desk.drop()
        }
    }

    @ViewBuilder private func tools(for words: [TranscriptWord]) -> some View {
        let ids = Set(words.map(\.id))
        let isRecording = state.shownNarration == nil
        let isCut = words.allSatisfy(\.isCut)
        let isHidden = words.allSatisfy { $0.isHidden == true }
        let isEmphasized = words.allSatisfy(\.isEmphasized)
        Text(L.Transcript.chosen(words.count)).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary).lineLimit(1).padding(.horizontal, 4)
        if isRecording {
            Button(isCut ? L.Transcript.restoreShort : L.Transcript.toolCut) { act { state.cutWords(ids, !isCut) } }
        }
        if !isCut {
            Button(isHidden ? L.Transcript.showCaption : L.Transcript.toolHide) { act { state.hideWords(ids, !isHidden) } }
            if isRecording { Button(L.Transcript.toolCover) { act { cover(words.map(\.id)) } } }
            Button(L.Transcript.toolEmphasize) { act { state.emphasize(ids, !isEmphasized) } }.buttonStyle(.studio(on: isEmphasized))
            if isRecording { Button(L.Transcript.toReel) { act { state.proposeReel(from: words) } } }
        }
        Menu {
            Button(L.Transcript.listen, systemImage: "speaker.wave.2") { state.listen(to: words) }
            if let first = words.first, let sentence = state.textPage.sentence(with: first.id), sentence.words.count > words.count {
                Button(L.Transcript.chooseSentence, systemImage: "selection.pin.in.out") { desk.choose(sentence.words) }
            }
            if words.count == 1, let word = words.first {
                if !word.isCut, word.isHidden != true { Button(L.Transcript.editWord, systemImage: "pencil") { act { desk.open(word.id) } } }
                if isRecording, let item = state.transcriptItem {
                    // A cut that clips a syllable is moved here.
                    Section(L.Transcript.edges) {
                        Button(L.Transcript.edgeEarlier, systemImage: "arrow.left.to.line.compact") { state.nudge(word.id, in: item.id, start: -0.05, end: 0) }
                        Button(L.Transcript.edgeStartLater, systemImage: "arrow.right.to.line.compact") { state.nudge(word.id, in: item.id, start: 0.05, end: 0) }
                        Button(L.Transcript.edgeEndEarlier, systemImage: "arrow.left.to.line.compact") { state.nudge(word.id, in: item.id, start: 0, end: -0.05) }
                        Button(L.Transcript.edgeLater, systemImage: "arrow.right.to.line.compact") { state.nudge(word.id, in: item.id, start: 0, end: 0.05) }
                    }
                    .menuActionDismissBehavior(.disabled)
                }
            }
        } label: { Image(systemName: "ellipsis").frame(width: 22) }
            .menuStyle(.button).accessibilityLabel(L.Transcript.moreActions)
    }

    /// The choice has done its work.
    private func act(_ action: () -> Void) {
        desk.drop()
        action()
    }
}

extension View {
    /// A text field below the picture: the keyboard must not cover it.
    func writesBelow() -> some View { modifier(WritesBelow()) }
}

private struct WritesBelow: ViewModifier {
    @Environment(AppState.self) private var state
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content.focused($isFocused).onChange(of: isFocused) { state.writesBelow = isFocused }.onDisappear { if isFocused { state.writesBelow = false } }
    }
}

/// Whose words are shown: a recording or a commentary
private struct SourcePicker: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let names: [(id: UUID, name: String)] = sources
        if names.count > 1 {
            MenuPicker(title: L.Transcript.source, selection: choice, options: names.map { Optional($0.id) }) { id in names.first { $0.id == id }?.name ?? "" }
        }
    }

    private var comments: [AudioClip] { state.document.audioClips.filter { $0.lane == .narration && $0.transcript?.isEmpty == false } }

    private var sources: [(id: UUID, name: String)] {
        let films: [(id: UUID, name: String)] = state.speechSources.map { ($0.id, $0.title) }
        let own: [(id: UUID, name: String)] = comments.map { ($0.id, "\(L.Audio.narration): \($0.asset.title)") }
        return films + own
    }

    private var choice: Binding<UUID?> {
        Binding(get: { state.shownNarration?.id ?? state.transcriptItem?.id }, set: { id in
            let isComment = comments.contains { $0.id == id }
            state.narrationTextID = isComment ? id : nil
            if !isComment { state.transcriptMediaID = id }
        })
    }
}

/// Captions made by the iPad, or brought along
private struct CaptionMenu: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Menu {
            Button(L.Transcript.transcribe, systemImage: "captions.bubble") { state.transcribe() }.disabled(state.captionsWaitFor == state.document.id)
            Button(L.Transcript.importOrPaste, systemImage: "square.and.arrow.down") { state.sheet = .transcriptImport }.disabled(state.shownNarration != nil)
        } label: { Text(L.Captions.title) }
            .menuStyle(.button)
    }
}

/// Hesitations are always chosen. Whole words are only cut when somebody asks for them. Repeated sentences are looked at first.
private struct CleanMenu: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let words = state.transcriptItem?.transcript ?? []
        let chosen = state.document.fillerWords
        let found = FillerDetector.matches(in: words, fillers: chosen)
        let count = words.reduce(0) { $0 + (!$1.isCut && found.contains($1.id) ? 1 : 0) }
        Menu {
            Button(L.Transcript.fillersNow(count), systemImage: "scissors") { state.cutFillers() }.disabled(count == 0)
            Button(L.Takes.title, systemImage: "repeat") { state.sheet = .takes }
            Section(L.Transcript.alsoCut) {
                ForEach(FillerDetector.phrases, id: \.self) { phrase in
                    Toggle(phrase, isOn: Binding(get: { chosen.contains(phrase) }, set: { isOn in
                        state.edit { document in
                            document.fillerWords.removeAll { $0 == phrase }
                            if isOn { document.fillerWords.append(phrase) }
                        }
                    }))
                }
            }
            .menuActionDismissBehavior(.disabled)
        } label: { Text(L.Transcript.clean) }
            .menuStyle(.button)
            .disabled(words.isEmpty)
    }
}

/// The one button for captions, with what to expect and what went wrong.
struct CaptionGenerator: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let words = state.document.allWords.count
        let isWaiting = state.captionsWaitFor == state.document.id
        VStack(alignment: .leading, spacing: 6) {
            Button { state.transcribe() } label: { Label(L.Transcript.transcribe, systemImage: "captions.bubble").frame(maxWidth: .infinity) }
                .buttonStyle(StudioButtonStyle(kind: words > 0 ? .quiet : .primary))
                .disabled(state.document.clips.isEmpty || state.job != nil || isWaiting)
            if isWaiting {
                Text(L.Jobs.captionsWait).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.accent)
            } else if let job = state.job {
                Text(job.detail.isEmpty ? job.title : job.detail).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary)
            } else if let problem = state.transcriptProblem {
                Label(problem, systemImage: "exclamationmark.triangle").font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.danger)
            } else if words > 0 {
                Text(L.Transcript.again(words)).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary)
            } else if WhisperKitService.downloadedFolder(state.whisperModel) == nil {
                Text(L.Transcript.firstTime(state.whisperModel.megabytes)).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Limit for pauses, and what it would cut
private struct PausePopover: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    /// Where somebody speaks; `nil` while the recordings are listened to
    @State private var speech: [UUID: [TimeSpan]]?

    var body: some View {
        let pauses = state.document.pauses
        let effect = speech.map { state.document.effect(of: state.document.pauseCuts(speech: $0, settings: pauses)) }
        VStack(alignment: .leading, spacing: 10) {
            ParameterSlider(title: L.Transcript.pauses, value: state.binding(\.pauses.threshold), range: 0.2...1.5) { String(format: "%.2f s", $0) }
            HStack(spacing: 8) {
                Button { select(.dynamic) } label: { Text(L.Transcript.dynamic).frame(maxWidth: .infinity) }.buttonStyle(.studio(active: pauses == .dynamic))
                Button { select(.natural) } label: { Text(L.Transcript.natural).frame(maxWidth: .infinity) }.buttonStyle(.studio(active: pauses == .natural))
            }
            Text(effect.map { $0.count == 0 ? L.Transcript.noPauses : L.Transcript.pausesFound($0.count, TimeFormat.decimal($0.seconds)) } ?? L.Jobs.pauses)
                .font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button { state.applyPauses(); dismiss() } label: { Text(L.Transcript.apply).frame(maxWidth: .infinity) }.buttonStyle(.studioPrimary).disabled(effect?.count == 0)
                Button { state.restorePauses(); dismiss() } label: { Text(L.Transcript.restore).frame(maxWidth: .infinity) }.buttonStyle(.studio).disabled(!state.document.media.values.contains { !$0.pauseCuts.isEmpty })
            }
        }
        .padding(16).frame(width: 380)
        .background(StudioTheme.panel)
        .foregroundStyle(StudioTheme.text)
        .preferredColorScheme(.dark)
        .task { speech = (try? await state.speechOfShots()) ?? [:] }
    }

    /// Only the limit; the white button cuts.
    private func select(_ settings: PauseSettings) { state.edit { $0.pauses = settings } }
}

/// Films and photos of the project, seen and not only named.
private struct CoverPicker: View {
    let choices: [MediaItem]
    let choose: (MediaItem) -> Void
    let pickPhoto: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // The photo picker can only come once this sheet has gone.
        StudioSheet(title: L.Transcript.coverWith, cancel: (L.Common.cancel, { dismiss() }), done: (L.Common.fromPhotos, { dismiss(); Task { try? await Task.sleep(for: .milliseconds(600)); pickPhoto() } })) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(choices) { item in
                        Button { dismiss(); choose(item) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                MediaPicture(item: item, time: min(1, item.duration / 2), width: 150, height: 96)
                                Text(item.title).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.text).lineLimit(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(StudioTheme.panel)
        }
        .preferredColorScheme(.dark)
    }
}

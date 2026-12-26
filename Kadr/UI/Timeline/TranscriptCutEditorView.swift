import PhotosUI
import SwiftUI

/// Text-based editing: words are corrected, taken out of the captions, or cut out of the film.
struct TranscriptCutEditorView: View {
    enum Tool: Hashable { case fix, hide, cut, range, cover, emphasize, seek }

    @Environment(AppState.self) private var state
    private var tool: Tool { state.panels.textTool }
    private var query: String { state.panels.textQuery }
    private var rangeStart: UUID? {
        get { state.panels.rangeStart }
        nonmutating set { state.panels.rangeStart = newValue }
    }
    @State private var match = 0
    @State private var editedWord: TranscriptWord?
    @State private var editedText = ""
    /// A finished range that waits for the answer: only its captions, or the film as well
    @State private var chosenRange: Set<UUID>?
    /// Words that wait for a picture over them
    @State private var covered: [UUID] = []
    @State private var picksCover = false
    @State private var asksForCover = false
    @State private var cover: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 0) {
            FilmStrip(isLarge: true)
            ViewThatFits(in: .horizontal) {
                toolbar
                ScrollView(.horizontal) { toolbar }.scrollIndicators(.hidden)
            }
            searchRow
            if let clip = state.shownNarration {
                NarrationText(clip: clip, found: matches.isEmpty ? nil : matches[match % matches.count].id) { editedText = $0.text; editedWord = $0 }
            } else if let item = state.transcriptItem, !item.transcript.isEmpty {
                words(item)
            } else {
                empty
            }
            PauseBar()
        }
        .onChange(of: state.selection) { state.followText() }
        .onChange(of: state.preview.isPlaying) { _, isPlaying in if !isPlaying { state.followText() } }
        .alert(L.Transcript.editWord, isPresented: Binding(get: { editedWord != nil }, set: { if !$0 { editedWord = nil } })) {
            TextField("", text: $editedText)
            Button(L.Common.save) { saveWord() }
            if let word = editedWord {
                if word.isHidden == true { Button(L.Transcript.showWord) { hide([word.id], false) } } else { Button(L.Transcript.hideWord, role: .destructive) { hide([word.id], true) } }
            }
            if let word = editedWord, let count = state.occurrences(of: word.text), count > 1 { Button(L.Transcript.everywhere(count)) { state.replaceEverywhere(word.text, with: editedText) } }
            Button(L.Common.cancel, role: .cancel) {}
        } message: { Text(L.Transcript.edgesHint) }
        .alert(L.Transcript.rangeQuestion, isPresented: Binding(get: { chosenRange != nil }, set: { if !$0 { chosenRange = nil } })) {
            if let ids = chosenRange, let item = state.transcriptItem {
                Button(L.Transcript.rangeHide) { hide(ids, true) }
                Button(L.Transcript.rangeCut, role: .destructive) { state.setWordsCut(true, ids, in: item.id) }
            }
            Button(L.Common.cancel, role: .cancel) {}
        }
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

    private var toolbar: some View {
        @Bindable var state = state
        return HStack(spacing: 6) {
            if state.shownNarration == nil { Segments(selection: $state.panels.textTool, options: [.fix, .hide, .cut, .range, .cover, .emphasize, .seek]) { tool in
                switch tool {
                case .fix: L.Transcript.toolFix
                case .hide: L.Transcript.toolHide
                case .range: L.Transcript.toolRange
                case .cut: L.Transcript.toolCut
                case .cover: L.Transcript.toolCover
                case .emphasize: L.Transcript.toolEmphasize
                case .seek: L.Transcript.toolSeek
                }
            }
            .frame(maxWidth: 600)
            .onChange(of: tool) { rangeStart = nil }
            }
            SourcePicker()
            Spacer(minLength: 4)
            // These work on a recording, not on a commentary.
            if state.shownNarration == nil {
                FillerMenu()
                Button(L.Takes.title) { state.sheet = .takes }.disabled(state.transcriptItem?.transcript.isEmpty ?? true)
            }
        }
        .buttonStyle(.studio)
        .disabled(state.document.clips.isEmpty)
        .padding(.horizontal, 10)
        .frame(height: 48)
    }

    private var searchRow: some View {
        @Bindable var state = state
        return HStack(spacing: 6) {
            TextField("", text: $state.panels.textQuery, prompt: Text(L.Transcript.search).foregroundStyle(StudioTheme.secondary)).accessibilityLabel(L.Transcript.search).writesBelow()
                .textFieldStyle(.plain).font(StudioTheme.ui(13)).submitLabel(.search).autocorrectionDisabled()
                .padding(.horizontal, 8).frame(maxWidth: 260, minHeight: 34)
                .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                .onChange(of: query) { match = 0 }
                .onSubmit { match += 1 }
            if !query.isEmpty {
                let count = matches.count
                Text(L.Transcript.matches(count == 0 ? 0 : match % count + 1, count)).font(StudioTheme.number(12)).foregroundStyle(StudioTheme.secondary)
                Button { match = (match + max(count, 1) - 1) % max(count, 1) } label: { Image(systemName: "chevron.up") }.buttonStyle(.studio).disabled(count == 0)
                Button { match = (match + 1) % max(count, 1) } label: { Image(systemName: "chevron.down") }.buttonStyle(.studio).disabled(count == 0)
            }
            Spacer(minLength: 0)
            if state.shownNarration == nil, tool == .range || tool == .cover { Text(rangeStart != nil ? L.Transcript.rangeEnd : tool == .cover ? L.Transcript.coverStart : L.Transcript.rangeStart).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.accent) }
            if state.shownNarration == nil { Button { state.sheet = .transcriptImport } label: { Text(L.Transcript.importOrPaste) }.buttonStyle(.studio) }
            // Without words the large button in the middle does this.
            if state.document.hasWords { Button { state.transcribe() } label: { Label(L.Transcript.transcribe, systemImage: "captions.bubble") }.buttonStyle(.studio).disabled(state.captionsWaitFor == state.document.id) }
        }
        .padding(.horizontal, 10).padding(.bottom, 6)
    }

    /// First words of every place where the text was said.
    private var matches: [TranscriptWord] {
        let wanted = Self.plain(query).split(separator: " ").map(String.init)
        guard let words = state.shownNarration?.transcript ?? state.transcriptItem?.transcript, let last = wanted.last, words.count >= wanted.count else { return [] }
        let plain = words.map { Self.plain($0.text) }
        return (0...(words.count - wanted.count)).filter { start in
            wanted.dropLast().enumerated().allSatisfy { plain[start + $0.offset] == $0.element } && plain[start + wanted.count - 1].hasPrefix(last)
        }.map { words[$0] }
    }

    private static func plain(_ text: String) -> String {
        String(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pl_PL")).map { $0.isLetter || $0.isNumber ? $0 : " " }).trimmingCharacters(in: .whitespaces)
    }

    private var mediaInOrder: [MediaItem] {
        var seen = Set<UUID>()
        return state.document.clips.compactMap { seen.insert($0.mediaID).inserted ? state.document.media[$0.mediaID] : nil }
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

    // MARK: Words

    private struct Sentence: Identifiable {
        var words: [TranscriptWord]
        var id: UUID { words[0].id }
    }

    private static func sentences(_ words: [TranscriptWord]) -> [Sentence] {
        var result: [Sentence] = []
        var current: [TranscriptWord] = []
        for word in words {
            current.append(word)
            if word.text.last.map({ ".?!…".contains($0) }) ?? false || current.count >= 40 {
                result.append(Sentence(words: current))
                current = []
            }
        }
        if !current.isEmpty { result.append(Sentence(words: current)) }
        return result
    }

    private func words(_ item: MediaItem) -> some View {
        let position = state.edl.source(at: state.preview.currentTime)
        let activeTime = position?.mediaID == item.id ? position?.time : nil
        let sentences = Self.sentences(item.transcript)
        let shots = state.document.clips.filter { $0.mediaID == item.id }
        let found = matches
        let current = found.isEmpty ? nil : found[match % found.count].id
        let active = activeTime.flatMap { time in sentences.last { ($0.words.first?.start ?? .infinity) <= time }?.id }
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(sentences) { sentence in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            sentenceMenu(sentence, item)
                            WordFlow(spacing: 2) {
                                ForEach(sentence.words) { word in wordView(word, item, activeTime, isFound: word.id == current, isInFilm: shots.contains { word.start < $0.sourceEnd && word.end > $0.sourceStart }) }
                            }
                        }
                        .id(sentence.id)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
            }
            .onChange(of: current) { _, id in
                guard let id, let sentence = sentences.first(where: { $0.words.contains { $0.id == id } }) else { return }
                withAnimation(StudioTheme.spring) { reader.scrollTo(sentence.id, anchor: .center) }
            }
            .onChange(of: active) { _, id in
                if let id { withAnimation(StudioTheme.spring) { reader.scrollTo(id, anchor: .center) } }
            }
        }
    }

    private func sentenceMenu(_ sentence: Sentence, _ item: MediaItem) -> some View {
        let ids = Set(sentence.words.map(\.id))
        return Menu {
            if sentence.words.allSatisfy({ $0.isHidden == true }) {
                Button(L.Transcript.showSentence, systemImage: "eye") { hide(ids, false) }
            } else {
                Button(L.Transcript.hideSentence, systemImage: "eye.slash") { hide(ids, true) }
            }
            Button(L.Transcript.cutSentence, systemImage: "scissors") { state.setWordsCut(true, ids, in: item.id) }
            Button(L.Transcript.cutFromHere, systemImage: "scissors.badge.ellipsis") { state.setWordsCut(true, Set(item.transcript.prefix { $0.id != sentence.id }.map(\.id)), in: item.id) }
            Button(L.Transcript.coverSentence, systemImage: "photo.on.rectangle") { chooseCover(for: sentence.words.map(\.id), item) }
            Button(L.Transcript.chapterHere, systemImage: "bookmark") { state.addChapter(sentence.words, of: item.id) }
            Button(L.Transcript.putFirst, systemImage: "text.line.first.and.arrowtriangle.forward") { state.putFirst(ids, of: item.id) }
            Button(L.Transcript.restoreSentence, systemImage: "arrow.uturn.backward") { state.setWordsCut(false, ids, in: item.id) }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "ellipsis").font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text).frame(width: 26, height: 26).background(StudioTheme.raised, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                Text(TimeFormat.short(sentence.words[0].start)).font(StudioTheme.number(11)).foregroundStyle(StudioTheme.secondary)
            }
            .frame(width: 84, height: 44, alignment: .leading).contentShape(Rectangle())
        }
        .accessibilityLabel(L.Transcript.sentenceActions + " " + TimeFormat.short(sentence.words[0].start))
    }

    private func wordView(_ word: TranscriptWord, _ item: MediaItem, _ activeTime: Double?, isFound: Bool, isInFilm: Bool) -> some View {
        let isActive = activeTime.map { $0 >= word.start && $0 < word.end } ?? false
        let isHidden = word.isHidden == true && !word.isCut
        return Button { tap(word, item) } label: {
            Text(word.text)
                .font(StudioTheme.ui(18))
                .strikethrough(word.isCut || isHidden, color: word.isCut ? StudioTheme.danger : StudioTheme.secondary)
                .foregroundStyle(word.isCut ? StudioTheme.danger : isHidden || !isInFilm ? StudioTheme.secondary : word.isEmphasized ? StudioTheme.accent : StudioTheme.text)
                .padding(.horizontal, 5).frame(minWidth: 26, minHeight: 42)
                .background(isFound || word.id == rangeStart ? StudioTheme.accent.opacity(0.35) : isActive ? StudioTheme.raised : .clear, in: RoundedRectangle(cornerRadius: 2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .accessibilityValue(word.isCut ? L.Transcript.isCut : isHidden ? L.Transcript.isHidden : "")
        .contextMenu {
            Button(L.Transcript.editWord, systemImage: "pencil") { editedText = word.text; editedWord = word }
            if word.isHidden == true { Button(L.Transcript.showWord, systemImage: "eye") { hide([word.id], false) } } else { Button(L.Transcript.hideWord, systemImage: "eye.slash") { hide([word.id], true) } }
            Button(L.Transcript.toolSeek, systemImage: "arrow.right.to.line") { seek(word, item) }
            Button(L.Transcript.listen, systemImage: "speaker.wave.2") { state.listen(to: word, of: item.id) }
            // A cut that clips a syllable is moved here.
            Button(L.Transcript.edgeEarlier, systemImage: "arrow.left.to.line.compact") { state.nudge(word.id, in: item.id, start: -0.05, end: 0) }
            Button(L.Transcript.edgeStartLater, systemImage: "arrow.right.to.line.compact") { state.nudge(word.id, in: item.id, start: 0.05, end: 0) }
            Button(L.Transcript.edgeEndEarlier, systemImage: "arrow.left.to.line.compact") { state.nudge(word.id, in: item.id, start: 0, end: -0.05) }
            Button(L.Transcript.edgeLater, systemImage: "arrow.right.to.line.compact") { state.nudge(word.id, in: item.id, start: 0, end: 0.05) }
        }
    }

    private func tap(_ word: TranscriptWord, _ item: MediaItem) {
        // The film always goes to the word, whatever is done with it. The seek comes first: afterwards the word may be cut.
        if tool != .seek, !state.preview.isPlaying { seek(word, item) }
        switch tool {
        case .fix:
            editedText = word.text; editedWord = word
        case .hide: hide([word.id], word.isHidden != true)
        case .range, .cover:
            guard let start = rangeStart, let from = item.transcript.firstIndex(where: { $0.id == start }), let to = item.transcript.firstIndex(where: { $0.id == word.id }) else { rangeStart = word.id; return }
            let ids = item.transcript[min(from, to)...max(from, to)].map(\.id)
            // From one cut word to another: the range comes back.
            let isCut = item.transcript[min(from, to)...max(from, to)].allSatisfy(\.isCut)
            if tool == .cover { chooseCover(for: ids, item) } else if isCut { state.setWordsCut(false, Set(ids), in: item.id) } else { chosenRange = Set(ids) }
            rangeStart = nil
        case .cut: state.setWordsCut(!word.isCut, [word.id], in: item.id)
        case .emphasize: state.edit { $0.media[item.id]?.transcript.update(word.id) { $0.isEmphasized.toggle() } }
        case .seek: seek(word, item)
        }
    }

    /// Only the captions change; picture and voice stay.
    private func hide(_ ids: Set<UUID>, _ isHidden: Bool) { state.edit { $0.hideWords(ids, isHidden) } }

    private func seek(_ word: TranscriptWord, _ item: MediaItem) {
        let clipID = state.shot(with: word, of: item.id)
        if let time = state.edl.timelineTime(of: SourcePosition(mediaID: item.id, clipID: clipID ?? UUID(), time: word.start)) { state.preview.seek(to: time) }
    }

    /// Material of the project first; the same photo does not have to be copied twice.
    private func chooseCover(for words: [UUID], _ item: MediaItem) {
        covered = words
        if state.coverChoices(besides: item.id).isEmpty { picksCover = true } else { asksForCover = true }
    }

    private func saveWord() {
        let text = editedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let word = editedWord else { return }
        // Everything deleted: the word goes from the captions.
        guard !text.isEmpty else { return hide([word.id], true) }
        state.edit { document in
            for id in document.media.keys { document.media[id]?.transcript.update(word.id) { $0.text = text } }
            for index in document.audioClips.indices { document.audioClips[index].transcript?.update(word.id) { $0.text = text } }
        }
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

/// The words of a commentary. They are corrected here; the recording itself is cut on the timeline.
private struct NarrationText: View {
    let clip: AudioClip
    let found: UUID?
    let edit: (TranscriptWord) -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        let time = state.preview.currentTime - clip.start + clip.sourceStart
        ScrollViewReader { reader in
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(L.Transcript.narrationHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                WordFlow(spacing: 2) {
                    ForEach(clip.transcript ?? []) { word in
                        let isActive = time >= word.start && time < word.end
                        Button {
                            if !state.preview.isPlaying { state.preview.seek(to: max(0, clip.start + word.start - clip.sourceStart)) }
                            edit(word)
                        } label: {
                            Text(word.text).font(StudioTheme.ui(18)).strikethrough(word.isHidden == true, color: StudioTheme.secondary)
                                .foregroundStyle(word.isHidden == true ? StudioTheme.secondary : word.isEmphasized ? StudioTheme.accent : StudioTheme.text)
                                .padding(.horizontal, 5).frame(minWidth: 26, minHeight: 42)
                                .background(word.id == found ? StudioTheme.accent.opacity(0.35) : isActive ? StudioTheme.raised : .clear, in: RoundedRectangle(cornerRadius: 2)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(word.id)
                        .contextMenu {
                            Button(L.Transcript.toolSeek, systemImage: "arrow.right.to.line") { state.preview.seek(to: max(0, clip.start + word.start - clip.sourceStart)) }
                            Button(L.Transcript.toolEmphasize, systemImage: "sparkle") { state.edit { $0.audioClips.update(clip.id) { $0.transcript?.update(word.id) { $0.isEmphasized.toggle() } } } }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 8)
        }
        .onChange(of: found) { _, id in
            if let id { withAnimation(StudioTheme.spring) { reader.scrollTo(id, anchor: .center) } }
        }
        }
    }
}

/// Hesitations are always chosen. Whole words are only cut when somebody asks for them.
private struct FillerMenu: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let words = state.transcriptItem?.transcript ?? []
        let chosen = state.document.fillerWords
        let count = FillerDetector.matches(in: words, fillers: chosen).filter { id in words.contains { $0.id == id && !$0.isCut } }.count
        Menu {
            Button(L.Transcript.toolCount(count), systemImage: "scissors") { state.cutFillers() }.disabled(count == 0)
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
        } label: { Text(L.Transcript.fillers) }
            .menuStyle(.button).menuActionDismissBehavior(.disabled)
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

/// Pause limit with two ready modes.
private struct PauseBar: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let pauses = state.document.pauses
        HStack(spacing: 8) {
            ParameterSlider(title: L.Transcript.pauses, value: state.binding(\.pauses.threshold), range: 0.2...1.5) { String(format: "%.2f s", $0) }
            Button(L.Transcript.dynamic) { select(.dynamic) }.buttonStyle(.studio(active: pauses == .dynamic))
            Button(L.Transcript.natural) { select(.natural) }.buttonStyle(.studio(active: pauses == .natural))
            Button(L.Transcript.apply) { state.applyPauses() }.buttonStyle(.studioPrimary)
            Button(L.Transcript.restoreShort) { state.restorePauses() }.buttonStyle(.studio).accessibilityLabel(L.Transcript.restore)
        }
        .disabled(state.document.clips.isEmpty)
        .padding(.horizontal, 10)
        .frame(height: 50)
        .overlay(alignment: .top) { StudioTheme.separator.frame(height: 1) }
    }

    /// Only the limit; the white button cuts.
    private func select(_ settings: PauseSettings) { state.edit { $0.pauses = settings } }
}

/// Words flowing like text.
struct WordFlow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? 600)
        return CGSize(width: proposal.width ?? 600, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, arrange(subviews, width: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
        var points: [CGPoint] = []
        var (x, y, rowHeight) = (CGFloat(0), CGFloat(0), CGFloat(0))
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (points, y + rowHeight)
    }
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

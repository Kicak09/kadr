import SwiftUI

/// Text-based editing: tap or drag across words to remove them from the film.
struct TranscriptCutEditorView: View {
    enum Tool: Hashable { case cut, emphasize, seek }

    @Environment(AppState.self) private var state
    @State private var tool = Tool.cut
    @State private var editedWord: TranscriptWord?
    @State private var editedText = ""

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if let item = state.transcriptItem, !item.transcript.isEmpty {
                words(item)
            } else {
                empty
            }
            PauseBar()
        }
        .alert(L.Transcript.editWord, isPresented: Binding(get: { editedWord != nil }, set: { if !$0 { editedWord = nil } })) {
            TextField("", text: $editedText)
            Button(L.Common.save) { saveWord() }
            Button(L.Common.cancel, role: .cancel) {}
        }
    }

    private var toolbar: some View {
        @Bindable var state = state
        return HStack(spacing: 6) {
            Segments(selection: $tool, options: [.cut, .emphasize, .seek]) { tool in
                switch tool {
                case .cut: L.Transcript.toolCut
                case .emphasize: L.Transcript.toolEmphasize
                case .seek: L.Transcript.toolSeek
                }
            }
            .frame(maxWidth: 270)
            let sources = mediaInOrder
            if sources.count > 1 {
                MenuPicker(title: L.Transcript.source, selection: Binding(get: { state.transcriptItem?.id }, set: { state.transcriptMediaID = $0 }),
                           options: sources.map { Optional($0.id) }) { id in sources.first { $0.id == id }?.title ?? "" }
                .frame(maxWidth: 160)
            }
            Spacer(minLength: 4)
            Button(L.Transcript.fillers) { state.cutFillers() }.disabled(state.transcriptItem?.transcript.isEmpty ?? true)
            Button(L.Takes.title) { state.sheet = .takes }.disabled(state.transcriptItem?.transcript.isEmpty ?? true)
            Button { state.sheet = .transcriptImport } label: { Text(L.Transcript.importOrPaste) }
            Button { state.transcribe() } label: { Label(L.Transcript.transcribe, systemImage: "waveform.badge.mic") }
        }
        .buttonStyle(.studio)
        .disabled(state.document.clips.isEmpty)
        .padding(.horizontal, 10)
        .frame(height: 48)
    }

    private var mediaInOrder: [MediaItem] {
        var seen = Set<UUID>()
        return state.document.clips.compactMap { seen.insert($0.mediaID).inserted ? state.document.media[$0.mediaID] : nil }
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Text(L.Transcript.empty).font(.headline)
            Text(L.Transcript.emptyHint).font(.footnote).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.center)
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
        let active = activeTime.flatMap { time in sentences.last { ($0.words.first?.start ?? .infinity) <= time }?.id }
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(sentences) { sentence in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            sentenceMenu(sentence, item)
                            WordFlow(spacing: 2) {
                                ForEach(sentence.words) { word in wordView(word, item, activeTime) }
                            }
                        }
                        .id(sentence.id)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
            }
            .onChange(of: active) { _, id in
                if state.preview.isPlaying, let id { withAnimation(StudioTheme.spring) { reader.scrollTo(id, anchor: .center) } }
            }
        }
    }

    private func sentenceMenu(_ sentence: Sentence, _ item: MediaItem) -> some View {
        let ids = Set(sentence.words.map(\.id))
        return Menu {
            Button(L.Transcript.cutSentence, systemImage: "scissors") { state.setWordsCut(true, ids, in: item.id) }
            Button(L.Transcript.restoreSentence, systemImage: "arrow.uturn.backward") { state.setWordsCut(false, ids, in: item.id) }
        } label: {
            Text(TimeFormat.short(sentence.words[0].start)).font(.caption2).monospacedDigit().foregroundStyle(StudioTheme.secondary)
                .frame(width: 48, height: 30, alignment: .leading).contentShape(Rectangle())
        }
    }

    private func wordView(_ word: TranscriptWord, _ item: MediaItem, _ activeTime: Double?) -> some View {
        let isActive = activeTime.map { $0 >= word.start && $0 < word.end } ?? false
        return Button { tap(word, item) } label: {
            Text(word.text)
                .font(.system(size: 18))
                .strikethrough(word.isCut, color: StudioTheme.danger)
                .foregroundStyle(word.isCut ? StudioTheme.danger.opacity(0.7) : word.isEmphasized ? StudioTheme.accent : StudioTheme.text)
                .padding(.horizontal, 4).padding(.vertical, 4)
                .background(isActive ? StudioTheme.raised : .clear, in: RoundedRectangle(cornerRadius: 2))
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .contextMenu {
            Button(L.Transcript.editWord, systemImage: "pencil") { editedText = word.text; editedWord = word }
            Button(L.Transcript.toolSeek, systemImage: "arrow.right.to.line") { seek(word, item) }
        }
    }

    private func tap(_ word: TranscriptWord, _ item: MediaItem) {
        switch tool {
        case .cut: state.setWordsCut(!word.isCut, [word.id], in: item.id)
        case .emphasize: state.edit { $0.media[item.id]?.transcript.update(word.id) { $0.isEmphasized.toggle() } }
        case .seek: seek(word, item)
        }
    }

    private func seek(_ word: TranscriptWord, _ item: MediaItem) {
        let clipID = state.document.clips.first { $0.mediaID == item.id && word.start >= $0.sourceStart && word.start < $0.sourceEnd }?.id
        if let time = state.edl.timelineTime(of: SourcePosition(mediaID: item.id, clipID: clipID ?? UUID(), time: word.start)) { state.preview.seek(to: time) }
    }

    private func saveWord() {
        let text = editedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let word = editedWord, let item = state.transcriptItem, !text.isEmpty else { return }
        state.edit { $0.media[item.id]?.transcript.update(word.id) { $0.text = text } }
    }
}

/// The one button for captions, with what to expect and what went wrong.
struct CaptionGenerator: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let words = state.speechSources.reduce(0) { $0 + $1.transcript.count }
        VStack(alignment: .leading, spacing: 6) {
            Button { state.transcribe() } label: { Label(L.Transcript.transcribe, systemImage: "captions.bubble").frame(maxWidth: .infinity) }
                .buttonStyle(.studioPrimary)
                .disabled(state.document.clips.isEmpty || state.job != nil)
            if let job = state.job {
                Text(job.detail.isEmpty ? job.title : job.detail).font(.system(size: 11)).foregroundStyle(StudioTheme.secondary)
            } else if let problem = state.transcriptProblem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.system(size: 11)).foregroundStyle(StudioTheme.danger)
            } else if words > 0 {
                Text(L.Transcript.again(words)).font(.system(size: 11)).foregroundStyle(StudioTheme.secondary)
            } else if WhisperKitService.downloadedFolder(state.whisperModel) == nil {
                Text(L.Transcript.firstTime).font(.system(size: 11)).foregroundStyle(StudioTheme.secondary)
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
            Button { state.restorePauses() } label: { Image(systemName: "arrow.uturn.backward") }.buttonStyle(.studio).accessibilityLabel(L.Transcript.restore)
        }
        .disabled(state.document.clips.isEmpty)
        .padding(.horizontal, 10)
        .frame(height: 50)
        .overlay(alignment: .top) { StudioTheme.separator.frame(height: 1) }
    }

    private func select(_ settings: PauseSettings) {
        state.edit { $0.pauses = settings }
        state.applyPauses()
    }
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

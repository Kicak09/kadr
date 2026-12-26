import SwiftUI
import Translation

/// Subtitles in another language, made on the iPad by the translator of iPadOS
struct TranslationRow: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if #available(iOS 18.0, *) {
            TranslationMenu()
            Text(L.Languages.hint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
        }
    }
}

@available(iOS 18.0, *)
private struct TranslationMenu: View {
    @Environment(AppState.self) private var state
    @State private var configuration: TranslationSession.Configuration?
    @State private var language = ""
    @State private var cues: [CaptionCue] = []
    @State private var isWorking = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Menu {
                ForEach(L.Languages.all, id: \.code) { item in Button(item.name) { translate(to: item.code) } }
            } label: {
                HStack(spacing: 8) { Text(L.Languages.title); if isWorking { ProgressView() } }
            }
            .menuStyle(.button).buttonStyle(.studio)
            .disabled(isWorking || !state.document.hasWords)
            if let problem { Text(problem).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.danger) }
        }
        .translationTask(configuration) { session in
            await work(Unchecked(session))
        }
    }

    private func translate(to code: String) {
        (cues, language, isWorking, problem) = (state.sentences, code, true, nil)
        let new = TranslationSession.Configuration(source: Locale.Language(identifier: "pl"), target: Locale.Language(identifier: code))
        // The same language once more only starts again when it is told to.
        if configuration == new { configuration?.invalidate() } else { configuration = new }
    }

    private func work(_ box: Unchecked<TranslationSession>) async {
        guard isWorking else { return }
        // Only this task ever uses it.
        nonisolated(unsafe) let session = box.value
        do {
            let answers = try await session.translations(from: cues.enumerated().map { TranslationSession.Request(sourceText: $1.text, clientIdentifier: String($0)) })
            var lines = cues.map(\.text)
            for answer in answers { if let index = answer.clientIdentifier.flatMap({ Int($0) }), lines.indices.contains(index) { lines[index] = answer.targetText } }
            state.saveTranslation(lines, of: cues, language: language)
        } catch { problem = L.Languages.failed }
        isWorking = false
    }
}

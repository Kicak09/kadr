import SwiftUI

/// One button that tries the whole app on this iPad.
struct SelfCheckView: View {
    @Environment(AppState.self) private var state
    @State private var results: [SelfCheck.Result] = []
    @State private var task: Task<Void, Never>?

    var body: some View {
        List {
            Section {
                Button { start() } label: { Label(task == nil ? L.Check.start : L.Check.running, systemImage: "checklist") }.disabled(task != nil || state.job != nil)
                Text(L.Check.hint).font(.footnote).foregroundStyle(StudioTheme.secondary)
            }
            if !results.isEmpty {
                Section {
                    ForEach(results) { result in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: symbol(result.state)).foregroundStyle(result.state == .failed ? StudioTheme.danger : StudioTheme.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.title)
                                Text(result.detail).font(.footnote).foregroundStyle(StudioTheme.secondary)
                            }
                        }
                    }
                }
            }
            if task == nil, !results.isEmpty {
                Section { ShareLink(item: report) { Label(L.Check.share, systemImage: "square.and.arrow.up") } }
            }
        }
        .scrollContentBackground(.hidden)
        .background(StudioTheme.panel)
        .navigationTitle(L.Check.title)
        .onDisappear { task?.cancel() }
    }

    private func symbol(_ state: SelfCheck.Result.State) -> String {
        switch state {
        case .passed: "checkmark.circle"
        case .failed: "xmark.circle.fill"
        case .skipped: "minus.circle"
        }
    }

    private var report: String {
        results.map { "\($0.state == .passed ? "OK" : $0.state == .failed ? "BŁĄD" : "--") \($0.title): \($0.detail)" }.joined(separator: "\n")
    }

    private func start() {
        results = []
        state.preview.pause()
        let (document, model) = (state.document, state.whisperModel)
        task = Task {
            await SelfCheck.run(document, speechModel: model) { results.append($0) }
            task = nil
        }
    }
}

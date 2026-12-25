import SwiftUI
import UIKit

/// What to try, what went wrong, and one button that collects everything Claude needs.
struct ScanView: View {
    @Environment(AppState.self) private var state
    @AppStorage(AppState.notesKey) private var notes = ""
    @State private var finished = Guide.finished
    @State private var results: [SelfCheck.Result] = []
    @State private var task: Task<Void, Never>?
    @State private var file: URL?
    @State private var isCopied = false

    var body: some View {
        List {
            Section { Text(L.Scan.intro).font(.footnote).foregroundStyle(StudioTheme.secondary) }
            Section(L.Scan.steps(finished.count, GuideStep.allCases.count)) {
                ForEach(GuideStep.allCases) { step in
                    let isDone = finished.contains(step)
                    row(isDone ? "checkmark.circle.fill" : "circle", isDone ? StudioTheme.accent : StudioTheme.secondary, L.Scan.step(step), L.Scan.how(step))
                }
            }
            Section(L.Scan.notes) {
                TextField(L.Scan.notesHint, text: $notes, axis: .vertical).lineLimit(3...10)
            }
            Section(L.Scan.scan) {
                Button { start() } label: { Label(task == nil ? L.Scan.start : L.Check.running, systemImage: "waveform.path.ecg") }.disabled(task != nil || state.job != nil)
                Button { file = state.writeScan(results) } label: { Label(L.Scan.journalOnly, systemImage: "doc.text") }.disabled(task != nil)
                Text(L.Check.hint).font(.footnote).foregroundStyle(StudioTheme.secondary)
            }
            if task == nil, let file {
                Section(L.Scan.ready) {
                    ShareLink(item: file) { Label(L.Scan.send, systemImage: "square.and.arrow.up") }
                    Button {
                        UIPasteboard.general.string = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
                        isCopied = true
                    } label: { Label(isCopied ? L.Scan.copied : L.Scan.copy, systemImage: "doc.on.doc") }
                    Text(L.Scan.sendHint).font(.footnote).foregroundStyle(StudioTheme.secondary)
                }
            }
            if !results.isEmpty {
                Section(L.Scan.results) {
                    ForEach(results) { result in row(symbol(result.state), result.state == .failed ? StudioTheme.danger : StudioTheme.secondary, result.title, result.detail) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(StudioTheme.panel)
        .navigationTitle(L.Scan.title)
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(task != nil)
        .onAppear {
            finished = Guide.finished
            DiagnosticLog.shared.add("SCAN", "opened on page \(state.page.rawValue) at \(String(format: "%.2f", state.preview.currentTime)) s")
        }
        .onDisappear { task?.cancel() }
    }

    private func row(_ symbol: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.footnote).foregroundStyle(StudioTheme.secondary)
            }
        }
    }

    private func symbol(_ state: SelfCheck.Result.State) -> String {
        switch state {
        case .passed: "checkmark.circle"
        case .failed: "xmark.circle.fill"
        case .skipped: "minus.circle"
        }
    }

    private func start() {
        (results, file, isCopied) = ([], nil, false)
        state.preview.pause()
        let (document, model) = (state.document, state.whisperModel)
        task = Task {
            // The screen must not lock during a long export.
            UIApplication.shared.isIdleTimerDisabled = true
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            DiagnosticLog.shared.add("SCAN", "started")
            await SelfCheck.run(document, speechModel: model) { result in
                results.append(result)
                DiagnosticLog.shared.add("SCAN", "\(result.state) \(result.title): \(result.detail)")
            }
            if !Task.isCancelled { file = state.writeScan(results) }
            task = nil
        }
    }
}

/// The same view on its own, from the top bar.
struct ScanSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScanView().toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.Common.done) { dismiss() } } }
        }
    }
}

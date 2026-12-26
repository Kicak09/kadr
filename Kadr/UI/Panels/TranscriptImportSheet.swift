import SwiftUI
import UniformTypeIdentifiers

struct TranscriptImportSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isPickingFile = false
    /// Waits for the answer whether the corrected words may go
    @State private var replacement: (@MainActor () -> Void)?

    var body: some View {
        let canUse = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && state.transcriptItem != nil && state.job == nil
        StudioSheet(title: L.Transcript.importOrPaste, cancel: (L.Common.cancel, { dismiss() })) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let item = state.transcriptItem { Text("\(L.Transcript.source): \(item.title)").font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
                    Button { isPickingFile = true } label: { Label(L.Transcript.file, systemImage: "doc.text").frame(maxWidth: .infinity) }.buttonStyle(.studio)
                    Text(L.Transcript.fileHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                    StudioTheme.hairline.frame(height: 1).padding(.vertical, 6)
                    HStack {
                        Text(L.Transcript.paste).font(StudioTheme.ui(14, weight: .semibold))
                        Spacer()
                        Button { text = UIPasteboard.general.string ?? text } label: { Label(L.Common.paste, systemImage: "doc.on.clipboard") }.buttonStyle(.studio)
                    }
                    Text(L.Transcript.pasteHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                    TextEditor(text: $text)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .font(StudioTheme.ui(14))
                        .frame(minHeight: 220)
                        .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                        .accessibilityLabel(L.Transcript.paste)
                    HStack {
                        Button(L.Transcript.align) { start(precise: false) }.buttonStyle(.studioPrimary).disabled(!canUse)
                        Button(L.Transcript.refine) { start(precise: true) }.buttonStyle(.studio)
                            .disabled(!canUse || WhisperKitService.downloadedFolder(state.whisperModel) == nil)
                    }
                    Text(L.Transcript.refineHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                }
                .padding(20)
            }
            .background(StudioTheme.panel)
        }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: Self.types) { result in
            guard case .success(let url) = result else { return }
            Task {
                // The file picker has to be gone before a question can appear.
                try? await Task.sleep(for: .milliseconds(600))
                replace {
                    state.importTranscript(url)
                    dismiss()
                }
            }
        }
        // Asked here, so that a pasted text is still there after "Anuluj".
        .confirmationDialog(L.Transcript.replaceTitle, isPresented: Binding(get: { replacement != nil }, set: { if !$0 { replacement = nil } }), titleVisibility: .visible) {
            Button(L.Transcript.replaceYes, role: .destructive) { replacement?(); replacement = nil }
        }
    }

    private func replace(_ action: @escaping @MainActor () -> Void) {
        if state.transcriptItem?.transcript.isEmpty ?? true { action() } else { replacement = action }
    }

    private static let types: [UTType] = ["srt", "vtt"].compactMap { UTType(filenameExtension: $0) } + [.json, .plainText, .text]

    private func start(precise: Bool) {
        replace {
            state.alignPastedText(text, precise: precise)
            dismiss()
        }
    }
}

import SwiftUI
import UniformTypeIdentifiers

struct TranscriptImportSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isPickingFile = false

    var body: some View {
        let canUse = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && state.transcriptItem != nil && state.job == nil
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let item = state.transcriptItem { Text("\(L.Transcript.source): \(item.title)").font(.footnote).foregroundStyle(StudioTheme.secondary) }
                    Button { isPickingFile = true } label: { Label(L.Transcript.file, systemImage: "doc.text").frame(maxWidth: .infinity) }.buttonStyle(.studio)
                    Text(L.Transcript.fileHint).font(.footnote).foregroundStyle(StudioTheme.secondary)
                    Divider().padding(.vertical, 6)
                    HStack {
                        Text(L.Transcript.paste).font(.headline)
                        Spacer()
                        PasteButton(payloadType: String.self) { strings in
                            let pasted = strings.joined(separator: "\n")
                            Task { @MainActor in text = pasted }
                        }
                        .labelStyle(.titleAndIcon)
                    }
                    Text(L.Transcript.pasteHint).font(.footnote).foregroundStyle(StudioTheme.secondary)
                    TextEditor(text: $text)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(minHeight: 220)
                        .background(StudioTheme.raised, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityLabel(L.Transcript.paste)
                    HStack {
                        Button(L.Transcript.align) { start(precise: false) }.buttonStyle(.studioPrimary).disabled(!canUse)
                        Button(L.Transcript.refine) { start(precise: true) }.buttonStyle(.studio)
                            .disabled(!canUse || WhisperKitService.downloadedFolder(state.whisperModel) == nil)
                    }
                    Text(L.Transcript.refineHint).font(.footnote).foregroundStyle(StudioTheme.secondary)
                }
                .padding(20)
            }
            .background(StudioTheme.panel)
            .navigationTitle(L.Transcript.importOrPaste)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L.Common.cancel) { dismiss() } } }
        }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: Self.types) { result in
            guard case .success(let url) = result else { return }
            state.importTranscript(url)
            dismiss()
        }
    }

    private static let types: [UTType] = ["srt", "vtt"].compactMap { UTType(filenameExtension: $0) } + [.json, .plainText, .text]

    private func start(precise: Bool) {
        state.alignPastedText(text, precise: precise)
        dismiss()
    }
}

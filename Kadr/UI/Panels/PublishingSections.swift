import SwiftUI
import UIKit

/// A short list before the export. Every row leads to its place, and none of them stops anything.
struct ExportChecks: View {
    @Environment(AppState.self) private var state
    @State private var showsAll = false

    var body: some View {
        let checks = state.exportChecks(state.usedSources)
        if !checks.isEmpty {
            StudioSection(L.Publish.checks) {
                ForEach(showsAll ? checks : Array(checks.prefix(5))) { check in
                    Button { state.show(check) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: Self.symbol(check.problem)).foregroundStyle(StudioTheme.accent).frame(width: 22)
                            Text(check.text).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text).multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary)
                        }
                        .frame(minHeight: 40).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if checks.count > 5, !showsAll { Button(L.Export.more(checks.count - 5)) { showsAll = true }.buttonStyle(.studio) }
                Text(L.Publish.checksHint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
            }
        }
    }

    private static func symbol(_ problem: ExportCheck.Problem) -> String {
        switch problem {
        case .noSource: "quote.bubble"
        case .noFilm: "film"
        case .missingFile: "questionmark.folder"
        case .sound: "speaker.wave.2"
        case .covered: "iphone"
        }
    }
}

/// Everything that goes beside the film: the description and the list of sources.
struct PublishingSection: View {
    @Environment(AppState.self) private var state
    @AppStorage(AppState.linksKey) private var links = ""
    @State private var isCopied: String?

    /// YouTube takes this many letters.
    private static let longest = 5000

    var body: some View {
        let used = state.usedSources
        let description = state.document.publishingText(used, links: links)
        StudioSection(L.Publish.title) {
            TextField(L.Publish.intro, text: Binding(get: { state.document.intro ?? "" }, set: { text in state.edit("intro") { $0.intro = text.isEmpty ? nil : text } }), axis: .vertical).lineLimit(2...8).studioField()
            TextField(L.Publish.links, text: $links, axis: .vertical).lineLimit(1...6).studioField().textInputAutocapitalization(.never).autocorrectionDisabled()
            Text(L.Publish.linksHint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
            if !description.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L.Publish.preview).font(StudioTheme.ui(12, weight: .semibold)).foregroundStyle(StudioTheme.secondary)
                    Text(description).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text)
                }
                .padding(.vertical, 4)
                if description.count > Self.longest { Text(L.Publish.tooLong(description.count)).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.danger) }
                copy(L.Publish.copy, description)
            }
        }
        StudioSection(L.Publish.list) {
            if used.isEmpty { Text(L.Publish.nothing).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary) } else {
                ForEach(used) { source in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(source.credit?.short ?? source.name).font(StudioTheme.ui(13, weight: .medium)).foregroundStyle(StudioTheme.text)
                        Text(source.clock + (source.credit == nil ? " · " + L.Publish.noSource : "")).font(StudioTheme.ui(12)).foregroundStyle(source.credit == nil ? StudioTheme.accent : StudioTheme.secondary)
                        if let link = source.credit?.webLink { Link(destination: link) { Text(link.absoluteString).font(StudioTheme.ui(12)).lineLimit(1) } }
                    }
                }
                copy(L.Publish.copyList, state.document.sourceReport(used).map(\.text).joined(separator: "\n"))
                Button(L.Publish.pdf) { state.exportSourceList() }.buttonStyle(.studio)
                Text(L.Publish.pdfHint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
            }
        }
    }

    private func copy(_ title: String, _ text: String) -> some View {
        Button { UIPasteboard.general.string = text; isCopied = text } label: { Label(isCopied == text ? L.Scan.copied : title, systemImage: isCopied == text ? "checkmark" : "doc.on.doc") }.buttonStyle(.studio)
    }
}

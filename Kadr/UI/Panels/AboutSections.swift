import SwiftUI
import UIKit

/// Looks for a newer version, and only when somebody taps.
struct UpdateSection: View {
    private enum Stand: Equatable { case unknown, asking, current, found(AppUpdate), failed }

    @State private var stand = Stand.unknown
    @Environment(\.openURL) private var openURL

    var body: some View {
        let info = Bundle.main.infoDictionary
        let installed = info?["CFBundleVersion"] as? String
        StudioSection(L.Update.title) {
            Text(L.Update.installed(info?["CFBundleShortVersionString"] as? String ?? "?")).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
            Button {
                stand = .asking
                Task {
                    do {
                        let newest = try await AppUpdate.fetch()
                        stand = newest.isNewer(than: installed) ? .found(newest) : .current
                    } catch { stand = .failed }
                }
            } label: { Label(stand == .asking ? L.Update.asking : L.Update.check, systemImage: "arrow.triangle.2.circlepath") }
                .buttonStyle(.studio).disabled(stand == .asking)
            switch stand {
            case .unknown, .asking: EmptyView()
            case .current: Text(L.Update.current).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
            case .failed: Text(L.Update.failed).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.danger)
            case .found(let update):
                VStack(alignment: .leading, spacing: 6) {
                    Text(L.Update.found(update.version)).font(StudioTheme.ui(14, weight: .semibold)).foregroundStyle(StudioTheme.text)
                    if !update.notes.isEmpty {
                        Text(L.Update.news).font(StudioTheme.ui(12, weight: .semibold)).foregroundStyle(StudioTheme.secondary)
                        Text(update.notes).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text)
                    }
                }
                .padding(.vertical, 4)
                let hasStore = UIApplication.shared.canOpenURL(AppUpdate.sideStore)
                Button { openURL(hasStore ? AppUpdate.sideStore : AppUpdate.page) } label: { Label(hasStore ? L.Update.openStore : L.Update.openPage, systemImage: "arrow.down.circle") }.buttonStyle(.studioPrimary)
                Text(hasStore ? L.Update.storeHint : L.Update.pageHint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
            }
        }
    }
}

/// Licences of everything in the app that others have made
struct LicencesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var state
    @State private var packFonts: [Licence] = []

    struct Licence: Identifiable {
        var name: String
        var text: String
        var id: String { name }
    }

    /// The files as their authors have published them
    static func bundled(_ file: String) -> String? {
        Bundle.main.url(forResource: file, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }

    private static let code: [Licence] = [("WhisperKit · MIT · Argmax", "WhisperKit-LICENSE"), ("Whisper · MIT · OpenAI", "Whisper-LICENSE"), ("swift-transformers · Apache 2.0 · Hugging Face", "WhisperKit-NOTICES")]
        .compactMap { entry in bundled(entry.1).map { Licence(name: entry.0, text: $0) } }

    private static let fonts: [Licence] = (Bundle.main.urls(forResourcesWithExtension: "txt", subdirectory: "Fonts/Licenses") ?? []).map { $0 as URL }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
        .compactMap { file in (try? String(contentsOf: file, encoding: .utf8)).map { Licence(name: file.lastPathComponent.replacingOccurrences(of: "-OFL.txt", with: ""), text: $0) } }

    var body: some View {
        StudioSheet(title: L.Licences.title, done: (L.Common.done, { dismiss() }), onlyCloses: true) {
            StudioForm {
                StudioSection(L.Licences.speech) { ForEach(Self.code) { LicenceRow(licence: $0) } }
                StudioSection(L.Licences.sounds) {
                    Text(L.Licences.soundsText).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                    if let page = URL(string: "https://creativecommons.org/publicdomain/zero/1.0/") { Link(destination: page) { Text("CC0 1.0").font(StudioTheme.ui(13)) } }
                    let authors = Set(state.audioLibrary.known.values.compactMap { $0.source?.author }.filter { !$0.isEmpty }).sorted()
                    if !authors.isEmpty { Text(L.Licences.authors(authors.joined(separator: ", "))).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
                }
                StudioSection(L.Licences.fonts) { ForEach(Self.fonts) { LicenceRow(licence: $0) } }
                if !packFonts.isEmpty { StudioSection(L.Licences.packFonts) { ForEach(packFonts) { LicenceRow(licence: $0) } } }
            }
        }
        .task { packFonts = await Task.detached(priority: .userInitiated) { PackLibrary.fontLicences().map { Licence(name: $0.font, text: $0.text) } }.value }
    }
}

/// A name that opens its whole text
private struct LicenceRow: View {
    let licence: LicencesSheet.Licence
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { isOpen.toggle() } label: {
                HStack {
                    Text(licence.name).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary).rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .frame(minHeight: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityValue(isOpen ? L.Common.opened : L.Common.closed)
            if isOpen { Text(licence.text).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary) }
        }
    }
}

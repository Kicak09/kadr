import SwiftUI

/// Whose picture or sound this is. Written once, it comes along with the same file into the next film.
struct SourceSection: View {
    let source: SourceCredit?
    /// The insert that can carry its source as a text
    var insert: UUID?
    let set: (SourceCredit) -> Void
    @Environment(AppState.self) private var state

    private func field(_ title: String, _ path: WritableKeyPath<SourceCredit, String>, isLink: Bool = false) -> some View {
        TextField(title, text: Binding(get: { source?[keyPath: path] ?? "" }, set: { text in
            var changed = source ?? SourceCredit()
            guard changed[keyPath: path] != text else { return }
            changed[keyPath: path] = text
            set(changed)
        }), axis: .vertical)
        .font(StudioTheme.ui(13)).studioField()
        .keyboardType(isLink ? .URL : .default)
        .textInputAutocapitalization(isLink ? .never : .sentences)
        .autocorrectionDisabled()
        .accessibilityLabel(title)
    }

    var body: some View {
        InspectorSection(title: L.Sources.title, startsClosed: true) {
            ToggleRow(title: L.Sources.own, isOn: Binding(get: { source?.isOwn == true }, set: { isOwn in
                var changed = source ?? SourceCredit()
                changed.isOwn = isOwn ? true : nil
                set(changed)
            }))
            if source?.isOwn != true {
                field(L.Sources.name, \.title)
                field(L.Sources.author, \.author)
                field(L.Sources.link, \.link, isLink: true)
                if let source, !SourceCredit.clean(source.link).isEmpty, source.webLink == nil { Text(L.Sources.badLink).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.danger) }
                field(L.Sources.licence, \.licence)
                field(L.Sources.note, \.note)
                if let insert {
                    Button { state.signSource(of: insert) } label: { Label(L.Sources.sign, systemImage: "text.below.photo").frame(maxWidth: .infinity) }
                        .buttonStyle(.studio).disabled(source?.short.isEmpty != false)
                }
                Text(L.Sources.hint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            }
        }
    }
}

/// Source of a sound. What the library knows is only shown.
struct SoundSourceSection: View {
    let clip: AudioClip
    @Environment(AppState.self) private var state

    var body: some View {
        let known = state.audioLibrary.sound(of: clip.asset)?.source
        if clip.asset.origin == .user {
            SourceSection(source: clip.source ?? known) { state.setSource($0, of: clip.asset) }
        } else if let known {
            InspectorSection(title: L.Sources.title, startsClosed: true) {
                Text([known.short, known.licence].filter { !$0.isEmpty }.joined(separator: " · ")).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                if let link = known.webLink { Link(destination: link) { Text(known.site ?? known.link).font(StudioTheme.ui(12)) } }
            }
        }
    }
}

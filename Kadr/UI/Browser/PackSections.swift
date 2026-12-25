import SwiftUI
import UniformTypeIdentifiers

/// Looks and effects of the installed packs, below the built-in looks.
struct PackSections: View {
    let gallery: LookGallery
    @Environment(AppState.self) private var state

    var body: some View {
        ForEach(state.packs) { pack in
            if !pack.titles.isEmpty {
                header("\(pack.name): \(L.Packs.titles)")
                CardGrid {
                    ForEach(pack.titles) { title in
                        Button { state.addPackTitle(title) } label: { BrowserCard(image: nil, title: title.name) { TitlePicture(title: title) } }.buttonStyle(.plain)
                    }
                }
            }
            if !pack.graphics.isEmpty {
                header("\(pack.name): \(L.Packs.graphics)")
                CardGrid {
                    ForEach(pack.graphics) { graphic in
                        Button { state.addGraphic(graphic, of: pack) } label: {
                            BrowserCard(image: nil, title: graphic.name) { EffectPicture(url: PackLibrary.effectURL(graphic.file, of: pack), isWhole: true).padding(8) }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if !pack.looks.isEmpty {
                header(pack.name)
                CardGrid {
                    ForEach(pack.looks) { look in
                        Button { state.edit { $0.look = look.look; $0.lookIntensity = 1 } } label: {
                            BrowserCard(image: gallery.pictures[Self.pictureID(look, pack)], title: look.name, isActive: state.document.look == look.look) { EmptyView() }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if !pack.effects.isEmpty {
                header("\(pack.name): \(L.Packs.effects)")
                CardGrid {
                    ForEach(pack.effects) { effect in
                        Button { state.addEffect(effect, of: pack) } label: {
                            BrowserCard(image: nil, title: effect.name) { EffectPicture(url: PackLibrary.effectURL(effect.picture, of: pack)) }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    static func pictureID(_ look: AssetPack.Look, _ pack: AssetPack) -> String { "pack-\(pack.id)-\(look.id)" }

    private func header(_ title: String) -> some View {
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(StudioTheme.text).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
    }
}

private struct TitlePicture: View {
    let title: AssetPack.Title

    var body: some View {
        let style = title.style
        Text(style.isUppercase == true ? title.text.uppercased() : title.text)
            .font(FontLibraryManager.shared.swiftUIFont(style, size: 22))
            .foregroundStyle(Color(style.textColor))
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5)
            .padding(.horizontal, 6)
            .background(style.boxColor.map { Color($0) } ?? .clear)
            .shadow(color: .black.opacity(style.outline == nil ? 0 : 1), radius: 1)
            .rotationEffect(.degrees(title.rotation ?? 0))
            .padding(6)
    }
}

private struct EffectPicture: View {
    let url: URL
    var isWhole = false
    @State private var picture: CGImage?

    var body: some View {
        ZStack { if let picture { Image(decorative: picture, scale: 1).resizable().aspectRatio(contentMode: isWhole ? .fit : .fill) } }
            .task(id: url) { picture = try? await FrameGrabber.picture(at: url, isImage: true, time: 0, maximumSize: 360).value }
    }
}

struct PackImportButton: View {
    @Environment(AppState.self) private var state
    @State private var isPicking = false

    var body: some View {
        Button { isPicking = true } label: { Label(L.Packs.importFile, systemImage: "shippingbox").frame(maxWidth: .infinity) }
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.kadrPack, .zip]) { result in
                if case .success(let url) = result { state.importPack(url) }
            }
    }
}

/// List of packs in the settings.
struct PackSettings: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Section(L.Packs.title) {
            ForEach(state.packs) { pack in
                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.name).foregroundStyle(StudioTheme.text)
                    Text(L.Packs.contents(looks: pack.looks.count, styles: pack.styles.count, titles: pack.titles.count, graphics: pack.graphics.count, fonts: pack.fonts.count, effects: pack.effects.count, sounds: pack.sounds.count))
                        .font(.caption).foregroundStyle(StudioTheme.secondary)
                }
                .swipeActions { Button(L.Common.delete, role: .destructive) { state.deletePack(pack) } }
            }
            PackImportButton()
            Text(L.Packs.hint).font(.footnote).foregroundStyle(StudioTheme.secondary)
        }
    }
}

extension UTType {
    static let kadrPack = UTType(exportedAs: "pl.kadr.pack", conformingTo: .data)
}

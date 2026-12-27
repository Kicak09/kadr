import Foundation

/// The pack "Moje": saved texts, shapes and looks. Saving under the same name replaces.
extension AppState {
    func save(_ change: (inout AssetPack) throws -> Void) {
        do {
            try PackLibrary.updateOwn(change)
            reloadPacks()
            say(L.Packs.templateSaved)
        } catch {
            DiagnosticLog.shared.add("ERROR", "own pack: \(error)")
            message = L.Packs.notSaved(error.localizedDescription)
        }
    }

    func saveTemplate(_ title: TitleClip, named name: String) {
        save { pack in
            pack.titles.removeAll { $0.name == name }
            pack.titles.insert(AssetPack.Title(id: UUID().uuidString.lowercased(), name: name, text: title.text, style: title.style,
                                               rotation: title.transform.base.rotation == 0 ? nil : title.transform.base.rotation, loop: title.loop, countsUp: title.countsUp, motionLength: title.motionLength), at: 0)
        }
    }

    func saveTemplate(_ clip: OverlayClip, named name: String) {
        guard let item = document.media[clip.mediaID], item.kind == .image else { return }
        let words = document.words(on: clip.id).flatMap { title in title.plate.map { PlateText(area: $0.area, sample: title.text, style: title.style, followsTint: $0.followsTint, countsUp: title.countsUp == true) } }
        save { pack in
            let source = AppFolders.media.appendingPathComponent(item.fileName)
            let file = "graphics/\(UUID().uuidString.lowercased()).\(source.pathExtension)"
            try FileManager.default.copyItem(at: source, to: PackLibrary.effectURL(file, of: pack))
            for old in pack.graphics where old.name == name { try? FileManager.default.removeItem(at: PackLibrary.effectURL(old.file, of: pack)) }
            pack.graphics.removeAll { $0.name == name }
            pack.graphics.insert(AssetPack.Graphic(id: UUID().uuidString.lowercased(), name: name, file: file, isWholeFilm: clip.fillsFilm, template: clip, text: words), at: 0)
        }
    }

    func saveLook(named name: String) {
        var look = document.look.scaled(document.lookIntensity)
        save { pack in
            if let table = look.lutFileName {
                // An own copy survives when the pack it came from is deleted.
                let copy = "moje-\(UUID().uuidString.prefix(8)).cube"
                try FileManager.default.copyItem(at: AppFolders.luts.appendingPathComponent(table), to: AppFolders.luts.appendingPathComponent(copy))
                look.lutFileName = copy
            }
            pack.looks.removeAll { $0.name == name }
            pack.looks.insert(AssetPack.Look(id: UUID().uuidString.lowercased(), name: name, look: look), at: 0)
        }
    }

    enum OwnItem { case title(String), graphic(String), look(String), template(String) }

    /// - Parameter name: `nil` deletes
    func changeOwn(_ item: OwnItem, name: String?) {
        do {
            try PackLibrary.updateOwn { pack in
                func change<Value: Identifiable>(_ list: inout [Value], _ id: String, _ path: WritableKeyPath<Value, String>) where Value.ID == String {
                    guard let index = list.firstIndex(where: { $0.id == id }) else { return }
                    if let name { list[index][keyPath: path] = name } else { list.remove(at: index) }
                }
                switch item {
                case .title(let id): change(&pack.titles, id, \.name)
                case .look(let id): change(&pack.looks, id, \.name)
                case .template(let id): change(&pack.templates, id, \.name)
                case .graphic(let id):
                    if name == nil, let graphic = pack.graphics.first(where: { $0.id == id }) { try? FileManager.default.removeItem(at: PackLibrary.effectURL(graphic.file, of: pack)) }
                    change(&pack.graphics, id, \.name)
                }
            }
            reloadPacks()
        } catch { message = L.Packs.notSaved(error.localizedDescription) }
    }

    /// Builds the file for the share sheet.
    func exportOwnPack() {
        do { ownPackFile = try PackLibrary.exportOwn(styles: userRecipes, without: removedGraphics) } catch is AssetPack.Failure { message = L.Packs.nothingToShare } catch { message = L.Packs.notSaved(L.Jobs.reason(error)) }
    }

    func toggleOwnColor(_ color: RGBAColor) {
        if let index = ownColors.firstIndex(of: color) { ownColors.remove(at: index) } else { ownColors = Array(([color] + ownColors).prefix(8)) }
        UserDefaults.standard.set(try? JSONEncoder().encode(ownColors), forKey: "ownColors")
    }
}

import PhotosUI
import SwiftUI

/// Whole films from a template, and templates from whole films.
extension AppState {
    /// A new film: the chosen shots go into the places of the template in the order they were chosen.
    func newFilm(from template: FilmTemplate, of pack: AssetPack, items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        run(L.Jobs.importing) { report in
            var shots: [MediaItem] = []
            var failed: [String] = []
            var reason = ""
            for (index, item) in items.enumerated() {
                report(Double(index) / Double(items.count), "")
                do {
                    let shot = try await MediaImporter.load(item)
                    if shot.kind == .video { shots.append(shot) }
                } catch is CancellationError { throw CancellationError() } catch {
                    failed.append("\(index + 1).")
                    if reason.isEmpty { reason = L.Jobs.reason(error) }
                }
            }
            guard let first = shots.first else { self.message = L.Jobs.notImported(failed.joined(separator: ", "), reason, all: true); return }
            // A shot is never cut into somebody's first word.
            var speech: [UUID: [TimeSpan]] = [:]
            for shot in shots where shot.hasAudio {
                if let spans = try? await AudioAnalyzer.shared.speech(in: AppFolders.media.appendingPathComponent(shot.fileName)) { speech[shot.id] = spans }
            }
            let pictures = try await self.pictures(for: template, of: pack)
            var film = ProjectDocument.fresh(name: self.freeName(template.name))
            film.frameRate = [24, 25, 30, 60].min { abs(Double($0) - first.frameRate) < abs(Double($1) - first.frameRate) } ?? 30
            film.aspect = template.aspect ?? .matching(width: first.width, height: first.height)
            film.aspectIsAutomatic = nil
            film.apply(self.recipe(of: template, pack) ?? .igMinimal, catalog: self.audioLibrary.catalog)
            for shot in shots { film.media[shot.id] = shot }
            film.clips = template.clips(for: shots, speech: speech.compactMapValues { $0.first?.start })
            // The pack only writes down special transitions. Everywhere else the style decides.
            for index in film.clips.indices.dropFirst() {
                let place = template.scene(ofClip: index, count: film.clips.count)
                if template.scenes.indices.contains(place), template.scenes[place].transition == nil, template.scenes[place].clip == nil { film.clips[index].transition = film.motion.defaultTransition }
            }
            template.decorate(&film, pack: pack, media: pictures) { AudioLibraryManager.url(for: $0).map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
            film.refreshAutoSFX(catalog: self.audioLibrary.catalog)
            self.openNew(film)
            self.usedTemplate = template
            self.templateSpeech = speech
            self.transcriptMediaID = first.id
            // All words in one place, so that nothing of the template stays in the film by accident.
            self.sheet = .templateTexts
            if !failed.isEmpty { self.message = L.Jobs.notImported(failed.joined(separator: ", "), reason, all: false) }
        }
    }

    /// Puts style, texts and graphics over the film that is open. Shots keep their length.
    func applyTemplate(_ template: FilmTemplate, of pack: AssetPack) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        run(L.Jobs.importing) { _ in
            let pictures = try await self.pictures(for: template, of: pack)
            let recipe = self.recipe(of: template, pack)
            self.edit { document in
                if let recipe { document.editTimeline { $0.apply(recipe, catalog: self.audioLibrary.catalog) } }
                if let aspect = template.aspect { document.aspect = aspect }
                template.decorate(&document, pack: pack, media: pictures) { AudioLibraryManager.url(for: $0).map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
            }
            self.usedTemplate = nil
            if !template.titles.isEmpty { self.sheet = .templateTexts }
        }
    }

    /// The whole recording in its place, or as long as the template wants it.
    func setWhole(_ isWhole: Bool, _ id: UUID) {
        guard let index = document.clips.firstIndex(where: { $0.id == id }), let item = document.media[document.clips[index].mediaID] else { return }
        let count = document.clips.count
        let made = usedTemplate.map { template in template.clips(for: Array(repeating: item, count: count), speech: templateSpeech.compactMapValues { $0.first?.start })[index] }
        edit { document in
            document.editTimeline { document in
                document.clips.update(id) { clip in
                    let (start, end) = isWhole ? (0, item.duration) : (made?.sourceStart ?? clip.sourceStart, made?.sourceEnd ?? clip.sourceEnd)
                    clip.transform.shiftKeys(by: start - clip.sourceStart)
                    (clip.sourceStart, clip.sourceEnd) = (start, end)
                }
            }
        }
    }

    /// Keeps the build of the open film. The same name replaces.
    func saveFilmTemplate(named name: String) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        save { pack in
            pack.templates.removeAll { $0.name == name }
            // Pictures that only older versions of the template used are not needed any more.
            let used = Set(pack.templates.flatMap { $0.graphics.map(\.graphicID) })
            for graphic in pack.graphics where graphic.isHidden == true && !used.contains(graphic.id) { try? FileManager.default.removeItem(at: PackLibrary.effectURL(graphic.file, of: pack)) }
            pack.graphics.removeAll { $0.isHidden == true && !used.contains($0.id) }

            var known: [UUID: String] = [:]
            // Pictures, and light effects; ordinary inserts belong to one film only.
            for item in document.media.values where document.overlays.contains(where: { $0.mediaID == item.id && (item.kind == .image || $0.blend == .screen) }) {
                let source = AppFolders.media.appendingPathComponent(item.fileName)
                let id = UUID().uuidString.lowercased()
                let file = "graphics/\(id).\(source.pathExtension)"
                try FileManager.default.copyItem(at: source, to: PackLibrary.effectURL(file, of: pack))
                pack.graphics.append(AssetPack.Graphic(id: id, name: item.title, file: file, isHidden: true))
                known[item.id] = id
            }
            pack.templates.insert(FilmTemplate(from: document, name: name, about: L.Templates.own) { known[$0.mediaID] }, at: 0)
        }
        let left = document.overlays.filter { document.media[$0.mediaID]?.kind == .video && $0.blend != .screen }.count
        if left > 0 { message = L.Templates.leftOut(left) }
    }

    /// "Relacja", "Relacja 2" …
    private func freeName(_ name: String) -> String {
        reloadProjects()
        let taken = Set(projectList.map(\.name) + [document.name])
        guard taken.contains(name) else { return name }
        return (2...).lazy.map { "\(name) \($0)" }.first { !taken.contains($0) } ?? name
    }

    private func recipe(of template: FilmTemplate, _ pack: AssetPack) -> EditingRecipePreset? {
        if var recipe = template.recipe {
            if let table = recipe.look.lutFileName, PackLibrary.lut(named: table) == nil { recipe.look.lutFileName = nil }
            return recipe
        }
        return pack.styles.first { $0.id == pack.installedName(template.styleID ?? "") }
    }

    private func pictures(for template: FilmTemplate, of pack: AssetPack) async throws -> [String: MediaItem] {
        var result: [String: MediaItem] = [:]
        for id in Set(template.graphics.map(\.graphicID)) {
            guard let graphic = pack.graphics.first(where: { $0.id == id }) else { continue }
            var item = try await MediaImporter.load(PackLibrary.effectURL(graphic.file, of: pack))
            item.title = "\(graphic.name) (\(pack.name))"
            result[id] = item
        }
        return result
    }
}

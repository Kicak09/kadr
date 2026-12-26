import PhotosUI
import SwiftUI

/// Whole films from a template, and templates from whole films.
extension AppState {
    /// A new film: the chosen shots go into the places of the template in the order they were chosen.
    func newFilm(from template: FilmTemplate, of pack: AssetPack, items: [PhotosPickerItem]) {
        guard !items.isEmpty, !isBusy() else { return }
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
                    failed.append(L.Jobs.file(index + 1))
                    if reason.isEmpty { reason = L.Jobs.reason(error) }
                }
            }
            guard let first = shots.first else { self.message = L.Jobs.notImported(failed.joined(separator: ", "), reason, all: true); return }
            // A shot is never cut into somebody's first word.
            var speech: [UUID: [TimeSpan]] = [:]
            for index in shots.indices where shots[index].hasAudio {
                let shot = shots[index]
                // Blows of a hammer are loud, but they are not words.
                if let isSpoken = await SpeechPresence.shared.isSpoken(AppFolders.media.appendingPathComponent(shot.fileName), duration: shot.duration) { shots[index].soundsLikePlace = !isSpoken }
                guard shots[index].isVoice else { continue }
                if let spans = try? await AudioAnalyzer.shared.speech(in: AppFolders.media.appendingPathComponent(shot.fileName)) { speech[shot.id] = spans }
            }
            let pictures = try await self.pictures(for: template, of: pack)
            var film = ProjectDocument.fresh(name: self.freeName(template.name))
            film.frameRate = first.filmRate
            film.aspect = template.aspect ?? .matching(width: first.width, height: first.height)
            film.aspectIsAutomatic = nil
            film.templateID = template.id
            film.apply(self.recipe(of: template, pack) ?? .igMinimal, catalog: self.audioLibrary.catalog)
            for shot in shots { film.media[shot.id] = shot }
            self.fill(&film, with: shots, template, pack, pictures, speech)
            self.openNew(film)
            self.usedTemplate = template
            self.templateSource = (pack, pictures)
            self.templateSpeech = speech
            self.transcriptMediaID = first.id
            // All words in one place, so that nothing of the template stays in the film by accident.
            self.sheet = .templateTexts
            if !failed.isEmpty { self.message = L.Jobs.notImported(failed.joined(separator: ", "), reason, all: false) }
        }
    }

    private func fill(_ film: inout ProjectDocument, with shots: [MediaItem], _ template: FilmTemplate, _ pack: AssetPack, _ pictures: [String: MediaItem], _ speech: [UUID: [TimeSpan]]) {
        film.clips = template.clips(for: shots, speech: speech.compactMapValues { $0.first?.start })
        // The pack only writes down special transitions. Everywhere else the style decides.
        for index in film.clips.indices.dropFirst() {
            let place = template.scene(ofClip: index, count: film.clips.count)
            if template.scenes.indices.contains(place), template.scenes[place].transition == nil, template.scenes[place].clip == nil { film.clips[index].transition = film.motion.defaultTransition }
        }
        template.decorate(&film, pack: pack, media: pictures) { Self.hasSound($0) }
        film.refreshAutoSFX(catalog: audioLibrary.catalog)
    }

    /// The recordings were chosen in the wrong order: they change places, the texts stay with the places.
    func moveTemplateShot(_ index: Int, by offset: Int) {
        guard let template = usedTemplate, let source = templateSource, document.clips.indices.contains(index), document.clips.indices.contains(index + offset) else { return }
        var shots = document.clips.compactMap { document.media[$0.mediaID] }
        guard shots.count == document.clips.count else { return }
        shots.swapAt(index, index + offset)
        let speech = templateSpeech
        let count = shots.count
        func start(_ item: MediaItem) -> Double? { speech[item.id]?.first?.start }
        // Whole or shortened: a choice made by hand goes along with its recording.
        var choices = document.clips.enumerated().map { index, clip -> Bool? in
            guard let item = document.media[clip.mediaID] else { return nil }
            let isWhole = clip.sourceEnd - clip.sourceStart >= item.duration - 0.05
            let made = template.clips(for: Array(repeating: item, count: count), speech: speech.compactMapValues { $0.first?.start })[index]
            return isWhole == (made.sourceEnd - made.sourceStart >= item.duration - 0.05) ? nil : isWhole
        }
        choices.swapAt(index, index + offset)
        let kept = choices
        edit { document in
            template.refill(&document, pack: source.pack, media: source.pictures, hasSound: Self.hasSound) { fill(&$0, with: shots, template, source.pack, source.pictures, speech) }
            document.editTimeline { document in
                for index in document.clips.indices {
                    guard kept.indices.contains(index), let isWhole = kept[index], let item = document.media[document.clips[index].mediaID] else { continue }
                    document.clips[index].show(template.range(of: item, at: index, count: count, isWhole: isWhole, speech: start(item)))
                }
            }
        }
    }

    private static func hasSound(_ asset: AudioAssetRef) -> Bool { AudioLibraryManager.url(for: asset).map { FileManager.default.fileExists(atPath: $0.path) } ?? false }

    /// Puts style, texts and graphics over the film that is open. Shots keep their length.
    func applyTemplate(_ template: FilmTemplate, of pack: AssetPack) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        run(L.Jobs.importing) { _ in
            let pictures = try await self.pictures(for: template, of: pack)
            let recipe = self.recipe(of: template, pack)
            self.edit { document in
                if let recipe { document.editTimeline { $0.apply(recipe, catalog: self.audioLibrary.catalog) } }
                if let aspect = template.aspect { document.aspect = aspect }
                template.decorate(&document, pack: pack, media: pictures) { Self.hasSound($0) }
            }
            self.usedTemplate = nil
            if !template.titles.isEmpty { self.sheet = .templateTexts }
        }
    }

    /// The template of a film that is opened again. Its pictures are in the film already.
    func findTemplate() {
        guard let id = document.templateID, let pack = packs.first(where: { $0.templates.contains { $0.id == id } }), let template = pack.templates.first(where: { $0.id == id }) else { return }
        var pictures: [String: MediaItem] = [:]
        for (number, place) in template.graphics.enumerated() {
            if let clip = document.overlays.first(where: { $0.templatePlace == number }), let item = document.media[clip.mediaID] { pictures[place.graphicID] = item }
        }
        usedTemplate = template
        templateSource = (pack, pictures)
    }

    /// The whole recording in its place, or as long as the template wants it.
    func setWhole(_ isWhole: Bool, _ id: UUID) {
        guard let index = document.clips.firstIndex(where: { $0.id == id }), let item = document.media[document.clips[index].mediaID], let template = usedTemplate else { return }
        let span = template.range(of: item, at: index, count: document.clips.count, isWhole: isWhole, speech: templateSpeech[item.id]?.first?.start)
        guard let source = templateSource else { edit { $0.editTimeline { $0.clips.update(id) { $0.show(span) } } }; return }
        // The texts of the template find their places again; those of the user move with the film.
        edit { document in
            template.refill(&document, pack: source.pack, media: source.pictures, hasSound: Self.hasSound) { document in
                document.titles.removeAll { $0.isFromTemplate == true }
                document.overlays.removeAll { $0.isFromTemplate == true }
                document.audioClips.removeAll { $0.isFromTemplate == true }
                document.editTimeline { $0.clips.update(id) { $0.show(span) } }
                template.decorate(&document, pack: source.pack, media: source.pictures, hasSound: Self.hasSound)
            }
        }
    }

    /// Keeps the build of the open film. The same name replaces.
    func saveFilmTemplate(named name: String) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        // Another film may be open before all recordings have been heard.
        let film = document
        let silent = speechSources.filter { $0.transcript.isEmpty && $0.isVoice && !$0.isMissing }
        guard !silent.isEmpty else { save(film, as: name, speech: [:]); return }
        run(L.Templates.saving, waits: true) { _ in
            var speech: [UUID: [TimeSpan]] = [:]
            for item in silent {
                speech[item.id] = try? await AudioAnalyzer.shared.speech(in: TranscriptEngine.audioSource(of: item).url).map { item.cameraSpan(of: $0) }
            }
            self.save(film, as: name, speech: speech)
        }
    }

    private func save(_ film: ProjectDocument, as name: String, speech: [UUID: [TimeSpan]]) {
        save { pack in
            pack.templates.removeAll { $0.name == name }
            // Pictures that only older versions of the template used are not needed any more.
            let used = Set(pack.templates.flatMap { $0.graphics.map(\.graphicID) })
            for graphic in pack.graphics where graphic.isHidden == true && !used.contains(graphic.id) { try? FileManager.default.removeItem(at: PackLibrary.effectURL(graphic.file, of: pack)) }
            pack.graphics.removeAll { $0.isHidden == true && !used.contains($0.id) }

            var known: [UUID: String] = [:]
            // A film over the shots belongs to one film only. Its place is kept, with a plain picture that asks for another one.
            let films = film.media.values.filter { item in item.kind == .video && film.overlays.contains { $0.mediaID == item.id && $0.blend != .screen } }
            if !films.isEmpty {
                let id = UUID().uuidString.lowercased()
                try Self.placeholder().write(to: PackLibrary.effectURL("graphics/\(id).png", of: pack))
                pack.graphics.append(AssetPack.Graphic(id: id, name: L.Templates.chooseFilm, file: "graphics/\(id).png", isHidden: true))
                for item in films { known[item.id] = id }
            }
            for item in film.media.values where film.overlays.contains(where: { $0.mediaID == item.id && (item.kind == .image || $0.blend == .screen) }) {
                let source = AppFolders.media.appendingPathComponent(item.fileName)
                let id = UUID().uuidString.lowercased()
                let file = "graphics/\(id).\(source.pathExtension)"
                try FileManager.default.copyItem(at: source, to: PackLibrary.effectURL(file, of: pack))
                pack.graphics.append(AssetPack.Graphic(id: id, name: item.title, file: file, isHidden: true))
                known[item.id] = id
            }
            pack.templates.insert(FilmTemplate(from: film, name: name, about: L.Templates.own, speech: speech) { known[$0.mediaID] }, at: 0)
        }
    }

    /// Stands on the timeline for a film that has to be chosen.
    private static func placeholder() -> Data {
        let size = CGSize(width: 640, height: 360)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            UIColor(white: 0.24, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let symbol = UIImage(systemName: "film", withConfiguration: UIImage.SymbolConfiguration(pointSize: 120))?.withTintColor(UIColor(white: 0.7, alpha: 1), renderingMode: .alwaysOriginal)
            if let symbol { symbol.draw(at: CGPoint(x: (size.width - symbol.size.width) / 2, y: (size.height - symbol.size.height) / 2)) }
        }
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

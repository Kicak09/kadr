import Foundation

/// Packs of looks, styles, fonts, sounds and effects.
extension AppState {
    /// Files opened from Safari, Files or AirDrop.
    func open(_ url: URL) {
        if url.pathExtension.lowercased() == FilmArchive.fileExtension { openFile(url); return }
        if url.pathExtension.lowercased() == AssetPack.fileExtension { importPacks([url]) } else { importRecipe(url) }
    }

    func importPacks(_ urls: [URL]) {
        run(L.Packs.importing, waits: true) { _ in
            var names: [String] = []
            var failed: [String] = []
            for url in urls {
                do {
                    let pack = try await Task.detached(priority: .userInitiated) { try PackLibrary.install(url) }.value
                    names.append(pack.name)
                    self.openPackID = pack.id
                } catch {
                    DiagnosticLog.shared.add("ERROR", "pack: \(error)")
                    let isFull = (error as NSError).code == NSFileWriteOutOfSpaceError || (error as NSError).code == 28
                    failed.append("\(url.lastPathComponent): " + (isFull ? L.Jobs.reason(NSError(domain: NSPOSIXErrorDomain, code: 28)) : L.Packs.failed))
                }
            }
            if !names.isEmpty {
                self.reloadPacks()
                self.browserTab = .packs
            }
            self.message = ((names.isEmpty ? [] : [L.Packs.installed(names.joined(separator: ", "))]) + failed).joined(separator: "\n")
        }
    }

    /// All ready packs come with the app. A newer Kadr brings newer ones; a pack that was deleted stays deleted.
    func installBundledPacks() {
        let defaults = UserDefaults.standard
        var offered = Set(defaults.stringArray(forKey: "bundledPacks") ?? [])
        // Earlier versions brought only this one.
        if defaults.bool(forKey: "starterPack") { offered.insert("nauka") }
        let installed = Dictionary(packs.map { ($0.id, $0.version) }, uniquingKeysWith: max)
        let files = Bundle.main.urls(forResourcesWithExtension: AssetPack.fileExtension, subdirectory: nil)?.map { $0 as URL } ?? []
        Task {
            var hasNew = false
            for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let known = offered
                let result = await Task.detached(priority: .utility) { () -> String? in
                    do {
                        let bundled = try PackLibrary.manifest(of: file)
                        guard bundled.isWanted(installed: installed, offered: known) else { return nil }
                        return try PackLibrary.install(file).id
                    } catch {
                        // Tried again at the next start, for example when there is room on the disk.
                        DiagnosticLog.shared.add("ERROR", "bundled pack \(file.lastPathComponent): \(error)")
                        return nil
                    }
                }.value
                guard let result else { continue }
                hasNew = true
                offered.insert(result)
                defaults.set(offered.sorted(), forKey: "bundledPacks")
            }
            guard hasNew else { return }
            if openPackID == nil { openPackID = "nauka" }
            reloadPacks()
        }
    }

    func deletePack(_ pack: AssetPack) {
        PackLibrary.remove(pack.id)
        reloadPacks()
    }

    /// Lays light over the film from the playhead on.
    func addEffect(_ effect: AssetPack.Effect, of pack: AssetPack) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        // Two packs may have arrows of the same name in other colours.
        let title = "\(effect.name) (\(pack.name))"
        let start = min(preview.currentTime, max(0, edl.duration - 1))
        aside {
            var item = if let known = self.document.media.values.first(where: { $0.title == title && $0.kind == .video }) { known } else {
                try await MediaImporter.load(PackLibrary.effectURL(effect.file, of: pack))
            }
            item.title = title
            var frame = OverlayFrameStyle()
            (frame.springIn, frame.appliesLook, frame.shadow, frame.cornerRadius) = (false, false, 0, 0)
            let clip = OverlayClip(mediaID: item.id, start: start, duration: min(item.duration, max(self.edl.duration - start, 1)), layout: .fullscreen, frame: frame, blend: .screen)
            self.edit { document in
                document.media[item.id] = item
                document.overlays.append(clip)
            }
            self.selection = .overlay(clip.id)
        }
    }

    func addPackTitle(_ template: AssetPack.Title) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        var title = TitleClip(text: template.text, start: preview.currentTime, style: template.style)
        title.transform.base.rotation = template.rotation ?? 0
        (title.loop, title.countsUp, title.motionLength) = (template.loop, template.countsUp, template.motionLength)
        title.style.leader?.fit(document.aspect)
        edit { $0.titles.append(title) }
        selection = .title(title.id)
        showElement(startingAt: title.start, duration: title.duration)
        if matchesFilm { Task { await match(.title(title.id)) } }
    }

    func addGraphic(_ graphic: AssetPack.Graphic, of pack: AssetPack) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        // Two packs may have arrows of the same name in other colours.
        let title = "\(graphic.name) (\(pack.name))"
        let isWhole = graphic.isWholeFilm == true
        let start = isWhole ? 0 : min(preview.currentTime, max(0, edl.duration - 1))
        let film = document.aspect.ratio
        aside {
            let plain = graphic.fitted(to: film)
            let isInk = graphic.hasDarkForm ? await self.isBright(below: plain, at: start) : false
            let graphic = isInk ? graphic.fitted(to: film, isDark: true) : plain
            // An older film may have the drawing from the time before it moved.
            let known = graphic.forms != nil ? nil : self.document.media.values.first { $0.title == title && $0.kind == .image }.flatMap { item in
                graphic.object == nil || (try? Data(contentsOf: AppFolders.media.appendingPathComponent(item.fileName))).flatMap(MovingPicture.init) != nil ? item : nil
            }
            var item = if let known { known } else {
                try MediaImporter.loadPicture(PackLibrary.effectURL(graphic.file, of: pack))
            }
            item.title = title
            var clip = graphic.clip(of: item.id)
            clip.start = start
            clip.fillsFilm = isWhole ? true : nil
            clip.isInk = isInk ? true : nil
            clip.duration = isWhole ? self.edl.duration : min(clip.duration, max(self.edl.duration - start, 1))
            clip.keepClear(of: self.document.aspect, item)
            let added = clip
            let words = graphic.text?.title(on: added)
            self.edit { document in
                document.media[item.id] = item
                document.overlays.append(added)
                if let words { document.titles.append(words) }
            }
            // The words of a card are written next.
            self.selection = words.map { .title($0.id) } ?? .overlay(added.id)
            self.noteGraphic(GraphicItem(graphic: graphic, pack: pack).id)
            self.show(added)
            if self.matchesFilm, graphic.template == nil { await self.match(.overlay(added.id)) }
        }
    }

    /// Small files of the app itself. They do not wait until captions or an export are ready.
    private func aside(_ operation: @escaping @MainActor () async throws -> Void) {
        let film = document.id
        Task {
            do { if film == document.id { try await operation() } } catch { message = error.localizedDescription }
        }
    }
}

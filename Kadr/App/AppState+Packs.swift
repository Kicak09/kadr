import Foundation

/// Packs of looks, styles, fonts, sounds and effects.
extension AppState {
    /// Files opened from Safari, Files or AirDrop.
    func open(_ url: URL) {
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

    /// One pack comes with the app, so the first evening does not start with an empty tab.
    func installStarterPack() {
        // A newer Kadr brings a newer pack; one that was deleted stays deleted.
        let isFirst = !UserDefaults.standard.bool(forKey: "starterPack") && packs.allSatisfy { $0.id == PackLibrary.ownID }
        guard isFirst || packs.contains(where: { $0.id == "nauka" && $0.version < 4 }) else { return }
        guard let file = Bundle.main.url(forResource: "nauka", withExtension: AssetPack.fileExtension) else { return }
        Task {
            guard (try? await Task.detached(priority: .utility, operation: { try PackLibrary.install(file) }).value) != nil else { return }
            UserDefaults.standard.set(true, forKey: "starterPack")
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
        // In a narrow film the line to the point would fall straight down.
        if document.aspect.isVertical, let leader = title.style.leader, abs(leader.x - 0.36) < 0.01 { title.style.leader?.x = 0.2 }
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
        aside {
            var item = if let known = self.document.media.values.first(where: { $0.title == title && $0.kind == .image }) { known } else {
                try await MediaImporter.load(PackLibrary.effectURL(graphic.file, of: pack))
            }
            item.title = title
            var clip = graphic.clip(of: item.id)
            clip.start = start
            clip.fillsFilm = isWhole ? true : nil
            clip.duration = isWhole ? self.edl.duration : min(clip.duration, max(self.edl.duration - start, 1))
            clip.keepClear(of: self.document.aspect, item)
            let added = clip
            self.edit { document in
                document.media[item.id] = item
                document.overlays.append(added)
            }
            self.selection = .overlay(added.id)
            self.showElement(startingAt: start, duration: added.duration)
            if self.matchesFilm, graphic.isColorful != true, graphic.template == nil { await self.match(.overlay(added.id)) }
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

import Foundation

/// Packs of looks, styles, fonts, sounds and effects.
extension AppState {
    /// Files opened from Safari, Files or AirDrop.
    func open(_ url: URL) {
        if url.pathExtension.lowercased() == FilmArchive.fileExtension { openFile(url); return }
        if url.pathExtension.lowercased() == AssetPack.fileExtension { importPacks([url]) } else { importRecipe(url) }
    }

    /// What came is shown in the library at once, so nobody has to look for it.
    func importPacks(_ urls: [URL]) {
        run(L.Packs.importing, waits: true) { _ in
            var new: [AssetPack] = []
            var failed: [String] = []
            for url in urls {
                do {
                    new.append(try await Task.detached(priority: .userInitiated) { try PackLibrary.install(url) }.value)
                } catch {
                    DiagnosticLog.shared.add("ERROR", "pack: \(error)")
                    failed.append("\(url.lastPathComponent): \(Self.reason(error))")
                }
            }
            if !new.isEmpty {
                // Somebody who loads a pack again although all of it was deleted wants to have it back.
                for pack in new where pack.hiding(self.removedGraphics).visibleGraphics.isEmpty { self.forgetRemovals(in: pack.id) }
                self.reloadPacks()
                self.settleFilters()
                // The settings stay open only for what they have to say about a file that did not work.
                if self.sheet == .settings, failed.isEmpty { self.sheet = nil }
                self.show(self.packs.filter { pack in new.contains { $0.id == pack.id } })
            }
            if !failed.isEmpty { self.message = failed.joined(separator: "\n") }
        }
    }

    /// Why a pack could not be used, in plain words
    private static func reason(_ error: any Error) -> String {
        switch error {
        case is ZipArchive.Failure: L.Packs.damaged
        case is AssetPack.Failure, is DecodingError: L.Packs.incomplete
        case let error as NSError where error.code == NSFileWriteOutOfSpaceError || error.code == 28: L.Jobs.reason(NSError(domain: NSPOSIXErrorDomain, code: 28))
        default: L.Packs.damaged
        }
    }

    private func show(_ new: [AssetPack]) {
        guard let first = new.first else { return }
        openPackID = first.id
        if page != .edit { page = .edit }
        let count = new.reduce(0) { $0 + $1.visibleGraphics.count }
        let drawn = new.filter { !$0.visibleGraphics.isEmpty }
        if drawn.isEmpty { showBrowser(.packs) } else {
            openGraphics(of: drawn[0].id)
            // Several packs together are seen without a filter for one of them.
            if drawn.count > 1 { panels.graphicPack = nil }
        }
        say(new.count < 3 ? L.Packs.arrived(new.map(\.name).joined(separator: ", "), graphics: count) : L.Packs.arrivedMany(new.count, graphics: count), seconds: 5)
    }

    /// All ready packs come with the app. A newer Kadr brings newer ones; a pack that was deleted stays deleted.
    func installBundledPacks() {
        let defaults = UserDefaults.standard
        var offered = Set(defaults.stringArray(forKey: "bundledPacks") ?? [])
        // Earlier versions brought only this one.
        if defaults.bool(forKey: "starterPack") { offered.insert("nauka") }
        let installed = Dictionary(packs.map { ($0.id, $0.version) }, uniquingKeysWith: max)
        // Looking into every file takes a while, and they only change together with the app.
        let state = Self.packState(installed)
        guard defaults.string(forKey: Self.packStateKey) != state else { return }
        Task {
            var hasFailed = false
            var hasNew = await retirePacks(offered)
            for (_, file) in PackLibrary.bundled.sorted(by: { $0.key < $1.key }) {
                let known = offered
                let result = await Task.detached(priority: .utility) { () -> (id: String?, isDone: Bool) in
                    do {
                        let bundled = try PackLibrary.manifest(of: file)
                        guard bundled.isWanted(installed: installed, offered: known) else { return (nil, true) }
                        return (try PackLibrary.install(file).id, true)
                    } catch {
                        // Tried again at the next start, for example when there is room on the disk.
                        DiagnosticLog.shared.add("ERROR", "bundled pack \(file.lastPathComponent): \(error)")
                        return (nil, false)
                    }
                }.value
                if !result.isDone { hasFailed = true }
                guard let id = result.id else { continue }
                hasNew = true
                offered.insert(id)
                defaults.set(offered.sorted(), forKey: "bundledPacks")
            }
            if !hasFailed {
                let now = await Task.detached(priority: .utility) { Dictionary(PackLibrary.installed().map { ($0.id, $0.version) }, uniquingKeysWith: max) }.value
                defaults.set(Self.packState(now), forKey: Self.packStateKey)
            }
            guard hasNew else { return }
            if openPackID == nil { openPackID = "nauka" }
            reloadPacks()
            settleFilters()
        }
    }

    private static let packStateKey = "bundledPacksState"

    /// The packs in the app and those on this iPad
    private static func packState(_ installed: [String: Int]) -> String {
        let files = PackLibrary.bundled.map { id, file in
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return "\(id) \(values?.fileSize ?? 0) \(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        }
        // "Moje" changes with every saved element and has nothing to do with the app.
        return (files.sorted() + installed.filter { $0.key != PackLibrary.ownID }.map { "\($0.key) \($0.value)" }.sorted()).joined(separator: "|")
    }

    /// Packs that do not come with the app any more leave once, if nobody uses them. Later they are files like any other.
    private func retirePacks(_ offered: Set<String>) async -> Bool {
        let key = "retiredPacks"
        let done = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        let waiting = offered.subtracting(PackLibrary.bundled.keys).subtracting(done)
        guard !waiting.isEmpty else { return false }
        let packs = packs
        let leaving = packs.filter { waiting.contains($0.id) }
        let gone: [String] = leaving.isEmpty ? [] : await Task.detached(priority: .utility) {
            let work = PackLibrary.savedWork(withCopies: true)
            return leaving.filter { pack in pack.mayRetire(offered: offered, others: packs.filter { $0.id != pack.id }, work: work.isWhole ? work.list : nil) }.map(\.id)
        }.value
        for id in gone {
            PackLibrary.remove(id)
            DiagnosticLog.shared.add("PACK", "retired \(id)")
        }
        UserDefaults.standard.set(done.union(waiting).sorted(), forKey: key)
        return !gone.isEmpty
    }

    // MARK: Deleting and bringing back

    /// Packs of the app that are not on this iPad now
    var missingPacks: [URL] {
        let known = Set(packs.map(\.id))
        return PackLibrary.bundled.filter { !known.contains($0.key) }.sorted { $0.key < $1.key }.map(\.value)
    }

    func restorePacks() { importPacks(missingPacks) }

    func deletePack(_ pack: AssetPack) {
        PackLibrary.remove(pack.id)
        // Loaded again, it is complete again.
        forgetRemovals(in: pack.id)
        reloadPacks()
        settleFilters()
        say(L.Packs.deleted(pack.name))
    }

    /// What is said before a pack is deleted: what goes, what stays, and which films would look or sound different.
    func consequences(of pack: AssetPack) async -> String {
        let film = document
        let others = packs.filter { $0.id != pack.id }
        let work = await Task.detached(priority: .userInitiated) {
            let own = pack.provides(besides: others)
            // The open film may be ahead of its file.
            let open = (try? JSONEncoder().encode(film)).flatMap(PackNeeds.init(json:))
            return (PackLibrary.savedWork(withCopies: false, withOwn: pack.id != PackLibrary.ownID).list + [open].compactMap { $0 }).map { $0.shared(with: own) }.filter { !$0.isEmpty }
        }.value
        func names(_ path: KeyPath<PackNeeds, Set<String>>) -> String? {
            let list = Set(work.filter { !$0[keyPath: path].isEmpty }.map(\.name)).sorted().map { "„\($0)”" }
            return list.isEmpty ? nil : list.joined(separator: ", ")
        }
        var lines = pack.visibleGraphics.isEmpty ? [] : [L.Packs.graphicsGo(pack.visibleGraphics.count)]
        if let films = names(\.fonts) { lines.append(L.Packs.fontsGo(work.reduce(into: Set<String>()) { $0.formUnion($1.fonts) }.sorted().joined(separator: ", "), films)) }
        if let films = names(\.tables) { lines.append(L.Packs.looksGo(films)) }
        if let films = names(\.sounds) { lines.append(L.Packs.soundsGo(films)) }
        if work.isEmpty { lines.append(L.Packs.filmsStay) }
        if PackLibrary.bundled[pack.id] != nil { lines.append(L.Packs.comesBack) }
        return lines.joined(separator: "\n")
    }

    // MARK: Graphics taken out of the library

    private static let removedKey = "removedGraphics"
    static var savedRemovals: Set<String> { Set(UserDefaults.standard.stringArray(forKey: removedKey) ?? []) }
    /// The installed packs as the user has arranged them
    static func readPacks() -> [AssetPack] {
        let removed = savedRemovals
        return PackLibrary.installed().map { $0.hiding(removed) }
    }

    /// They are only left out, so they can come back and stay away also after an update of their pack.
    func removeGraphics(_ items: [GraphicItem]) {
        let ids = GraphicItem.twins(of: items, in: packs).subtracting(removedGraphics)
        guard !ids.isEmpty else { return }
        keepRemovals(removedGraphics.union(ids))
        let removal = PanelState.Removal(text: items.count == 1 ? L.Graphics.removed(items[0].graphic.name) : L.Graphics.removedMany(items.count), ids: ids)
        (panels.pickedGraphics, panels.removal) = (nil, removal)
        Task {
            try? await Task.sleep(for: .seconds(8))
            if panels.removal == removal { panels.removal = nil }
        }
    }

    func undoRemoval() {
        guard let removal = panels.removal else { return }
        panels.removal = nil
        keepRemovals(removedGraphics.subtracting(removal.ids))
    }

    func restoreGraphics() {
        let count = removedCount
        panels.removal = nil
        keepRemovals([])
        say(L.Graphics.restored(count))
    }

    /// Those whose packs are still here
    var removedCount: Int { removedGraphics.isEmpty ? 0 : packs.reduce(0) { $0 + $1.graphics.count { $0.isRemoved == true && $0.isHidden != true } } }

    /// Everything with the name of a group, in the pack that is shown or in all of them
    func graphics(like item: GraphicItem) -> [GraphicItem] {
        GraphicItem.all(in: packs, pack: panels.graphicPack).filter { $0.category == item.category }
    }

    func pick(_ item: GraphicItem) { panels.pickedGraphics?.formSymmetricDifference([item.id]) }

    func removePicked() {
        let picked = panels.pickedGraphics ?? []
        removeGraphics(GraphicItem.every(in: packs).filter { picked.contains($0.id) })
        panels.pickedGraphics = nil
    }

    private func forgetRemovals(in pack: String) { keepRemovals(removedGraphics.filter { !$0.hasPrefix(AssetPack.key("", in: pack)) }) }

    private func keepRemovals(_ ids: Set<String>) {
        guard ids != removedGraphics else { return }
        removedGraphics = ids
        UserDefaults.standard.set(ids.sorted(), forKey: Self.removedKey)
        settleFilters()
    }

    /// A filter for something that is not there any more would leave an empty library.
    private func settleFilters() {
        if let id = panels.graphicPack, packs.first(where: { $0.id == id })?.visibleGraphics.isEmpty != false { panels.graphicPack = nil }
        if let look = panels.graphicLook, !packs.contains(where: { $0.visibleGraphics.contains { $0.look == look } }) { panels.graphicLook = nil }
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
            var ground = Ground.dark
            if graphic.hasDarkForm {
                // Measured where it will stand: moved into the picture and above the captions.
                let picture = try MediaImporter.inspectPicture(PackLibrary.effectURL(plain.file, of: pack))
                var trial = plain.clip(of: picture.id)
                trial.keepClear(of: self.document.aspect, picture)
                trial.keepWhole(in: self.document.aspect, picture, above: self.document.captionsTop)
                ground = await self.ground(below: plain, trial, picture, at: start)
            }
            let isInk = ground == .bright
            let graphic = isInk ? graphic.fitted(to: film, isDark: true) : plain
            // The same name is not enough: a drawing saved again, or a newer pack, has another picture. Charts and writing get another file with every change.
            let isDrawn = graphic.forms != nil || graphic.template?.chart != nil || graphic.template?.writing != nil
            let source = PackLibrary.effectURL(graphic.file, of: pack).path
            let known = isDrawn ? nil : self.document.media.values.first {
                $0.title == title && $0.kind == .image && FileManager.default.contentsEqual(atPath: AppFolders.media.appendingPathComponent($0.fileName).path, andPath: source)
            }
            var item = if let known { known } else {
                try MediaImporter.loadPicture(PackLibrary.effectURL(graphic.file, of: pack))
            }
            item.title = title
            var clip = graphic.clip(of: item.id)
            if clip.chart?.font == nil { clip.chart?.font = self.document.titleStyle.fontID }
            // Half of it over a white shirt: a calm card behind the chart keeps every number readable. The panel takes it away with one tap.
            if ground == .mixed, clip.chart?.ground == ChartSpec.Ground.none { clip.chart?.ground = .dark }
            clip.start = start
            clip.fillsFilm = isWhole ? true : nil
            clip.isInk = isInk ? true : nil
            clip.duration = isWhole ? self.edl.duration : min(clip.duration, max(self.edl.duration - start, 1))
            clip.keepClear(of: self.document.aspect, item)
            clip.keepWhole(in: self.document.aspect, item, above: self.document.captionsTop)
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

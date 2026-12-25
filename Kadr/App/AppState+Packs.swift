import Foundation

/// Packs of looks, styles, fonts, sounds and effects.
extension AppState {
    /// Files opened from Safari, Files or AirDrop.
    func open(_ url: URL) {
        if url.pathExtension.lowercased() == AssetPack.fileExtension { importPack(url) } else { importRecipe(url) }
    }

    func importPack(_ url: URL) {
        run(L.Packs.importing) { _ in
            do {
                let pack = try await Task.detached(priority: .userInitiated) { try PackLibrary.install(url) }.value
                self.reloadPacks()
                self.message = L.Packs.installed(pack.name)
            } catch {
                DiagnosticLog.shared.add("ERROR", "pack: \(error)")
                self.message = L.Packs.failed
            }
        }
    }

    func deletePack(_ pack: AssetPack) {
        PackLibrary.remove(pack.id)
        reloadPacks()
    }

    /// Lays light over the film from the playhead on.
    func addEffect(_ effect: AssetPack.Effect, of pack: AssetPack) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        let start = min(preview.currentTime, max(0, edl.duration - 1))
        run(L.Jobs.importing) { _ in
            var item = if let known = self.document.media.values.first(where: { $0.title == effect.name && $0.kind == .video }) { known } else {
                try await MediaImporter.load(PackLibrary.effectURL(effect.file, of: pack))
            }
            item.title = effect.name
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
        edit { $0.titles.append(title) }
        selection = .title(title.id)
    }

    func addGraphic(_ graphic: AssetPack.Graphic, of pack: AssetPack) {
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        let start = min(preview.currentTime, max(0, edl.duration - 1))
        run(L.Jobs.importing) { _ in
            var item = if let known = self.document.media.values.first(where: { $0.title == graphic.name && $0.kind == .image }) { known } else {
                try await MediaImporter.load(PackLibrary.effectURL(graphic.file, of: pack))
            }
            item.title = graphic.name
            var frame = OverlayFrameStyle()
            (frame.appliesLook, frame.shadow, frame.cornerRadius, frame.scale) = (false, 0, 0, 0.4)
            let clip = OverlayClip(mediaID: item.id, start: start, duration: min(3, max(self.edl.duration - start, 1)), layout: .framed, frame: frame)
            self.edit { document in
                document.media[item.id] = item
                document.overlays.append(clip)
            }
            self.selection = .overlay(clip.id)
        }
    }
}

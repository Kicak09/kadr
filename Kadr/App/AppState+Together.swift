import PhotosUI
import SwiftUI

/// Several elements at once, tracks, cameras and films that travel as one file
extension AppState {
    // MARK: Several elements

    func beginPicking(_ ids: Set<UUID> = []) {
        var ids = ids
        if case .clip(let id) = selection { ids.insert(id) } else if let id = selectedElementID { ids.insert(id) }
        selection = nil
        picked = document.withPartners(ids)
        isPicking = true
    }

    func endPicking() { (isPicking, picked, textSelection) = (false, [], []) }

    func togglePick(_ id: UUID) {
        let group = document.withPartners([id])
        if picked.contains(id) { picked.subtract(group) } else { picked.formUnion(group) }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func pickFromHere() {
        let ids = document.elements(from: preview.currentTime).filter { !isLocked($0) }
        beginPicking(ids)
    }

    func pickEverything() { beginPicking(document.elements(from: 0).filter { !isLocked($0) }) }

    func deletePicked() {
        let ids = picked
        edit { $0.remove(ids) }
        endPicking()
    }

    func copyPicked() {
        let set = document.elements(picked)
        guard !set.isEmpty else { return }
        remember(set)
        endPicking()
    }

    func movePickedHere() {
        let ids = picked
        let time = preview.currentTime
        edit { film in film.shift(ids, by: time - film.elements(ids).start) }
    }

    func givePickedLook() {
        guard let clipboard else { return }
        let ids = picked
        edit { $0.giveLook(of: clipboard, to: ids) }
    }

    // MARK: Tracks

    func isLocked(_ id: UUID) -> Bool {
        guard let lanes = document.lanes, !lanes.locked.isEmpty else { return false }
        if document.clips.contains(where: { $0.id == id }) { return lanes.locked.contains(TimelineLane.video.code) }
        if let clip = document.overlays.first(where: { $0.id == id }) { return lanes.locked.contains((clip.effect == nil ? TimelineLane.overlays : .effects).code) }
        if document.titles.contains(where: { $0.id == id }) { return lanes.locked.contains(TimelineLane.titles.code) }
        return document.audioClips.first { $0.id == id }.map { lanes.locked.contains(TimelineLane($0.lane).code) } ?? false
    }

    func toggleLane(_ lane: TimelineLane) { edit { $0.setLane(lane.code, isOff: !$0.isOff(lane.code)) } }

    func toggleLock(_ lane: TimelineLane) {
        edit { $0.setLane(lane.code, isLocked: !$0.isLocked(lane.code)) }
        if let id = selectedElementID, isLocked(id) { selection = nil }
        picked = picked.filter { !isLocked($0) }
    }

    /// Only this track is heard; the same again brings the others back.
    func listenOnly(to lane: TimelineLane) {
        let others = TimelineLane.allCases.filter { $0.isSound && $0 != lane }
        edit { film in
            let isAlone = others.allSatisfy { film.isOff($0.code) }
            for other in others { film.setLane(other.code, isOff: !isAlone) }
            film.setLane(lane.code, isOff: false)
        }
    }

    // MARK: Cameras

    /// Looks for the place of the recording by its sound, below the recording that is shown now.
    func addCamera(load: @escaping @MainActor () async throws -> MediaItem) {
        guard let main = currentVideo else { message = L.Errors.emptyTimeline; return }
        guard main.hasAudio, !main.isMissing else { message = L.Cameras.noSound; return }
        run(L.Jobs.syncing) { report in
            var item = try await load()
            guard item.kind == .video, item.hasAudio else { throw KadrError.syncFailed }
            report(nil, item.title)
            let first = try await AudioAnalyzer.shared.envelope(of: AppFolders.media.appendingPathComponent(main.fileName))
            let second = try await AudioAnalyzer.shared.envelope(of: AppFolders.media.appendingPathComponent(item.fileName))
            let result = await Task.detached { AudioWaveformSync.align(camera: first, external: second) }.value
            guard let result, result.confidence > 0.35 else { throw KadrError.syncFailed }
            let clocks = await Task.detached { AudioWaveformSync.drift(camera: first, external: second, offset: result.offset) }.value
            item.camera = CameraLink(main: main.id, offset: clocks?.offset ?? result.offset, drift: clocks?.drift)
            let added = item
            self.edit { $0.media[added.id] = added }
            self.say(L.Cameras.ready, undoes: true)
        }
    }

    /// The cameras for the shot under the playhead
    var camerasHere: [MediaItem] { document.cameras(at: preview.currentTime, edl: edl) }

    /// Works while the film runs, as at a mixing desk.
    func showCamera(_ id: UUID?) {
        let time = preview.currentTime
        edit { $0.showCamera(id, from: time) }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    // MARK: Films as files

    func saveAsFile() {
        let film = document
        guard !film.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        guard film.missingMedia.isEmpty else { message = KadrError.missingFile(film.missingMedia[0].title).localizedDescription; return }
        let entries = FontLibraryManager.shared.entries
        let url = AppFolders.exports.appendingPathComponent(AppFolders.fileName(film.name)).appendingPathExtension(FilmArchive.fileExtension)
        run(L.Travel.saving) { report in
            let work = Task.detached(priority: .userInitiated) { () -> [String] in
                let used = PackNeeds(of: film)?.fonts ?? []
                let fonts = entries.filter { used.contains($0.id) }.flatMap { [$0.file, $0.italicFile].compactMap { $0 } }.filter { $0.path.hasPrefix(AppFolders.userFonts.path) }
                try FilmArchive.write(film, fonts: fonts, to: url) { report($0, film.name) }
                return film.lost(besides: Set(entries.map(\.id)))
            }
            let lost = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            self.add(finished: url)
            if !lost.isEmpty { self.message = L.Travel.notInFile(lost.joined(separator: ", ")) }
        }
    }

    func openFile(_ url: URL) {
        if isBusy() { return }
        run(L.Travel.opening) { report in
            let work = Task.detached(priority: .userInitiated) {
                let isScoped = url.startAccessingSecurityScopedResource()
                defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
                return try FilmArchive.read(url) { report($0, url.lastPathComponent) }
            }
            let film: ProjectDocument
            do {
                film = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            } catch let error as FilmArchive.Failure {
                self.message = error == .notAFilm ? L.Travel.notAFilm : L.Travel.damaged
                return
            }
            FontLibraryManager.shared.reload()
            self.audioLibrary.reload()
            let fonts = Set(FontLibraryManager.shared.entries.map(\.id))
            let lost = await Task.detached(priority: .userInitiated) { film.lost(besides: fonts) }.value
            guard self.openNew(film) else { return }
            self.say(L.Travel.opened(film.name))
            if !lost.isEmpty { self.message = L.Travel.notHere(lost.joined(separator: ", ")) }
        }
    }

    // MARK: Subtitles in another language

    /// Whole sentences, because three words by themselves cannot be translated.
    var sentences: [CaptionCue] { CaptionBuilder.cues(from: document.spokenWords(using: edl), maxWords: 16, maxCharacters: 84) }

    func saveTranslation(_ lines: [String], of cues: [CaptionCue], language: String) {
        let url = AppFolders.exports.appendingPathComponent(AppFolders.fileName(document.name) + ".\(language)").appendingPathExtension("srt")
        do {
            try Data(SubtitleExporter.srt(zip(cues, lines).map { ($0.start, $0.end, $1) }).utf8).write(to: url)
            add(finished: url)
        } catch { message = error.localizedDescription }
    }
}

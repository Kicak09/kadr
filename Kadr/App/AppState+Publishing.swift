import Foundation
import UIKit

/// Sources, the description for the film and the short look before the export
extension AppState {
    /// Links that stand below every film
    static let linksKey = "publish.links"

    var usedSources: [UsedSource] {
        document.usedSources(known: { self.audioLibrary.sound(of: $0)?.source }, seconds: { self.audioLibrary.sound(of: $0)?.seconds })
    }

    // MARK: Writing a source down

    func setSource(_ source: SourceCredit, ofMedia id: UUID) {
        let kept = source.isEmpty && source.isOwn != true ? nil : source
        edit("source-\(id)") { $0.media[id]?.source = kept }
        guard let item = document.media[id] else { return }
        let url = AppFolders.media.appendingPathComponent(item.fileName)
        remember("media-\(id)") {
            // Reading the file may wait for the disk.
            guard let mark = await Task.detached(priority: .utility, operation: { SourceMemory.mark(of: url) }).value else { return }
            SourceMemory.keep(kept, for: mark, SourceMemory.mediaKey)
        }
    }

    /// Every use of the sound in this film gets it.
    func setSource(_ source: SourceCredit, of asset: AudioAssetRef) {
        // An empty source stays written down, otherwise the one of the library would come back under the finger.
        edit("source-\(asset.id)") { document in
            for index in document.audioClips.indices where document.audioClips[index].asset.id == asset.id { document.audioClips[index].source = source }
        }
        remember("sound-\(asset.id)") { self.audioLibrary.remember(source, of: asset) }
    }

    /// A moment after the last letter
    private func remember(_ key: String, _ work: @escaping @MainActor () async -> Void) {
        sourceTasks[key]?.cancel()
        sourceTasks[key] = Task {
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { await work() }
        }
    }

    func signSource(of element: UUID) {
        var written: UUID?
        edit { written = $0.sign(element) }
        guard let written, let title = document.titles.first(where: { $0.id == written }) else { return }
        showElement(startingAt: title.start, duration: title.duration)
        say(L.Sources.signed, undoes: true)
    }

    // MARK: List as a file

    func exportSourceList() {
        let url = AppFolders.exports.appendingPathComponent(AppFolders.fileName(document.name + " " + L.Publish.fileEnding)).appendingPathExtension("pdf")
        do {
            try SourcesPDF.data(document.sourceReport(usedSources)).write(to: url, options: .atomic)
            add(finished: url)
        } catch { message = L.Errors.plain(error) }
    }

    // MARK: Before the export

    /// Only what is known already: nothing is measured for it, so it costs no waiting.
    func exportChecks(_ used: [UsedSource]) -> [ExportCheck] {
        var checks = document.missingMedia.map { ExportCheck(id: "file \($0.name)", problem: .missingFile, text: L.Publish.missing($0.title), selection: place(of: $0.media).0, time: place(of: $0.media).1) }
        checks += document.missingSounds.map { name in
            let clip = document.audioClips.first { $0.asset.title == name }
            return ExportCheck(id: "sound \(name)", problem: .missingFile, text: L.Publish.missing(name), selection: clip.map { .audio($0.id) }, time: clip?.start)
        }
        checks += document.exportChecks(used)
        if let mixPeak, mixPeak > 1.12, measuredMix == PreviewStructure(document) { checks.append(ExportCheck(id: "peak", problem: .sound, text: L.Publish.tooLoud)) }
        for clip in document.shown.audioClips where clip.lane.isBed {
            guard let loudness = audioLibrary.sound(of: clip.asset)?.loudness, let distance = document.distanceToVoice(of: clip, loudness: loudness) else { continue }
            if distance <= BedLevel.closest { checks.append(ExportCheck(id: "bed \(clip.id)", problem: .sound, text: L.Publish.coversVoice(clip.asset.title), selection: .audio(clip.id), time: clip.start)) }
            if distance > BedLevel.farthest { checks.append(ExportCheck(id: "bed \(clip.id)", problem: .sound, text: L.Publish.hardlyHeard(clip.asset.title), selection: .audio(clip.id), time: clip.start)) }
        }
        return checks + coveredTexts
    }

    private func place(of media: UUID) -> (TimelineSelection?, Double?) {
        if let clip = document.overlays.first(where: { $0.mediaID == media }) { return (.overlay(clip.id), clip.start) }
        guard let segment = edl.segments.first(where: { $0.mediaID == media }) else { return (nil, nil) }
        return (.clip(segment.clipID), segment.start)
    }

    /// Texts keep away from the buttons of a phone app by themselves, unless somebody has moved them.
    private var coveredTexts: [ExportCheck] {
        guard document.aspect.isPhoneScreen else { return [] }
        let (film, insets) = (document.shown, document.aspect.safeInsets)
        func isCovered(_ box: CGRect?) -> Bool { box.map { insets.covers(left: $0.minX, top: $0.minY, right: $0.maxX, bottom: $0.maxY) } ?? false }
        var checks = film.titles.filter { $0.plate == nil && $0.transform.base != .identity && isCovered(Self.movedBox($0.cue, $0.style, $0.transform.base, film.aspect)) }.map {
            ExportCheck(id: "title \($0.id)", problem: .covered, text: L.Publish.covered($0.text.replacingOccurrences(of: "\n", with: " ")), selection: .title($0.id), time: $0.start)
        }
        if film.captionsVisible, let moved = film.captionTransform, moved != .identity, let cue = captionCues.first(where: { isCovered(Self.movedBox($0, film.captionStyle, moved, film.aspect)) }) {
            checks.append(ExportCheck(id: "captions", problem: .covered, text: L.Publish.coveredCaptions, selection: .captions, time: cue.start))
        }
        return checks
    }

    /// Closes the sheet and shows what was meant.
    func show(_ check: ExportCheck) {
        sheet = nil
        if let time = check.time { showElement(startingAt: time, duration: 1) }
        guard let selection = check.selection else {
            if check.problem == .sound { (page, self.selection, inspectorTab) = (.sound, nil, .audio); reveal(.settings) }
            return
        }
        self.selection = selection
        if check.problem == .noSource { wantedSection = L.Sources.title }
    }
}

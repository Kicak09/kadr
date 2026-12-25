import Foundation

/// Things worth trying before a scan. They tick themselves off.
enum GuideStep: String, CaseIterable, Sendable, Identifiable {
    case addFilm, play, crop, transcribe, cutWords, look, sound, cutout, steady, speed, reels, export
    var id: String { rawValue }

    /// Steps finished by this change of the project.
    static func finished(from before: ProjectDocument, to after: ProjectDocument) -> Set<GuideStep> {
        var steps: Set<GuideStep> = []
        func words(_ document: ProjectDocument) -> Int { document.media.values.reduce(0) { $0 + $1.transcript.count } }
        func cuts(_ document: ProjectDocument) -> Int { document.media.values.reduce(0) { sum, item in sum + item.pauseCuts.count + item.transcript.filter(\.isCut).count } }
        func sounds(_ document: ProjectDocument) -> Int { document.audioClips.filter { !$0.isAutomatic }.count }
        if after.clips.count > before.clips.count { steps.insert(.addFilm) }
        if after.aspect != before.aspect, !before.clips.isEmpty { steps.insert(.crop) }
        if after.clips.map(\.crop) != before.clips.map(\.crop), after.clips.contains(where: { $0.crop != nil }) { steps.insert(.crop) }
        if words(before) == 0, words(after) > 0 { steps.insert(.transcribe) }
        if words(before) > 0, cuts(after) > cuts(before) { steps.insert(.cutWords) }
        if after.look != before.look || after.lookIntensity != before.lookIntensity, !after.clips.isEmpty { steps.insert(.look) }
        if sounds(after) > sounds(before) { steps.insert(.sound) }
        if after.clips.contains(where: { $0.cutout.isActive }), !before.clips.contains(where: { $0.cutout.isActive }) { steps.insert(.cutout) }
        if after.clips.contains(where: { $0.stabilization.isActive }), !before.clips.contains(where: { $0.stabilization.isActive }) { steps.insert(.steady) }
        if after.clips.count == before.clips.count, after.clips.map(\.speed) != before.clips.map(\.speed) { steps.insert(.speed) }
        return steps
    }
}

/// Names the changed parts of a project without their content.
enum ChangeSummary {
    static func areas(from before: ProjectDocument, to after: ProjectDocument) -> String {
        var areas: [String] = []
        func compare<Value: Equatable>(_ name: String, _ path: KeyPath<ProjectDocument, Value>) {
            if before[keyPath: path] != after[keyPath: path] { areas.append(name) }
        }
        func count<Element: Equatable>(_ name: String, _ path: KeyPath<ProjectDocument, [Element]>) {
            let (old, new) = (before[keyPath: path], after[keyPath: path])
            if old != new { areas.append(old.count == new.count ? name : "\(name) \(old.count)->\(new.count)") }
        }
        compare("name", \.name)
        if before.aspect != after.aspect { areas.append("format \(before.aspect.rawValue)->\(after.aspect.rawValue)") }
        if before.recipeID != after.recipeID { areas.append("style") }
        compare("media", \.media)
        count("clips", \.clips)
        count("overlays", \.overlays)
        count("titles", \.titles)
        count("audio", \.audioClips)
        count("markers", \.markers)
        compare("look", \.look)
        compare("lookIntensity", \.lookIntensity)
        compare("captionStyle", \.captionStyle)
        compare("motion", \.motion)
        compare("pauses", \.pauses)
        compare("voice", \.voice)
        compare("ducking", \.ducking)
        return areas.isEmpty ? "other" : areas.joined(separator: ", ")
    }
}

/// Puts everything Claude needs into one text. Names are replaced; recordings and transcripts are not part of it.
struct ScanReport: Sendable {
    var device: String
    var project: ProjectDocument
    var results: [String]
    var notes: String
    var finished: Set<GuideStep>
    var journal: String
    var crashes: [String]
    var privateNames: [String]

    func text() -> String {
        var parts = ["KADR SCAN", device]
        parts.append("## NOTES\n" + (notes.isEmpty ? "none" : notes))
        parts.append("## CHECK\n" + (results.isEmpty ? "not run" : results.joined(separator: "\n")))
        parts.append("## TRIED\n" + GuideStep.allCases.map { "\(finished.contains($0) ? "[x]" : "[ ]") \($0.rawValue)" }.joined(separator: "\n"))
        parts.append("## PROJECT\n" + Self.describe(project))
        parts.append("## JOURNAL\n" + Self.redacted(journal, names: privateNames))
        for crash in crashes { parts.append("## CRASH\n" + String(crash.prefix(60_000))) }
        return parts.joined(separator: "\n\n") + "\n"
    }

    static func describe(_ project: ProjectDocument) -> String {
        var lines = ["format \(project.aspect.rawValue) \(project.frameRate) fps, \(String(format: "%.1f", project.edl.duration)) s, clips \(project.clips.count), overlays \(project.overlays.count), titles \(project.titles.count), sounds \(project.audioClips.count)"]
        for (index, item) in project.media.values.sorted(by: { $0.duration > $1.duration }).enumerated() {
            lines.append("media \(index + 1): \(item.kind.rawValue) \(Int(item.width))x\(Int(item.height)) \(String(format: "%.2f", item.frameRate)) fps \(String(format: "%.1f", item.duration)) s \(item.colorFormat.rawValue)"
                + (item.isCinematic ? " cinematic" : "") + (item.hasAudio ? " audio" : " silent") + ", words \(item.transcript.count), cuts \(item.effectiveCuts.count), reframe \(item.reframePath.count)")
        }
        for (index, clip) in project.clips.enumerated() {
            var used: [String] = []
            if clip.crop != nil { used.append("crop") }
            if clip.fitsWholeFrame { used.append("fit") }
            if clip.cutout.isActive { used.append("cutout \(clip.cutout.mode.rawValue)") }
            if clip.stabilization.isActive { used.append("steady") }
            if clip.speed != ClipSpeed() { used.append("speed") }
            if !clip.transform.isNeutral { used.append("keys \(clip.transform.keys.count)") }
            if !used.isEmpty { lines.append("clip \(index + 1): " + used.joined(separator: ", ")) }
        }
        return lines.joined(separator: "\n")
    }

    /// Longer names first, so a name inside of another one leaves nothing behind.
    static func redacted(_ text: String, names: [String]) -> String {
        Set(names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }).filter { $0.count > 2 }.sorted { ($0.count, $0) > ($1.count, $1) }
            .reduce(text) { $0.replacingOccurrences(of: $1, with: "<name>") }
    }
}

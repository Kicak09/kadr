import Foundation

/// Something the finished film shows or plays, with every time it does
struct UsedSource: Identifiable, Sendable, Equatable {
    enum Kind: Sendable, Equatable { case picture, music, effect }
    var id: String
    var kind: Kind
    var name: String
    /// `nil` = nobody has written it down yet
    var credit: SourceCredit?
    /// In the time of the finished film, without gaps that nobody would notice
    var times: [TimeSpan]
    /// Where it is used first
    var target: TimelineSelection
    /// A photo or film over the shots: here a source is usually expected.
    var isInsert = false

    var clock: String { times.map { TimeFormat.clock($0.start) + "–" + TimeFormat.clock($0.end) }.joined(separator: ", ") }
}

/// One line of the list of sources, for the text and for the PDF
struct ReportLine: Sendable, Equatable {
    enum Style: Sendable { case title, heading, name, detail }
    var text: String
    var style: Style
    var link: URL?
}

/// Something worth a look before the export. It never stands in the way.
struct ExportCheck: Identifiable, Sendable, Equatable {
    enum Problem: Sendable, Equatable { case noSource, noFilm, missingFile, sound, covered }
    var id: String
    var problem: Problem
    var text: String
    var selection: TimelineSelection?
    var time: Double?
}

extension ProjectDocument {
    /// Everything that is seen or heard in the finished film and was not made by the user, in the order of its first moment.
    /// What was cut out, switched off or still waits for its scene is not in it.
    /// - Parameters:
    ///   - known: what the library says about a sound
    ///   - seconds: length of a sound
    func usedSources(known: (AudioAssetRef) -> SourceCredit? = { _ in nil }, seconds: (AudioAssetRef) -> Double? = { _ in nil }) -> [UsedSource] {
        let film = shown
        let edl = film.edl
        let length = edl.duration
        var found: [UsedSource] = []
        func add(_ file: String, _ name: String, _ credit: SourceCredit?, _ kind: UsedSource.Kind, _ from: Double, _ to: Double, _ target: TimelineSelection, isInsert: Bool = false) {
            let span = TimeSpan(start: max(0, from), end: min(length, to))
            guard span.duration > 0.01, credit?.isOwn != true else { return }
            let credit = credit?.isEmpty == false ? credit : nil
            // Two files from one page are one source.
            let id = "\(kind) " + (credit.map { "\($0.short) \($0.link) \($0.licence) \($0.note)" } ?? file)
            if let index = found.firstIndex(where: { $0.id == id }) {
                if span.start < found[index].times[0].start { found[index].target = target }
                found[index].times = TimeSpan.union(found[index].times + [span], joiningGap: 0.1)
                found[index].isInsert = found[index].isInsert || isInsert
            } else { found.append(UsedSource(id: id, kind: kind, name: name, credit: credit, times: [span], target: target, isInsert: isInsert)) }
        }
        let shots = Dictionary(film.clips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for segment in edl.segments {
            // The camera of the user needs no source, so a shot is only named when it has one.
            for id in [segment.mediaID, shots[segment.clipID].flatMap { $0.backdrop.style == .picture ? $0.backdrop.pictureID : nil }].compactMap({ $0 }) {
                guard let item = film.media[id], let credit = item.source, !credit.isEmpty else { continue }
                add(id.uuidString, item.title, credit, .picture, segment.start, segment.end, .clip(segment.clipID))
            }
        }
        for clip in film.overlays where clip.needsFilm != true && clip.effect == nil {
            guard let item = film.media[clip.mediaID] else { continue }
            let isInsert = clip.isInsert && clip.isAngle != true
            guard isInsert || item.source?.isEmpty == false else { continue }
            add(item.id.uuidString, item.title, item.source, .picture, clip.start, clip.fillsFilm == true ? length : clip.end, .overlay(clip.id), isInsert: isInsert)
        }
        for clip in film.audioClips where clip.volume > 0.001 {
            let credit = clip.source ?? known(clip.asset)
            // A commentary is the user's own voice.
            if clip.lane == .narration, credit?.isEmpty != false { continue }
            let rest = clip.loops ? nil : seconds(clip.asset).map { max(0, $0 - clip.sourceStart) }
            let end = clip.start + min(clip.duration ?? .infinity, rest ?? .infinity)
            add(clip.asset.id, clip.asset.title, credit, clip.lane == .sfx ? .effect : .music, clip.start, end, .audio(clip.id))
        }
        return found.sorted { $0.times[0].start < $1.times[0].start }
    }

    // MARK: Text

    /// The list of sources with times and links
    func sourceReport(_ used: [UsedSource]) -> [ReportLine] {
        var lines = [ReportLine(text: name, style: .title), ReportLine(text: L.Publish.reportAbout(TimeFormat.clock(edl.duration)), style: .detail)]
        for (kind, heading) in [(UsedSource.Kind.picture, L.Publish.pictures), (.music, L.Publish.music), (.effect, L.Publish.effects)] {
            let part = used.filter { $0.kind == kind }
            if !part.isEmpty { lines.append(ReportLine(text: heading, style: .heading)) }
            for source in part {
                lines.append(ReportLine(text: source.credit?.short ?? source.name, style: .name))
                lines.append(ReportLine(text: source.clock, style: .detail))
                guard let credit = source.credit else { lines.append(ReportLine(text: L.Publish.noSource, style: .detail)); continue }
                let link = SourceCredit.clean(credit.link)
                if !link.isEmpty { lines.append(ReportLine(text: link, style: .detail, link: credit.webLink)) }
                let licence = SourceCredit.clean(credit.licence)
                if !licence.isEmpty { lines.append(ReportLine(text: L.Publish.licence(licence), style: .detail)) }
                let note = SourceCredit.clean(credit.note)
                if !note.isEmpty { lines.append(ReportLine(text: note, style: .detail)) }
            }
        }
        return lines
    }

    /// Ready to be pasted below the film: own words, chapters, sources, music and the links that stand below every film.
    func publishingText(_ used: [UsedSource], links: String) -> String {
        func line(_ source: UsedSource, _ start: String) -> String? {
            guard let credit = source.credit else { return nil }
            let tail = [SourceCredit.clean(credit.link), SourceCredit.clean(credit.licence)].filter { !$0.isEmpty && $0 != credit.short }
            return ([start + credit.short] + tail).joined(separator: " · ")
        }
        func part(_ heading: String, _ lines: [String]) -> String { lines.isEmpty ? "" : ([heading] + lines).joined(separator: "\n") }
        // Fewer than three chapters are not taken by YouTube.
        let marks = chapters.components(separatedBy: "\n")
        let parts = [
            intro ?? "",
            marks.count < 3 ? "" : part(L.Publish.chapters, marks),
            part(L.Publish.pictures, used.filter { $0.kind == .picture }.compactMap { source in line(source, source.times.map { TimeFormat.clock($0.start) }.joined(separator: ", ") + " ") }),
            // Clicks from a free library would only fill the page.
            part(L.Publish.music, used.filter { $0.kind == .music || $0.kind == .effect && $0.credit?.licence.hasPrefix("CC0") != true }.compactMap { line($0, "") }),
            links
        ]
        return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    // MARK: Text over the insert

    /// A small calm line that names the source for exactly as long as the picture stands there. A second time it follows the picture.
    /// - Returns: the text, `nil` when there is nothing to write
    @discardableResult
    mutating func sign(_ element: UUID) -> UUID? {
        guard let clip = overlays.first(where: { $0.id == element }), let credit = media[clip.mediaID]?.source, credit.isOwn != true, !credit.short.isEmpty else { return nil }
        let (start, end) = (max(0, clip.start), min(clip.fillsFilm == true ? .infinity : clip.end, edl.duration))
        guard end > start else { return nil }
        let text = L.Sources.signature(credit.short.count > 90 ? credit.short.prefix(89) + "…" : credit.short)
        if let index = titles.firstIndex(where: { $0.signs == element }) {
            (titles[index].text, titles[index].start, titles[index].duration) = (text, start, end - start)
            return titles[index].id
        }
        // Above the picture, because the captions stand below.
        let style = CaptionStyle(fontID: captionStyle.fontID, weight: 500, size: 0.03, verticalPosition: aspect.safeInsets.top + 0.03, side: .leading)
        var title = TitleClip(text: text, start: start, duration: end - start, style: style)
        title.signs = element
        titles.append(title)
        return title.id
    }

    // MARK: Before the export

    /// What the film itself shows to be unfinished
    func exportChecks(_ used: [UsedSource]) -> [ExportCheck] {
        overlays.filter { $0.needsFilm == true }.map { ExportCheck(id: "film \($0.id)", problem: .noFilm, text: L.Publish.noFilm(TimeFormat.clock($0.start)), selection: .overlay($0.id), time: $0.start) }
            + used.filter { $0.isInsert && $0.credit == nil }.map { ExportCheck(id: "source \($0.id)", problem: .noSource, text: L.Publish.withoutSource($0.name, TimeFormat.clock($0.times[0].start)), selection: $0.target, time: $0.times[0].start) }
    }
}

extension SafeInsets {
    /// Outside of the part that the phone app leaves free
    func covers(left: Double, top: Double, right: Double, bottom: Double) -> Bool {
        let play = 0.01
        return left < leading - play || right > 1 - trailing + play || top < self.top - play || bottom > 1 - self.bottom + play
    }
}

/// Spreads the lines of a document over its pages.
enum PageLayout {
    static func places(_ heights: [Double], room: Double) -> [(page: Int, y: Double)] {
        var (page, y) = (0, 0.0)
        return heights.map { height in
            if y > 0, y + height > room { (page, y) = (page + 1, 0) }
            defer { y += height }
            return (page, y)
        }
    }
}

import Foundation

/// Reels from a long recording, and the choice between repeated takes.
extension AppState {
    /// Looks for the best parts of the recording under the transcript.
    func findHighlights(length: ClosedRange<Double>, completion: @escaping @MainActor ([Highlight]) -> Void) {
        guard var item = transcriptItem else { message = L.Errors.emptyTimeline; return }
        let unused = document.unusedSpans(of: item.id)
        item.transcript = wordsInFilm(of: item)
        let searched = item
        run(L.Jobs.highlights) { _ in
            let item = searched
            let source = TranscriptEngine.audioSource(of: item)
            // Without usable sound the words alone decide.
            var envelope = item.hasAudio || item.externalAudio != nil ? try? await AudioAnalyzer.shared.envelope(of: source.url) : nil
            if item.externalAudio != nil { envelope = nil }
            let loudness = envelope
            let found = await Task.detached { HighlightFinder.find(in: item.transcript, cuts: item.effectiveCuts + unused, envelope: loudness, length: length) }.value
            completion(found)
            if found.isEmpty { self.message = L.Highlights.none }
        }
    }

    /// What was deleted from the film is not offered again.
    func wordsInFilm(of item: MediaItem) -> [TranscriptWord] {
        let unused = document.unusedSpans(of: item.id)
        return item.transcript.map { word in
            var word = word
            let middle = (word.start + word.end) / 2
            if unused.contains(where: { $0.start <= middle && $0.end > middle }) { word.isCut = true }
            return word
        }
    }

    /// Saves every part as a vertical project of its own with the current style. The open project does not change.
    /// - Parameter withTitle: the first words stand large over the opening seconds
    func createReels(_ highlights: [Highlight], withTitle: Bool, titles: [Double: String], completion: @escaping @MainActor () -> Void) {
        guard let item = transcriptItem, !highlights.isEmpty else { return }
        let base = document
        run(L.Jobs.reels) { report in
            self.newReels = []
            for (index, highlight) in highlights.sorted(by: { $0.span.start < $1.span.start }).enumerated() {
                let share = Double(index) / Double(highlights.count)
                report(share, highlight.title)
                var reel = base.reel(from: highlight, of: item, name: highlight.title)
                if item.width > item.height, item.reframePath.isEmpty {
                    // Only the used part is searched for the speaker.
                    let keys = try await AutoReframer().analyze(url: AppFolders.media.appendingPathComponent(item.fileName), range: highlight.span) { done in
                        report(share + done / Double(highlights.count), highlight.title)
                    }
                    reel.media[item.id]?.reframePath = keys
                }
                if withTitle {
                    var title = TitleClip(text: (titles[highlight.id] ?? highlight.title).trimmingCharacters(in: CharacterSet(charactersIn: ".… ")), start: 0.1, style: reel.titleStyle)
                    title.duration = min(3, reel.edl.duration)
                    if !title.text.isEmpty { reel.titles = [title] }
                }
                reel.refreshAutoSFX(catalog: self.audioLibrary.catalog)
                try Self.encoder.encode(reel).write(to: Self.projectURL(reel.id), options: .atomic)
                self.newReels.insert(reel.id)
            }
            self.reloadProjects()
            Guide.mark([.reels])
            self.message = L.Highlights.created(highlights.count)
            completion()
        }
    }

    func seek(toSource time: Double, of mediaID: UUID) {
        let clip = document.clips.first { $0.mediaID == mediaID && time >= $0.sourceStart && time < $0.sourceEnd }?.id
        if let target = edl.timelineTime(of: SourcePosition(mediaID: mediaID, clipID: clip ?? UUID(), time: time)) { preview.seek(to: target) }
    }

    /// The last four seconds of a moment, and nothing after them
    func playEnd(of span: TimeSpan, in mediaID: UUID) {
        seek(toSource: max(span.start, span.end - 4), of: mediaID)
        let start = preview.currentTime
        let clip = document.clips.first { $0.mediaID == mediaID && span.end - 0.05 >= $0.sourceStart && span.end - 0.05 < $0.sourceEnd }?.id
        let end = edl.timelineTime(of: SourcePosition(mediaID: mediaID, clipID: clip ?? UUID(), time: span.end - 0.05)) ?? start + 4
        preview.play(from: start, to: max(start + 0.5, end))
    }

    // MARK: Takes

    func repeatedTakes() -> [TakeGroup] {
        var seen = Set<UUID>()
        let sources = document.clips.compactMap { clip -> (mediaID: UUID, words: [TranscriptWord])? in
            guard seen.insert(clip.mediaID).inserted, let words = document.media[clip.mediaID]?.transcript, !words.isEmpty else { return nil }
            return (clip.mediaID, words)
        }
        return TakeFinder.groups(in: sources, fillers: document.fillerWords)
    }

    /// Keeps the chosen take of every group and cuts the others.
    func keepTakes(_ groups: [TakeGroup], chosen: [UUID: Int]) {
        edit { document in
            // All of a group at once: the silence between two rejected takes goes as well. Work between two groups stays.
            for group in groups {
                let kept = chosen[group.id] ?? group.best
                var rejected: [UUID: Set<UUID>] = [:]
                for (index, take) in group.takes.enumerated() where index != kept { rejected[take.mediaID, default: []].formUnion(take.words.map(\.id)) }
                for (media, words) in rejected { document.setCut(true, words: words, in: media) }
            }
        }
        report(L.Takes.done(groups.reduce(0) { $0 + $1.takes.count - 1 }))
    }
}

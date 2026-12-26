import Foundation

/// Reels from a long recording, and the choice between repeated takes.
extension AppState {
    /// Looks for the best parts of the recording under the transcript.
    func findHighlights(length: ClosedRange<Double>, completion: @escaping @MainActor ([Highlight]) -> Void) {
        guard let item = transcriptItem else { message = L.Errors.emptyTimeline; return }
        run(L.Jobs.highlights) { _ in
            let source = TranscriptEngine.audioSource(of: item)
            // Without usable sound the words alone decide.
            var envelope = item.hasAudio || item.externalAudio != nil ? try? await AudioAnalyzer.shared.envelope(of: source.url) : nil
            if item.externalAudio != nil { envelope = nil }
            let loudness = envelope
            let found = await Task.detached { HighlightFinder.find(in: item.transcript, cuts: item.effectiveCuts, envelope: loudness, length: length) }.value
            completion(found)
            if found.isEmpty { self.message = L.Highlights.none }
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
            for group in groups {
                let kept = chosen[group.id] ?? group.best
                for (index, take) in group.takes.enumerated() where index != kept {
                    document.setCut(true, words: Set(take.words.map(\.id)), in: take.mediaID)
                }
            }
        }
        message = L.Takes.done(groups.reduce(0) { $0 + $1.takes.count - 1 })
    }
}

extension ProjectDocument {
    /// A new vertical project with one part of a recording and the style of this one.
    func reel(from highlight: Highlight, of item: MediaItem, name: String) -> ProjectDocument {
        var reel = self
        reel.id = UUID()
        reel.name = name
        reel.createdAt = Date()
        reel.modifiedAt = Date()
        reel.aspect = .reels
        reel.media = [item.id: item]
        // A breath before the first word and after the last one.
        // The shot it comes from brings its colour, volume and speed along; frame and movement were made for another format.
        var clip = clips.first { $0.mediaID == item.id && highlight.span.start >= $0.sourceStart - 0.2 && highlight.span.start < $0.sourceEnd } ?? VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: item.duration)
        (clip.id, clip.crop, clip.transform, clip.transition, clip.audioOffset) = (UUID(), nil, TransformTrack(), ClipTransition(), 0)
        (clip.sourceStart, clip.sourceEnd) = (max(0, highlight.span.start - 0.12), min(item.duration, highlight.span.end + 0.3))
        if !clip.speed.curve.isEmpty { clip.speed = ClipSpeed() }
        if let picture = clip.backdrop.pictureID { reel.media[picture] = media[picture] }
        reel.clips = [clip]
        reel.overlays = []
        reel.titles = []
        reel.markers = []
        (reel.parked, reel.displaced) = (nil, nil)
        reel.captionsVisible = true
        // One music and one ambience go along. A commentary was spoken for another place.
        let bed = [AudioLane.music, .ambient].compactMap { lane in reel.audioClips.first { $0.lane == lane } }
        reel.audioClips = bed
        for index in reel.audioClips.indices {
            reel.audioClips[index].sourceStart = reel.audioClips[index].loopStart ?? reel.audioClips[index].sourceStart
            reel.audioClips[index].start = 0
            reel.audioClips[index].duration = nil
        }
        for index in reel.slots.indices { reel.slots[index].mediaID = nil }
        return reel
    }
}

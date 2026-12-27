import Foundation

/// Work with words and pauses of the text page. The timeline uses the part about pauses as well.
extension AppState {
    // MARK: The text

    /// The text of the shown recording or commentary, divided into sentences once per change
    var textPage: TranscriptPage {
        if let clip = shownNarration { return textMemo.page(words: clip.transcript ?? [], shots: nil, pauses: []) }
        guard let item = transcriptItem else { return textMemo.page(words: [], shots: nil, pauses: []) }
        return textMemo.page(words: item.transcript, shots: TimeSpan.union(document.clips.filter { $0.mediaID == item.id }.map(\.sourceRange)), pauses: item.pauses)
    }

    /// The moment of the film in the time of the shown words; `nil` while something else is heard
    func textTime(at time: Double) -> Double? {
        if let clip = shownNarration { return time >= clip.start ? time - clip.start + clip.sourceStart : nil }
        guard let place = edl.source(at: time), place.mediaID == transcriptItem?.id else { return nil }
        return place.time
    }

    func seek(toWord word: TranscriptWord) {
        if let clip = shownNarration { return preview.seek(to: max(0, clip.start + word.start - clip.sourceStart)) }
        guard let item = transcriptItem else { return }
        if let time = edl.timelineTime(of: SourcePosition(mediaID: item.id, clipID: shot(with: word, of: item.id) ?? UUID(), time: word.start)) { preview.seek(to: time) }
    }

    /// Plays these words as they are in the film now.
    func listen(to words: [TranscriptWord]) {
        guard let first = words.first, let last = words.last else { return }
        if let clip = shownNarration {
            let start = max(0, clip.start + first.start - clip.sourceStart)
            return preview.play(from: start, to: start + last.end - first.start + 0.2, asFilmed: true)
        }
        guard let item = transcriptItem else { return }
        func time(_ word: TranscriptWord, _ moment: Double) -> Double? { edl.timelineTime(of: SourcePosition(mediaID: item.id, clipID: shot(with: word, of: item.id) ?? UUID(), time: moment)) }
        guard let start = time(first, first.start) else { return }
        // Of words that are cut out the joint is heard.
        let isGone = words.allSatisfy(\.isCut)
        let end = max(start, time(last, last.end) ?? start)
        preview.play(from: max(0, start - (isGone ? 1.2 : 0.1)), to: end + (isGone ? 1.2 : 0.2), asFilmed: true)
    }

    // MARK: Chosen words

    /// In the order they are spoken; words of another text do not count
    var chosenWords: [TranscriptWord] { textSelection.isEmpty ? [] : textPage.words.filter { textSelection.contains($0.id) } }

    /// Backspace and X on the text page. In a commentary only the caption goes: its sound is cut on the timeline.
    /// - Returns: `false` when no words are chosen
    func deleteChosenWords() -> Bool {
        guard bottomMode == .transcript else { return false }
        let words = chosenWords
        guard !words.isEmpty else { return false }
        let ids = Set(words.map(\.id))
        if shownNarration == nil { cutWords(ids, true) } else { hideWords(ids, true) }
        textSelection = []
        // The first warning about a sentence that is in the film twice says more.
        if note == nil { say(L.Transcript.wordsGone(words.count), undoes: true) }
        return true
    }

    func cutWords(_ ids: Set<UUID>, _ isCut: Bool) {
        guard shownNarration == nil, let item = transcriptItem else { return }
        setWordsCut(isCut, ids, in: item.id)
    }

    /// Only the captions change; picture and voice stay.
    func hideWords(_ ids: Set<UUID>, _ isHidden: Bool) { edit { $0.hideWords(ids, isHidden) } }

    func emphasize(_ ids: Set<UUID>, _ isOn: Bool) { edit { $0.updateWords(ids) { $0.isEmphasized = isOn } } }

    /// Another text for these words. An empty one takes them out of the captions.
    func rewrite(_ words: [TranscriptWord], as text: String) {
        let ids = words.map(\.id)
        if text.split(whereSeparator: \.isWhitespace) != words.flatMap({ $0.text.split(whereSeparator: \.isWhitespace) }) { return rewrite(ids, as: text) }
        // Read and found right: nobody has to look at it again. That is no step of its own.
        if words.contains(where: \.isDoubtful) { amend { $0.updateWords(Set(ids)) { $0.confidence = nil } } }
    }

    func rewriteCaption(_ cue: CaptionCue, as text: String) { rewrite(cue.words.map(\.id), as: text) }

    private func rewrite(_ ids: [UUID], as text: String) {
        if text.contains(where: { !$0.isWhitespace }) { edit { $0.rewrite(ids, as: text) } } else { hideWords(Set(ids), true) }
    }

    // MARK: Single pauses

    /// The pause that was cut out at a red line of the timeline. `nil` = the line stands for another cut.
    func pause(atJoint time: Double) -> SpokenPause? { document.pause(atJoint: time) }

    /// The film around a pause as it is now: with the joint, or with the silence
    func listen(to pause: SpokenPause) {
        let place = max(0, pause.span.start - 0.01)
        let clip = document.clips.first { $0.mediaID == pause.mediaID && place >= $0.sourceStart && place < $0.sourceEnd }?.id
        guard let time = edl.timelineTime(of: SourcePosition(mediaID: pause.mediaID, clipID: clip ?? UUID(), time: place)) else { return }
        preview.play(from: max(0, time - 1.2), to: time + (pause.isCut ? 0 : pause.span.duration) + 1.2, asFilmed: true)
    }

    /// Brings one pause back. It stays when all pauses are cut again, with any limit.
    func restorePause(_ pause: SpokenPause) { edit { $0.setPause(pause, isCut: false) } }

    /// Takes a pause out that was brought back.
    func cutPause(_ pause: SpokenPause) { edit { $0.setPause(pause, isCut: true) } }
}

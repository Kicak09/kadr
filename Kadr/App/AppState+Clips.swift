import AVFoundation
import Foundation
import PhotosUI
import SwiftUI

extension ProjectDocument {
    /// Divides the selected insert, text or sound.
    /// - Returns: `false` when the moment lies outside of it
    mutating func split(_ selection: TimelineSelection, at time: Double) -> Bool {
        func isInside(_ start: Double, _ end: Double) -> Bool { time > start + 0.1 && time < end - 0.1 }
        switch selection {
        case .overlay(let id):
            guard let index = overlays.firstIndex(where: { $0.id == id }), isInside(overlays[index].start, overlays[index].end) else { return false }
            let head = time - overlays[index].start
            var right = overlays[index]
            right.id = UUID()
            (right.start, right.duration) = (time, right.duration - head)
            right.sourceStart += head * right.speed.rate
            (right.isFromTemplate, right.templatePlace) = (nil, nil)  // the template knows one element per place, the other half belongs to the user
            right.transform.shiftKeys(by: -head)
            // One element on the screen: only its real ends move in and out.
            var motion = overlays[index].motion
            if let writing = right.writing {
                let clip = overlays[index]
                (overlays[index].writing, right.writing) = writing.divided(at: head, of: clip.duration, lead: clip.writingLead, exit: clip.writingExit)
            }
            motion.exit = .none
            overlays[index].animation = motion
            motion = right.motion
            motion.entrance = .none
            right.animation = motion
            right.chart?.isAnimated = false
            // Nor does an effect come and go in the middle.
            overlays[index].effect?.fall = 0
            overlays[index].effect?.title = nil
            right.effect?.rise = 0
            right.effect?.title = nil
            overlays[index].duration = head
            overlays.insert(right, at: index + 1)
        case .title(let id):
            guard let index = titles.firstIndex(where: { $0.id == id }), isInside(titles[index].start, titles[index].start + titles[index].duration) else { return false }
            let head = time - titles[index].start
            var right = titles[index]
            right.id = UUID()
            (right.start, right.duration) = (time, right.duration - head)
            right.transform.shiftKeys(by: -head)
            (right.isFromTemplate, right.templatePlace) = (nil, nil)
            titles[index].duration = head
            titles.insert(right, at: index + 1)
        case .audio(let id):
            // The second half of a loop goes on where the first one stopped.
            guard let index = audioClips.firstIndex(where: { $0.id == id }), isInside(audioClips[index].start, audioClips[index].duration.map { audioClips[index].start + $0 } ?? edl.duration) else { return false }
            let head = time - audioClips[index].start
            var right = audioClips[index]
            right.id = UUID()
            right.moveStart(by: head)
            (right.isFromTemplate, right.templatePlace) = (nil, nil)
            (right.fadeIn, right.isAutomatic) = (0, false)
            audioClips[index].duration = head
            (audioClips[index].fadeOut, audioClips[index].isAutomatic) = (0, false)
            audioClips.insert(right, at: index + 1)
        case .clip, .captions: return false
        }
        return true
    }

    /// Shows another part of the same recording in a shot of the same length.
    mutating func slip(_ id: UUID, to start: Double) {
        editPicture { document in
            document.clips.update(id) { clip in
                let length = clip.sourceEnd - clip.sourceStart
                let new = min(max(0, start), max(0, (document.media[clip.mediaID]?.duration ?? clip.sourceEnd) - length))
                clip.transform.shiftKeys(by: new - clip.sourceStart)
                (clip.sourceStart, clip.sourceEnd) = (new, new + length)
            }
        }
    }

    /// Another recording in the same place with the same movement and transition.
    mutating func replace(_ id: UUID, with item: MediaItem) {
        media[item.id] = item
        editPicture { document in
            document.clips.update(id) { clip in
                let length = clip.sourceEnd - clip.sourceStart
                let start = min(max(0, (item.duration - length) / 2), 0.8)
                clip.transform.shiftKeys(by: start - clip.sourceStart)
                (clip.mediaID, clip.sourceStart, clip.sourceEnd) = (item.id, start, min(item.duration, start + length))
                (clip.crop, clip.color, clip.stabilization) = (nil, nil, Stabilization())
            }
        }
    }
}

/// The selected shot of the main track.
extension AppState {
    func slip(_ clip: VideoClip, to start: Double) { edit("slip-\(clip.id)") { $0.slip(clip.id, to: start) } }

    /// Moves the edge of a word, for cuts that catch a syllable. Neighbours never overlap.
    /// How often the word was said in the film; `nil` for a word without letters
    func occurrences(of text: String) -> Int? {
        let wanted = Self.bare(text)
        guard !wanted.core.isEmpty else { return nil }
        return document.allWords.filter { Self.bare($0.text).core.lowercased() == wanted.core.lowercased() }.count
    }

    /// A name that was misheard once was misheard every time.
    func replaceEverywhere(_ old: String, with new: String) {
        let (wanted, fresh) = (Self.bare(old).core.lowercased(), Self.bare(new).core)
        guard !wanted.isEmpty, !fresh.isEmpty else { return }
        edit { document in
            func corrected(_ words: [TranscriptWord]) -> [TranscriptWord] {
                words.map { word in
                    var word = word
                    let parts = Self.bare(word.text)
                    if parts.core.lowercased() == wanted { word.text = parts.lead + fresh + parts.tail }
                    return word
                }
            }
            for id in Array(document.media.keys) {
                let words = corrected(document.media[id]?.transcript ?? [])
                document.media[id]?.transcript = words
            }
            for index in document.audioClips.indices {
                let words = document.audioClips[index].transcript.map(corrected)
                document.audioClips[index].transcript = words
            }
        }
    }

    /// The word without the punctuation around it
    private nonisolated static func bare(_ text: String) -> (lead: String, core: String, tail: String) {
        let isSign: (Character) -> Bool = { !$0.isLetter && !$0.isNumber }
        let lead = String(text.prefix(while: isSign))
        let rest = text.dropFirst(lead.count)
        let tail = String(rest.reversed().prefix(while: isSign).reversed())
        return (lead, String(rest.dropLast(tail.count)), tail)
    }

    /// The sound around a word and the cut next to it
    func listen(to word: TranscriptWord, of media: UUID) {
        let clip = shot(with: word, of: media)
        guard let time = edl.timelineTime(of: SourcePosition(mediaID: media, clipID: clip ?? UUID(), time: word.start)) else { return }
        preview.play(from: max(0, time - 1.2), to: time + word.end - word.start + 1.2)
    }

    func nudge(_ word: UUID, in media: UUID, start: Double, end: Double) {
        edit { document in
            document.editTimeline { document in
                guard let words = document.media[media]?.transcript, let index = words.firstIndex(where: { $0.id == word }) else { return }
                let earliest = index > 0 ? words[index - 1].start + 0.05 : 0
                let latest = index + 1 < words.count ? words[index + 1].end - 0.05 : words[index].end + 1
                let from = max(earliest, words[index].start + start)
                let to = min(latest, words[index].end + end)
                document.media[media]?.transcript[index].start = from
                document.media[media]?.transcript[index].end = max(to, from + 0.05)
                if index > 0, words[index - 1].end > from { document.media[media]?.transcript[index - 1].end = from }
                if index + 1 < words.count, words[index + 1].start < to { document.media[media]?.transcript[index + 1].start = to }
                document.media[media]?.closeJoints()
            }
        }
    }

    func replaceClip(_ id: UUID, with item: PhotosPickerItem) {
        run(L.Jobs.importing) { _ in
            let item = try await MediaImporter.load(item)
            if item.kind == .video { self.edit { $0.replace(id, with: item) } }
        }
    }

    func replaceClip(_ id: UUID, withMedia mediaID: UUID) {
        if let item = document.media[mediaID] { edit { $0.replace(id, with: item) } }
    }

    // MARK: Colour of one shot

    /// The other shots with their numbers, to choose the one that looks right
    func otherShots(than id: UUID) -> [(id: UUID, name: String)] {
        document.clips.enumerated().filter { $0.element.id != id }.map { ($0.element.id, "\($0.offset + 1). \(document.media[$0.element.mediaID]?.title ?? "")") }
    }

    /// Brightness, white balance and saturation like in the shot before (or after, for the first one).
    /// - Parameter other: the shot to follow; `nil` = the neighbour
    func matchColor(of id: UUID, to other: UUID? = nil) {
        guard let index = document.clips.firstIndex(where: { $0.id == id }), document.clips.count > 1 else { return }
        let clip = document.clips[index]
        let model = document.clips.first { $0.id == other } ?? document.clips[index > 0 ? index - 1 : 1]
        run(L.Jobs.colors) { _ in
            guard let own = await self.statistics(clip.mediaID, from: clip.sourceStart, to: clip.sourceEnd), let wanted = await self.statistics(model.mediaID, from: model.sourceStart, to: model.sourceEnd) else { throw KadrError.cannotReadFrames }
            let color = ClipColor.matching(own, to: wanted, adjusted: model.color ?? ClipColor())
            self.edit { $0.clips.update(id) { $0.color = color } }
        }
    }

    /// An insert like the shot it covers.
    func matchColor(ofInsert id: UUID) {
        guard let clip = document.overlays.first(where: { $0.id == id }), let below = edl.source(at: clip.start), let model = document.clips.first(where: { $0.id == below.clipID }) else { return }
        run(L.Jobs.colors) { _ in
            guard let own = await self.statistics(clip.mediaID, from: clip.sourceStart, to: clip.sourceStart + clip.duration * clip.speed.rate),
                  let wanted = await self.statistics(model.mediaID, from: model.sourceStart, to: model.sourceEnd) else { throw KadrError.cannotReadFrames }
            let color = ClipColor.matching(own, to: wanted, adjusted: model.color ?? ClipColor())
            self.edit { $0.overlays.update(id) { $0.color = color } }
        }
    }

    /// Moves one edge of a shot by whole frames of the film.
    func stepEdge(of id: UUID, isStart: Bool, frames: Int) {
        let seconds = Double(frames) / Double(max(1, document.frameRate))
        edit("edge-\(id)-\(isStart)") { document in
            document.moveEdge(of: id, isStart: isStart, by: seconds)
        }
        guard let place = document.clips.firstIndex(where: { $0.id == id }) else { return }
        let pieces = edl.segments.filter { $0.clipID == document.clips[place].id }
        if let first = pieces.first, let last = pieces.last { preview.showAfterBuild(isStart ? first.start + first.head : max(first.start, last.end - last.tail - 1 / Double(max(1, document.frameRate)))) }
    }

    /// How long a sound can last from its start: a commentary or an effect ends with its file, only a bed goes on to the end of the film.
    func soundRoom(_ clip: AudioClip) -> Double {
        guard !(clip.lane.isBed && clip.loops), let url = AudioLibraryManager.url(for: clip.asset) else { return .infinity }
        // Asked at every step of a drag, so every file is opened once.
        if let known = soundLengths[url] { return max(0.1, known - clip.sourceStart) }
        guard let file = try? AVAudioFile(forReading: url) else { return .infinity }
        let length = Double(file.length) / file.processingFormat.sampleRate
        soundLengths[url] = length
        return max(0.1, length - clip.sourceStart)
    }

    /// The same single frames for a sound
    func stepSound(_ id: UUID, isStart: Bool, frames: Int) {
        let seconds = Double(frames) / Double(max(1, document.frameRate))
        let film = edl.duration
        let room = document.audioClips.first { $0.id == id }.map(soundRoom) ?? .infinity
        edit("sound-edge-\(id)-\(isStart)") { document in
            document.audioClips.update(id) { clip in
                let length = min(clip.duration ?? film - clip.start, room)
                if isStart {
                    clip.moveStart(by: min(max(seconds, -clip.sourceStart, -clip.start), length - 0.1))
                } else { clip.duration = min(max(0.1, length + seconds), room) }
                clip.isAutomatic = false
            }
        }
    }

    /// The quick way to cut: the shot below the playhead loses what lies before or behind it. A chosen insert, text or sound goes first.
    func trimHere(isStart: Bool) {
        guard !isPicking, !document.clips.isEmpty else { return }
        switch selection {
        case .overlay, .title, .audio: trimToPlayhead(isStart: isStart)
        case .clip, .captions, nil:
            guard let id = edl.source(at: preview.currentTime)?.clipID else { return }
            guard !isLocked(id) else { say(L.Timeline.isLocked); return }
            trimShot(id, isStart: isStart)
        }
    }

    private func trimShot(_ id: UUID, isStart: Bool) {
        guard let shot = document.clips.first(where: { $0.id == id }), let place = edl.source(at: preview.currentTime), place.clipID == id else { message = L.Timeline.trimOutside; return }
        let pieces = edl.segments.filter { $0.clipID == id }
        guard let first = pieces.first, let last = pieces.last else { return }
        let way = shot.map.time(ofSource: place.time) - shot.map.time(ofSource: isStart ? first.sourceStart : last.sourceEnd)
        // The line stands at this edge already.
        guard abs(way) > 0.5 / Double(max(1, document.frameRate)) else { say(L.Timeline.noSplit); return }
        edit { $0.moveEdge(of: id, isStart: isStart, by: way) }
        // A start moves everything behind it to the left.
        if isStart, let first = edl.segments.first(where: { $0.clipID == id }) { preview.showAfterBuild(first.start + first.head) }
    }

    /// Begins or ends the chosen element where the playhead stands.
    func trimToPlayhead(isStart: Bool) {
        let time = preview.currentTime
        switch selection {
        case .clip(let id): trimShot(id, isStart: isStart)
        case .overlay(let id):
            setEdgeHere(id, isStart)
        case .title(let id):
            setEdgeHere(id, isStart)
        case .audio(let id):
            guard let clip = document.audioClips.first(where: { $0.id == id }) else { return }
            let room = soundRoom(clip)
            // The end may move to the right as well, as far as the sound goes.
            guard isStart ? time < min(edl.duration, clip.start + min(clip.duration ?? .infinity, room)) - 0.05 : time > clip.start + 0.05 else { message = isStart ? L.Timeline.startOutside : L.Timeline.endOutside; return }
            edit { document in
                document.audioClips.update(id) { new in
                    if isStart {
                        new.moveStart(by: max(time - clip.start, -clip.sourceStart))
                    } else { new.duration = min(time - clip.start, room) }
                    new.isAutomatic = false
                }
            }
        case .captions, nil: break
        }
    }

    /// Shorter or longer: the end of an insert or a title comes to the playhead from either side.
    private func setEdgeHere(_ id: UUID, _ isStart: Bool) {
        let time = preview.currentTime
        var isDone = false
        edit { isDone = $0.setEdge(of: id, isStart: isStart, to: time) }
        if !isDone { message = isStart ? L.Timeline.startOutside : L.Timeline.endOutside } else if let span = selectedSpan { say(L.Again.lasts(TimeFormat.decimal(span.duration))) }
    }

    /// Name of the chosen element for the panel. Captions belong to the film.
    var selectedElement: (kind: String, name: String)? {
        switch selection {
        case .clip(let id):
            document.clips.firstIndex { $0.id == id }.map { ("\(L.Timeline.shotName) \($0 + 1)", document.media[document.clips[$0].mediaID]?.title ?? "") }
        case .overlay(let id):
            document.overlays.first { $0.id == id }.map { clip in clip.effect.map { (L.Effects.element, L.Effects.name($0.kind)) } ?? (L.Timeline.overlayName, document.shownName(of: clip)) }
        case .title(let id):
            document.titles.first { $0.id == id }.map { (L.Tool.title, $0.text.split(whereSeparator: \.isNewline).joined(separator: " ")) }
        case .audio(let id):
            document.audioClips.first { $0.id == id }.map { (L.Tool.sound, $0.asset.title) }
        case .captions, nil: nil
        }
    }

    // MARK: Inserts

    /// Moves one edge of an insert by whole frames; the rest of its picture stays where it is.
    func stepInsertEdge(of id: UUID, isStart: Bool, frames: Int) {
        let seconds = Double(frames) / Double(max(1, document.frameRate))
        edit("insert-edge-\(id)-\(isStart)") { document in
            let length = document.overlays.first { $0.id == id }.flatMap { document.media[$0.mediaID] }.flatMap { $0.kind == .video ? $0.duration : nil }
            document.overlays.update(id) { clip in
                let rate = max(clip.speed.rate, 0.1)
                if isStart {
                    let shift = min(max(seconds, -clip.start, length == nil ? -.infinity : -clip.sourceStart / rate), clip.duration - 0.1)
                    clip.start += shift
                    clip.duration -= shift
                    clip.transform.shiftKeys(by: -shift)
                    if length != nil { clip.sourceStart += shift * rate }
                } else {
                    clip.duration = max(0.1, min(clip.duration + seconds, length.map { ($0 - clip.sourceStart) / rate } ?? .infinity))
                }
            }
        }
        if let clip = document.overlays.first(where: { $0.id == id }) { preview.showAfterBuild(isStart ? clip.start : clip.end - 1 / Double(max(1, document.frameRate))) }
    }

    /// Another picture or film with the same place, frame and movement.
    func replaceInsert(_ id: UUID, with photo: PhotosPickerItem) {
        run(L.Jobs.importing, waits: true) { _ in self.replaceInsert(id, with: try await MediaImporter.load(photo)) }
    }

    func replaceInsert(_ id: UUID, with item: MediaItem) {
        var wanted = 0.0
        edit { document in
            document.media[item.id] = item
            wanted = document.overlays.first { $0.id == id }?.duration ?? 0
            document.overlays.update(id) { clip in
                (clip.mediaID, clip.sourceStart, clip.crop, clip.color, clip.needsFilm) = (item.id, 0, nil, nil, nil)
                guard item.kind == .video else { return }
                let rate = max(clip.speed.rate, 0.1)
                clip.duration = min(clip.duration, item.duration / rate)
                // The first second is often the hand that has just pressed the button.
                clip.sourceStart = max(0, min((item.duration - clip.duration * rate) / 2, 0.8))
            }
        }
        if let clip = document.overlays.first(where: { $0.id == id }), clip.duration < wanted - 0.15 { message = L.Templates.tooShort(TimeFormat.decimal(clip.duration), TimeFormat.decimal(wanted)) }
    }

    func slipInsert(_ id: UUID, to start: Double) { edit("slip-\(id)") { $0.overlays.update(id) { $0.sourceStart = max(0, start) } } }

    /// Lays a picture or film over exactly these words.
    func cover(_ words: [UUID], of mediaID: UUID, with photo: PhotosPickerItem) {
        run(L.Jobs.importing, waits: true) { _ in self.cover(words, of: mediaID, with: try await MediaImporter.load(photo)) }
    }

    func cover(_ words: [UUID], of mediaID: UUID, with item: MediaItem) {
        let wanted = Set(words)
        // A sentence that is also in the opening of the film stands there twice: the shot under the playhead wins.
        let spoken = (document.media[mediaID]?.transcript ?? []).filter { wanted.contains($0.id) && !$0.isCut }
        // Otherwise it belongs to the place where the sentence is told, not to the hook.
        let shots = document.clips.filter { clip in clip.mediaID == mediaID && spoken.contains { $0.start < clip.sourceEnd && $0.end > clip.sourceStart } }
        let current = edl.source(at: preview.currentTime)?.clipID
        let shot = shots.first { $0.id == current && preview.currentTime > 0.05 } ?? shots.max { $0.sourceEnd - $0.sourceStart < $1.sourceEnd - $1.sourceStart }
        guard let shot, let place = document.clips.firstIndex(where: { $0.id == shot.id }) else { message = L.Transcript.nothingToCover; return }
        // A shot that was split for a step closer is still one sentence.
        var (left, right) = (place, place)
        func continues(_ a: Int, _ b: Int) -> Bool {
            guard document.clips.indices.contains(a), document.clips.indices.contains(b) else { return false }
            return document.clips[b].mediaID == mediaID && document.clips[a].mediaID == mediaID && document.clips[b].sourceStart >= document.clips[a].sourceEnd - 0.05
        }
        while continues(left - 1, left), spoken.contains(where: { $0.start < document.clips[left - 1].sourceEnd - 0.01 }) { left -= 1 }
        while continues(right, right + 1), spoken.contains(where: { $0.end > document.clips[right + 1].sourceStart + 0.01 }) { right += 1 }
        let (opening, closing) = (document.clips[left], document.clips[right])
        let times = spoken.filter { $0.start < closing.sourceEnd && $0.end > opening.sourceStart }
        guard let start = times.first?.start, let end = times.last?.end,
              let from = edl.timelineTime(of: SourcePosition(mediaID: mediaID, clipID: opening.id, time: max(start, opening.sourceStart))),
              let to = edl.timelineTime(of: SourcePosition(mediaID: mediaID, clipID: closing.id, time: min(end, closing.sourceEnd) - 0.001)), to > from
        else { message = L.Transcript.nothingToCover; return }
        let first = (start: from, end: to)
        let length = max(first.end - first.start, 0.5)
        var clip = OverlayClip(mediaID: item.id, start: first.start, duration: item.kind == .image ? length : min(length, item.duration), layout: .fullscreen, frame: document.overlayFrame)
        // Not the first second: there the hand still lets go of the button.
        if item.kind == .video { clip.sourceStart = min(max(0, item.duration - clip.duration) / 2, 0.8) }
        let added = clip
        edit { document in
            document.media[item.id] = item
            document.overlays.append(added)
        }
        selection = .overlay(added.id)
        preview.seek(to: added.start)
    }

    /// Photos and films of this project that can lie over a sentence
    func coverChoices(besides mediaID: UUID) -> [MediaItem] {
        let drawings = Set(document.overlays.filter { !$0.isInsert }.map(\.mediaID))
        return document.media.values.filter { $0.id != mediaID && !$0.isMissing && !drawings.contains($0.id) }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// A strong sentence as the opening of the film. Its place in the middle stays.
    func putFirst(_ words: Set<UUID>, of media: UUID) {
        var made: UUID?
        edit { made = $0.putFirst(words: words, of: media) }
        guard let made else { message = L.Transcript.nothingToCover; return }
        selection = .clip(made)
        preview.showAfterBuild(0)
        say(L.Transcript.isFirst, undoes: true)
    }

    private func statistics(_ mediaID: UUID, from start: Double, to end: Double) async -> LookStatistics? {
        guard let item = document.media[mediaID] else { return nil }
        var pixels: [SIMD3<Float>] = []
        for part in [0.2, 0.5, 0.8] {
            guard let picture = try? await FrameGrabber.picture(of: item, at: start + (end - start) * part, maximumSize: 240) else { continue }
            pixels += await Task.detached(priority: .userInitiated) { AutoLookAnalyzer.linearPixels(of: picture.value) }.value
        }
        return LookStatistics(linearPixels: pixels)
    }

    // MARK: Narration

    /// Ends a running recording and lays it into the film. Nothing that was said gets lost.
    func finishRecording() { if recorder != nil { toggleRecording() } }

    /// A call, an alarm or another app. What was said so far is kept.
    func interruptRecording() {
        guard recorder != nil else { return }
        if toggleRecording() { message = L.Audio.recordingInterrupted }
    }

    /// - Returns: `false` when a finished recording could not be kept
    @discardableResult
    func toggleRecording() -> Bool {
        if let recorder {
            // Pausing comes back here through the preview: by then there is nothing left to stop.
            self.recorder = nil
            preview.pause()
            preview.player.isMuted = false
            guard let url = recorder.stop() else { return false }
            do {
                guard let sound = try audioLibrary.keepRecording(url) else { return false }
                var clip = AudioClip(lane: .narration, asset: sound.asset, start: recorder.start)
                clip.volume = 1
                let added = clip
                edit { $0.audioClips.append(added) }
                selection = .audio(added.id)
                preview.seek(to: added.start)
                return true
            } catch { message = error.localizedDescription }
            return false
        }
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return false }
        // At the end the film begins again, and the voice with it.
        if preview.currentTime >= preview.duration - 0.05 { preview.seek(to: 0) }
        let recorder = makeRecorder(preview.currentTime)
        // Known from the first tap on, so that a second one ends this recording instead of starting another.
        self.recorder = recorder
        Task {
            let isAllowed = await recorder.isAllowed()
            // The tracks may still be on their way after the last cut.
            while preview.isBuilding, self.recorder === recorder { try? await Task.sleep(for: .milliseconds(50)) }
            guard self.recorder === recorder else { return }
            do {
                guard isAllowed else { throw KadrError.noAudioTrack }
                // The film runs silently, so the microphone does not hear it.
                preview.player.isMuted = true
                if abs(preview.currentTime - recorder.start) > 0.001 { preview.seek(to: recorder.start) }
                try recorder.begin { [weak self] in self?.interruptRecording() }
                preview.play(isRecording: true)
                // Without a picture there is nothing to speak to.
                if !preview.isPlaying { finishRecording() }
            } catch {
                self.recorder = nil
                preview.pause()
                preview.player.isMuted = false
                DiagnosticLog.shared.add("ERROR", "recording: \((error as NSError).code)")
                message = isAllowed ? L.Audio.microphoneBusy : L.Audio.noMicrophone
            }
        }
        return true
    }

    func importNarration(_ url: URL) {
        do {
            if let sound = try audioLibrary.importSounds([url], lane: .narration).first { addSound(sound) }
        } catch { message = error.localizedDescription }
    }
}

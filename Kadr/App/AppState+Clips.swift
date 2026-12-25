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
            right.transform.shiftKeys(by: -head)
            // One element on the screen: only its real ends move in and out.
            var motion = overlays[index].motion
            motion.exit = .none
            overlays[index].animation = motion
            motion = right.motion
            motion.entrance = .none
            right.animation = motion
            overlays[index].duration = head
            overlays.insert(right, at: index + 1)
        case .title(let id):
            guard let index = titles.firstIndex(where: { $0.id == id }), isInside(titles[index].start, titles[index].start + titles[index].duration) else { return false }
            let head = time - titles[index].start
            var right = titles[index]
            right.id = UUID()
            (right.start, right.duration) = (time, right.duration - head)
            right.transform.shiftKeys(by: -head)
            titles[index].duration = head
            titles.insert(right, at: index + 1)
        case .audio(let id):
            // The second half of a loop goes on where the first one stopped.
            guard let index = audioClips.firstIndex(where: { $0.id == id }), isInside(audioClips[index].start, audioClips[index].duration.map { audioClips[index].start + $0 } ?? edl.duration) else { return false }
            let head = time - audioClips[index].start
            var right = audioClips[index]
            right.id = UUID()
            right.start = time
            right.duration = right.duration.map { $0 - head }
            if right.lane.isBed, right.loops { right.loopStart = right.loopStart ?? right.sourceStart }
            right.sourceStart += head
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

    /// Brightness, white balance and saturation like in the shot before (or after, for the first one).
    func matchColor(of id: UUID) {
        guard let index = document.clips.firstIndex(where: { $0.id == id }), document.clips.count > 1 else { return }
        let clip = document.clips[index]
        let model = document.clips[index > 0 ? index - 1 : 1]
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
            guard let shot = document.clips.first(where: { $0.id == id }), let item = document.media[shot.mediaID] else { return }
            document.editTimeline { document in
                document.clips.update(id) { clip in
                    if isStart {
                        clip.trim(start: min(max(0, shot.map.source(at: seconds)), shot.sourceEnd - 0.2))
                    } else {
                        clip.trim(end: max(min(item.duration, shot.map.source(at: shot.map.duration + seconds)), shot.sourceStart + 0.2))
                    }
                }
            }
        }
        guard let place = document.clips.firstIndex(where: { $0.id == id }) else { return }
        let pieces = edl.segments.filter { $0.clipID == document.clips[place].id }
        if let first = pieces.first, let last = pieces.last { preview.showAfterBuild(isStart ? first.start : max(first.start, last.end - 1 / Double(max(1, document.frameRate)))) }
    }

    // MARK: Inserts

    /// Another picture or film with the same place, frame and movement.
    func replaceInsert(_ id: UUID, with photo: PhotosPickerItem) {
        run(L.Jobs.importing, waits: true) { _ in self.replaceInsert(id, with: try await MediaImporter.load(photo)) }
    }

    func replaceInsert(_ id: UUID, with item: MediaItem) {
        edit { document in
            document.media[item.id] = item
            document.overlays.update(id) { clip in
                (clip.mediaID, clip.sourceStart, clip.crop, clip.color) = (item.id, 0, nil, nil)
                if item.kind == .video { clip.duration = min(clip.duration, item.duration / max(clip.speed.rate, 0.1)) }
            }
        }
    }

    func slipInsert(_ id: UUID, to start: Double) { edit("slip-\(id)") { $0.overlays.update(id) { $0.sourceStart = max(0, start) } } }

    /// Lays a picture or film over exactly these words.
    func cover(_ words: [UUID], of mediaID: UUID, with photo: PhotosPickerItem) {
        run(L.Jobs.importing, waits: true) { _ in self.cover(words, of: mediaID, with: try await MediaImporter.load(photo)) }
    }

    func cover(_ words: [UUID], of mediaID: UUID, with item: MediaItem) {
        let wanted = Set(words)
        // Only what is still in the film can be covered.
        let spoken = edl.captionWords(media: document.media).filter { wanted.contains($0.id) }
        guard let first = spoken.first, let last = spoken.last else { message = L.Transcript.nothingToCover; return }
        let length = max(last.end - first.start, 0.5)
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

    func toggleRecording() {
        if let recorder {
            self.recorder = nil
            preview.pause()
            preview.player.isMuted = false
            guard let url = recorder.stop() else { return }
            do {
                guard let sound = try audioLibrary.importSounds([url], lane: .narration).first else { return }
                try? FileManager.default.removeItem(at: url)
                var clip = AudioClip(lane: .narration, asset: sound.asset, start: recorder.start)
                clip.volume = 1
                let added = clip
                edit { $0.audioClips.append(added) }
                selection = .audio(added.id)
                preview.seek(to: added.start)
            } catch { message = error.localizedDescription }
            return
        }
        guard !document.clips.isEmpty else { message = L.Errors.emptyTimeline; return }
        Task {
            guard await NarrationRecorder.isAllowed() else { message = L.Audio.noMicrophone; return }
            do {
                // The film runs silently, so the microphone does not hear it.
                preview.player.isMuted = true
                let recorder = NarrationRecorder(start: preview.currentTime)
                try recorder.begin()
                preview.play(isRecording: true)
                self.recorder = recorder
            } catch {
                preview.pause()
                preview.player.isMuted = false
                message = error.localizedDescription
            }
        }
    }

    func importNarration(_ url: URL) {
        do {
            if let sound = try audioLibrary.importSounds([url], lane: .narration).first { addSound(sound) }
        } catch { message = error.localizedDescription }
    }
}

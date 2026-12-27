import AVFoundation

/// Replaces only the sound of a clip. The video is copied bit by bit: no new compression, and Dolby
/// Vision stays Dolby Vision.
enum PassthroughRemuxer {
    static func remux(item: MediaItem, voice: VoiceSettings, to url: URL) async throws {
        let cache = MediaAssetCache.shared
        let camera = AppFolders.media.appendingPathComponent(item.fileName)
        let picture = try await cache.entry(for: camera)
        guard let videoTrack = picture.video else { throw KadrError.noVideoTrack }

        let soundFile = item.externalAudio.map { AppFolders.media.appendingPathComponent($0.fileName) } ?? camera
        guard item.playable == item else { throw KadrError.missingFile(L.Browser.recorderSound(item.title)) }
        let link = item.externalAudio
        let (preset, settings) = voice.treatment(link != nil ? .recorder : .camera)
        let sound = voice.masteringEnabled && item.isVoice
            ? try await cache.entry(for: AudioMasteringEngine.shared.master(soundFile, preset: preset, settings: settings))
            : try await cache.entry(for: soundFile)
        guard let audioTrack = sound.audio else { throw KadrError.noAudioTrack }

        let composition = AVMutableComposition()
        guard let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let audio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw KadrError.exportFailed("AVMutableComposition")
        }
        let length = CMTime.timeline(picture.videoEnd)
        try video.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: videoTrack, at: .zero)
        video.preferredTransform = try await videoTrack.load(.preferredTransform)
        // external time = camera time + offset. The clocks drift apart, so every half minute is placed anew.
        let from = max(0, link?.cameraTime(of: 0) ?? 0)
        let to = min(picture.videoEnd, link?.cameraTime(of: sound.audioEnd) ?? sound.audioEnd)
        guard to > from else { throw KadrError.syncFailed }
        // Where the recorder was off the camera is heard. Only the treated sounds have the same format.
        let own = link != nil && item.hasAudio && voice.masteringEnabled && item.isVoice
            ? try await cache.entry(for: AudioMasteringEngine.shared.master(camera, preset: voice.preset, settings: voice.mastering)) : nil
        func fill(_ gap: TimeSpan) throws {
            guard let own, let track = own.audio else { return }
            let end = min(gap.end, own.audioEnd)
            guard end - gap.start > 0.05 else { return }
            try audio.insertTimeRange(CMTimeRange(start: .timeline(gap.start), duration: .timeline(end - gap.start)), of: track, at: .timeline(gap.start))
        }
        // In the order of the film: whatever is inserted pushes later sound back.
        try fill(TimeSpan(start: 0, end: from))
        let step = (link?.drift ?? 0) == 0 ? to - from : 30
        var place = from
        while place < to - 0.001 {
            let length = min(step, to - place)
            let start = max(0, place + (link?.offset(at: place + length / 2) ?? 0))
            try audio.insertTimeRange(CMTimeRange(start: .timeline(start), duration: .timeline(min(length, sound.audioEnd - start))), of: audioTrack, at: .timeline(place))
            place += length
        }

        try fill(TimeSpan(start: to, end: picture.videoEnd))

        try? FileManager.default.removeItem(at: url)
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
            throw KadrError.exportFailed("AVAssetExportSession")
        }
        session.outputURL = url
        session.outputFileType = .mov
        await session.export()
        guard session.status == .completed else { throw KadrError.exportFailed(session.error?.localizedDescription ?? "?") }
    }
}

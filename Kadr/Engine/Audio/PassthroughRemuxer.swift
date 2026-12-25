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
        let offset = item.externalAudio?.offset ?? 0
        let sound = voice.masteringEnabled
            ? try await cache.entry(for: AudioMasteringEngine.shared.master(soundFile, preset: voice.preset, settings: voice.mastering))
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
        // external time = camera time + offset
        let sourceStart = max(0, offset)
        let timelineStart = max(0, -offset)
        let duration = min(sound.audioEnd - sourceStart, picture.videoEnd - timelineStart)
        guard duration > 0 else { throw KadrError.syncFailed }
        try audio.insertTimeRange(CMTimeRange(start: .timeline(sourceStart), duration: .timeline(duration)), of: audioTrack, at: .timeline(timelineStart))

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

import AVFoundation
import Observation

/// Bundled CC0 sounds and the user's own files, with favourites and listening.
@MainActor @Observable
final class AudioLibraryManager {
    private(set) var sounds: [LibrarySound] = []
    private(set) var playingID: String?
    var favorites: Set<String> {
        didSet { UserDefaults.standard.set(Array(favorites), forKey: "audio.favorites") }
    }
    /// Second of the sound that is being listened to
    private(set) var position = 0.0
    var duration: Double { player?.duration ?? 0 }
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private var isHeld = false
    /// Length and loudness of the user's own files, measured once
    @ObservationIgnored private var facts: [String: [Double]] = UserDefaults.standard.dictionary(forKey: AudioLibraryManager.factsKey) as? [String: [Double]] ?? [:]
    @ObservationIgnored private var measuring: Task<Void, Never>?
    /// Is waited for, so it is measured first
    @ObservationIgnored private var wanted: String?
    private static let factsKey = "audio.facts.2"

    init() {
        favorites = Set(UserDefaults.standard.stringArray(forKey: "audio.favorites") ?? [])
        reload()
    }

    /// Bundled sounds by catalogue id, for recipes. Hidden ones too: a style of an older pack may want them.
    @ObservationIgnored private(set) var catalog: [String: AudioAssetRef] = [:]
    /// The same with everything that is known about them
    @ObservationIgnored private(set) var known: [String: LibrarySound] = [:]
    @ObservationIgnored private var bundled: [LibrarySound] = []

    func sound(of asset: AudioAssetRef) -> LibrarySound? {
        sounds.first { $0.asset.origin == asset.origin && $0.asset.path == asset.path } ?? bundled.first { asset.origin == .bundled && $0.asset.path == asset.path }
    }

    nonisolated static func url(for asset: AudioAssetRef) -> URL? {
        let url = switch asset.origin {
        case .bundled: Bundle.main.resourceURL?.appendingPathComponent("AudioLibrary/" + asset.path)
        case .user: AppFolders.userAudio.appendingPathComponent(asset.path)
        }
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    func reload() {
        if bundled.isEmpty, let url = Bundle.main.url(forResource: "catalog", withExtension: "json", subdirectory: "AudioLibrary"), let data = try? Data(contentsOf: url) {
            bundled = (try? LibrarySound.bundled(data)) ?? []
        }
        // Somebody's favourite stays where it was.
        var result = bundled.filter { !$0.isHidden || favorites.contains($0.id) }
        var packed: [String: AssetPack.Sound] = [:]
        for pack in PackLibrary.installed() { for sound in pack.sounds { packed[pack.installedName(sound.file)] = sound } }
        let written = SourceMemory.all(SourceMemory.soundKey)
        // Imported files live in one folder per lane: UserAudio/music/song.m4a
        for lane in AudioLane.allCases {
            let folder = AppFolders.userAudio.appendingPathComponent(lane.rawValue)
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            result += files.filter { Self.extensions.contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .map { file in
                    let known = packed[file.lastPathComponent]
                    let path = lane.rawValue + "/" + file.lastPathComponent
                    return LibrarySound(asset: AudioAssetRef(origin: .user, path: path, title: known?.title ?? file.deletingPathExtension().lastPathComponent),
                                        lane: lane, category: known?.category ?? L.Audio.imported, mood: known?.mood, license: known?.license ?? "",
                                        seconds: facts[path]?.first, loudness: facts[path]?.last,
                                        source: written[path] ?? known.map { SourceCredit(title: $0.title, author: $0.author ?? "", link: $0.source ?? "", licence: $0.license) })
                }
        }
        sounds = result
        known = Dictionary((bundled + result).map { ($0.asset.id, $0) }, uniquingKeysWith: { first, _ in first })
        catalog = known.mapValues(\.asset)
        measure()
    }

    /// Own files are measured one after another in the background, so that they come into the film as loud as the ones of the app.
    private func measure() {
        guard measuring == nil else { return }
        let waiting = sounds.filter { $0.asset.origin == .user && facts[$0.asset.path] == nil }
        guard let next = waiting.first(where: { $0.asset.path == wanted }) ?? waiting.first, let url = Self.url(for: next.asset) else { return }
        let (path, isEffect) = (next.asset.path, next.lane == .sfx)
        measuring = Task { [weak self] in
            let found = await Task.detached(priority: .utility) { await Self.facts(of: url, isEffect: isEffect) }.value
            guard let self else { return }
            facts[path] = found
            UserDefaults.standard.set(facts, forKey: Self.factsKey)
            if let index = sounds.firstIndex(where: { $0.asset.origin == .user && $0.asset.path == path }) {
                (sounds[index].seconds, sounds[index].loudness) = (found.first, found.last)
                if known[next.asset.id]?.id == next.id { known[next.asset.id] = sounds[index] }
            }
            measuring = nil
            measure()
        }
    }

    /// The next film with this file finds its source written down.
    func remember(_ source: SourceCredit, of asset: AudioAssetRef) {
        guard asset.origin == .user else { return }
        SourceMemory.keep(source, for: asset.path, SourceMemory.soundKey)
        for index in sounds.indices where sounds[index].asset.origin == .user && sounds[index].asset.path == asset.path { sounds[index].source = source }
    }

    /// Waits until a file has been measured; `nil` when it is gone.
    func measuredLoudness(of asset: AudioAssetRef) async -> Double? {
        while let sound = sound(of: asset) {
            if let loudness = sound.loudness { return loudness }
            wanted = asset.path
            measure()
            try? await Task.sleep(for: .milliseconds(200))
        }
        return nil
    }

    /// - Returns: seconds and LUFS, of an effect its loudest tenth of a second. A file that cannot be read counts as a finished song.
    private nonisolated static func facts(of url: URL, isEffect: Bool) async -> [Double] {
        var meters = [LoudnessMeter(rate: 48_000), LoudnessMeter(rate: 48_000)]
        var count = 0
        try? await AudioFileReader.read(url, sampleRate: 48_000, channels: 2) { samples in
            for index in samples.indices { meters[index & 1].add(Double(samples[index])) }
            count += samples.count / 2
        }
        let seconds = Double(count) / 48_000
        guard isEffect else { return [seconds, LoudnessMeter.integrated(meters) ?? BedLevel.unmeasured] }
        // Silence behind it, so that a click shorter than a tenth of a second counts as well.
        for _ in 0..<4800 { for index in meters.indices { meters[index].add(0) } }
        return [seconds, LoudnessMeter.loudest(meters) ?? BedLevel.unmeasured]
    }

    static let extensions: Set<String> = ["wav", "m4a", "mp3", "aac", "aif", "aiff", "caf", "flac"]

    @discardableResult
    func importSounds(_ urls: [URL], lane: AudioLane) throws -> [LibrarySound] {
        let folder = AppFolders.userAudio.appendingPathComponent(lane.rawValue)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let paths = try urls.map { lane.rawValue + "/" + (try AppFolders.importFile($0, to: folder)).lastPathComponent }
        reload()
        return sounds.filter { $0.asset.origin == .user && paths.contains($0.asset.path) }
    }

    /// A finished recording is moved, not copied: that works on a full iPad as well.
    func keepRecording(_ url: URL) throws -> LibrarySound? {
        let folder = AppFolders.userAudio.appendingPathComponent(AudioLane.narration.rawValue)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var target = folder.appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: target.path) { target = folder.appendingPathComponent("\(UUID().uuidString.prefix(4)) \(url.lastPathComponent)") }
        try FileManager.default.moveItem(at: url, to: target)
        reload()
        let path = AudioLane.narration.rawValue + "/" + target.lastPathComponent
        return sounds.first { $0.asset.origin == .user && $0.asset.path == path }
    }

    func delete(_ sound: LibrarySound) {
        guard sound.asset.origin == .user, let url = Self.url(for: sound.asset) else { return }
        try? FileManager.default.removeItem(at: url)
        favorites.remove(sound.id)
        // Another file may get the same name.
        facts[sound.asset.path] = nil
        SourceMemory.keep(nil, for: sound.asset.path, SourceMemory.soundKey)
        reload()
    }

    func toggleFavorite(_ sound: LibrarySound) {
        if favorites.remove(sound.id) == nil { favorites.insert(sound.id) }
    }

    /// Plays a sound alone, all songs equally loud.
    /// - Parameter isAllowed: asked while it plays; the film and a sound are never heard at once
    func togglePlayback(_ sound: LibrarySound, while isAllowed: @escaping @MainActor () -> Bool) {
        let wasPlaying = playingID == sound.id
        stopPlayback()
        guard !wasPlaying, let url = Self.url(for: sound.asset), let player = try? AVAudioPlayer(contentsOf: url) else { return }
        // Heard also with the side switch of the iPad on silent, like the film.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let gain = sound.lane.isBed ? pow(10, (-18 - (sound.loudness ?? BedLevel.unmeasured)) / 20) : sound.lane == .sfx ? sound.effectGain : 1
        player.volume = Float(min(1, 0.8 * gain))
        player.play()
        self.player = player
        playingID = sound.id
        watch = Task { [weak self] in
            while !Task.isCancelled, let self, let player = self.player, player.isPlaying || self.isHeld, isAllowed() {
                if !self.isHeld { self.position = player.currentTime }
                try? await Task.sleep(for: .milliseconds(100))
            }
            if !Task.isCancelled { self?.stopPlayback() }
        }
    }

    /// The finger is on the line of the sound that plays.
    func hold(at time: Double) {
        guard let player else { return }
        isHeld = true
        player.pause()
        position = min(max(0, time), max(0, player.duration - 0.1))
    }

    func release() {
        guard let player, isHeld else { return }
        player.currentTime = position
        player.play()
        isHeld = false
    }

    func stopPlayback() {
        watch?.cancel()
        player?.stop()
        player = nil
        playingID = nil
        (position, isHeld) = (0, false)
    }
}

import AVFoundation
import Observation

struct LibrarySound: Identifiable, Sendable, Equatable {
    var asset: AudioAssetRef
    var lane: AudioLane
    var category: String
    /// Only bundled ambient and music have one.
    var mood: String?
    var license: String
    var id: String { asset.origin.rawValue + "/" + asset.path }
    var shelf: SoundShelf { SoundShelf(lane: lane, category: category) }
}

/// Bundled CC0 sounds and the user's own files, with favourites and listening.
@MainActor @Observable
final class AudioLibraryManager {
    private(set) var sounds: [LibrarySound] = []
    private(set) var playingID: String?
    var favorites: Set<String> {
        didSet { UserDefaults.standard.set(Array(favorites), forKey: "audio.favorites") }
    }
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var stopTask: Task<Void, Never>?

    init() {
        favorites = Set(UserDefaults.standard.stringArray(forKey: "audio.favorites") ?? [])
        reload()
    }

    /// Bundled sounds by catalogue id, for recipes.
    var catalog: [String: AudioAssetRef] {
        Dictionary(sounds.map { ($0.asset.id, $0.asset) }, uniquingKeysWith: { first, _ in first })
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
        struct Entry: Decodable {
            var file: String
            var title: String
            var kind: String
            var category: String
            var mood: String?
            var license: String
        }
        var result: [LibrarySound] = []
        if let url = Bundle.main.url(forResource: "catalog", withExtension: "json", subdirectory: "AudioLibrary"),
           let data = try? Data(contentsOf: url), let entries = try? JSONDecoder().decode([Entry].self, from: data) {
            result = entries.compactMap { entry in
                guard let lane = AudioLane(rawValue: entry.kind) else { return nil }
                return LibrarySound(asset: AudioAssetRef(origin: .bundled, path: entry.file, title: entry.title), lane: lane,
                                    category: entry.category, mood: entry.mood, license: entry.license)
            }
        }
        var packed: [String: AssetPack.Sound] = [:]
        for pack in PackLibrary.installed() { for sound in pack.sounds { packed[pack.installedName(sound.file)] = sound } }
        // Imported files live in one folder per lane: UserAudio/music/song.m4a
        for lane in AudioLane.allCases {
            let folder = AppFolders.userAudio.appendingPathComponent(lane.rawValue)
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            result += files.filter { Self.extensions.contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .map { file in
                    let known = packed[file.lastPathComponent]
                    return LibrarySound(asset: AudioAssetRef(origin: .user, path: lane.rawValue + "/" + file.lastPathComponent,
                                                             title: known?.title ?? file.deletingPathExtension().lastPathComponent),
                                        lane: lane, category: known?.category ?? L.Audio.imported, mood: known?.mood, license: known?.license ?? "")
                }
        }
        sounds = result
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
        reload()
    }

    func toggleFavorite(_ sound: LibrarySound) {
        if favorites.remove(sound.id) == nil { favorites.insert(sound.id) }
    }

    func togglePlayback(_ sound: LibrarySound) {
        let wasPlaying = playingID == sound.id
        stopPlayback()
        guard !wasPlaying, let url = Self.url(for: sound.asset), let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.volume = 0.8
        player.play()
        self.player = player
        playingID = sound.id
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(min(player.duration, 20)))
            if !Task.isCancelled { self?.stopPlayback() }
        }
    }

    func stopPlayback() {
        stopTask?.cancel()
        player?.stop()
        player = nil
        playingID = nil
    }
}

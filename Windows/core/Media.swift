import Foundation

/// What the window has found out about a file
struct MediaFacts: Codable, Sendable {
    var duration = 0.0, videoEnd = 0.0, audioEnd = 0.0
    var hasVideo = false, hasAudio = false
    /// As stored, before the rotation
    var width = 0.0, height = 0.0
    /// Quarter turns clockwise in degrees
    var rotation = 0.0
    var frameRate = 30.0, shortestFrame: Double?
    var transfer: String?
    /// This computer has no decoder for the picture.
    var isUnreadable: Bool?
    var codec: String?
}

actor MediaAssetCache {
    static let shared = MediaAssetCache()
    struct Entry: Sendable {
        var asset: AVURLAsset
        var video: AVAssetTrack?
        var videoEnd: Double
        var audio: AVAssetTrack?
        var audioEnd: Double
        var geometry: SourceGeometry
        var duration: Double
        var facts: MediaFacts
    }
    private var entries: [URL: Entry] = [:]

    func entry(for url: URL) async throws -> Entry {
        if let entry = entries[url] { return entry }
        let facts = try await Host.ask("probe", ["file": url.path], as: MediaFacts.self)
        let (w, h) = (facts.width, facts.height)
        let turn: Affine2D = switch facts.rotation {
        case 90: Affine2D(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
        case 180: Affine2D(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case 270: Affine2D(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
        default: .identity
        }
        let entry = Entry(asset: AVURLAsset(url: url), video: facts.hasVideo ? AVAssetTrack(url: url, mediaType: .video) : nil, videoEnd: facts.videoEnd,
                          audio: facts.hasAudio ? AVAssetTrack(url: url, mediaType: .audio) : nil, audioEnd: facts.audioEnd,
                          geometry: SourceGeometry(naturalWidth: w, naturalHeight: h, preferredTransform: turn), duration: facts.duration, facts: facts)
        entries[url] = entry
        SoundLengths.shared.note(facts.audioEnd, of: url)
        return entry
    }

    func purge() { entries.removeAll() }
}

struct PhotosPickerItem: Sendable, Equatable {}

enum MediaImporter {
    static let photoPrefix = "foto-"
    static let pictures: Set<String> = ["jpg", "jpeg", "png", "webp", "gif", "bmp", "avif", "heic", "heif", "tif", "tiff"]

    static func load(_ item: PhotosPickerItem) async throws -> MediaItem { throw KadrError.cannotReadFrames }

    static func load(_ url: URL) async throws -> MediaItem {
        let copy = try AppFolders.importFile(url, to: AppFolders.media)
        let item: MediaItem
        do { item = try await inspect(copy) } catch {
            // Nothing stays behind of a file that cannot be used.
            try? FileManager.default.removeItem(at: copy)
            throw error
        }
        let known = SourceMemory.all(SourceMemory.mediaKey)
        guard !known.isEmpty, let mark = SourceMemory.mark(of: copy), let source = known[mark] else { return item }
        var remembered = item
        remembered.source = source
        return remembered
    }

    static func loadPicture(_ url: URL) throws -> MediaItem { try inspectPicture(AppFolders.importFile(url, to: AppFolders.media)) }

    /// Reads the size of a drawing that stays where it is.
    static func inspectPicture(_ url: URL) throws -> MediaItem {
        guard let handle = try? FileHandle(forReadingFrom: url), let head = try? handle.read(upToCount: 32), head.count >= 24, head[1] == 0x50, head[2] == 0x4E, head[3] == 0x47 else { throw KadrError.cannotReadFrames }
        try? handle.close()
        func number(_ at: Int) -> Double { Double(Int(head[at]) << 24 | Int(head[at + 1]) << 16 | Int(head[at + 2]) << 8 | Int(head[at + 3])) }
        return picture(url, number(16), number(20))
    }

    private static func picture(_ url: URL, _ width: Double, _ height: Double) -> MediaItem {
        MediaItem(kind: .image, fileName: url.lastPathComponent, title: url.deletingPathExtension().lastPathComponent, width: width, height: height)
    }

    static func inspect(_ url: URL) async throws -> MediaItem {
        if pictures.contains(url.pathExtension.lowercased()) {
            if let quick = try? inspectPicture(url) { return quick }
            struct Size: Decodable { var width, height: Double }
            let size = try await Host.ask("pictureSize", ["file": url.path], as: Size.self)
            return picture(url, size.width, size.height)
        }
        let entry = try await MediaAssetCache.shared.entry(for: url)
        guard entry.video != nil else { throw KadrError.noVideoTrack }
        if entry.facts.isUnreadable == true { throw Host.Failure(errorDescription: "Ten komputer nie umie odtworzyć nagrania „\(url.lastPathComponent)” (\(entry.facts.codec ?? "nieznany format")). Nagranie w H.264 zadziała na pewno, a do HEVC wystarczy darmowe rozszerzenie wideo ze sklepu Microsoft lub sterownik karty graficznej.") }
        let format: SourceColorFormat = entry.facts.transfer == "hlg" ? .hlg : entry.facts.transfer == "pq" ? .pq : .sdr
        let size = entry.geometry.displayedSize
        return MediaItem(kind: .video, fileName: url.lastPathComponent, title: url.deletingPathExtension().lastPathComponent, duration: entry.duration, width: size.width, height: size.height,
                         frameRate: FrameRate.of(average: entry.facts.frameRate, shortestFrame: entry.facts.shortestFrame ?? 0), colorFormat: format, isCinematic: false, isLog: nil, hasAudio: entry.audio != nil)
    }
}

/// Listening to a sound alone; the window plays it.
final class AVAudioPlayer {
    nonisolated(unsafe) static var current: AVAudioPlayer?
    nonisolated(unsafe) static var changes = 0
    let url: URL
    var volume: Float = 1
    var duration = 0.0
    var position = 0.0
    var currentTime: Double { get { position } set { position = newValue; Self.changes += 1 } }
    private(set) var isPlaying = false
    init(contentsOf url: URL) throws { self.url = url }
    func play() { isPlaying = true; Self.current = self; Self.changes += 1 }
    func pause() { isPlaying = false; Self.changes += 1 }
    func stop() { isPlaying = false; if Self.current === self { Self.current = nil }; Self.changes += 1 }
    static func ended() { current?.isPlaying = false }
}
final class AVAudioSession {
    enum Category { case playback }
    enum Mode { case moviePlayback }
    static func sharedInstance() -> AVAudioSession { AVAudioSession() }
    func setCategory(_ category: Category, mode: Mode) throws {}
    func setActive(_ value: Bool) throws {}
}

// MARK: Not on this computer yet. Nothing in the window leads here.

actor SpeechPresence {
    static let shared = SpeechPresence()
    func isSpoken(_ url: URL, duration: Double) async -> Bool? { nil }
}
enum VoiceIsolator {
    static func isolate(_ source: URL, amount: Double, sampleRate: Double) async throws -> URL { throw KadrError.noAudioTrack }
}
final class PersonSegmenter {
    func mask(for frame: CVPixelBuffer, track: Int32 = 0, quarterTurn: Int = 0, isAccurate: Bool = false) -> CVPixelBuffer? { nil }
    func reset() {}
    static func object(in url: URL) -> CVPixelBuffer? { nil }
}
enum WhisperModel: String, CaseIterable, Sendable, Identifiable {
    case accurate = "large-v3-v20240930_626MB", turbo = "large-v3-v20240930_turbo", quick = "small_216MB"
    var id: String { rawValue }
    var megabytes: Int { switch self { case .accurate: 626; case .turbo: 1600; case .quick: 216 } }
}
actor WhisperKitService {
    static let shared = WhisperKitService()
    nonisolated static func downloadedFolder(_ model: WhisperModel) -> URL? { nil }
    func download(_ model: WhisperModel, progress: @escaping @Sendable (Double) -> Void) async throws { throw KadrError.modelDownload }
    func transcribe(_ url: URL, model: WhisperModel, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptWord] { throw KadrError.modelDownload }
}

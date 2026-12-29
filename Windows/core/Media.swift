import Foundation
import Observation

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
    /// The sound has a format that cannot be read here.
    var silent: String?
    /// The end of the file is missing.
    var isCut: Bool?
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
    private var calls: UInt32 = 0

    func entry(for url: URL) async throws -> Entry {
        if let entry = entries[url] {
            // WebAssembly has no tail calls here: what goes on after an `await` without a pause lies on top of what was before. A film with
            // 220 shots of known files filled the stack that way, and the film could not be opened. A pause clears it.
            calls &+= 1
            if calls % 8 == 0 { await Task.yield() }
            return entry
        }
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

/// Something chosen by the user, which on a computer is always a file
struct PhotosPickerItem: Sendable, Equatable { var url: URL }

enum MediaImporter {
    static let photoPrefix = "foto-"
    static let pictures: Set<String> = ["jpg", "jpeg", "png", "webp", "gif", "bmp", "avif", "heic", "heif", "tif", "tiff"]

    static func load(_ item: PhotosPickerItem) async throws -> MediaItem { try await load(item.url) }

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

    /// What to do with a recording whose picture has no decoder here. HEVC is decoded by the graphics card alone: Chromium asks its driver (D3D11/D3D12) and has
    /// neither a decoder of its own nor a way to the HEVC extension of the Microsoft Store, so nobody must be sent there.
    static func unreadable(_ codec: String?) -> String {
        switch codec {
        case "HEVC": "To nagranie jest w formacie HEVC, a ten komputer nie ma do niego dekodera. Robi to karta graficzna, więc zwykle wystarczy nowszy sterownik: Windows Update albo Lenovo Vantage, a potem uruchom Kadr ponownie. Rozszerzenie HEVC ze sklepu Microsoft tu nie pomoże. Inne wyjście: zapisz nagranie jako MP4 (H.264), a w iPhonie na przyszłość wybierz Ustawienia → Aparat → Formaty → Najbardziej zgodne."
        case "ProRes": "To nagranie jest w formacie ProRes, którego Kadr na Windowsie nie odtworzy. Zapisz je w innym programie jako MP4 (H.264) i dodaj ponownie."
        default: "Ten komputer nie odtworzy obrazu w formacie \(codec ?? "tego pliku"). Zapisz nagranie w innym programie jako MP4 (H.264) i dodaj ponownie."
        }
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
        if entry.facts.isUnreadable == true { throw Host.Failure(errorDescription: Self.unreadable(entry.facts.codec)) }
        if let codec = entry.facts.silent { Host.tell("Nagranie „\(url.lastPathComponent)” ma dźwięk w formacie \(codec), którego Kadr nie odczyta. Dodałem je bez dźwięku.") }
        if entry.facts.isCut == true { Host.tell("Nagranie „\(url.lastPathComponent)” jest ucięte. Kadr pokaże je do miejsca, w którym się urywa. Najlepiej skopiuj je jeszcze raz.") }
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
/// The model that listens on Windows: NVIDIA Parakeet, see main/speech.js. The shared code still knows it under the name of the iPad's.
enum WhisperModel: String, CaseIterable, Sendable, Identifiable {
    case accurate = "parakeet-tdt-0.6b-v3"
    var id: String { rawValue }
    var megabytes: Int { 488 }
}

/// Is the model on this computer? The page shows it, so it is watched.
@MainActor @Observable
final class SpeechModel {
    static let shared = SpeechModel()
    fileprivate(set) var isReady = false { didSet { Self.known = isReady } }
    /// The same for questions from anywhere
    nonisolated(unsafe) fileprivate static var known = false

    func look() async { if let facts = try? await WhisperKitService.facts() { isReady = facts.isReady } }
    func delete() async throws {
        _ = try await Host.ask("speech", ["order": "delete"])
        await look()
    }
    fileprivate func set(_ isReady: Bool) { self.isReady = isReady }
}

actor WhisperKitService {
    static let shared = WhisperKitService()

    struct Facts: Decodable, Sendable { var isReady: Bool; var step: String?; var part: Double; var problem: String? }
    private struct Turn: Decodable { var turn: Int }
    private struct Heard: Decodable {
        struct Word: Decodable { var text: String; var start, end, confidence: Double; var isFiller: Bool? }
        var words: [Word]
        var isLast: Bool
    }

    static func facts() async throws -> Facts { try await Host.ask("speech", ["order": "state"], as: Facts.self) }
    nonisolated static func downloadedFolder(_ model: WhisperModel) -> URL? { SpeechModel.known ? AppFolders.models : nil }

    func download(_ model: WhisperModel, progress: @escaping @Sendable (Double) -> Void) async throws {
        _ = try await Host.ask("speech", ["order": "download"])
        do {
            while true {
                try await Task.sleep(for: .milliseconds(250))
                let facts = try await Self.facts()
                if let problem = facts.problem { throw Host.Failure(errorDescription: problem) }
                guard facts.step != nil else {
                    guard facts.isReady else { throw KadrError.modelDownload }
                    break
                }
                progress(facts.step == "download" ? min(facts.part, 0.99) : 1)
            }
        } catch {
            if error is CancellationError || Task.isCancelled { _ = try? await Host.ask("speech", ["order": "cancel"]) }
            throw error
        }
        await SpeechModel.shared.set(true)
    }

    /// Piece after piece, so the text grows on the screen and "Przerwij" is heard soon.
    func transcribe(_ url: URL, model: WhisperModel, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptWord] {
        guard SpeechModel.known else { throw KadrError.modelMissing }
        let turn = try await Host.ask("speech", ["order": "begin"], as: Turn.self).turn
        var words: [TranscriptWord] = []
        var from = 0.0
        while true {
            try Task.checkCancellation()
            let heard = try await Host.ask("hear", ["file": url.path, "from": from, "to": from + 20, "turn": turn], as: Heard.self)
            words += heard.words.map { heard in
                var word = TranscriptWord(text: heard.text, start: heard.start, end: heard.end, confidence: heard.confidence)
                // A hesitation stands in the text, where it can be cut, and not in the captions.
                if heard.isFiller == true { word.isHidden = true }
                return word
            }
            onText(words.suffix(12).map(\.text).joined(separator: " "))
            if heard.isLast { break }
            from += 20
        }
        try Task.checkCancellation()
        guard !words.isEmpty else { throw KadrError.noSpeech }
        return SubtitleParser.normalized(words)
    }
}

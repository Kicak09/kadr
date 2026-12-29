import Foundation

/// Pictures of the finished film for the shared code. Each sampler is drawn by the same renderer as the preview.
typealias AVAssetImageGenerator = SampledFilm
struct SampledFilm: @unchecked Sendable { var build: TimelineBuild; var snapshot: RenderSnapshot; var number: Int; var side: Double }

enum FilmSampler {
    nonisolated(unsafe) private static var count = 0

    static func generator(_ document: ProjectDocument, lut: CubeLUT?) async throws -> Unchecked<SampledFilm> {
        var bare = document
        (bare.titles, bare.captionsVisible, bare.audioClips) = ([], false, [])
        bare.overlays.removeAll { $0.isGraphic == true && $0.effect == nil || $0.needsFilm == true }
        bare.ends = nil
        for id in Array(bare.media.keys) {
            bare.media[id]?.hasAudio = false
            bare.media[id]?.externalAudio = nil
        }
        return Unchecked(try await film(bare, lut, side: 240, isFinal: false))
    }

    private static func film(_ document: ProjectDocument, _ lut: CubeLUT?, side: Double, isFinal: Bool) async throws -> SampledFilm {
        let build = try await CompositionBuilder.build(document, requiresMastering: false)
        count += 1
        return SampledFilm(build: build, snapshot: CompositionBuilder.snapshot(document, build: build, lut: lut, options: RenderOptions(isFinal: isFinal)), number: count, side: side)
    }

    static func picture(_ film: Unchecked<SampledFilm>, at time: Double) async throws -> Unchecked<CGImage> {
        let film = film.value
        let (w, h) = (Double(film.snapshot.aspect.canvasWidth), Double(film.snapshot.aspect.canvasHeight))
        let scale = film.side > 0 ? min(1, film.side / max(w, h)) : 1
        let (width, height) = (Int((w * scale / 2).rounded()) * 2, Int((h * scale / 2).rounded()) * 2)
        let number = Films.keep(film.build, film.snapshot)
        defer { Films.release(number) }
        let data = try await Host.ask("sample", ["film": number, "time": time, "width": width, "height": height])
        return Unchecked(CGImage(width: width, height: height, bytes: [UInt8](data)))
    }

    static func still(_ document: ProjectDocument, lut: CubeLUT?, at time: Double, withWords: Bool, withEffects: Bool = true) async throws -> Unchecked<CGImage> {
        var film = document
        film.audioClips = []
        film.ends = nil
        if !withWords {
            (film.titles, film.captionsVisible) = ([], false)
            film.overlays.removeAll { $0.isGraphic == true && $0.effect == nil }
        }
        if !withEffects { film.overlays.removeAll { $0.effect != nil } }
        let ready = try await self.film(film, lut, side: 0, isFinal: true)
        let last = max(0, ready.build.duration - 1 / Double(max(1, film.frameRate)))
        return try await picture(Unchecked(ready), at: min(max(0, time), last))
    }

    static func write(_ picture: CGImage, to url: URL) throws { try PNG.data(picture).write(to: url) }
}

/// Films that the window draws besides the one in the preview: samples and exports
@MainActor
enum Films {
    /// No tracks = only words
    struct Film { var build: TimelineBuild?; var snapshot: RenderSnapshot }
    nonisolated(unsafe) private(set) static var all: [Int: Film] = [:]
    nonisolated(unsafe) private static var last = 0
    nonisolated static func keep(_ build: TimelineBuild?, _ snapshot: RenderSnapshot) -> Int {
        last += 1
        all[last] = Film(build: build, snapshot: snapshot)
        return last
    }
    nonisolated static func release(_ number: Int) { all[number] = nil }
}

/// Plain PNG without compression of its own; the files are few and small.
enum PNG {
    static func data(_ image: CGImage) -> Data {
        let pixels = image.pixels
        var raw = [UInt8]()
        raw.reserveCapacity((image.width * 4 + 1) * image.height)
        for y in 0..<image.height {
            raw.append(0)
            for x in 0..<image.width {
                let at = (y * image.width + x) * 4
                let alpha = Int(pixels[at + 3])
                func plain(_ value: UInt8) -> UInt8 { alpha == 0 ? 0 : UInt8(min(255, Int(value) * 255 / alpha)) }
                raw += [plain(pixels[at + 2]), plain(pixels[at + 1]), plain(pixels[at]), pixels[at + 3]]
            }
        }
        var file = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        func number(_ value: Int) -> [UInt8] { [UInt8(value >> 24 & 255), UInt8(value >> 16 & 255), UInt8(value >> 8 & 255), UInt8(value & 255)] }
        func add(_ name: String, _ body: [UInt8]) {
            let content = Array(name.utf8) + body
            file.append(contentsOf: number(body.count) + content + number(Int(Int32(bitPattern: checksum(content)))))
        }
        add("IHDR", number(image.width) + number(image.height) + [8, 6, 0, 0, 0])
        var stream: [UInt8] = [0x78, 0x01]
        var (a, b) = (1, 0)
        for start in stride(from: 0, to: max(raw.count, 1), by: 65_535) {
            let end = min(start + 65_535, raw.count)
            let size = end - start
            stream += [end == raw.count ? 1 : 0, UInt8(size & 255), UInt8(size >> 8), UInt8(~size & 255), UInt8(~size >> 8 & 255)]
            stream += raw[start..<end]
        }
        for value in raw { a = (a + Int(value)) % 65_521; b = (b + a) % 65_521 }
        add("IDAT", stream + number(b << 16 | a))
        add("IEND", [])
        return file
    }

    private static let table: [UInt32] = (0..<256).map { index in (0..<8).reduce(UInt32(index)) { value, _ in value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 } }
    private static func checksum(_ bytes: [UInt8]) -> UInt32 { ~bytes.reduce(~UInt32(0)) { table[Int(($0 ^ UInt32($1)) & 255)] ^ ($0 >> 8) } }
}

/// The window decodes, draws and encodes; the shared code says what.
enum VideoExporter {
    static let canWriteMaster = false

    struct Order: Codable { var width, height, frameRate: Int; var bitrate: Double; var codec: String }

    @discardableResult
    static func export(_ document: ProjectDocument, lut: CubeLUT?, settings: ExportSettings, to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> Double? {
        if let missing = document.missingMedia.first { throw KadrError.missingFile(missing.title) }
        let build = try await CompositionBuilder.build(document, requiresMastering: true)
        let snapshot = CompositionBuilder.snapshot(document, build: build, lut: lut, options: RenderOptions(isFinal: true))
        let number = Films.keep(build, snapshot)
        defer { Films.release(number); Host.progress[number] = nil }
        Host.progress[number] = progress
        let scale = settings.is4K ? 2 : 1
        let (width, height) = (document.aspect.canvasWidth * scale, document.aspect.canvasHeight * scale)
        try? FileManager.default.removeItem(at: url)
        // A voice has its level already, and everything else was chosen to lie below it.
        let target: Double? = settings.levelsSound == true && CompositionBuilder.masteredFiles(document).isEmpty ? document.voice.mastering.targetLUFS : nil
        struct Answer: Decodable { var loudness: Double? }
        let answer: Answer = try await withTaskCancellationHandler {
            try await Host.ask("export", ["film": number, "file": url.path, "width": width, "height": height, "frameRate": document.frameRate, "duration": build.duration, "codec": settings.codec.rawValue,
                                          "bitrate": settings.bitrate(width: Double(width), height: Double(height), frameRate: document.frameRate), "target": target as Any? ?? NSNull(), "plan": try Plan(build).object], as: Answer.self)
        } onCancel: { Host.log("cancel-export") }
        try Task.checkCancellation()
        progress(1)
        return answer.loudness
    }

    static func loudness(of build: TimelineBuild) async throws -> (loudness: Double?, peak: Double) {
        struct Answer: Decodable { var loudness: Double?; var peak: Double }
        let answer = try await Host.ask("loudness", ["duration": build.duration, "plan": try Plan(build).object], as: Answer.self)
        return (answer.loudness, answer.peak)
    }
}

/// The tracks of a film as the window needs them: which part of which file when, and how loud
struct Plan: Encodable {
    struct Track: Encodable { var id: Int32; var isSound: Bool; var segments: [AVMutableCompositionTrack.Segment]; var ramps: [AVMutableAudioMixInputParameters.Ramp] }
    var tracks: [Track]
    var duration: Double

    init(_ build: TimelineBuild) {
        let ramps = Dictionary(build.audioMix.inputParameters.map { ($0.trackID, $0.ramps) }, uniquingKeysWith: { first, _ in first })
        tracks = build.composition.tracks.map { Track(id: $0.trackID, isSound: $0.mediaType == .audio, segments: $0.plan, ramps: ramps[$0.trackID] ?? []) }
        duration = build.duration
    }
    var object: Any { get throws { try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) } }
}

extension Host { nonisolated(unsafe) static var progress: [Int: @Sendable (Double) -> Void] = [:] }

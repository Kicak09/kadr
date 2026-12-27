import Foundation

// The window talks to the shared code with JSON: a buffer goes in, a buffer comes out.

@_cdecl("kadr_alloc") public func kadrAlloc(_ size: Int32) -> UnsafeMutableRawPointer { .allocate(byteCount: max(1, Int(size)), alignment: 16) }
@_cdecl("kadr_free") public func kadrFree(_ pointer: UnsafeMutableRawPointer) { pointer.deallocate() }

nonisolated(unsafe) private var answer = Data()

@_cdecl("kadr_answer") public func kadrAnswer(_ target: UnsafeMutableRawPointer) { answer.withUnsafeBytes { if let base = $0.baseAddress { target.copyMemory(from: base, byteCount: $0.count) } } }

/// - Returns: length of the answer, negative for an error with its text as the answer
@_cdecl("kadr_call") public func kadrCall(_ input: UnsafeMutableRawPointer, _ size: Int32) -> Int32 {
    do {
        answer = try Command.run(Data(bytes: input, count: Int(size)))
        return Int32(answer.count)
    } catch {
        answer = Data("\(error)".utf8)
        return -Int32(max(1, answer.count))
    }
}

struct Command: Decodable {
    var name: String
    var film: ProjectDocument?
    var clip: UUID?
    var time: Double?

    struct Piece: Encodable { var clip: UUID; var media: UUID; var start, end, sourceStart, sourceEnd: Double }
    struct Answer: Encodable { var film: ProjectDocument?; var duration: Double; var pieces: [Piece] }

    static func run(_ data: Data) throws -> Data {
        let command = try JSONDecoder().decode(Command.self, from: data)
        var film = command.film ?? ProjectDocument(name: "", recipe: .essay)
        if command.name == "trimEnd", let clip = command.clip, let time = command.time {
            film.editTimeline { film in film.clips.update(clip) { $0.trim(end: time) } }
        }
        let edl = film.edl
        return try JSONEncoder().encode(Answer(film: film, duration: edl.duration, pieces: edl.segments.map { Piece(clip: $0.clipID, media: $0.mediaID, start: $0.start, end: $0.end, sourceStart: $0.sourceStart, sourceEnd: $0.sourceEnd) }))
    }
}

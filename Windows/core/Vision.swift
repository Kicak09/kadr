import Foundation

// What the iPad asks its Vision framework, answered by the window: small models that lie next to the program, see app/engine/eyes.js.

// MARK: Silhouettes

/// The masks are made by the window. The renderer cannot wait, so a missing one is noted; the window makes it and draws once more.
final class PersonSegmenter {
    /// Frames whose person is not known yet, with the turn that makes them stand upright
    nonisolated(unsafe) static var people: [(frame: Int32, turn: Int)] = []
    nonisolated(unsafe) static var pictures: Set<String> = []
    nonisolated(unsafe) private static var objects: [String: CVPixelBuffer?] = [:]

    func mask(for frame: CVPixelBuffer, track: Int32 = 0, quarterTurn: Int = 0, isAccurate: Bool = false) -> CVPixelBuffer? {
        frame.isAsked = true
        if let known = frame.person { return known }
        if !Self.people.contains(where: { $0.frame == frame.id }) { Self.people.append((frame.id, quarterTurn)) }
        return nil
    }
    func reset() {}

    /// - Returns: `nil` as long as nobody has looked, afterwards the main object or `nil` inside
    static func object(in url: URL) -> CVPixelBuffer?? {
        if let known = objects.removeValue(forKey: url.path) { return .some(known) }
        pictures.insert(url.path)
        return .none
    }
    static func give(_ mask: CVPixelBuffer?, picture path: String) { objects[path] = .some(mask) }
}

private func mask(_ id: Int32, _ width: Int32, _ height: Int32) -> CVPixelBuffer? {
    id == 0 ? nil : CVPixelBuffer(id: id, width: Int(width), height: Int(height), format: kCVPixelFormatType_OneComponent8)
}

/// How many masks the last picture has missed
@_cdecl("kadr_missing") public func kadrMissing() -> Int32 { Int32(PersonSegmenter.people.count + PersonSegmenter.pictures.count) }

/// Was the person of this frame needed for the last picture?
@_cdecl("kadr_was_asked") public func kadrWasAsked(_ frame: Int32) -> Int32 {
    guard let buffer = CVPixelBuffer.living[frame]?.buffer else { return 0 }
    defer { buffer.isAsked = false }
    return buffer.isAsked ? 1 : 0
}

/// A mask without a number: this frame has no person that could be cut out.
@_cdecl("kadr_person") public func kadrPerson(_ frame: Int32, _ id: Int32, _ width: Int32, _ height: Int32) { CVPixelBuffer.living[frame]?.buffer?.person = .some(mask(id, width, height)) }

@_cdecl("kadr_object") public func kadrObject(_ path: UnsafeRawPointer, _ size: Int32, _ id: Int32, _ width: Int32, _ height: Int32) {
    PersonSegmenter.give(mask(id, width, height), picture: String(decoding: UnsafeRawBufferPointer(start: path, count: Int(size)), as: UTF8.self))
}

extension Session {
    /// The masks that are missing; asked once.
    func missingMasks() -> Any {
        defer { (PersonSegmenter.people, PersonSegmenter.pictures) = ([], []) }
        return ["people": PersonSegmenter.people.map { [Int($0.frame), $0.turn] }, "pictures": Array(PersonSegmenter.pictures)] as [String: Any]
    }
}

// MARK: Following

/// Follows the speaker, so that horizontal footage can be cropped to 9:16. The same steps as on the iPad.
struct AutoReframer: Sendable {
    var interval = 0.5
    var deadZone = 0.05
    private struct Subject: Decodable { var x, y: Double }
    private struct Seen: Decodable { var subject: Subject? }

    func analyze(url: URL, range: TimeSpan, progress: @Sendable (Double) -> Void) async throws -> [ReframeKey] {
        var keys: [ReframeKey] = []
        let count = max(1, Int(range.duration / interval))
        for index in 0...count {
            try Task.checkCancellation()
            let time = min(range.start + Double(index) * interval, range.end)
            if let seen = try? await Host.ask("subject", ["file": url.path, "time": time], as: Seen.self), let subject = seen.subject { keys.append(ReframeKey(time: time, x: subject.x, y: subject.y)) }
            progress(Double(index) / Double(count))
        }
        return Self.smoothed(keys, deadZone: deadZone)
    }

    static func smoothed(_ keys: [ReframeKey], deadZone: Double) -> [ReframeKey] {
        guard var held = keys.first else { return [] }
        var result = [held]
        for key in keys.dropFirst() {
            let isMoving = abs(key.x - held.x) > deadZone || abs(key.y - held.y) > deadZone * 1.6
            held.time = key.time
            if isMoving {
                held.x += (key.x - held.x) * 0.55
                held.y += (key.y - held.y) * 0.45
            }
            result.append(held)
        }
        return result
    }
}

/// Follows anything inside of a box drawn by the user, in both directions from the frame it was drawn on.
enum ObjectTracker {
    private struct Turn: Decodable { var turn: Int }
    private struct Steps: Decodable { var part: Double; var isDone: Bool; var steps: [[Double]] }

    static func track(_ box: CGRect, at time: Double, in url: URL, range: TimeSpan, progress: @Sendable (Double) -> Void) async throws -> [(time: Double, box: CGRect)] {
        let turn = try await Host.ask("follow", ["file": url.path, "from": range.start, "to": range.end, "time": time, "interval": max(1 / 15, range.duration / 600),
                                                 "box": [box.minX, box.minY, box.width, box.height].map { Double($0) }], as: Turn.self).turn
        do {
            while true {
                try Task.checkCancellation()
                let found = try await Host.ask("followed", ["turn": turn], as: Steps.self)
                progress(found.part)
                if found.isDone { return found.steps.map { ($0[0], CGRect(x: $0[1], y: $0[2], width: $0[3], height: $0[4])) } }
            }
        } catch {
            _ = try? await Host.ask("followed", ["turn": turn, "isOver": true])
            throw error
        }
    }
}

// MARK: Steadying

enum CameraMotionAnalyzer {
    /// - Parameter range: source seconds
    static func analyze(_ url: URL, range: TimeSpan, progress: @Sendable (Double) -> Void) async throws -> CameraMotion {
        var estimator = MotionEstimator()
        var motion: CameraMotion?
        var from = range.start
        while from < range.end {
            try Task.checkCancellation()
            // Every frame of about a second, only its brightness: number, width, height, then the times and the pixels
            let data = try await Host.ask("grays", ["file": url.path, "from": from, "to": range.end, "side": 400, "count": 30])
            guard data.count >= 16 else { break }
            let head = data.prefix(12).withUnsafeBytes { bytes in (0..<3).map { Int(bytes.loadUnaligned(fromByteOffset: $0 * 4, as: Int32.self)) } }
            let (count, width, height) = (head[0], head[1], head[2])
            guard count > 0, data.count >= 16 + count * (8 + width * height) else { break }
            let times = data.withUnsafeBytes { bytes in (0..<count).map { bytes.loadUnaligned(fromByteOffset: 16 + $0 * 8, as: Double.self) } }
            for (index, time) in times.enumerated() {
                let start = data.startIndex + 16 + count * 8 + index * width * height
                let frame = GrayFrame(width: width, height: height, pixels: [UInt8](data[start..<start + width * height]))
                var current = motion ?? CameraMotion(aspect: Double(width) / Double(height))
                current.append(time, estimator.add(frame))
                motion = current
            }
            from = (times.last ?? range.end) + 0.001
            progress((from - range.start) / max(range.duration, 0.1))
        }
        guard let motion, motion.times.count > 2 else { throw KadrError.noVideoTrack }
        return motion
    }
}

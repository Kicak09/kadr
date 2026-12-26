import Foundation

/// A change of the picture for a while. It lies above the film and its full-screen inserts, and below everything drawn and written.
struct FilmEffect: Codable, Sendable, Equatable {
    enum Kind: String, Codable, CaseIterable, Sendable, Identifiable {
        case blur, darken, brighten, mosaic, mono, magnify
        var id: String { rawValue }
    }

    enum Area: String, Codable, CaseIterable, Sendable { case whole, oval, rectangle }

    var kind: Kind
    var area = Area.whole
    /// 0...1
    var amount = 0.35
    /// The place gets darker as well, 0...1. Around a magnifying glass it is everything else.
    var dim = 0.0
    /// Seconds in which it begins and ends
    var rise = 0.4
    var fall = 0.5
    /// Everything but the area
    var isOutside = false
    /// The person stays as they are.
    var sparesPerson = false
    /// Edge of the area, 0...1
    var softness = 0.15
    /// Width of the area divided by its height
    var proportion = 1.0
    /// The title it belongs to: both come and go together.
    var title: UUID?

    /// Elements without a file of their own
    static let mediaID = UUID(uuid: (0x4B, 0x41, 0x44, 0x52, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 1))
    /// It begins this much before the title, so that the words come to a quiet picture.
    static let lead = 0.2

    /// The usual setting of a kind
    init(_ kind: Kind, area: Area? = nil) {
        self.kind = kind
        switch kind {
        case .blur: (amount, dim) = (0.35, 0.15)
        case .darken: amount = 0.45
        case .brighten: (amount, softness, self.area) = (0.35, 0.4, .oval)
        // A face must be covered in the very first frame.
        case .mosaic: (amount, rise, fall, self.area) = (0.4, 0, 0, .oval)
        case .mono: amount = 1
        case .magnify: (amount, softness, dim, self.area) = (0.4, 0, 0.35, .oval)
        }
        if let area { self.area = area }
        if self.area == .oval { proportion = kind == .mosaic || kind == .brighten ? 0.8 : 1 }
        if self.area == .rectangle { proportion = 1.6 }
    }

    /// How much of the effect is there: it grows and goes, it is never faded over a sharp copy.
    func presence(at local: Double, of duration: Double) -> Double {
        func soft(_ value: Double) -> Double { let x = min(max(value, 0), 1); return x * x * (3 - 2 * x) }
        // A short effect keeps both ends.
        let shrink = min(1, duration / max(rise + fall, 0.0001))
        let begin = rise > 0.001 ? soft(local / (rise * shrink)) : 1
        let end = fall > 0.001 ? soft((duration - local) / (fall * shrink)) : 1
        return min(begin, end)
    }

    /// Standard deviation of the blur in pixels. The shorter side counts, so that 16:9 and 9:16 look the same.
    static func sigma(_ amount: Double, shorterSide: Double) -> Double { amount * amount * 0.09 * shorterSide + amount * 0.012 * shorterSide }

    var magnification: Double { 1.1 + amount * 1.9 }

    func clip(start: Double, duration: Double) -> OverlayClip {
        var clip = OverlayClip(mediaID: Self.mediaID, start: start, duration: duration)
        clip.animation = .off
        clip.isGraphic = true
        clip.frame = OverlayFrameStyle(cornerRadius: 0, shadow: 0, hasBorder: false, scale: area == .oval ? 0.3 : 0.45, springIn: false, appliesLook: false)
        clip.effect = self
        clip.layout = area == .whole ? .fullscreen : .framed
        return clip
    }
}

/// How far the film is there: from black at the beginning and to black at the end.
struct FilmEnds: Codable, Sendable, Equatable {
    /// Seconds, 0 = at once
    var opening = 0.0
    var closing = 0.0

    var isPlain: Bool { opening < 0.02 && closing < 0.02 }

    func level(at time: Double, of duration: Double) -> Double {
        let begin = opening > 0.02 ? time / opening : 1
        let end = closing > 0.02 ? (duration - time) / closing : 1
        return min(max(min(begin, end), 0), 1)
    }

    func gain(of duration: Double) -> GainCurve? {
        isPlain || duration <= 0 ? nil : .fades(start: 0, end: duration, fadeIn: opening > 0.02 ? opening : 0, fadeOut: closing > 0.02 ? closing : 0, volume: 1)
    }
}

/// Louder or quieter for a while
struct VolumeChange: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    /// Seconds from the beginning of the sound
    var start: Double
    var duration: Double
    /// Decibels
    var gain: Double

    static let ramp = 0.5

    /// Several changes multiply; each comes and goes within half a second.
    static func curve(_ changes: [VolumeChange], from start: Double) -> GainCurve? {
        guard !changes.isEmpty else { return nil }
        var result: GainCurve?
        for change in changes {
            let ramp = min(Self.ramp, change.duration / 2)
            let (first, last, level) = (start + change.start, start + change.start + change.duration, pow(10, change.gain / 20))
            let own = GainCurve(points: [.init(time: first, gain: 1), .init(time: first + ramp, gain: level), .init(time: last - ramp, gain: level), .init(time: last, gain: 1)])
            result = result.map { $0.multiplied(by: own, from: min($0.points.first?.time ?? first, first), to: max($0.points.last?.time ?? last, last)) } ?? own
        }
        return result
    }
}

extension ProjectDocument {
    /// Inserts and drawings from the lowest to the highest
    var overlaysInOrder: [OverlayClip] { overlays.sorted { ($0.level ?? 0, $0.start) < ($1.level ?? 0, $1.start) } }

    /// Above or below everything it meets
    mutating func reorder(_ id: UUID, toFront: Bool) {
        let others = overlays.filter { $0.id != id }.map { $0.level ?? 0 }
        let level = toFront ? (others.max() ?? 0) + 1 : (others.min() ?? 0) - 1
        overlays.update(id) { $0.level = level }
    }

    func effect(for title: UUID) -> OverlayClip? { overlays.first { $0.effect?.title == title } }

    /// An effect below a title begins just before it, ends with it and disappears with it. Once it is moved by itself it is free.
    mutating func settleEffects(since old: ProjectDocument) {
        overlays.removeAll { clip in
            guard let title = clip.effect?.title, !titles.contains(where: { $0.id == title }) else { return false }
            return old.titles.contains { $0.id == title }
        }
        for index in overlays.indices {
            guard let id = overlays[index].effect?.title else { continue }
            guard let title = titles.first(where: { $0.id == id }) else { overlays[index].effect?.title = nil; continue }
            let was = old.overlays.first { $0.id == overlays[index].id }
            let before = old.titles.first { $0.id == id }
            let isMoved = was.map { $0.start != overlays[index].start || $0.duration != overlays[index].duration } ?? false
            // Both move when something before them is cut: then the effect still follows.
            if isMoved, before?.start == title.start, before?.duration == title.duration { overlays[index].effect?.title = nil; continue }
            let start = max(0, title.start - FilmEffect.lead)
            (overlays[index].start, overlays[index].duration) = (start, title.start + title.duration - start)
        }
    }
}

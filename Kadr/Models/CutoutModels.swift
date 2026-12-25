import Foundation

/// Removes the background: around a person, or a coloured screen behind them.
struct Cutout: Codable, Sendable, Equatable {
    enum Mode: String, Codable, CaseIterable, Sendable { case none, person, screen }
    var mode = Mode.none
    var key = RGBAColor(red: 0.10, green: 0.69, blue: 0.25)
    /// 0...1, how far a colour may be from the screen colour and still disappear
    var tolerance = 0.42
    var softness = 0.25
    /// -1 cuts into the figure, 1 leaves more around it
    var edge = 0.0

    var isActive: Bool { mode != .none }
}

/// What shows where the picture of a clip does not reach, or was removed.
struct Backdrop: Codable, Sendable, Equatable {
    enum Style: String, Codable, CaseIterable, Sendable { case black, blur, color, picture }
    var style = Style.black
    var color = RGBAColor(red: 0.13, green: 0.12, blue: 0.11)
    var pictureID: UUID?
    /// 0...1
    var blur = 0.5
}

extension KeyedDecodingContainer {
    func decode(_ type: Cutout.Type, forKey key: Key) throws -> Cutout { try decodeIfPresent(type, forKey: key) ?? Cutout() }
    func decode(_ type: Backdrop.Type, forKey key: Key) throws -> Backdrop { try decodeIfPresent(type, forKey: key) ?? Backdrop() }
    func decode(_ type: VoiceIsolation.Type, forKey key: Key) throws -> VoiceIsolation { try decodeIfPresent(type, forKey: key) ?? VoiceIsolation() }
}

/// Separation of speech from everything else, before the other voice tools.
struct VoiceIsolation: Codable, Sendable, Equatable, Hashable {
    /// 0 = off, 1 = only the voice
    var amount = 0.0
}

enum ScreenColor {
    /// Colour of an evenly lit screen from the border pixels of a frame, sRGB 0...1. `nil` without a clear colour.
    static func detect(border: [SIMD3<Float>]) -> RGBAColor? {
        let coloured = border.filter { max($0.x, $0.y, $0.z) - min($0.x, $0.y, $0.z) > 0.16 && max($0.y, $0.z) > $0.x }
        guard coloured.count * 4 > border.count else { return nil }
        func middle(_ path: KeyPath<SIMD3<Float>, Float>) -> Double { Double(coloured.map { $0[keyPath: path] }.sorted()[coloured.count / 2]) }
        return RGBAColor(red: middle(\.x), green: middle(\.y), blue: middle(\.z))
    }
}

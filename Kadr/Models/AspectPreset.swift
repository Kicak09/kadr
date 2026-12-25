import Foundation

/// Output format of a project.
enum AspectPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case youtube, reels, shorts, tiktok, portrait, square, classic, cinema

    var id: String { rawValue }

    /// One of every shape; the three 9:16 formats differ only in their safe zones.
    static let shapes: [AspectPreset] = [.youtube, .reels, .portrait, .square, .classic, .cinema]
    static let phoneScreens: [AspectPreset] = [.reels, .shorts, .tiktok]

    var title: String {
        switch self {
        case .reels: "Reels 9:16"
        case .shorts: "Shorts 9:16"
        case .tiktok: "TikTok 9:16"
        default: ratioName
        }
    }

    var ratioName: String {
        switch self {
        case .reels, .shorts, .tiktok: "9:16"
        case .youtube: "16:9"
        case .portrait: "4:5"
        case .square: "1:1"
        case .classic: "4:3"
        case .cinema: "21:9"
        }
    }

    /// Working canvas. Exports in 4K scale it by two.
    var canvasWidth: Int {
        switch self {
        case .youtube, .cinema: 1920
        case .classic: 1440
        default: 1080
        }
    }

    var canvasHeight: Int {
        switch self {
        case .reels, .shorts, .tiktok: 1920
        case .portrait: 1350
        case .cinema: 816
        default: 1080
        }
    }

    var ratio: Double { Double(canvasWidth) / Double(canvasHeight) }
    /// Narrow enough to need short caption lines.
    var isVertical: Bool { ratio < 1.1 }
    var isPhoneScreen: Bool { Self.phoneScreens.contains(self) }

    /// The shape closest to this footage.
    static func matching(width: Double, height: Double) -> AspectPreset {
        guard width > 0, height > 0 else { return .youtube }
        let wanted = log(width / height)
        return shapes.min { abs(log($0.ratio) - wanted) < abs(log($1.ratio) - wanted) } ?? .youtube
    }

    /// Parts of the frame covered by the host app's own interface, as fractions of the frame.
    var safeInsets: SafeInsets {
        switch self {
        case .reels: SafeInsets(top: 0.14, bottom: 0.20, leading: 0.06, trailing: 0.12)
        case .shorts: SafeInsets(top: 0.12, bottom: 0.24, leading: 0.05, trailing: 0.16)
        case .tiktok: SafeInsets(top: 0.13, bottom: 0.22, leading: 0.06, trailing: 0.14)
        case .youtube, .classic, .cinema: SafeInsets(top: 0.05, bottom: 0.10, leading: 0.05, trailing: 0.05)
        case .portrait, .square: SafeInsets(top: 0.05, bottom: 0.08, leading: 0.05, trailing: 0.05)
        }
    }
}

struct SafeInsets: Sendable, Equatable {
    var top: Double
    var bottom: Double
    var leading: Double
    var trailing: Double
}

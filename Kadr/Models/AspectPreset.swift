import Foundation

/// Output format of a project.
enum AspectPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case reels, shorts, tiktok, youtube

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reels: "Reels 9:16"
        case .shorts: "Shorts 9:16"
        case .tiktok: "TikTok 9:16"
        case .youtube: "YouTube 16:9"
        }
    }

    var isVertical: Bool { self != .youtube }

    /// Working canvas. Exports in 4K scale it by two.
    var canvasWidth: Int { isVertical ? 1080 : 1920 }
    var canvasHeight: Int { isVertical ? 1920 : 1080 }
    var ratio: Double { Double(canvasWidth) / Double(canvasHeight) }

    /// Parts of the frame covered by the host app's own interface, as fractions of the frame.
    var safeInsets: SafeInsets {
        switch self {
        case .reels: SafeInsets(top: 0.14, bottom: 0.20, leading: 0.06, trailing: 0.12)
        case .shorts: SafeInsets(top: 0.12, bottom: 0.24, leading: 0.05, trailing: 0.16)
        case .tiktok: SafeInsets(top: 0.13, bottom: 0.22, leading: 0.06, trailing: 0.14)
        case .youtube: SafeInsets(top: 0.05, bottom: 0.10, leading: 0.05, trailing: 0.05)
        }
    }
}

struct SafeInsets: Sendable, Equatable {
    var top: Double
    var bottom: Double
    var leading: Double
    var trailing: Double
}

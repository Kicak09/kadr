import Foundation

/// Times as they are read on the screen. Polish numbers have a comma.
enum TimeFormat {
    /// 2,5
    static func decimal(_ seconds: Double) -> String { String(format: "%.1f", seconds).replacingOccurrences(of: ".", with: ",") }

    /// 1:05,3
    static func short(_ seconds: Double) -> String {
        let tenths = Int((max(0, seconds) * 10).rounded(.down))
        return String(format: "%d:%02d,%d", tenths / 600, tenths / 10 % 60, tenths % 10)
    }

    /// 1:05, 1:02:05: the way YouTube reads it
    static func clock(_ seconds: Double) -> String {
        let whole = Int(max(0, seconds) + 0.001)
        return whole >= 3600 ? String(format: "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60) : String(format: "%d:%02d", whole / 60, whole % 60)
    }

    /// 01:05
    static func ruler(_ seconds: Double) -> String {
        let whole = Int(max(0, seconds).rounded())
        return String(format: "%02d:%02d", whole / 60, whole % 60)
    }

    /// 01:05:12, the last part counts frames. Hours only stand there when the film has them.
    static func timecode(_ seconds: Double, frameRate: Int) -> String {
        let rate = max(1, frameRate)
        let frames = Int((max(0, seconds) * Double(rate) + 0.01).rounded(.down))
        let whole = frames / rate
        let short = String(format: "%02d:%02d:%02d", whole / 60 % 60, whole % 60, frames % rate)
        return whole < 3600 ? short : String(format: "%02d:", whole / 3600) + short
    }
}

extension String {
    /// The name of a drawing without the pack behind it: "Żarówka (Nauka i praca)" is only "Żarówka" on the screen.
    var withoutPack: String {
        guard hasSuffix(")"), let bracket = range(of: " (", options: .backwards), bracket.lowerBound > startIndex else { return self }
        return String(self[..<bracket.lowerBound])
    }
}

extension ProjectDocument {
    /// Name of an insert as it is shown. Own films and photos keep everything their file is called.
    func shownName(of clip: OverlayClip) -> String {
        // A chart may have become another one than its file was.
        if let chart = clip.chart { return L.Charts.kindName(chart.kind) }
        let title = media[clip.mediaID]?.title ?? ""
        return clip.isInsert ? title : title.withoutPack
    }
}

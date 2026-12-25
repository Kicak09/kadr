import Foundation

enum SubtitleExporter {
    enum Format: String, CaseIterable, Sendable { case srt, vtt }

    static func export(_ cues: [CaptionCue], format: Format) -> String {
        let visible = cues.filter { $0.end > $0.start && !$0.words.isEmpty }
        switch format {
        case .srt:
            return visible.enumerated().map { index, cue in
                "\(index + 1)\n\(timestamp(cue.start, ",")) --> \(timestamp(cue.end, ","))\n\(cue.text)\n"
            }.joined(separator: "\n")
        case .vtt:
            return "WEBVTT\n\n" + visible.map { cue in
                let text = cue.text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                return "\(timestamp(cue.start, ".")) --> \(timestamp(cue.end, "."))\n\(text)\n"
            }.joined(separator: "\n")
        }
    }

    static func timestamp(_ seconds: Double, _ separator: String) -> String {
        let total = Int((max(0, seconds) * 1000).rounded())
        return String(format: "%02d:%02d:%02d%@%03d", total / 3_600_000, total / 60_000 % 60, total / 1000 % 60,
                      separator as NSString, total % 1000)
    }
}

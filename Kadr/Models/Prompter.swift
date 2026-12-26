import Foundation

/// Cuts a text into lines that can be read in one breath.
enum Prompter {
    static func lines(_ script: String, words most: Int = 11) -> [String] {
        var lines: [String] = []
        for paragraph in script.split(whereSeparator: \.isNewline) {
            var line: [Substring] = []
            for word in paragraph.split(separator: " ") {
                line.append(word)
                let ends = word.last.map { ".?!…".contains($0) } ?? false
                let pauses = line.count >= 6 && (word.last.map { ",;:–—".contains($0) } ?? false)
                if ends || pauses || line.count >= most { lines.append(line.joined(separator: " ")); line = [] }
            }
            if !line.isEmpty { lines.append(line.joined(separator: " ")) }
        }
        return lines
    }

    /// Number of the line that is read at a moment; the end of a sentence takes a short breath.
    static func line(at time: Double, of lines: [String], wordsPerMinute: Double) -> Int {
        var passed = 0.0
        for (index, line) in lines.enumerated() {
            passed += Double(line.split(separator: " ").count) / max(wordsPerMinute, 1) * 60 + (line.last.map { ".?!…".contains($0) } == true ? 0.35 : 0)
            if time < passed { return index }
        }
        return max(0, lines.count - 1)
    }
}

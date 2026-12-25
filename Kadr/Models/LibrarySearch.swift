import Foundation

/// Forgiving search: no accents, any order of words, and other endings of a word also match.
struct LibrarySearch: Sendable {
    private let words: [String]
    var isEmpty: Bool { words.isEmpty }

    init(_ query: String) { words = Self.words(query).map(Self.stem) }

    /// Every word of the query must begin some word of the fields.
    func matches(_ fields: [String]) -> Bool {
        guard !words.isEmpty else { return true }
        let known = fields.flatMap(Self.words)
        return words.allSatisfy { word in known.contains { $0.hasPrefix(word) } }
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "ł", with: "l").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pl_PL"))
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// "strzałki" and "strzałka" both become "strzalk".
    private static func stem(_ word: String) -> String {
        word.count > 4 && word.last.map("aeiouy".contains) == true ? String(word.dropLast()) : word
    }
}

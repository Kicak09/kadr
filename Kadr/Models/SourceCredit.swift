import Foundation

/// Where a picture, a film or a sound comes from, in the words of the user.
struct SourceCredit: Codable, Sendable, Hashable {
    var title = ""
    var author = ""
    var link = ""
    var licence = ""
    var note = ""
    /// Made by the user: nothing has to be named
    var isOwn: Bool?

    /// Nothing that could be shown to a viewer
    var isEmpty: Bool { [title, author, link, licence, note].allSatisfy { Self.clean($0).isEmpty } }

    /// Only pages of the web can be opened from a list or a PDF. "wikipedia.org/wiki/Kot" counts as well.
    var webLink: URL? {
        let text = Self.clean(link)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        let isBare = text.range(of: #"^[\p{L}0-9-]+(\.[\p{L}0-9-]+)+([/?#].*)?$"#, options: .regularExpression) != nil
        guard let url = URL(string: isBare ? "https://" + text : text), ["http", "https"].contains(url.scheme?.lowercased()), url.host?.isEmpty == false else { return nil }
        return url
    }

    /// "youtube.com"
    var site: String? { webLink?.host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } }

    /// "Author, Title", or the page when nothing else is known
    var short: String {
        let named = [author, title].map(Self.clean).filter { !$0.isEmpty }
        if !named.isEmpty { return named.joined(separator: ", ") }
        return site ?? [link, note, licence].map(Self.clean).first { !$0.isEmpty } ?? ""
    }

    static func clean(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
}

/// Sources that were written once: the same file brings its source along into the next film.
enum SourceMemory {
    static let mediaKey = "sources.media", soundKey = "sources.sounds"

    static func all(_ key: String, in store: UserDefaults = .standard) -> [String: SourceCredit] {
        store.data(forKey: key).flatMap { try? JSONDecoder().decode([String: SourceCredit].self, from: $0) } ?? [:]
    }

    static func keep(_ credit: SourceCredit?, for file: String, _ key: String, in store: UserDefaults = .standard) {
        var list = all(key, in: store)
        guard list[file] != credit else { return }
        list[file] = credit
        store.set(try? JSONEncoder().encode(list), forKey: key)
    }

    /// Recognises a file without its name: its length, its beginning and its end.
    static func mark(of url: URL) -> String? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        let part = 65_536
        guard let size = try? file.seekToEnd(), size > 0, (try? file.seek(toOffset: 0)) != nil, var data = try? file.read(upToCount: part) else { return nil }
        if size > UInt64(part) {
            guard (try? file.seek(toOffset: size - UInt64(min(UInt64(part), size - UInt64(part))))) != nil, let end = try? file.readToEnd() else { return nil }
            data.append(end)
        }
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in data { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return "\(size)-\(String(hash, radix: 16))"
    }
}

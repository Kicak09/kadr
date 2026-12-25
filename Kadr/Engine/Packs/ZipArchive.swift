import Foundation

/// Reads the entries of a ZIP file: stored ones everywhere, compressed ones on Apple systems.
struct ZipArchive {
    enum Failure: Error { case notAnArchive, unsupported }

    private struct Entry {
        var offset: Int
        var packedSize: Int
        var size: Int
        var method: Int
    }

    private let data: Data
    private var entries: [String: Entry] = [:]
    var names: [String] { entries.keys.sorted() }

    init(_ data: Data) throws {
        // Offsets below count from the first byte.
        self.data = data.startIndex == 0 ? data : Data(data)
        guard data.count >= 22 else { throw Failure.notAnArchive }
        // The directory is announced at the very end, before an optional comment.
        var end = data.count - 22
        let earliest = max(0, end - 65_535)
        while end >= earliest, number(end, 4) != 0x0605_4b50 { end -= 1 }
        guard end >= earliest else { throw Failure.notAnArchive }
        var position = number(end + 16, 4)
        for _ in 0..<number(end + 10, 2) {
            guard position + 46 <= data.count, number(position, 4) == 0x0201_4b50 else { throw Failure.notAnArchive }
            let nameLength = number(position + 28, 2)
            guard position + 46 + nameLength <= data.count else { throw Failure.notAnArchive }
            let name = String(decoding: self.data[(position + 46)..<(position + 46 + nameLength)], as: UTF8.self)
            entries[name] = Entry(offset: number(position + 42, 4), packedSize: number(position + 20, 4), size: number(position + 24, 4), method: number(position + 10, 2))
            position += 46 + nameLength + number(position + 30, 2) + number(position + 32, 2)
        }
    }

    func contents(of name: String) throws -> Data? {
        guard let entry = entries[name] else { return nil }
        guard entry.offset + 30 <= data.count, number(entry.offset, 4) == 0x0403_4b50 else { throw Failure.notAnArchive }
        let start = entry.offset + 30 + number(entry.offset + 26, 2) + number(entry.offset + 28, 2)
        guard start + entry.packedSize <= data.count else { throw Failure.notAnArchive }
        let packed = data.subdata(in: start..<(start + entry.packedSize))
        switch entry.method {
        case 0: return packed
        case 8:
            #if canImport(Darwin)
            let content = try (packed as NSData).decompressed(using: .zlib) as Data
            guard content.count == entry.size else { throw Failure.notAnArchive }
            return content
            #else
            throw Failure.unsupported
            #endif
        default: throw Failure.unsupported
        }
    }

    /// Little endian; 0 outside of the file.
    private func number(_ position: Int, _ bytes: Int) -> Int {
        guard position >= 0, position + bytes <= data.count else { return 0 }
        return (0..<bytes).reduce(0) { $0 | Int(data[position + $1]) << (8 * $1) }
    }
}

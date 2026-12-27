import Foundation

/// Keeps what was used last, up to a total size.
struct LimitedCache<Key: Hashable, Value> {
    private struct Entry {
        var value: Value
        var size: Int
        var used: Int
    }

    let limit: Int
    private(set) var size = 0
    private var entries: [Key: Entry] = [:]
    private var clock = 0

    init(limit: Int) { self.limit = limit }

    func contains(_ key: Key) -> Bool { entries[key] != nil }

    mutating func value(for key: Key) -> Value? {
        clock += 1
        entries[key]?.used = clock
        return entries[key]?.value
    }

    /// The newest one stays, however large it is.
    mutating func insert(_ value: Value, for key: Key, size new: Int) {
        clock += 1
        size += new - (entries[key]?.size ?? 0)
        entries[key] = Entry(value: value, size: new, used: clock)
        while size > limit, entries.count > 1, let oldest = entries.min(by: { $0.value.used < $1.value.used }) {
            size -= oldest.value.size
            entries[oldest.key] = nil
        }
    }

    mutating func removeAll() {
        entries.removeAll()
        size = 0
    }
}

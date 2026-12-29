import Foundation
import KadrHost

// Parts of the system that WebAssembly does not have. There is one thread, so nothing ever waits for a lock.

struct DispatchQoS { static let utility = DispatchQoS(), userInitiated = DispatchQoS(), background = DispatchQoS(), userInteractive = DispatchQoS() }

/// Work in the background is simply done. Pictures it asks for are only read ahead.
final class DispatchQueue: @unchecked Sendable {
    nonisolated(unsafe) static var isAhead = false
    init(label: String, qos: DispatchQoS = .utility) {}
    func async(execute work: () -> Void) {
        let before = Self.isAhead
        Self.isAhead = true
        work()
        Self.isAhead = before
    }
    func sync<T>(execute work: () throws -> T) rethrows -> T { try work() }
}

@discardableResult func autoreleasepool<T>(invoking body: () throws -> T) rethrows -> T { try body() }

extension URL {
    func startAccessingSecurityScopedResource() -> Bool { false }
    func stopAccessingSecurityScopedResource() {}
}

/// Everything that comes with the app lies in /app. (The library for WebAssembly loses the last letter of some names.)
final class Bundle: Sendable {
    static let main = Bundle()
    let resourceURL: URL? = URL(fileURLWithPath: "/app", isDirectory: true)
    var infoDictionary: [String: Any]? { nil }
    func url(forResource name: String, withExtension ending: String?, subdirectory: String? = nil) -> URL? {
        let path = "/app/" + (subdirectory.map { $0 + "/" } ?? "") + name + (ending.map { "." + $0 } ?? "")
        return FileManager.default.fileExists(atPath: path) ? URL(fileURLWithPath: path) : nil
    }
    func urls(forResourcesWithExtension ending: String, subdirectory: String?) -> [URL]? {
        let folder = URL(fileURLWithPath: "/app/" + (subdirectory ?? ""), isDirectory: true)
        return (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?.filter { $0.pathExtension == ending }
    }
}

extension FileManager {
    /// The library for WebAssembly only knows the one with a path.
    func contentsOfDirectory(at url: URL, includingPropertiesForKeys keys: [URLResourceKey]?, options: DirectoryEnumerationOptions = []) throws -> [URL] {
        try contentsOfDirectory(atPath: url.path).filter { !options.contains(.skipsHiddenFiles) || !$0.hasPrefix(".") }.map { url.appendingPathComponent($0) }
    }

    /// Asked of the system itself: the library counts in 32 bits here, and one recording can be larger.
    func sizeAndDate(of file: URL) -> (Int64, Date)? {
        var facts = stat()
        guard stat(file.path, &facts) == 0 else { return nil }
        return (Int64(facts.st_size), Date(timeIntervalSince1970: Double(facts.st_mtim.tv_sec) + Double(facts.st_mtim.tv_nsec) / 1e9))
    }

    /// The one of the library goes by way of a second file, which it cannot do here.
    @discardableResult func createFile(atPath path: String, contents: Data?) -> Bool { (try? (contents ?? Data()).write(to: URL(fileURLWithPath: path))) != nil }

    /// With everything inside
    func removeItem(at url: URL) throws {
        var isFolder: ObjCBool = false
        guard fileExists(atPath: url.path, isDirectory: &isFolder) else { throw CocoaError(.fileNoSuchFile) }
        if isFolder.boolValue { for name in try contentsOfDirectory(atPath: url.path) { try removeItem(at: url.appendingPathComponent(name)) } }
        guard (isFolder.boolValue ? rmdir(url.path) : unlink(url.path)) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    /// One file, in pieces
    func copyItem(at source: URL, to target: URL) throws {
        guard !fileExists(atPath: target.path) else { throw CocoaError(.fileWriteFileExists) }
        guard let input = fopen(source.path, "rb") else { throw CocoaError(.fileReadNoSuchFile) }
        defer { fclose(input) }
        guard let output = fopen(target.path, "wb") else { throw CocoaError(.fileWriteUnknown) }
        defer { fclose(output) }
        var piece = [UInt8](repeating: 0, count: 1 << 20)
        while true {
            let count = fread(&piece, 1, piece.count, input)
            guard count > 0 else { break }
            guard fwrite(piece, 1, count, output) == count else { throw CocoaError(.fileWriteOutOfSpace) }
        }
    }
}

extension Data {
    /// Beside the old file first, so that there is always a complete one.
    func write(to url: URL, isWhole: Bool) throws {
        let new = url.deletingLastPathComponent().appendingPathComponent(".new-" + url.lastPathComponent)
        try write(to: new)
        guard rename(new.path, url.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}

/// Settings in one small file
final class UserDefaults: @unchecked Sendable {
    static let standard = UserDefaults()
    private var values: [String: Any]
    private static let file = AppFolders.documents.deletingLastPathComponent().appendingPathComponent("settings.json")

    private init() { values = (try? Data(contentsOf: Self.file)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:] }

    private func save() { if let data = try? JSONSerialization.data(withJSONObject: values, options: [.sortedKeys]) { try? data.write(to: Self.file) } }

    func set(_ value: Any?, forKey key: String) {
        if let data = value as? Data { values[key] = ["data": data.base64EncodedString()] } else if let value { values[key] = value } else { values[key] = nil }
        save()
    }
    func removeObject(forKey key: String) { set(nil, forKey: key) }
    func object(forKey key: String) -> Any? { values[key] }
    func string(forKey key: String) -> String? { values[key] as? String }
    func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    func integer(forKey key: String) -> Int { (values[key] as? NSNumber)?.intValue ?? values[key] as? Int ?? 0 }
    func double(forKey key: String) -> Double { (values[key] as? NSNumber)?.doubleValue ?? values[key] as? Double ?? 0 }
    func stringArray(forKey key: String) -> [String]? { (values[key] as? [Any])?.compactMap { $0 as? String } }
    func array(forKey key: String) -> [Any]? { values[key] as? [Any] }
    func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
    func data(forKey key: String) -> Data? { ((values[key] as? [String: Any])?["data"] as? String).flatMap { Data(base64Encoded: $0) } }
}

/// The window behind the code
enum Host {
    struct Failure: LocalizedError { var errorDescription: String? }

    nonisolated(unsafe) private static var number: Int32 = 0
    nonisolated(unsafe) private static var waiting: [Int32: CheckedContinuation<Data, any Error>] = [:]

    /// Asks the window for something that takes its time.
    static func ask(_ name: String, _ values: [String: Any]) async throws -> Data {
        var question = values
        question["ask"] = name
        let text = try JSONSerialization.data(withJSONObject: question)
        return try await withCheckedThrowingContinuation { continuation in
            number += 1
            waiting[number] = continuation
            text.withUnsafeBytes { kadr_js_ask(number, $0.baseAddress!, Int32($0.count)) }
        }
    }

    static func ask<Answer: Decodable>(_ name: String, _ values: [String: Any], as: Answer.Type) async throws -> Answer {
        try JSONDecoder().decode(Answer.self, from: try await ask(name, values))
    }

    static func resume(_ number: Int32, _ data: Data, isError: Bool) {
        guard let continuation = waiting.removeValue(forKey: number) else { return }
        if isError { continuation.resume(throwing: Failure(errorDescription: String(decoding: data, as: UTF8.self))) } else { continuation.resume(returning: data) }
    }

    /// Says something to the user without stopping the work.
    static func tell(_ text: String) { Task { _ = try? await ask("tell", ["text": text]) } }

    static func log(_ text: String) {
        var text = text
        text.withUTF8 { if let base = $0.baseAddress { kadr_js_log(base, Int32($0.count)) } }
    }
}

func withUTF8<Result>(_ text: String, _ body: (UnsafeRawPointer, Int32) -> Result) -> Result {
    var text = text
    return text.withUTF8 { buffer in
        guard let base = buffer.baseAddress else { return withUnsafeBytes(of: 0) { body($0.baseAddress!, 0) } }
        return body(UnsafeRawPointer(base), Int32(buffer.count))
    }
}

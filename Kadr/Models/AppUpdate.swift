import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The newest published version, as its file kadr.json describes it
struct AppUpdate: Sendable, Equatable {
    var version: String
    var build: Int
    var notes: String

    static let file = URL(string: "https://github.com/Kicak09/kadr/releases/latest/download/kadr.json")!
    static let page = URL(string: "https://github.com/Kicak09/kadr/releases/latest")!
    static let sideStore = URL(string: "sidestore://")!

    enum Failure: Error { case unreadable }

    static func newest(in data: Data) throws -> AppUpdate {
        struct List: Decodable { var apps: [App] }
        struct App: Decodable { var versions: [Version] }
        struct Version: Decodable { var version: String; var buildVersion: String?; var localizedDescription: String? }
        let all = try JSONDecoder().decode(List.self, from: data).apps.flatMap(\.versions).compactMap { entry -> AppUpdate? in
            // Older lists had the number only at the end of the version: 2.0.104
            guard let build = Int(entry.buildVersion ?? "") ?? entry.version.split(separator: ".").last.flatMap({ Int($0) }) else { return nil }
            return AppUpdate(version: entry.version, build: build, notes: (entry.localizedDescription ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        guard let newest = all.max(by: { $0.build < $1.build }) else { throw Failure.unreadable }
        return newest
    }

    /// 2.0.99 is older than 2.0.104: numbers are compared, not letters.
    func isNewer(than installed: String?) -> Bool { build > (installed.flatMap { Int($0) } ?? 0) }

    /// Asks once, when somebody taps. Nothing about the user or the iPad goes along: no cookies, no version, no name of the device.
    static func fetch() async throws -> AppUpdate {
        let setup = URLSessionConfiguration.ephemeral
        (setup.httpShouldSetCookies, setup.httpCookieAcceptPolicy, setup.timeoutIntervalForRequest) = (false, .never, 20)
        let session = URLSession(configuration: setup)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: file, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        request.setValue("pl", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_000_000 else { throw Failure.unreadable }
        return try newest(in: data)
    }
}

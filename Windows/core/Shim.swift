import Foundation

// What the shared code of Kadr needs from Apple's systems and WebAssembly does not have.

/// There is one thread, so work in the background is simply done.
struct DispatchQoS { static let utility = DispatchQoS(), userInitiated = DispatchQoS(), background = DispatchQoS() }

final class DispatchQueue: Sendable {
    init(label: String, qos: DispatchQoS = .utility) {}
    func async(execute work: () -> Void) { work() }
    func sync<T>(execute work: () throws -> T) rethrows -> T { try work() }
}

extension URL {
    func startAccessingSecurityScopedResource() -> Bool { false }
    func stopAccessingSecurityScopedResource() {}
}

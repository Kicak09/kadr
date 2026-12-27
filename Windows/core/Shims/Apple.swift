import Foundation

// Small things of iPadOS that the editing code asks for.

struct Binding<Value> {
    private let get: () -> Value
    private let set: (Value) -> Void
    init(get: @escaping () -> Value, set: @escaping (Value) -> Void) { (self.get, self.set) = (get, set) }
    var wrappedValue: Value { get { get() } nonmutating set { set(newValue) } }
}

struct UIBackgroundTaskIdentifier: Equatable { static let invalid = UIBackgroundTaskIdentifier() }
@MainActor
final class UIApplication {
    enum State { case active, inactive, background }
    static let shared = UIApplication()
    /// The window keeps the computer awake while this is on.
    var isIdleTimerDisabled = false
    var applicationState: State { .active }
    func beginBackgroundTask(_ handler: @escaping () -> Void) -> UIBackgroundTaskIdentifier { .invalid }
    func endBackgroundTask(_ id: UIBackgroundTaskIdentifier) {}
}
struct UISelectionFeedbackGenerator { func selectionChanged() {} }
enum UIAccessibility {
    enum Notification { case announcement }
    static func post(notification: Notification, argument: Any?) {}
}
func CACurrentMediaTime() -> Double { Date().timeIntervalSinceReferenceDate }

@MainActor
final class DiagnosticMonitor {
    static let shared = DiagnosticMonitor()
    static let device = "Windows"
    let crashReports: [String] = []
}

extension DiagnosticLog { static let shared = DiagnosticLog(url: AppFolders.documents.deletingLastPathComponent().appendingPathComponent("journal.txt")) }

/// The preview has no sound while a commentary is recorded.
final class SilentPlayer { var isMuted = false }

extension AppState {
    /// Stands on the timeline for a film that has to be chosen.
    static func placeholder() -> Data {
        PNG.data(CGImage(width: 64, height: 36, bytes: (0..<64 * 36).flatMap { _ in [61, 61, 61, 255] as [UInt8] }))
    }
}

/// Lengths of sound files that were opened before
final class SoundLengths: @unchecked Sendable {
    static let shared = SoundLengths()
    private var known: [URL: Double] = [:]
    func length(of url: URL) -> Double? { known[url] }
    func note(_ seconds: Double, of url: URL) { known[url] = seconds }
}

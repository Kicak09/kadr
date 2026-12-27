import Foundation

/// Films made one after another. iPadOS stops the work soon after the app has left the screen:
/// the film that was being made then begins again after the return, and the others follow.
@MainActor
enum ExportSeries {
    /// - Parameters:
    ///   - make: one film; `interrupted` when it failed because the app was away
    ///   - comeBack: returns when the app is on the screen again
    /// - Returns: films that could not be made, and why
    static func run(_ films: Int, make: @MainActor (Int) async throws -> Void, comeBack: @MainActor () async throws -> Void) async throws -> [(film: Int, problem: any Error)] {
        var problems: [(film: Int, problem: any Error)] = []
        var film = 0
        while film < films {
            do {
                try await make(film)
                film += 1
            } catch KadrError.interrupted {
                try await comeBack()
                try Task.checkCancellation()
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                problems.append((film, error))
                film += 1
            }
        }
        return problems
    }
}

import XCTest
@testable import Kadr

/// Real transcription of Polish speech. Runs only when the build machine provides a recording.
final class SpeechTests: XCTestCase {
    private func check(_ model: WhisperModel) async throws {
        guard let path = ProcessInfo.processInfo.environment["KADR_SPEECH"] else { throw XCTSkip("no recording") }
        let service = WhisperKitService.shared
        var begin = Date()
        func lap(_ name: String) {
            print("SPEECH \(model.rawValue) \(name): \(String(format: "%.0f", Date().timeIntervalSince(begin))) s")
            begin = Date()
        }
        try await service.download(model) { _ in }
        lap("download and preparation")
        await service.unload()
        // Loads again from the disk, like the next start of the app.
        let words = try await service.transcribe(URL(fileURLWithPath: path), model: model) { _ in }
        lap("transcription")
        let text = words.map(\.text).joined(separator: " ")
        print("SPEECH \(model.rawValue) text: \(text)")
        await service.unload()
        XCTAssertTrue(text.lowercased().contains("napisy"), text)
        XCTAssertTrue(zip(words, words.dropFirst()).allSatisfy { $0.start <= $1.start })
    }

    func testQuickModel() async throws { try await check(.quick) }
    func testTurboModel() async throws { try await check(.turbo) }
    func testAccurateModel() async throws { try await check(.accurate) }
}

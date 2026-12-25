import XCTest
@testable import Kadr

final class AutoLookAnalyzerTests: XCTestCase {
    /// Grey ramp around `middle`, tinted by `cast`.
    private func scene(middle: Float, spread: Float = 0.8, cast: SIMD3<Float> = SIMD3(1, 1, 1)) -> [SIMD3<Float>] {
        (0..<2000).map { index in
            let t = Float(index) / 1999
            return SIMD3(repeating: middle * (1 - spread + 2 * spread * t)) * cast
        }
    }

    private func propose(_ pixels: [SIMD3<Float>], format: SourceColorFormat = .sdr) throws -> AutoLookProposal {
        LookAdvisor.propose(statistics: try XCTUnwrap(LookStatistics(linearPixels: pixels)), colorFormat: format)
    }

    private func technicalEV(_ proposal: AutoLookProposal) throws -> Double {
        let recipe = try XCTUnwrap(EditingRecipePreset.builtIn.first { $0.id == proposal.recipeID })
        return proposal.look.exposureEV - recipe.look.exposureEV
    }

    func testUnderexposedCoolDaylight() throws {
        let proposal = try propose(scene(middle: 0.08, cast: SIMD3(0.8, 1, 1.3)), format: .hlg)
        XCTAssertGreaterThan(try technicalEV(proposal), 0.2)
        XCTAssertGreaterThan(proposal.look.temperature, 0.1, "a cool cast is warmed up")
        XCTAssertEqual(proposal.report, "Lekko niedoświetlone, chłodne światło dzienne, HDR Dolby Vision.")
    }

    func testClippedHighlightsAreProtected() throws {
        var pixels = scene(middle: 0.10)
        pixels += [SIMD3<Float>](repeating: SIMD3(1, 1, 1), count: 400)
        let proposal = try propose(pixels)
        let recipe = try XCTUnwrap(EditingRecipePreset.builtIn.first { $0.id == proposal.recipeID })
        XCTAssertLessThanOrEqual(try technicalEV(proposal), 0.15 + 1e-9)
        XCTAssertLessThan(proposal.look.highlights, recipe.look.highlights - 0.2)
        XCTAssertLessThan(proposal.look.bloom, recipe.look.bloom)
        XCTAssertTrue(proposal.report.contains("przepalone"))
    }

    func testFluorescentGreenGetsMagenta() throws {
        let proposal = try propose(scene(middle: 0.18, cast: SIMD3(1, 1.2, 0.95)))
        XCTAssertGreaterThan(proposal.look.tint, 0.1)
        XCTAssertTrue(proposal.report.contains("świetlówki"))
    }

    func testNightStaysNight() throws {
        let proposal = try propose(scene(middle: 0.02, cast: SIMD3(1.3, 1, 0.7)))
        XCTAssertEqual(proposal.recipeID, "nightDiary")
        XCTAssertLessThan(try technicalEV(proposal), 0.75)
    }

    func testCorrectionsAreAlwaysSafe() throws {
        for middle in [0.001, 0.05, 0.2, 0.6, 0.95] as [Float] {
            for cast in [SIMD3<Float>(1, 1, 1), SIMD3(2, 1, 0.3), SIMD3(0.4, 1, 2), SIMD3(0.5, 1.6, 0.5)] {
                let look = try propose(scene(middle: middle, cast: cast)).look
                XCTAssertTrue((-1...1).contains(look.exposureEV))
                XCTAssertTrue((-0.5...0.5).contains(look.temperature))
                XCTAssertTrue((-0.3...0.3).contains(look.tint))
                XCTAssertTrue((0.85...1.4).contains(look.contrast))
            }
        }
        XCTAssertNil(LookStatistics(linearPixels: []))
    }

    func testIntensityZeroIsNeutral() {
        XCTAssertEqual(LookPreset.nostalgia35.parameters.scaled(0), .neutral)
        XCTAssertEqual(LookPreset.noir.parameters.scaled(1), LookPreset.noir.parameters)
        XCTAssertEqual(LookPreset.noir.parameters.scaled(0.5).saturation, 0.5, accuracy: 1e-9)
    }

    func testWheelPushesHueWithoutBrightness() {
        let wheel = ColorWheel().moved(toX: 3, y: 4)
        XCTAssertEqual(wheel.x, 0.6, accuracy: 1e-9)
        XCTAssertEqual(wheel.y, 0.8, accuracy: 1e-9)
        XCTAssertEqual(wheel.rgb.x + wheel.rgb.y + wheel.rgb.z, 0, accuracy: 1e-9)
        XCTAssertEqual(ColorWheel(x: 1).rgb.x, 1, accuracy: 1e-9)
        XCTAssertGreaterThan(ColorWheel(x: -0.5, y: 0.866).rgb.y, 0.99)
    }

    func testLooksSavedBeforeTheWheelsStillOpen() throws {
        var look = LookPreset.noir.parameters
        look.highlightWheel = ColorWheel(x: 0.2, y: 0.1, level: -0.3)
        let data = try JSONEncoder().encode(look)
        XCTAssertEqual(try JSONDecoder().decode(LookParameters.self, from: data), look)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["shadowWheel", "midtoneWheel", "highlightWheel"] { json[key] = nil }
        let old = try JSONDecoder().decode(LookParameters.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old, LookPreset.noir.parameters)
    }
}

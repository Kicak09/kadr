import XCTest
@testable import Kadr

final class CubicBezierTests: XCTestCase {
    func testKnownValues() {
        XCTAssertEqual(CubicBezierCurve(0.25, 0.1, 0.25, 1).value(at: 0.5), 0.8024, accuracy: 1e-3)  // CSS "ease"
        XCTAssertEqual(CubicBezierCurve.easeInOut.value(at: 0.5), 0.5, accuracy: 1e-6)
        for x in stride(from: 0.0, through: 1, by: 0.1) {
            XCTAssertEqual(CubicBezierCurve(0.3, 0.3, 0.7, 0.7).value(at: x), x, accuracy: 1e-6)
        }
    }

    func testFlatDerivativeUsesBisection() {
        let curve = CubicBezierCurve(1, 0, 0, 1)  // vertical tangent in the middle
        var previous = 0.0
        for x in stride(from: 0.0, through: 1, by: 0.01) {
            let value = curve.value(at: x)
            XCTAssertGreaterThanOrEqual(value, previous - 1e-6)
            previous = value
        }
        XCTAssertEqual(curve.value(at: 0.5), 0.5, accuracy: 1e-3)
    }

    func testClampsOutsideAndInvalidHandles() {
        let curve = CubicBezierCurve(-2, 0, 3, 1)
        XCTAssertEqual(curve.x1, 0)
        XCTAssertEqual(curve.x2, 1)
        XCTAssertEqual(curve.value(at: -1), 0)
        XCTAssertEqual(curve.value(at: 2), 1)
    }
}

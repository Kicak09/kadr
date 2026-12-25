import XCTest
@testable import Kadr

final class SpringSolverTests: XCTestCase {
    func testAllBranchesStartAtZeroAndSettleAtOne() {
        for damping in [4.0, 19.99999, 20.0, 20.00001, 45.0] {  // under, near critical, critical, over
            let spring = SpringSolver(mass: 1, stiffness: 100, damping: damping)
            XCTAssertEqual(spring.value(at: 0), 0, accuracy: 1e-9)
            XCTAssertEqual(spring.value(at: 12), 1, accuracy: 1e-3, "damping \(damping)")
            XCTAssertTrue(spring.value(at: 0.1).isFinite)
        }
    }

    func testMatchesNumericalIntegration() {
        for damping in [5.0, 20.0, 40.0] {
            let spring = SpringSolver(mass: 1, stiffness: 100, damping: damping, initialVelocity: 1.5)
            var x = -1.0
            var v = 1.5
            let dt = 1e-5
            for _ in 0..<30_000 {
                v += (-100 * x - damping * v) * dt
                x += v * dt
            }
            XCTAssertEqual(spring.value(at: 0.3), 1 + x, accuracy: 1e-3)
        }
    }

    func testBranchesAreContinuousAroundCriticalDamping() {
        let values = [19.99, 20.0, 20.01].map { SpringSolver(mass: 1, stiffness: 100, damping: $0).value(at: 0.15) }
        XCTAssertEqual(values[0], values[1], accuracy: 1e-3)
        XCTAssertEqual(values[2], values[1], accuracy: 1e-3)
    }

    func testDegenerateInputDoesNotDivideByZero() {
        XCTAssertTrue(SpringSolver(mass: 0, stiffness: 0, damping: 0).value(at: 1).isFinite)
    }

    func testPresetsStayCalm() {
        for preset in SpringPreset.allCases {
            let peak = stride(from: 0.0, through: 6, by: 0.01).map { preset.solver.value(at: $0) }.max() ?? 0
            XCTAssertLessThan(peak, 1.08, "\(preset) overshoots like a cartoon")
            let settled = preset.solver.settlingTime()
            XCTAssertEqual(preset.solver.value(at: settled), 1, accuracy: 0.02)
        }
    }

    func testZoomStaysWithinRecipeLimits() {
        for recipe in EditingRecipePreset.builtIn {
            let motion = MotionEvaluator(settings: recipe.motion)
            for segment in 0..<4 {
                for local in stride(from: 0.0, through: 5, by: 0.05) {
                    let zoom = motion.zoom(segmentIndex: segment, local: local, duration: 5)
                    XCTAssertGreaterThanOrEqual(zoom, 1 - 1e-9)
                    XCTAssertLessThanOrEqual(zoom, 1 + (recipe.motion.zoomAmount - 1) * 1.08 + 1e-9)
                }
            }
        }
    }

    // MARK: Geometry

    func testPortraitIPhoneVideoIsRotatedUpright() {
        // iPhone portrait: 1920x1080 frames with a 90 degree preferred transform.
        let geometry = SourceGeometry(naturalWidth: 1920, naturalHeight: 1080,
                                      preferredTransform: Affine2D(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0))
        XCTAssertEqual(geometry.displayedSize.width, 1080, accuracy: 1e-6)
        XCTAssertEqual(geometry.displayedSize.height, 1920, accuracy: 1e-6)
        let uv = geometry.textureTransform(aspect: 1080.0 / 1920.0, fits: false)
        let topLeft = uv.apply(0, 0)  // the top left of the upright image is the bottom left of the encoded one
        XCTAssertEqual(topLeft.x, 0, accuracy: 1e-6)
        XCTAssertEqual(topLeft.y, 1, accuracy: 1e-6)
        let bottomLeft = uv.apply(0, 1)
        XCTAssertEqual(bottomLeft.x, 1, accuracy: 1e-6)
        XCTAssertEqual(bottomLeft.y, 1, accuracy: 1e-6)
    }

    func testFillCropFollowsFocusAndStaysInside() {
        let geometry = SourceGeometry(naturalWidth: 1920, naturalHeight: 1080)
        for focus in [0.0, 0.5, 0.95] {
            let uv = geometry.textureTransform(aspect: 9.0 / 16.0, fits: false, zoom: 1.09, focus: (focus, 0.5))
            for corner in [(0.0, 0.0), (1.0, 1.0)] {
                let point = uv.apply(corner.0, corner.1)
                XCTAssertTrue((-1e-9...1 + 1e-9).contains(point.x) && (-1e-9...1 + 1e-9).contains(point.y))
            }
        }
        let fit = geometry.textureTransform(aspect: 9.0 / 16.0, fits: true)
        XCTAssertLessThan(fit.apply(0.5, 0).y, 0, "letterbox area lies outside the texture")
    }

    func testAffineInverse() {
        let transform = Affine2D(a: 2, b: 1, c: -1, d: 3, tx: 5, ty: -7)
        let point = transform.then(transform.inverse).apply(3, 4)
        XCTAssertEqual(point.x, 3, accuracy: 1e-9)
        XCTAssertEqual(point.y, 4, accuracy: 1e-9)
    }
}

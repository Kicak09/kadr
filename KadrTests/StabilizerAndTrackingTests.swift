import XCTest
@testable import Kadr

final class StabilizerAndTrackingTests: XCTestCase {
    /// A smooth random landscape seen by a camera with the given placement of its content.
    private static func frame(_ camera: Similarity, blob: Double? = nil, width: Int = 400, height: Int = 224) -> GrayFrame {
        let view = camera.inverse
        func lattice(_ x: Int, _ y: Int) -> Double {
            var h = UInt64(bitPattern: Int64(x &* 73_856_093 ^ y &* 19_349_663))
            h = (h ^ (h >> 31)) &* 0x9E37_79B9_7F4A_7C15
            return Double((h ^ (h >> 29)) & 0xFFFF) / 65535
        }
        func noise(_ x: Double, _ y: Double) -> Double {
            let (ix, iy) = (Int(x.rounded(.down)), Int(y.rounded(.down)))
            let (fx, fy) = (x - Double(ix), y - Double(iy))
            let (sx, sy) = (fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy))
            let top = lattice(ix, iy) * (1 - sx) + lattice(ix + 1, iy) * sx
            return top * (1 - sy) + (lattice(ix, iy + 1) * (1 - sx) + lattice(ix + 1, iy + 1) * sx) * sy
        }
        var pixels = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let (px, py) = ((Double(x) + 0.5 - Double(width) / 2) / Double(height), (Double(y) + 0.5 - Double(height) / 2) / Double(height))
                var value: Double
                if let blob, hypot(px - blob, py) < 0.17 {
                    value = noise((px - blob) * 40 + 500, py * 40)  // moves on its own
                } else {
                    let p = view.apply(px, py)
                    value = noise(p.x * 14 + 90, p.y * 14 + 90) * 0.6 + noise(p.x * 45 + 300, p.y * 45 + 300) * 0.4
                }
                value = 30 + value * 190
                pixels[y * width + x] = UInt8(value)
            }
        }
        return GrayFrame(width: width, height: height, pixels: pixels)
    }

    func testMeasuresShiftTurnAndZoom() {
        let moves = [Similarity(x: 0.02, y: -0.013), Similarity(x: -0.055, y: 0.04), Similarity(angle: 0.02), Similarity(x: 0.004, y: 0.002, angle: -0.008, zoom: 0.012), .identity]
        for move in moves {
            var estimator = MotionEstimator()
            XCTAssertEqual(estimator.add(Self.frame(.identity)), .identity)
            let found = estimator.add(Self.frame(move))
            XCTAssertEqual(found.x, move.x, accuracy: 0.0012, "\(move)")
            XCTAssertEqual(found.y, move.y, accuracy: 0.0012, "\(move)")
            XCTAssertEqual(found.angle, move.angle, accuracy: 0.0015, "\(move)")
            XCTAssertEqual(found.zoom, move.zoom, accuracy: 0.002, "\(move)")
        }
    }

    func testAWalkingPersonDoesNotMoveTheCamera() {
        var estimator = MotionEstimator()
        _ = estimator.add(Self.frame(.identity, blob: -0.2))
        let found = estimator.add(Self.frame(Similarity(x: 0.01), blob: -0.16))
        XCTAssertEqual(found.x, 0.01, accuracy: 0.002)
        XCTAssertEqual(found.y, 0, accuracy: 0.002)
    }

    func testNothingToMeasure() {
        var estimator = MotionEstimator()
        let grey = GrayFrame(width: 400, height: 224, pixels: [UInt8](repeating: 90, count: 400 * 224))
        _ = estimator.add(grey)
        XCTAssertEqual(estimator.add(grey), .identity)
    }

    func testSimilarityAlgebra() {
        let a = Similarity(x: 0.1, y: -0.2, angle: 0.3, zoom: 0.1), b = Similarity(x: -0.05, y: 0.02, angle: -0.1, zoom: -0.2)
        let direct = b.apply(a.apply(0.3, 0.4).x, a.apply(0.3, 0.4).y)
        let joined = a.then(b).apply(0.3, 0.4)
        XCTAssertEqual(direct.x, joined.x, accuracy: 1e-12)
        XCTAssertEqual(direct.y, joined.y, accuracy: 1e-12)
        let back = a.then(a.inverse).apply(0.3, 0.4)
        XCTAssertEqual(back.x, 0.3, accuracy: 1e-12)
        XCTAssertEqual(back.y, 0.4, accuracy: 1e-12)
    }

    /// Pan with a trembling hand; returns the motion and the shaky positions of the content.
    private func shakyPan(jolt: Double = 0) -> (CameraMotion, [Double]) {
        var motion = CameraMotion(aspect: 16.0 / 9)
        var positions: [Double] = []
        for index in 0..<240 {
            let t = Double(index) / 30
            let hand: Double = 0.008 * sin(t * 19) + 0.005 * sin(t * 31 + 1)
            let bump: Double = (120..<126).contains(index) ? jolt : 0
            positions.append(hand + bump - 0.05 * t)
            let step = index == 0 ? 0 : positions[index] - positions[index - 1]
            motion.append(t, Similarity(x: step))
        }
        return (motion, positions)
    }

    func testTheHandGoesAndThePanStays() {
        let (motion, positions) = shakyPan()
        let path = StabilizedPath(motion, strength: 0.5)
        let calm = zip(positions, path.corrections).map { $0 + $1.x }
        func shake(_ values: [Double]) -> Double {
            var sum = 0.0
            for i in 1..<values.count - 1 {
                let bend: Double = values[i + 1] - 2 * values[i] + values[i - 1]
                sum += abs(bend)
            }
            return sum
        }
        XCTAssertLessThan(shake(calm), shake(positions) * 0.05)
        XCTAssertEqual(calm[239] - calm[0], positions[239] - positions[0], accuracy: 0.03, "the pan is kept")
        XCTAssertGreaterThan(path.zoom, 1)
        XCTAssertLessThan(path.zoom, 1.08)
    }

    func testBordersNeverShow() {
        for jolt in [0.0, 0.6] {
            let (motion, _) = shakyPan(jolt: jolt)
            let path = StabilizedPath(motion, strength: 1)
            XCTAssertLessThanOrEqual(path.zoom, StabilizedPath.largestZoom + 1e-6)
            for time in motion.times {
                let texture = path.texture(at: time)
                for (x, y) in [(0.0, 0.0), (1, 0), (0, 1), (1, 1)] {
                    let point = texture.apply(x, y)
                    XCTAssertTrue((-0.002...1.002).contains(point.x) && (-0.002...1.002).contains(point.y), "\(point) at \(time)")
                }
            }
        }
    }

    func testMotionSurvivesSaving() throws {
        let (motion, _) = shakyPan()
        let copy = try JSONDecoder().decode(CameraMotion.self, from: JSONEncoder().encode(motion))
        XCTAssertEqual(copy.id, motion.id)
        XCTAssertEqual(copy.times.count, motion.times.count)
        XCTAssertEqual(copy.steps[77].x, motion.steps[77].x, accuracy: 1e-6)
        XCTAssertEqual(copy.times[239], motion.times[239], accuracy: 1e-5)
    }

    func testUprightPositionOfATurnedPhoneFilm() {
        // 90° clockwise, the way iPhones store portrait films.
        let geometry = SourceGeometry(naturalWidth: 1920, naturalHeight: 1080, preferredTransform: Affine2D(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0))
        let point = geometry.displayedPoint(texture: (0.25, 0.1))
        XCTAssertEqual(point.x, 0.9, accuracy: 1e-9)
        XCTAssertEqual(point.y, 0.25, accuracy: 1e-9)
        let mapped = geometry.textureToDisplayed.apply(0.25, 0.1)
        XCTAssertEqual(mapped.x, 0.9, accuracy: 1e-9)
        XCTAssertEqual(mapped.y, 0.25, accuracy: 1e-9)
        XCTAssertEqual(geometry.quarterTurn, 1)
        XCTAssertEqual(SourceGeometry(naturalWidth: 1920, naturalHeight: 1080).quarterTurn, 0)
    }

    func testATitleFollowsTheObject() {
        let points = (0...40).map { TrackedPoint(time: 2 + Double($0) * 0.1, x: 0.3 + Double($0) * 0.01, y: 0.5, size: 0.1 + Double($0) * 0.0025) }
        let base = FrameTransform(y: -0.2)
        let track = ObjectPath.track(following: ObjectPath.smoothed(points), anchor: 4, base: base, start: 1.5, followsSize: true)
        XCTAssertEqual(track.keys.count, 2, "a straight line needs two keys")
        XCTAssertEqual(track.value(at: 2.5).x, 0, accuracy: 0.005, "unchanged where the box was drawn")
        XCTAssertEqual(track.value(at: 3.5).x, 0.1, accuracy: 0.005)
        XCTAssertEqual(track.value(at: 3.5).y, -0.2, accuracy: 1e-9)
        XCTAssertEqual(track.value(at: 4.5).scale, 0.2 / 0.15, accuracy: 0.02)
    }
}

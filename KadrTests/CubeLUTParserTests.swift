import XCTest
@testable import Kadr

final class CubeLUTParserTests: XCTestCase {
    private let body = "0 0 0\n1 0 0\n0 1 0\n1 1 0\n0 0 1\n1 0 1\n0 1 1\n1 1 1\n"

    func testParsesCommentsTitleAndDomain() throws {
        let lut = try CubeLUTParser.parse("# film\r\nTITLE \"Ciepły #1\"\r\n\r\nLUT_3D_SIZE 2\r\nDOMAIN_MIN 0 0 0\nDOMAIN_MAX 2 2 2\n" + body + "# end")
        XCTAssertEqual(lut.size, 2)
        XCTAssertEqual(lut.domainMax, SIMD3(2, 2, 2))
        XCTAssertEqual(lut.values.count, 32)
        XCTAssertEqual(Array(lut.values[4..<8]), [1, 0, 0, 1], "red changes fastest")
    }

    func testErrors() {
        func check(_ text: String, _ expected: CubeLUTError, line: UInt = #line) {
            XCTAssertThrowsError(try CubeLUTParser.parse(text), line: line) { XCTAssertEqual($0 as? CubeLUTError, expected, line: line) }
        }
        check(body, .missingSize)
        check("LUT_1D_SIZE 16\n", .unsupported1D)
        check("LUT_3D_SIZE 500\n", .invalidSize(500))
        check("LUT_3D_SIZE 2\n0 0 0\n", .wrongCount(expected: 8, found: 1))
        check("LUT_3D_SIZE 2\n0 0 x\n", .invalidLine(2))
        check("LUT_3D_SIZE 2\nDOMAIN_MAX 0 0 0\n" + body, .invalidDomain)
    }

    func testMessagesFillInNumbers() {
        XCTAssertEqual(CubeLUTError.wrongCount(expected: 8, found: 1).errorDescription, "Plik .cube ma 1 wartości zamiast 8.")
    }
}

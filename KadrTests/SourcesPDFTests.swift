import XCTest
@testable import Kadr
#if canImport(UIKit)
import PDFKit
import UIKit

final class SourcesPDFTests: XCTestCase {
    /// Every web link lies where its text is printed, and nothing else can be tapped.
    @MainActor func testLinksLieOnTheirText() throws {
        var lines = [ReportLine(text: "Film", style: .title)]
        for number in 1...60 {
            let credit = SourceCredit(link: "https://example.org/strona\(number)x")
            lines += [ReportLine(text: "Źródło \(number)", style: .name), ReportLine(text: credit.link, style: .detail, link: credit.webLink)]
        }
        lines.append(ReportLine(text: "javascript:alert(1)", style: .detail, link: SourceCredit(link: "javascript:alert(1)").webLink))
        let document = try XCTUnwrap(PDFDocument(data: SourcesPDF.data(lines)))
        XCTAssertGreaterThan(document.pageCount, 1)
        let pages = (0..<document.pageCount).compactMap { document.page(at: $0) }
        XCTAssertEqual(pages.flatMap(\.annotations).compactMap(\.url).count, 60)
        for number in [1, 30, 60] {
            let text = "https://example.org/strona\(number)x"
            let found = try XCTUnwrap(document.findString(text, withOptions: []).first)
            let page = try XCTUnwrap(found.pages.first)
            let place = found.bounds(for: page)
            let link = try XCTUnwrap(page.annotations.first { $0.url?.absoluteString == text })
            XCTAssertTrue(link.bounds.insetBy(dx: -4, dy: -4).contains(place), "\(link.bounds) \(place)")
        }
    }

    @MainActor func testTheLicencesAreInTheApp() {
        XCTAssertEqual(LicencesSheet.bundled("WhisperKit-LICENSE")?.contains("MIT License"), true)
        XCTAssertEqual(LicencesSheet.bundled("Whisper-LICENSE")?.contains("OpenAI"), true)
        XCTAssertEqual(LicencesSheet.bundled("WhisperKit-NOTICES")?.contains("END OF TERMS AND CONDITIONS"), true)
        XCTAssertFalse(PackLibrary.fontLicences().isEmpty)
    }
}
#endif

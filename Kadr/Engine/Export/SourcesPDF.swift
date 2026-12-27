import PDFKit
import UIKit

/// The list of sources as a page for printing or sending. Its links can be tapped.
enum SourcesPDF {
    static let page = CGSize(width: 595, height: 842)
    static let margin: CGFloat = 48

    @MainActor static func data(_ lines: [ReportLine]) -> Data {
        // A very long note goes on over the next pages.
        let pieces = lines.flatMap { line -> [ReportLine] in
            guard line.text.count > 1500 else { return [line] }
            let letters = Array(line.text)
            return stride(from: 0, to: letters.count, by: 1500).map { ReportLine(text: String(letters[$0..<min($0 + 1500, letters.count)]), style: line.style, link: line.link) }
        }
        let width = page.width - 2 * margin
        let texts = pieces.map(text)
        let sizes = texts.map { $0.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).size }
        let heights = zip(pieces, sizes).map { Double($1.height.rounded(.up) + space(above: $0.style)) }
        let places = PageLayout.places(heights, room: Double(page.height - 2 * margin))
        func frame(_ index: Int) -> CGRect {
            let above = space(above: pieces[index].style)
            return CGRect(x: margin, y: margin + CGFloat(places[index].y) + above, width: width, height: CGFloat(heights[index]) - above)
        }
        let drawn = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: page)).pdfData { context in
            var open = -1
            for index in texts.indices {
                while open < places[index].page { context.beginPage(); open += 1 }
                texts[index].draw(with: frame(index), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            }
        }
        // Links are laid over the finished pages, whose origin is at the bottom.
        guard pieces.contains(where: { $0.link != nil }), let document = PDFDocument(data: drawn) else { return drawn }
        for index in pieces.indices {
            guard let link = pieces[index].link, let sheet = document.page(at: places[index].page) else { continue }
            let place = frame(index)
            let area = PDFAnnotation(bounds: CGRect(x: place.minX, y: page.height - place.maxY, width: min(sizes[index].width.rounded(.up), width), height: place.height), forType: .link, withProperties: nil)
            area.url = link
            sheet.addAnnotation(area)
        }
        return document.dataRepresentation() ?? drawn
    }

    private static func space(above style: ReportLine.Style) -> CGFloat {
        switch style {
        case .title: 0
        case .heading: 22
        case .name: 10
        case .detail: 2
        }
    }

    private static func text(_ line: ReportLine) -> NSAttributedString {
        let font = switch line.style {
        case .title: UIFont.systemFont(ofSize: 20, weight: .semibold)
        case .heading: UIFont.systemFont(ofSize: 14, weight: .semibold)
        case .name: UIFont.systemFont(ofSize: 11, weight: .medium)
        case .detail: UIFont.systemFont(ofSize: 10, weight: .regular)
        }
        var look: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: line.link != nil ? UIColor(red: 0.05, green: 0.3, blue: 0.7, alpha: 1) : line.style == .detail ? UIColor(white: 0.35, alpha: 1) : UIColor(white: 0.05, alpha: 1)]
        if line.link != nil { look[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        return NSAttributedString(string: line.text, attributes: look)
    }
}

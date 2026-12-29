import Foundation

/// The list of sources as a page for printing or sending, with the measures of the iPad's. Its links can be clicked and its text can be copied.
enum SourcesPDF {
    static let page = (width: 595.0, height: 842.0), margin = 48.0

    private struct Look { var size: Double; var above: Double; var gray: Double; var isBold: Bool }
    private struct Row { var glyphs: [(id: Int, letter: Unicode.Scalar)]; var width: Double }
    private struct Block { var line: ReportLine; var look: Look; var rows: [Row]; var height: Double }

    static func data(_ report: [ReportLine]) throws -> Data {
        guard let file = Bundle.main.url(forResource: "Inter", withExtension: "ttf", subdirectory: "Fonts"), let font = PrintFont(try Data(contentsOf: file)) else { throw KadrError.cannotReadFrames }
        // A very long note goes on over the next pages.
        let pieces = report.flatMap { line -> [ReportLine] in
            guard line.text.count > 1500 else { return [line] }
            let letters = Array(line.text)
            return stride(from: 0, to: letters.count, by: 1500).map { ReportLine(text: String(letters[$0..<min($0 + 1500, letters.count)]), style: line.style, link: line.link) }
        }
        let blocks = pieces.map { line in
            let look = look(line.style)
            let rows = rows(line.text, font, look.size)
            return Block(line: line, look: look, rows: rows, height: Double(rows.count) * look.size * 1.21 + look.above)
        }
        let places = PageLayout.places(blocks.map(\.height), room: page.height - 2 * margin)
        var pages = [(text: String, links: [(box: [Double], address: String)])](repeating: ("", []), count: (places.last?.page ?? 0) + 1)
        var used: [Int: Unicode.Scalar] = [:]
        for (block, place) in zip(blocks, places) {
            let isLink = block.line.link != nil
            let color = isLink ? "0.05 0.3 0.7" : "\(block.look.gray) \(block.look.gray) \(block.look.gray)"
            var top = page.height - margin - place.y - block.look.above
            for row in block.rows {
                let base = top - block.look.size * 0.97
                let text = row.glyphs.map { hexadecimal($0.id) }.joined()
                for glyph in row.glyphs { used[glyph.id] = glyph.letter }
                pages[place.page].text += "BT \(color) rg \(color) RG \(block.look.isBold ? "2 Tr \(number(block.look.size * 0.028)) w" : "0 Tr") /F1 \(number(block.look.size)) Tf \(number(margin)) \(number(base)) Td <\(text)> Tj ET\n"
                if let link = block.line.link {
                    pages[place.page].text += "\(color) rg \(number(margin)) \(number(base - 1.6)) \(number(row.width)) 0.6 re f\n"
                    pages[place.page].links.append(([margin, base - block.look.size * 0.28, margin + row.width, top], link.absoluteString))
                }
                top -= block.look.size * 1.21
            }
        }
        return write(pages, font, used)
    }

    private static func look(_ style: ReportLine.Style) -> Look {
        switch style {
        case .title: Look(size: 20, above: 0, gray: 0.05, isBold: true)
        case .heading: Look(size: 14, above: 22, gray: 0.05, isBold: true)
        case .name: Look(size: 11, above: 10, gray: 0.05, isBold: true)
        case .detail: Look(size: 10, above: 2, gray: 0.35, isBold: false)
        }
    }

    /// Breaks between words; a word that is longer than the page is divided.
    private static func rows(_ text: String, _ font: PrintFont, _ size: Double) -> [Row] {
        let room = page.width - 2 * margin
        var rows: [Row] = []
        for paragraph in text.precomposedStringWithCanonicalMapping.split(separator: "\n", omittingEmptySubsequences: false) {
            var row = Row(glyphs: [], width: 0)
            for word in paragraph.split(separator: " ", omittingEmptySubsequences: true) {
                // What the font does not have is left out instead of being shown as an empty box.
                let glyphs = word.unicodeScalars.compactMap { letter in font.glyph(letter).map { (id: $0, letter: letter) } }
                let (width, gap) = (glyphs.reduce(0) { $0 + font.width($1.id) } * size, font.glyph(" ").map { font.width($0) * size } ?? 0)
                if !row.glyphs.isEmpty {
                    if row.width + gap + width <= room, let space = font.glyph(" ") {
                        row.glyphs.append((space, " "))
                        row.width += gap
                    } else { rows.append(row); row = Row(glyphs: [], width: 0) }
                }
                for glyph in glyphs {
                    let step = font.width(glyph.id) * size
                    if row.width + step > room { rows.append(row); row = Row(glyphs: [], width: 0) }
                    row.glyphs.append(glyph)
                    row.width += step
                }
            }
            rows.append(row)
        }
        return rows
    }

    private static func number(_ value: Double) -> String { String(format: "%.2f", value) }
    private static func hexadecimal(_ value: Int) -> String { let text = String(value, radix: 16, uppercase: true); return String(repeating: "0", count: max(0, 4 - text.count)) + text }

    // MARK: File

    private static func write(_ pages: [(text: String, links: [(box: [Double], address: String)])], _ font: PrintFont, _ used: [Int: Unicode.Scalar]) -> Data {
        var file = Data("%PDF-1.7\n%\u{E2}\u{E3}\n".utf8)
        var places: [Int] = []
        func add(_ body: String, _ stream: Data? = nil) {
            places.append(file.count)
            file.append(Data("\(places.count) 0 obj\n".utf8))
            if let stream {
                file.append(Data("<< \(body) /Length \(stream.count) >>\nstream\n".utf8))
                file.append(stream)
                file.append(Data("\nendstream".utf8))
            } else { file.append(Data(body.utf8)) }
            file.append(Data("\nendobj\n".utf8))
        }
        let first = 8
        // Two objects for each page, and one for each of its links
        var next = first
        let numbers = pages.map { page -> Int in defer { next += 2 + page.links.count }; return next }
        add("<< /Type /Catalog /Pages 2 0 R /Lang (pl-PL) >>")
        add("<< /Type /Pages /Count \(pages.count) /Kids [\(numbers.map { "\($0) 0 R" }.joined(separator: " "))] >>")
        add("<< /Type /Font /Subtype /Type0 /BaseFont /KADRAA+Inter /Encoding /Identity-H /DescendantFonts [4 0 R] /ToUnicode 7 0 R >>")
        let ids = used.keys.sorted()
        let widths = ids.map { "\($0) [\(Int((font.width($0) * 1000).rounded()))]" }.joined(separator: " ")
        add("<< /Type /Font /Subtype /CIDFontType2 /BaseFont /KADRAA+Inter /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor 5 0 R /CIDToGIDMap /Identity /DW 600 /W [\(widths)] >>")
        add("<< /Type /FontDescriptor /FontName /KADRAA+Inter /Flags 4 /FontBBox [-700 -300 2600 1100] /ItalicAngle 0 /Ascent 969 /Descent -242 /CapHeight 727 /StemV 80 /FontFile2 6 0 R >>")
        let program = font.subset(Set(ids))
        add("/Length1 \(program.count)", program)
        var map = "/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n/CMapName /Adobe-Identity-UCS def\n/CMapType 2 def\n1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n"
        for start in stride(from: 0, to: ids.count, by: 100) {
            let part = ids[start..<min(start + 100, ids.count)]
            map += "\(part.count) beginbfchar\n" + part.map { id in "<\(hexadecimal(id))> <\(String(used[id] ?? " ").utf16.map { hexadecimal(Int($0)) }.joined())>\n" }.joined() + "endbfchar\n"
        }
        add("", Data((map + "endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend").utf8))
        for (page, number) in zip(pages, numbers) {
            let links = page.links.indices.map { "\(number + 2 + $0) 0 R" }.joined(separator: " ")
            add("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(Int(Self.page.width)) \(Int(Self.page.height))] /Resources << /Font << /F1 3 0 R >> >> /Contents \(number + 1) 0 R /Annots [\(links)] >>")
            add("", Data(page.text.utf8))
            for link in page.links {
                let address = link.address.utf8.flatMap { $0 == 40 || $0 == 41 || $0 == 92 ? [92, $0] : [$0] }
                add("<< /Type /Annot /Subtype /Link /Border [0 0 0] /Rect [\(link.box.map(Self.number).joined(separator: " "))] /A << /S /URI /URI (\(String(decoding: address, as: UTF8.self))) >> >>")
            }
        }
        let table = file.count
        file.append(Data(("xref\n0 \(places.count + 1)\n0000000000 65535 f \n" + places.map { String(format: "%010d 00000 n \n", $0) }.joined()
            + "trailer\n<< /Size \(places.count + 1) /Root 1 0 R >>\nstartxref\n\(table)\n%%EOF\n").utf8))
        return file
    }
}

/// A TrueType font for paper: which letter is which drawing, how wide it is, and a copy with nothing but the drawings that are needed
struct PrintFont {
    private let bytes: [UInt8]
    private let tables: [String: (at: Int, size: Int)]
    private let unit: Double
    private let measured: Int
    private let hasLongPlaces: Bool
    private let glyphs: [UInt32: Int]

    init?(_ data: Data) {
        let bytes = [UInt8](data)
        func short(_ at: Int) -> Int { at + 1 < bytes.count ? Int(bytes[at]) << 8 | Int(bytes[at + 1]) : 0 }
        func long(_ at: Int) -> Int { short(at) << 16 | short(at + 2) }
        var tables: [String: (at: Int, size: Int)] = [:]
        for index in 0..<short(4) where 28 + index * 16 <= bytes.count { tables[String(decoding: bytes[12 + index * 16..<16 + index * 16], as: UTF8.self)] = (long(20 + index * 16), long(24 + index * 16)) }
        guard let head = tables["head"], let hhea = tables["hhea"], let cmap = tables["cmap"], tables["glyf"] != nil, tables["loca"] != nil, tables["hmtx"] != nil, tables["maxp"] != nil, short(head.at + 18) > 0 else { return nil }
        (self.bytes, self.tables, unit, measured, hasLongPlaces) = (bytes, tables, Double(short(head.at + 18)), short(hhea.at + 34), short(head.at + 50) == 1)
        var glyphs: [UInt32: Int] = [:]
        for index in 0..<short(cmap.at + 2) {
            let table = cmap.at + long(cmap.at + 8 + index * 8)
            if short(table) == 12 {
                for group in 0..<min(long(table + 12), 20_000) {
                    let entry = table + 16 + group * 12
                    let (first, last, id) = (long(entry), long(entry + 4), long(entry + 8))
                    if first <= last, last - first < 70_000 { for letter in first...last { glyphs[UInt32(letter)] = id + letter - first } }
                }
            } else if short(table) == 4 {
                let count = short(table + 6) / 2
                for part in 0..<count {
                    let (last, first) = (short(table + 14 + part * 2), short(table + 16 + (count + part) * 2))
                    let (shift, place) = (short(table + 16 + (count * 2 + part) * 2), table + 16 + (count * 3 + part) * 2)
                    guard first <= last, first != 0xFFFF else { continue }
                    for letter in first...last {
                        let id = short(place) == 0 ? letter + shift : short(place + short(place) + (letter - first) * 2)
                        if id & 0xFFFF != 0 { glyphs[UInt32(letter)] = (short(place) == 0 ? id : id + shift) & 0xFFFF }
                    }
                }
            }
        }
        self.glyphs = glyphs
    }

    private func short(_ at: Int) -> Int { at + 1 < bytes.count ? Int(bytes[at]) << 8 | Int(bytes[at + 1]) : 0 }
    private func long(_ at: Int) -> Int { short(at) << 16 | short(at + 2) }

    func glyph(_ letter: Unicode.Scalar) -> Int? {
        if let id = glyphs[letter.value] { return id }
        return letter.properties.isWhitespace ? glyphs[32] : nil
    }

    /// In parts of the size
    func width(_ glyph: Int) -> Double { Double(short((tables["hmtx"]?.at ?? 0) + min(glyph, measured - 1) * 4)) / unit }

    private func place(_ glyph: Int) -> Range<Int> {
        guard let loca = tables["loca"], let glyf = tables["glyf"] else { return 0..<0 }
        let (from, to) = hasLongPlaces ? (long(loca.at + glyph * 4), long(loca.at + glyph * 4 + 4)) : (short(loca.at + glyph * 2) * 2, short(loca.at + glyph * 2 + 2) * 2)
        return from < to && glyf.at + to <= bytes.count ? glyf.at + from..<glyf.at + to : 0..<0
    }

    /// Letters such as "ą" are made of others, which have to come along.
    private func parts(of glyph: Int) -> [Int] {
        let place = place(glyph)
        guard place.count > 10, short(place.lowerBound) > 32767 else { return [] }
        var (at, found) = (place.lowerBound + 10, [Int]())
        while at + 4 <= place.upperBound {
            let flags = short(at)
            found.append(short(at + 2))
            at += 4 + (flags & 1 != 0 ? 4 : 2) + (flags & 8 != 0 ? 2 : flags & 0x40 != 0 ? 4 : flags & 0x80 != 0 ? 8 : 0)
            if flags & 0x20 == 0 { break }
        }
        return found
    }

    func subset(_ wanted: Set<Int>) -> Data {
        var (kept, open) = (Set([0]), Array(wanted))
        while let glyph = open.popLast() { if kept.insert(glyph).inserted { open += parts(of: glyph) } }
        var (drawings, places) = ([UInt8](), [UInt8]())
        func big(_ value: Int) -> [UInt8] { [UInt8(value >> 24 & 255), UInt8(value >> 16 & 255), UInt8(value >> 8 & 255), UInt8(value & 255)] }
        let count = short((tables["maxp"]?.at ?? 0) + 4)
        for glyph in 0..<count {
            places += big(drawings.count)
            if kept.contains(glyph) { drawings += bytes[place(glyph)]; while drawings.count % 4 != 0 { drawings.append(0) } }
        }
        places += big(drawings.count)
        var content: [(name: String, bytes: [UInt8])] = []
        for name in ["head", "hhea", "hmtx", "maxp", "cvt ", "fpgm", "prep"] { if let table = tables[name], table.at + table.size <= bytes.count { content.append((name, Array(bytes[table.at..<table.at + table.size]))) } }
        content[0].bytes[50] = 0
        content[0].bytes[51] = 1
        content += [("glyf", drawings), ("loca", places)]
        content.sort { $0.name < $1.name }
        var (list, body) = ([UInt8](), [UInt8]())
        let power = 8 >> (content.count >= 8 ? 0 : 1)
        list += [0, 1, 0, 0, 0, UInt8(content.count), 0, UInt8(power * 16), 0, UInt8(power == 8 ? 3 : 2), 0, UInt8(content.count * 16 - power * 16)]
        for (name, bytes) in content {
            var padded = bytes
            while padded.count % 4 != 0 { padded.append(0) }
            var sum: UInt32 = 0
            for at in stride(from: 0, to: padded.count, by: 4) {
                var word = UInt32(padded[at])
                for next in 1...3 { word = word << 8 | UInt32(padded[at + next]) }
                sum &+= word
            }
            list += Array(name.utf8)
            for value in [Int(Int32(bitPattern: sum)), 12 + content.count * 16 + body.count, bytes.count] { list += big(value) }
            body += padded
        }
        return Data(list + body)
    }
}

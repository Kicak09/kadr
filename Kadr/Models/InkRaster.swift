import Foundation

/// Draws a drawing pixel by pixel and goes on where it stopped: a frame costs only what has been written since the last one.
///
/// Every pixel keeps the largest share of it that the stroke has covered so far. So the picture of a moment is the same
/// whether it was reached step by step, as in the export, or at once, as after a jump in the preview.
final class InkRaster {
    struct Region: Equatable {
        var left: Int
        var top: Int
        var right: Int
        var bottom: Int
        var width: Int { right - left }
        var height: Int { bottom - top }

        func joined(_ other: Region) -> Region { Region(left: min(left, other.left), top: min(top, other.top), right: max(right, other.right), bottom: max(bottom, other.bottom)) }
    }

    let drawing: InkDrawing
    let width: Int
    let height: Int
    private let frame: CGRect
    private let timing: InkTiming
    /// Finished strokes on their page: blue, green, red, alpha, premultiplied
    private var pixels: [UInt8]
    /// Of the stroke that is being written
    private var coverage: [UInt8]
    private var stroke = 0
    private var samples: [InkCurve.Sample] = []
    private var next = 0
    private var touched: Region?
    /// Everything up to here is in the picture.
    private(set) var time = -1.0
    var isFinished: Bool { stroke >= drawing.strokes.count }

    /// The part of the frame with ink fills the picture. On a page the frame lies whole in the middle of it.
    init(_ drawing: InkDrawing, width: Int, height: Int) {
        (self.drawing, self.width, self.height, timing) = (drawing, width, height, InkTiming(drawing))
        if drawing.board == nil, let area = drawing.area {
            let size = CGSize(width: CGFloat(width) / area.width, height: CGFloat(height) / area.height)
            frame = CGRect(x: -area.minX * size.width, y: -area.minY * size.height, width: size.width, height: size.height)
        } else {
            let wide = min(Double(width), Double(height) * drawing.ratio)
            let high = wide / drawing.ratio
            frame = CGRect(x: (Double(width) - wide) / 2, y: (Double(height) - high) / 2, width: wide, height: high)
        }
        pixels = drawing.board.map { Self.page($0, width, height) } ?? [UInt8](repeating: 0, count: width * height * 4)
        coverage = [UInt8](repeating: 0, count: width * height)
    }

    var whole: Region { Region(left: 0, top: 0, right: width, bottom: height) }

    /// Writes on until a moment of the whole writing, which must not lie before `time`.
    /// - Returns: what has changed
    func write(until moment: Double) -> Region? {
        var changed: Region?
        let isFirst = time < 0
        time = max(time, moment)
        while stroke < drawing.strokes.count, timing.spans[stroke].start < moment || moment >= timing.total {
            let span = timing.spans[stroke]
            if samples.isEmpty { (samples, next) = (InkCurve.samples(of: drawing.strokes[stroke], in: frame), 0) }
            let local = moment >= timing.total ? .infinity : moment - span.start
            let isDone = moment >= span.end
            while next + 1 < samples.count, isDone || samples[next + 1].time <= local {
                cover(samples[next], samples[next + 1], share: 1)
                next += 1
            }
            if samples.count == 1 { cover(samples[0], samples[0], share: 1) }
            if !isDone, next + 1 < samples.count {
                let (from, to) = (samples[next], samples[next + 1])
                if local >= from.time { cover(from, to, share: (local - from.time) / max(to.time - from.time, 1e-6)) }
            }
            if let touched { changed = changed.map { $0.joined(touched) } ?? touched }
            guard isDone else { break }
            finishStroke()
        }
        return isFirst ? whole : changed
    }

    /// The picture of the moment
    func copy(_ region: Region) -> [UInt8] {
        var result = [UInt8](repeating: 0, count: region.width * region.height * 4)
        pixels.withUnsafeBufferPointer { source in
            result.withUnsafeMutableBufferPointer { target in
                for row in region.top..<region.bottom {
                    let (from, to) = ((row * width + region.left) * 4, (row - region.top) * region.width * 4)
                    for index in 0..<region.width * 4 { target[to + index] = source[from + index] }
                }
            }
        }
        if stroke < drawing.strokes.count, let touched {
            let part = Region(left: max(region.left, touched.left), top: max(region.top, touched.top), right: min(region.right, touched.right), bottom: min(region.bottom, touched.bottom))
            if part.width > 0, part.height > 0 {
                result.withUnsafeMutableBufferPointer { lay(part, on: $0, left: region.left, top: region.top, rowLength: region.width) }
            }
        }
        return result
    }

    private func finishStroke() {
        if let touched {
            pixels.withUnsafeMutableBufferPointer { lay(touched, on: $0, left: 0, top: 0, rowLength: width) }
            coverage.withUnsafeMutableBufferPointer { coverage in
                for row in touched.top..<touched.bottom { for column in touched.left..<touched.right { coverage[row * width + column] = 0 } }
            }
        }
        (touched, samples, next) = (nil, [], 0)
        stroke += 1
    }

    /// Lays the stroke that is being written over a picture.
    private func lay(_ part: Region, on target: UnsafeMutableBufferPointer<UInt8>, left: Int, top: Int, rowLength: Int) {
        let stroke = drawing.strokes[stroke]
        let color = drawing.color(of: stroke)
        func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        let ink = (byte(color.blue), byte(color.green), byte(color.red))
        let opacity = byte(stroke.pen.opacity * color.alpha)
        coverage.withUnsafeBufferPointer { coverage in
            for row in part.top..<part.bottom {
                for column in part.left..<part.right {
                    let covered = Int(coverage[row * width + column])
                    guard covered > 0 else { continue }
                    let alpha = (covered * opacity + 127) / 255
                    let rest = 255 - alpha
                    let place = ((row - top) * rowLength + column - left) * 4
                    func mix(_ offset: Int, _ value: Int) {
                        let below = Int(target[place + offset]) * rest
                        target[place + offset] = UInt8((value * alpha + below + 127) / 255)
                    }
                    mix(0, ink.0)
                    mix(1, ink.1)
                    mix(2, ink.2)
                    mix(3, 255)
                }
            }
        }
    }

    /// The part of a line between two round points that is written already. A longer part always contains the shorter one.
    private func cover(_ from: InkCurve.Sample, _ to: InkCurve.Sample, share: Double) {
        let (dx, dy) = (to.x - from.x, to.y - from.y)
        let length = hypot(dx, dy)
        let (ux, uy) = length > 1e-6 ? (dx / length, dy / length) : (0, 0)
        let reach = length * min(max(share, 0), 1)
        let slope = length > 1e-6 ? min(max((to.radius - from.radius) / length, -0.9), 0.9) : 0
        // The nearest round point lies a little aside when the line gets thicker or thinner.
        let lean = slope / (1 - slope * slope).squareRoot()
        let end = (x: from.x + ux * reach, y: from.y + uy * reach)
        let room = max(from.radius, from.radius + slope * reach) + 1
        let region = Region(left: max(0, Int((min(from.x, end.x) - room).rounded(.down))), top: max(0, Int((min(from.y, end.y) - room).rounded(.down))),
                            right: min(width, Int((max(from.x, end.x) + room).rounded(.up)) + 1), bottom: min(height, Int((max(from.y, end.y) + room).rounded(.up)) + 1))
        guard region.width > 0, region.height > 0 else { return }
        touched = touched.map { $0.joined(region) } ?? region
        coverage.withUnsafeMutableBufferPointer { coverage in
            for row in region.top..<region.bottom {
                let y = Double(row) + 0.5 - from.y
                for column in region.left..<region.right {
                    let x = Double(column) + 0.5 - from.x
                    let along = x * ux + y * uy
                    let aside = abs(x * uy - y * ux)
                    let place = min(max(along + (length > 1e-6 ? aside * lean : 0), 0), reach)
                    let (px, py) = (x - ux * place, y - uy * place)
                    let value = from.radius + slope * place - (px * px + py * py).squareRoot() + 0.5
                    guard value > 0 else { continue }
                    let covered = value >= 1 ? 255 : UInt8(value * 255)
                    let index = row * width + column
                    if covered > coverage[index] { coverage[index] = covered }
                }
            }
        }
    }

    /// The empty page with its dots or lines
    private static func page(_ board: InkBoard, _ width: Int, _ height: Int) -> [UInt8] {
        func bytes(_ color: RGBAColor) -> (UInt8, UInt8, UInt8) { (UInt8((color.blue * 255).rounded()), UInt8((color.green * 255).rounded()), UInt8((color.red * 255).rounded())) }
        let (paper, ruling) = (board.paper.color, board.paper.ruling)
        let shades = (0...255).map { bytes(paper.mixed(with: ruling, Double($0) / 255)) }
        let shorter = Double(min(width, height))
        let gap = shorter / 20
        // Lines and dots begin half a gap from the middle, so that both edges look the same.
        func distances(_ count: Int) -> [Double] {
            (0..<count).map { place in
                let step = (Double(place) + 0.5 - Double(count) / 2) / gap - 0.5
                return abs(step - step.rounded()) * gap
            }
        }
        let (columns, rows) = (distances(width), distances(height))
        let (dot, line) = (max(1, shorter * 0.0022), max(0.6, shorter * 0.0007))
        var result = [UInt8](repeating: 255, count: width * height * 4)
        result.withUnsafeMutableBufferPointer { target in
            for row in 0..<height {
                for column in 0..<width {
                    let share: Double = switch board.pattern {
                    case .plain: 0
                    case .dots: rows[row] < dot + 1 && columns[column] < dot + 1 ? dot + 0.5 - hypot(rows[row], columns[column]) : 0
                    case .grid: line + 0.5 - min(rows[row], columns[column])
                    }
                    let shade = shades[Int(min(max(share, 0), 1) * 255)]
                    let place = (row * width + column) * 4
                    (target[place], target[place + 1], target[place + 2]) = shade
                }
            }
        }
        return result
    }
}

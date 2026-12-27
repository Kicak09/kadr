import SwiftUI
import UIKit

/// The glass over the film: what is written lies exactly where it will be in the film.
struct InkSurface: View {
    let session: InkSession

    var body: some View {
        InkCanvas(session: session, drawing: session.drawing)
            .accessibilityElement()
            .accessibilityLabel(L.Ink.surface)
    }
}

private struct InkCanvas: UIViewRepresentable {
    let session: InkSession
    let drawing: InkDrawing

    func makeUIView(context: Context) -> InkCanvasView { InkCanvasView(session: session) }

    func updateUIView(_ view: InkCanvasView, context: Context) { view.show(drawing) }
}

/// Finished strokes are drawn once, the one being written lies above them in layers that the screen draws by itself.
private final class InkCanvasView: UIView, UIPencilInteractionDelegate {
    private struct Shown {
        var stroke: InkStroke
        var color: RGBAColor
        var path: CGPath
        var box: CGRect
    }

    private let session: InkSession
    private var shown: [Shown] = []
    private var board: InkBoard?
    private var size = CGSize.zero

    /// The finger or pencil that writes
    private var touch: UITouch?
    private var capture: InkCapture?
    private var moment = 0.0
    /// The stroke being written. Its layers are opaque and the whole is not, so a highlighter does not darken where they meet.
    private let wet = CALayer()
    private var tail = CAShapeLayer()
    /// Points before this one have their final layer.
    private var settled = 0

    init(session: InkSession) {
        self.session = session
        super.init(frame: .zero)
        (backgroundColor, isOpaque, isMultipleTouchEnabled, contentMode) = (.clear, false, true, .redraw)
        layer.addSublayer(wet)
        let pencil = UIPencilInteraction()
        pencil.delegate = self
        addInteraction(pencil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != size else { return }
        size = bounds.size
        wet.frame = bounds
        let drawing = session.drawing
        shown = drawing.strokes.map { made($0, drawing.color(of: $0)) }
        setNeedsDisplay()
    }

    /// Two quick taps on the pencil take the eraser and the pen in turn.
    func pencilInteractionDidTap(_ interaction: UIPencilInteraction) { session.erases.toggle() }

    // MARK: Finished

    func show(_ drawing: InkDrawing) {
        guard size.width > 1, size.height > 1 else { return }
        if board != drawing.board {
            board = drawing.board
            setNeedsDisplay()
        }
        // Mostly one stroke more, or one less somewhere.
        var known = shown[...]
        var next: [Shown] = []
        for stroke in drawing.strokes {
            let color = drawing.color(of: stroke)
            if let place = known.firstIndex(where: { $0.stroke == stroke && $0.color == color }) {
                for gone in known[..<place] { setNeedsDisplay(gone.box) }
                next.append(known[place])
                known = known[(place + 1)...]
            } else {
                let new = made(stroke, color)
                next.append(new)
                setNeedsDisplay(new.box)
            }
        }
        for gone in known { setNeedsDisplay(gone.box) }
        shown = next
    }

    private func made(_ stroke: InkStroke, _ color: RGBAColor) -> Shown {
        let samples = InkCurve.samples(of: stroke, in: CGRect(origin: .zero, size: size))
        var box = CGRect.null
        for sample in samples { box = box.union(CGRect(x: sample.x - sample.radius, y: sample.y - sample.radius, width: sample.radius * 2, height: sample.radius * 2)) }
        return Shown(stroke: stroke, color: color, path: Self.path(samples), box: box.insetBy(dx: -2, dy: -2))
    }

    private static func path(_ samples: [InkCurve.Sample]) -> CGPath {
        let path = CGMutablePath()
        for shape in InkCurve.shapes(of: samples) {
            path.addLines(between: shape)
            path.closeSubpath()
        }
        return path
    }

    private static func color(_ color: RGBAColor, _ alpha: Double = 1) -> CGColor { UIColor(Color(color)).withAlphaComponent(alpha * color.alpha).cgColor }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        if let board { page(board, rect, context) }
        for item in shown where item.box.intersects(rect) {
            context.setFillColor(Self.color(item.color, item.stroke.pen.opacity))
            context.addPath(item.path)
            context.fillPath()
        }
    }

    /// The same page as in the film, see `InkRaster`
    private func page(_ board: InkBoard, _ rect: CGRect, _ context: CGContext) {
        context.setFillColor(Self.color(board.paper.color))
        context.fill(rect)
        guard board.pattern != .plain else { return }
        context.setFillColor(Self.color(board.paper.ruling))
        let shorter = min(size.width, size.height)
        let gap = shorter / 20
        func places(_ length: CGFloat, _ from: CGFloat, _ to: CGFloat) -> [CGFloat] {
            let count = Int((length / gap / 2).rounded(.up))
            let all = (-count - 1...count).map { (number: Int) -> CGFloat in length / 2 + (CGFloat(number) + 0.5) * gap }
            return all.filter { $0 > from - 4 && $0 < to + 4 }
        }
        let (columns, rows) = (places(size.width, rect.minX, rect.maxX), places(size.height, rect.minY, rect.maxY))
        if board.pattern == .grid {
            let half = max(0.25, shorter * 0.0007)
            for x in columns { context.fill(CGRect(x: x - half, y: rect.minY, width: half * 2, height: rect.height)) }
            for y in rows { context.fill(CGRect(x: rect.minX, y: y - half, width: rect.width, height: half * 2)) }
        } else {
            let radius = max(0.5, shorter * 0.0022)
            for x in columns { for y in rows { context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)) } }
        }
    }

    // MARK: Writing

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // The pencil comes first: a hand that lies on the glass has not written anything.
        guard let new = touches.first(where: { $0.type == .pencil }) ?? touches.first, !session.isSaving, size.width > 1 else { return }
        if new.type == .pencil {
            session.hasPencil = true
            if touch?.type != .pencil { drop() }
        } else if session.hasPencil, new.type == .direct { return }
        guard touch == nil else { return }
        touch = new
        if session.erases {
            session.beginErasing()
            erase(new, event)
        } else {
            moment = session.moment(of: new.timestamp)
            capture = InkCapture(pen: session.pen, ratio: session.drawing.ratio, time: new.timestamp)
            wet.opacity = Float(session.pen.opacity * session.color.alpha)
            addLayer()
            write(new, event)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        if capture == nil { erase(touch, event) } else { write(touch, event) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        if capture == nil { erase(touch, event) } else { take(touch, event) }
        if let capture { session.add(capture, at: moment) }
        // Drawn in the same moment in which the wet stroke goes.
        show(session.drawing)
        drop()
    }

    /// The system wanted this touch for something else, or it was a palm.
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        drop()
    }

    private func drop() {
        (touch, capture, settled) = (nil, nil, 0)
        quietly {
            for layer in wet.sublayers ?? [] { layer.removeFromSuperlayer() }
        }
    }

    private func erase(_ touch: UITouch, _ event: UIEvent?) {
        for touch in event?.coalescedTouches(for: touch) ?? [touch] {
            let place = touch.preciseLocation(in: self)
            session.erase(at: Double(place.x / size.width), Double(place.y / size.height))
        }
        show(session.drawing)
    }

    /// All positions between two pictures of the screen, up to 240 a second
    private func take(_ touch: UITouch, _ event: UIEvent?) {
        for touch in event?.coalescedTouches(for: touch) ?? [touch] { if var now = capture { add(touch, to: &now); capture = now } }
    }

    private func add(_ touch: UITouch, to capture: inout InkCapture) {
        let place = touch.preciseLocation(in: self)
        let force = touch.type == .pencil && touch.maximumPossibleForce > 0 ? Double(touch.force / touch.maximumPossibleForce) : nil
        capture.add(x: Double(place.x / size.width), y: Double(place.y / size.height), time: touch.timestamp, force: force)
    }

    private func write(_ touch: UITouch, _ event: UIEvent?) {
        take(touch, event)
        guard let capture else { return }
        // Only the end changes with every touch, so a long stroke stays as quick as a short one.
        let count = capture.points.count
        if count - settled > 60 {
            tail.path = path(capture.points[settled..<count - 12])
            settled = count - 13
            addLayer()
        }
        // Where the pencil will be when this picture is on the screen
        var ahead = capture
        for touch in event?.predictedTouches(for: touch) ?? [] { add(touch, to: &ahead) }
        quietly { tail.path = path(ahead.points[settled...]) }
    }

    private func path(_ points: ArraySlice<InkPoint>) -> CGPath {
        let stroke = InkStroke(pen: session.pen, color: 0, width: InkDrawing.widths[session.width], start: 0, points: Array(points))
        return Self.path(InkCurve.samples(of: stroke, in: CGRect(origin: .zero, size: size), tapers: (settled == 0, false)))
    }

    private func addLayer() {
        quietly {
            tail = CAShapeLayer()
            tail.frame = wet.frame
            tail.contentsScale = layer.contentsScale
            tail.fillColor = Self.color(RGBAColor(red: session.color.red, green: session.color.green, blue: session.color.blue))
            wet.addSublayer(tail)
        }
    }

    /// Without the soft changes that layers make by themselves
    private func quietly(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

import Foundation

/// 2D affine transform in row-vector convention, the same as CGAffineTransform.
struct Affine2D: Sendable, Equatable {
    var a = 1.0, b = 0.0, c = 0.0, d = 1.0, tx = 0.0, ty = 0.0

    static let identity = Affine2D()
    static func translation(_ x: Double, _ y: Double) -> Affine2D { Affine2D(tx: x, ty: y) }
    static func scale(_ x: Double, _ y: Double) -> Affine2D { Affine2D(a: x, d: y) }

    /// Applies `self` first, then `next`.
    func then(_ next: Affine2D) -> Affine2D {
        Affine2D(a: a * next.a + b * next.c, b: a * next.b + b * next.d,
                 c: c * next.a + d * next.c, d: c * next.b + d * next.d,
                 tx: tx * next.a + ty * next.c + next.tx, ty: tx * next.b + ty * next.d + next.ty)
    }

    func apply(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
        (a * x + c * y + tx, b * x + d * y + ty)
    }

    var inverse: Affine2D {
        let determinant = a * d - b * c
        guard abs(determinant) > 1e-12 else { return .identity }
        let i = 1 / determinant
        return Affine2D(a: d * i, b: -b * i, c: -c * i, d: a * i,
                        tx: (c * ty - d * tx) * i, ty: (b * tx - a * ty) * i)
    }
}

/// How a source frame is placed on the canvas.
struct SourceGeometry: Sendable, Equatable {
    /// Encoded size, before the preferred transform.
    var naturalWidth: Double
    var naturalHeight: Double
    var preferredTransform: Affine2D = .identity
    /// Used part of the upright frame, `nil` = all of it
    var crop: CropArea?
    var isMirrored = false

    private var displayedBounds: (x: Double, y: Double, width: Double, height: Double) {
        let corners = [(0.0, 0.0), (naturalWidth, 0), (0, naturalHeight), (naturalWidth, naturalHeight)]
            .map { preferredTransform.apply($0.0, $0.1) }
        let xs = corners.map(\.x)
        let ys = corners.map(\.y)
        return (xs.min()!, ys.min()!, xs.max()! - xs.min()!, ys.max()! - ys.min()!)
    }

    /// The part of the upright frame left by the crop.
    private var usedBounds: (x: Double, y: Double, width: Double, height: Double) {
        let bounds = displayedBounds
        guard let crop else { return bounds }
        return (bounds.x + crop.x * bounds.width, bounds.y + crop.y * bounds.height, crop.width * bounds.width, crop.height * bounds.height)
    }

    /// The same part in the texture: left, top, right, bottom.
    var textureLimits: (left: Double, top: Double, right: Double, bottom: Double) {
        guard crop != nil else { return (0, 0, 1, 1) }
        let bounds = usedBounds
        let back = preferredTransform.inverse
        let (a, b) = (back.apply(bounds.x, bounds.y), back.apply(bounds.x + bounds.width, bounds.y + bounds.height))
        return (min(a.x, b.x) / naturalWidth, min(a.y, b.y) / naturalHeight, max(a.x, b.x) / naturalWidth, max(a.y, b.y) / naturalHeight)
    }

    /// Texture position (0...1) to the position in the upright frame (0...1).
    func displayedPoint(texture: (x: Double, y: Double)) -> (x: Double, y: Double) {
        let bounds = displayedBounds
        let point = preferredTransform.apply(texture.x * naturalWidth, texture.y * naturalHeight)
        return ((point.x - bounds.x) / max(bounds.width, 1e-9), (point.y - bounds.y) / max(bounds.height, 1e-9))
    }

    /// The same as a map, for whole pictures.
    var textureToDisplayed: Affine2D {
        let bounds = displayedBounds
        return Affine2D.scale(naturalWidth, naturalHeight).then(preferredTransform).then(.translation(-bounds.x, -bounds.y))
            .then(.scale(1 / max(bounds.width, 1e-9), 1 / max(bounds.height, 1e-9)))
    }

    /// Phone films filmed upright are stored lying down: +1 = has to be turned clockwise, -1 = the other way, 0 = neither.
    var quarterTurn: Int {
        guard abs(preferredTransform.a) < 0.1, abs(preferredTransform.d) < 0.1 else { return 0 }
        return preferredTransform.b > 0 ? 1 : -1
    }

    var displayedSize: (width: Double, height: Double) { (usedBounds.width, usedBounds.height) }

    /// Maps a point of the target area (0...1, y down) to the texture (0...1, y down).
    /// - Parameters:
    ///   - aspect: width / height of the target area
    ///   - fits: show the whole frame instead of filling the area
    ///   - zoom: extra scale, 1 = none
    ///   - focus: point of the displayed frame (0...1) to keep in the centre, as far as the edges allow
    func textureTransform(aspect: Double, fits: Bool, zoom: Double = 1,
                          focus: (x: Double, y: Double) = (0.5, 0.5)) -> Affine2D {
        let bounds = usedBounds
        guard bounds.width > 0, bounds.height > 0, aspect > 0 else { return .identity }
        let sourceAspect = bounds.width / bounds.height
        // Visible part of the displayed frame, as a fraction of that frame.
        var visibleWidth = 1.0
        var visibleHeight = 1.0
        if (sourceAspect > aspect) != fits { visibleWidth = aspect / sourceAspect } else { visibleHeight = sourceAspect / aspect }
        visibleWidth /= max(zoom, 0.01)
        visibleHeight /= max(zoom, 0.01)
        func origin(_ focus: Double, _ visible: Double) -> Double {
            visible >= 1 ? (1 - visible) / 2 : min(max(focus - visible / 2, 0), 1 - visible)
        }
        let side: Affine2D = isMirrored ? Affine2D.scale(-1, 1).then(.translation(1, 0)) : .identity
        return side.then(.scale(visibleWidth, visibleHeight))
            .then(.translation(origin(focus.x, visibleWidth), origin(focus.y, visibleHeight)))
            .then(.scale(bounds.width, bounds.height))
            .then(.translation(bounds.x, bounds.y))
            .then(preferredTransform.inverse)
            .then(.scale(1 / naturalWidth, 1 / naturalHeight))
    }
}

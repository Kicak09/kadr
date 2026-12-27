import Foundation

/// Between the frame in which somebody writes and the element that carries the writing through the film
enum InkPlacement {
    /// The writing as it lies in the film now, in shares of its frame
    /// - Parameters:
    ///   - rest: place of the element without any movement
    ///   - place: movement of the moment
    ///   - aspect: width by height of the film
    static func seen(_ ink: InkDrawing, rest: CGRect, place: FrameTransform, crop: CropArea?, isMirrored: Bool, aspect: Double) -> InkDrawing {
        let matrix: Affine2D
        if ink.board != nil {
            // A page always fills the film; what was written lies whole in the middle of it.
            let (wide, high) = ink.ratio > aspect ? (1, aspect / ink.ratio) : (ink.ratio / aspect, 1)
            matrix = Affine2D.scale(wide, high).then(.translation((1 - wide) / 2, (1 - high) / 2))
        } else {
            guard let area = ink.area else { return InkDrawing(ratio: aspect) }
            let crop = crop ?? .full
            matrix = Affine2D.translation(-area.minX, -area.minY).then(.scale(1 / area.width, 1 / area.height))
                .then(.translation(-crop.x, -crop.y)).then(.scale(1 / crop.width, 1 / crop.height))
                .then(isMirrored ? Affine2D.scale(-1, 1).then(.translation(1, 0)) : .identity)
                .then(.scale(rest.width, rest.height)).then(.translation(rest.minX, rest.minY))
                .then(place.matrix(aspect: aspect, pivot: (Double(rest.midX), Double(rest.midY))))
        }
        // How long one unit of width becomes
        var result = InkDrawing(ratio: aspect, board: ink.board)
        let (old, new) = (ink.unit, result.unit)
        let length = hypot(matrix.a * old.x / new.x, matrix.b * old.x / new.y)
        result = ink.moved(by: matrix, scale: length)
        result.ratio = aspect
        return result
    }

    /// The movement that brings an element from its resting place to where it was written
    static func place(_ target: CGRect, rest: CGRect) -> FrameTransform {
        var place = FrameTransform()
        (place.x, place.y) = (Double(target.midX - rest.midX), Double(target.midY - rest.midY))
        place.scale = Double(target.width / max(rest.width, 1e-6))
        return place
    }

    /// The movements of an element whose content was written anew, so that it moves as before
    /// - Parameters:
    ///   - shown: its movement while it was being written on
    ///   - new: its place at that moment now
    static func carried(_ track: TransformTrack, shown: FrameTransform, rest: CGRect, new: FrameTransform, newRest: CGRect, aspect: Double) -> TransformTrack {
        let old = (x: Double(rest.midX), y: Double(rest.midY))
        let middle = (x: Double(newRest.midX), y: Double(newRest.midY))
        let undone = shown.matrix(aspect: aspect, pivot: old).inverse
        return track.mapped { value in
            let center = undone.then(value.matrix(aspect: aspect, pivot: old)).apply(middle.x + new.x, middle.y + new.y)
            var result = value
            (result.x, result.y) = (center.x - middle.x, center.y - middle.y)
            result.scale = new.scale * value.scale / max(shown.scale, 1e-6)
            result.rotation = value.rotation - shown.rotation
            return result
        }
    }
}

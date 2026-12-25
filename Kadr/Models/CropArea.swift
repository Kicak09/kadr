import Foundation

/// The part of a shot that is used, as fractions of the upright frame, y down.
struct CropArea: Codable, Sendable, Equatable {
    enum Corner: CaseIterable, Sendable { case topLeading, topTrailing, bottomLeading, bottomTrailing }

    static let smallest = 0.08
    static let full = CropArea(x: 0, y: 0, width: 1, height: 1)

    var x: Double
    var y: Double
    var width: Double
    var height: Double

    var isFull: Bool { width > 0.999 && height > 0.999 }

    /// The largest area of this shape in the middle.
    /// - Parameters:
    ///   - ratio: width / height of the result
    ///   - source: width / height of the whole frame
    static func centered(ratio: Double, source: Double) -> CropArea {
        guard ratio > 0, source > 0 else { return .full }
        let width = min(1, ratio / source)
        let height = min(1, source / ratio)
        return CropArea(x: (1 - width) / 2, y: (1 - height) / 2, width: width, height: height)
    }

    func ratio(source: Double) -> Double { width * source / max(height, 1e-9) }

    func moved(x dx: Double, y dy: Double) -> CropArea {
        CropArea(x: min(max(x + dx, 0), 1 - width), y: min(max(y + dy, 0), 1 - height), width: width, height: height)
    }

    /// Pulls one corner; the opposite one stays.
    /// - Parameter ratio: shape to keep, `nil` = free
    func resized(_ corner: Corner, x dx: Double, y dy: Double, ratio: Double?, source: Double) -> CropArea {
        let isLeading = corner == .topLeading || corner == .bottomLeading
        let isTop = corner == .topLeading || corner == .topTrailing
        let anchorX = isLeading ? x + width : x
        let anchorY = isTop ? y + height : y
        let roomX = isLeading ? anchorX : 1 - anchorX
        let roomY = isTop ? anchorY : 1 - anchorY
        var newWidth = min(max(width + (isLeading ? -dx : dx), Self.smallest), roomX)
        var newHeight = min(max(height + (isTop ? -dy : dy), Self.smallest), roomY)
        if let ratio, ratio > 0 {
            let share = source / ratio  // height for a width of 1
            // The finger's larger movement decides.
            let wished = max(newWidth, newHeight / share)
            newWidth = min(wished, roomX, roomY / share)
            newHeight = newWidth * share
        }
        return CropArea(x: isLeading ? anchorX - newWidth : anchorX, y: isTop ? anchorY - newHeight : anchorY, width: newWidth, height: newHeight)
    }
}

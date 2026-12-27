import Foundation

/// A number typed beside a slider, in the words the slider itself uses: "35%" of a slider from 0 to 1 is 0.35.
enum SliderNumber {
    /// The first number of a text, with a comma or a point
    static func read(_ text: String) -> Double? {
        let plain = text.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: ",", with: ".")
        guard let found = plain.range(of: #"[-+]?[0-9]*\.?[0-9]+"#, options: .regularExpression) else { return nil }
        return Double(plain[found].replacingOccurrences(of: "+", with: ""))
    }

    /// What the typed text means for the slider; `nil` when it is no number, or when the slider does not show plain numbers.
    static func value(of text: String, in range: ClosedRange<Double>, format: (Double) -> String) -> Double? {
        guard let typed = read(text), let scale = scale(range, format) else { return nil }
        return min(max((typed - scale.shift) / scale.factor, range.lowerBound), range.upperBound)
    }

    static func canType(in range: ClosedRange<Double>, format: (Double) -> String) -> Bool { scale(range, format) != nil }

    /// How the shown number follows from the value
    private static func scale(_ range: ClosedRange<Double>, _ format: (Double) -> String) -> (factor: Double, shift: Double)? {
        let width = range.upperBound - range.lowerBound
        guard width > 0, let low = read(format(range.lowerBound)), let high = read(format(range.upperBound)), let middle = read(format(range.lowerBound + width / 2)) else { return nil }
        let factor = (high - low) / width
        // Rounding may hide a little, another scale would be far off.
        guard abs(factor) > 0.0001, abs((low + high) / 2 - middle) <= max(1, abs(high - low) * 0.03) else { return nil }
        // Round factors are meant exactly: 100 for percent, 1 for seconds.
        let exact = [1, 100, -1, -100].first { abs($0 - factor) < abs($0) * 0.02 } ?? factor
        return (exact, abs(low - exact * range.lowerBound) < 1 ? 0 : low - exact * range.lowerBound)
    }
}

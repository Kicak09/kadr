import Foundation

struct CubeLUT: Sendable, Equatable {
    var title: String
    var size: Int
    var domainMin: SIMD3<Float>
    var domainMax: SIMD3<Float>
    /// RGBA, red changes fastest: the memory layout of a 3D texture.
    var values: [Float]
}

enum CubeLUTError: LocalizedError, Equatable {
    case missingSize
    case unsupported1D
    case invalidSize(Int)
    case invalidLine(Int)
    case wrongCount(expected: Int, found: Int)
    case invalidDomain

    var errorDescription: String? {
        switch self {
        case .missingSize: L.Errors.lutMissingSize
        case .unsupported1D: L.Errors.lut1D
        case .invalidSize(let size): L.Errors.lutSize(size)
        case .invalidLine(let line): L.Errors.lutLine(line)
        case .wrongCount(let expected, let found): L.Errors.lutCount(expected, found)
        case .invalidDomain: L.Errors.lutDomain
        }
    }
}

enum CubeLUTParser {
    static func parse(_ text: String) throws -> CubeLUT {
        var title = ""
        var size: Int?
        var low = SIMD3<Float>(0, 0, 0)
        var high = SIMD3<Float>(1, 1, 1)
        var values: [Float] = []
        let lines = text.split(omittingEmptySubsequences: false) { $0.isNewline }
        for (index, raw) in lines.enumerated() {
            let line = raw.prefix { $0 != "#" }.trimmingCharacters(in: .whitespaces)
            guard let first = line.first else { continue }
            let parts = line.split(whereSeparator: \.isWhitespace)
            if first.isLetter {
                switch parts[0].uppercased() {
                case "TITLE":
                    title = line.dropFirst(5).trimmingCharacters(in: CharacterSet(charactersIn: " \t\""))
                case "LUT_1D_SIZE":
                    throw CubeLUTError.unsupported1D
                case "LUT_3D_SIZE":
                    guard parts.count == 2, let value = Int(parts[1]) else { throw CubeLUTError.invalidLine(index + 1) }
                    guard (2...129).contains(value) else { throw CubeLUTError.invalidSize(value) }
                    size = value
                    values.reserveCapacity(value * value * value * 4)
                case "DOMAIN_MIN":
                    low = try vector(parts.dropFirst(), line: index + 1)
                case "DOMAIN_MAX":
                    high = try vector(parts.dropFirst(), line: index + 1)
                case "LUT_3D_INPUT_RANGE":
                    guard parts.count == 3, let a = Float(parts[1]), let b = Float(parts[2]) else {
                        throw CubeLUTError.invalidLine(index + 1)
                    }
                    low = SIMD3(repeating: a)
                    high = SIMD3(repeating: b)
                default:
                    // Vendors add their own keywords; words such as "nan" are not values either.
                    if Float(parts[0]) != nil { throw CubeLUTError.invalidLine(index + 1) }
                }
            } else {
                let rgb = try vector(parts[...], line: index + 1)
                values += [rgb.x, rgb.y, rgb.z, 1]
            }
        }
        guard let size else { throw CubeLUTError.missingSize }
        let expected = size * size * size
        guard values.count == expected * 4 else {
            throw CubeLUTError.wrongCount(expected: expected, found: values.count / 4)
        }
        guard high.x > low.x, high.y > low.y, high.z > low.z else { throw CubeLUTError.invalidDomain }
        return CubeLUT(title: title, size: size, domainMin: low, domainMax: high, values: values)
    }

    private static func vector(_ parts: ArraySlice<Substring>, line: Int) throws -> SIMD3<Float> {
        let numbers = parts.compactMap { Float($0) }.filter(\.isFinite)
        guard parts.count == 3, numbers.count == 3 else { throw CubeLUTError.invalidLine(line) }
        return SIMD3(numbers[0], numbers[1], numbers[2])
    }
}

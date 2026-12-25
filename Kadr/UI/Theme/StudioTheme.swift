import SwiftUI

/// Dark, quiet design system. Only this file knows colour values.
enum StudioTheme {
    static let background = Color(hex: 0x0B0C0F)
    static let panel = Color(hex: 0x13161C)
    static let raised = Color(hex: 0x1C2029)
    static let separator = Color.white.opacity(0.08)
    static let text = Color(hex: 0xF2F4F8)
    static let secondary = Color(hex: 0x9299A8)
    static let accent = Color(hex: 0x34D399)
    static let cream = Color(hex: 0xF5EBD9)
    static let danger = Color(hex: 0xE57373)

    static let radius: CGFloat = 10
    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.88)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    init(_ color: RGBAColor) {
        self.init(.sRGB, red: color.red, green: color.green, blue: color.blue, opacity: color.alpha)
    }
}

/// Filled or quiet button with a touch target of at least 36 points.
struct StudioButtonStyle: ButtonStyle {
    enum Kind { case primary, quiet }
    var kind = Kind.quiet
    var isActive = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .foregroundStyle(kind == .primary ? StudioTheme.background : isActive ? StudioTheme.accent : StudioTheme.text)
            .background(kind == .primary ? StudioTheme.accent : isActive ? StudioTheme.accent.opacity(0.14) : StudioTheme.raised,
                        in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
    }
}

extension ButtonStyle where Self == StudioButtonStyle {
    static var studio: StudioButtonStyle { StudioButtonStyle() }
    static var studioPrimary: StudioButtonStyle { StudioButtonStyle(kind: .primary) }
    static func studio(active: Bool) -> StudioButtonStyle { StudioButtonStyle(isActive: active) }
}

/// Titled group in the inspector.
struct InspectorSection<Content: View>: View {
    let title: String
    var hint: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).foregroundStyle(StudioTheme.text)
                if let hint { Text(hint).font(.footnote).foregroundStyle(StudioTheme.secondary) }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }
}

/// Slider with a readable value. A double tap on the label restores the neutral value.
struct ParameterSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var neutral: Double?
    var format: (Double) -> String = { String(format: "%+.0f", $0 * 100) }

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(title).foregroundStyle(StudioTheme.secondary)
                Spacer()
                Text(format(value)).foregroundStyle(StudioTheme.text).monospacedDigit()
            }
            .font(.footnote)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { if let neutral { value = neutral } }
            Slider(value: $value, in: range)
                .accessibilityLabel(title)
                .accessibilityValue(format(value))
        }
    }

    static func percent(_ value: Double) -> String { String(format: "%.0f%%", value * 100) }
    static func seconds(_ value: Double) -> String { String(format: "%.2f s", value) }
    static func decibels(_ value: Double) -> String { String(format: "%.0f dB", value) }
}

/// Menu picker over a full row.
struct MenuRow<Value: Hashable, Options: RandomAccessCollection>: View where Options.Element == Value {
    let title: String
    @Binding var selection: Value
    let options: Options
    let label: (Value) -> String

    var body: some View {
        HStack {
            Text(title).font(.footnote).foregroundStyle(StudioTheme.secondary)
            Spacer()
            Picker(title, selection: $selection) {
                ForEach(Array(options), id: \.self) { Text(label($0)).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
        }
    }
}

struct ToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(title, isOn: $isOn).font(.footnote).foregroundStyle(StudioTheme.text)
    }
}

enum TimeFormat {
    /// 1:05.3
    static func short(_ seconds: Double) -> String {
        let tenths = Int((max(0, seconds) * 10).rounded(.down))
        return String(format: "%d:%02d.%d", tenths / 600, tenths / 10 % 60, tenths % 10)
    }
}

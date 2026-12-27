import SwiftUI
import UIKit

/// "Grafit": neutral greys without a tint, so the interface never colours the judgement of the picture.
/// Colour only carries meaning. Only this file knows colour values.
enum StudioTheme {
    static let background = Color(hex: 0x141414)
    static let panel = Color(hex: 0x1F1F1F)
    static let bar = Color(hex: 0x272727)
    static let raised = Color(hex: 0x333333)
    static let well = Color(hex: 0x121212)
    static let separator = Color(hex: 0x0C0C0C)
    static let hairline = Color.white.opacity(0.10)
    static let text = Color(hex: 0xE6E6E6)
    static let secondary = Color(hex: 0x9C9C9C)
    /// Outline of an empty control: seen without looking for it
    static let edge = Color(hex: 0x757575)
    /// Main action
    static let primary = Color(hex: 0xDADADA)
    /// Selected or switched on
    static let accent = Color(hex: 0xE9B949)
    /// Position in time and the open page
    static let playhead = Color(hex: 0xFF4F34)
    static let cream = Color(hex: 0xF0E6D2)
    static let danger = Color(hex: 0xE5675B)
    /// Red letters on the lighter ground of a button
    static let dangerText = Color(hex: 0xF28C82)

    static let radius: CGFloat = 3
    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.88)

    /// Sizes follow the text size chosen on the iPad, up to a third larger, so the panels still hold together.
    static func scaled(_ size: CGFloat) -> CGFloat { min(max(UIFontMetrics.default.scaledValue(for: size), size), size * 1.35) }
    static func ui(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font { .system(size: scaled(size), weight: weight, design: design) }
    static func number(_ size: CGFloat) -> Font { .system(size: scaled(size), weight: .medium, design: .monospaced) }

    /// Bar and waveform of a track.
    static func track(_ lane: TimelineLane) -> (fill: Color, detail: Color) {
        switch lane {
        case .titles: (Color(hex: 0x66558A), Color(hex: 0xCBBDEB))
        case .captions: (Color(hex: 0x5E5029), Color(hex: 0xE6D49C))
        case .effects: (Color(hex: 0x3F6266), Color(hex: 0xB5DADD))
        case .overlays, .video: (Color(hex: 0x3B3B3B), Color(hex: 0xD0D0D0))
        case .voice: (Color(hex: 0x2B4A39), Color(hex: 0x8FD0A6))
        case .music: (Color(hex: 0x3E3B57), Color(hex: 0xA9A2DA))
        case .ambient: (Color(hex: 0x2A4452), Color(hex: 0x80B5CB))
        case .narration: (Color(hex: 0x4A4A2B), Color(hex: 0xD6D08F))
        case .sfx: (Color(hex: 0x4D3A2F), Color(hex: 0xDDAE8B))
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    init(_ color: RGBAColor) {
        self.init(.sRGB, red: color.red, green: color.green, blue: color.blue, opacity: color.alpha)
    }
}

// MARK: - Buttons

struct StudioButtonStyle: ButtonStyle {
    enum Kind { case primary, quiet, tool, choice }
    var kind = Kind.quiet
    var isActive = false
    /// Space beside the words; less where several buttons share one row
    var padding: CGFloat = 11
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(kind == .tool ? StudioTheme.ui(16) : StudioTheme.ui(13, weight: .medium))
            .labelStyle(.compact)
            .lineLimit(1)
            .padding(.horizontal, kind == .tool ? 0 : padding)
            .frame(minWidth: kind == .tool ? 38 : 0, minHeight: kind == .tool ? 44 : 36)
            .foregroundStyle(configuration.role == .destructive ? StudioTheme.dangerText : foreground)
            .background(fill, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            // A choice that stands has an edge; a button that does something has none.
            .overlay { if kind == .choice, isActive { RoundedRectangle(cornerRadius: StudioTheme.radius).strokeBorder(StudioTheme.text.opacity(0.7)) } }
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : kind == .primary ? 0.8 : 0.35)
            // Reaches a little beyond what is drawn: 44 points for a finger.
            .contentShape(Rectangle().inset(by: kind == .tool ? 0 : -4))
            .hoverEffect(.highlight)
    }

    /// Grey fill: one of several choices. Amber: something is switched on.
    private var foreground: Color {
        switch kind {
        case .primary: isEnabled ? StudioTheme.background : StudioTheme.secondary
        case .choice: isActive ? StudioTheme.text : StudioTheme.secondary
        case .quiet, .tool: isActive ? StudioTheme.accent : StudioTheme.text
        }
    }

    private var fill: Color {
        switch kind {
        case .primary: isEnabled ? StudioTheme.primary : StudioTheme.raised
        case .choice: isActive ? StudioTheme.raised : StudioTheme.well
        case .quiet: StudioTheme.raised
        case .tool: .clear
        }
    }
}

extension ButtonStyle where Self == StudioButtonStyle {
    static var studio: StudioButtonStyle { StudioButtonStyle() }
    static var studioCompact: StudioButtonStyle { StudioButtonStyle(padding: 5) }
    static var studioPrimary: StudioButtonStyle { StudioButtonStyle(kind: .primary) }
    static var tool: StudioButtonStyle { StudioButtonStyle(kind: .tool) }
    static func studio(active: Bool) -> StudioButtonStyle { StudioButtonStyle(kind: .choice, isActive: active) }
    /// Does something, and is lit while that is on.
    static func studio(on: Bool) -> StudioButtonStyle { StudioButtonStyle(kind: .quiet, isActive: on) }
    static func tool(active: Bool) -> StudioButtonStyle { StudioButtonStyle(kind: .tool, isActive: active) }
}

/// Words in a row, the open one is white. Head of the panels.
struct PanelTabs<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { value in
                let isActive = value == selection
                Button { selection = value } label: {
                    Text(label(value))
                        .font(StudioTheme.ui(options.count > 4 ? 12 : 13, weight: isActive ? .semibold : .regular))
                        .lineLimit(1).minimumScaleFactor(0.9).padding(.horizontal, options.count > 4 ? 4 : 2)
                        .foregroundStyle(isActive ? StudioTheme.text : StudioTheme.secondary)
                        .frame(minWidth: 40, maxWidth: options.count > 4 ? nil : .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect()
                .accessibilityAddTraits(isActive ? .isSelected : [])
                // Many words get the same gaps instead of the same widths.
                if options.count > 4, value != options.last { Spacer(minLength: 0) }
            }
        }
        .padding(.horizontal, options.count > 4 ? 5 : 0)
        .frame(height: 44)
        .background(StudioTheme.bar)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }
}

/// A few exclusive choices.
struct Segments<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String

    var body: some View {
        WordRow(spacing: 1) {
            ForEach(options, id: \.self) { value in
                let isActive = value == selection
                Button { selection = value } label: {
                    Text(label(value))
                        .font(StudioTheme.ui(12, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.9)
                        .padding(.horizontal, 2)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(isActive ? StudioTheme.text : StudioTheme.secondary)
                        .background(isActive ? StudioTheme.raised : StudioTheme.well)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isActive ? .isSelected : [])
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: StudioTheme.radius))
    }
}

/// Equal parts of a row, unless a word needs more than its part: then each gets what it needs, and the rest is shared.
struct WordRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let whole = sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, sizes.count - 1))
        return CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? whole, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = Self.widths(subviews.map { $0.sizeThatFits(.unspecified).width }, in: bounds.width - spacing * CGFloat(max(0, subviews.count - 1)))
        var x = bounds.minX
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: widths[index], height: bounds.height))
            x += widths[index] + spacing
        }
    }

    static func widths(_ wanted: [CGFloat], in room: CGFloat) -> [CGFloat] {
        guard !wanted.isEmpty else { return [] }
        let (part, whole) = (room / CGFloat(wanted.count), wanted.reduce(0, +))
        if wanted.allSatisfy({ $0 <= part }) { return wanted.map { _ in part } }
        return whole <= room ? wanted.map { $0 + (room - whole) / CGFloat(wanted.count) } : wanted.map { $0 * room / max(whole, 1) }
    }
}

// MARK: - Inspector rows

/// Titled group in the inspector.
struct InspectorSection<Content: View>: View {
    let title: String
    let hint: String?
    let content: Content
    /// Closed or open, remembered under its name
    @AppStorage private var isClosed: Bool
    @Environment(AppState.self) private var state: AppState?

    /// - Parameter startsClosed: for what is needed rarely
    init(title: String, hint: String? = nil, startsClosed: Bool = false, @ViewBuilder content: () -> Content) {
        (self.title, self.hint, self.content) = (title, hint, content())
        _isClosed = AppStorage(wrappedValue: startsClosed, "section." + title)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(StudioTheme.spring) { isClosed.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(title).font(StudioTheme.ui(12, weight: .semibold)).foregroundStyle(StudioTheme.text).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(StudioTheme.ui(10, weight: .semibold)).foregroundStyle(StudioTheme.secondary).rotationEffect(.degrees(isClosed ? -90 : 0))
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .background(StudioTheme.bar)
                .contentShape(Rectangle().inset(by: -5))
            }
            .buttonStyle(.plain)
            .accessibilityValue(isClosed ? L.Common.closed : L.Common.opened)
            if !isClosed {
                VStack(alignment: .leading, spacing: 8) {
                    if let hint { Text(hint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
                    content
                }
                .padding(.horizontal, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, isClosed ? 2 : 14)
        .id("section." + title)
        // Somebody searched for exactly this.
        .onChange(of: state?.wantedSection, initial: true) { _, wanted in if wanted == title { isClosed = false } }
    }
}

/// Name, track and value in one compact line. Dragging anywhere on the track moves the value relative to
/// where it was, so nothing jumps. A double tap restores the neutral value.
struct ParameterSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var neutral: Double?
    var isCentered = false
    var format: (Double) -> String = { String(format: "%+.0f", $0 * 100) }

    @State private var dragStart = 0.0
    @State private var isTyping = false
    @State private var typed = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                .lineLimit(2).minimumScaleFactor(0.85)
                .frame(width: 92, alignment: .leading)
            SliderTrack(position: position(value), origin: origin)
                .overlay {
                    HorizontalPan(onChange: { share, isStart in
                        if isStart { dragStart = value }
                        value = min(max(dragStart + share * (range.upperBound - range.lowerBound), range.lowerBound), range.upperBound)
                    }, onReset: { if let neutral { value = neutral } })
                }
            // Polish numbers have a comma.
            Text(format(value).replacingOccurrences(of: ".", with: ","))
                .font(StudioTheme.number(11)).foregroundStyle(StudioTheme.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 5)
                .frame(width: 60, height: 22, alignment: .trailing)
                .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: 2))
                .frame(height: 44).contentShape(Rectangle())
                .onTapGesture {
                    guard SliderNumber.canType(in: range, format: format) else { return }
                    typed = ""
                    isTyping = true
                }
                .popover(isPresented: $isTyping) { field }
        }
        .frame(height: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 20 * (direction == .increment ? 1 : -1)
            value = min(max(value + step, range.lowerBound), range.upperBound)
        }
    }

    /// The exact number, typed as it is shown
    private var field: some View {
        TextField(format(value).replacingOccurrences(of: ".", with: ","), text: $typed)
            .font(StudioTheme.number(15)).multilineTextAlignment(.trailing)
            .keyboardType(.numbersAndPunctuation).submitLabel(.done).focused($isFocused)
            .padding(.horizontal, 12).frame(width: 130, height: 48)
            .onAppear { isFocused = true }
            .onSubmit {
                if let new = SliderNumber.value(of: typed, in: range, format: format) { value = new }
                isTyping = false
            }
            .presentationCompactAdaptation(.popover)
            .preferredColorScheme(.dark)
    }

    private func position(_ value: Double) -> Double { min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1) }

    /// Values with a sign fill from their neutral point, amounts from the left.
    private var origin: Double {
        let hasSign = isCentered || (range.lowerBound < 0 && range.upperBound > 0)
        return hasSign ? position(neutral ?? 0) : 0
    }

    static func percent(_ value: Double) -> String { String(format: "%.0f%%", value * 100) }
    static func seconds(_ value: Double) -> String { String(format: "%.2f s", value) }
    static func decibels(_ value: Double) -> String { String(format: "%.0f dB", value) }
}

struct SliderTrack: View {
    let position: Double
    let origin: Double

    var body: some View {
        Canvas { context, size in
            let middle = size.height / 2
            func x(_ share: Double) -> CGFloat { 1.5 + CGFloat(share) * (size.width - 3) }
            context.fill(Path(CGRect(x: 0, y: middle - 1, width: size.width, height: 2)), with: .color(StudioTheme.edge))
            context.fill(Path(CGRect(x: min(x(origin), x(position)), y: middle - 1, width: abs(x(position) - x(origin)), height: 2)), with: .color(StudioTheme.primary))
            context.fill(Path(CGRect(x: x(position) - 1.5, y: middle - 7, width: 3, height: 14)), with: .color(StudioTheme.text))
        }
    }
}

/// Picture and words of a button next to each other, without the wide column of a system list
struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 7) { configuration.icon; configuration.title } }
}

extension LabelStyle where Self == CompactLabelStyle { static var compact: CompactLabelStyle { CompactLabelStyle() } }

/// Head of every sheet: the same buttons and corners as in the studio.
struct StudioSheet<Content: View>: View {
    let title: String
    var cancel: (name: String, action: () -> Void)?
    var done: (name: String, action: () -> Void)?
    var isReady = true
    /// The button only puts the sheet away; the work of the sheet has a button of its own.
    var onlyCloses = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title).font(StudioTheme.ui(15, weight: .semibold)).foregroundStyle(StudioTheme.text).lineLimit(1).padding(.horizontal, 130)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    if let cancel { Button(cancel.name, action: cancel.action).buttonStyle(.studio).keyboardShortcut(.cancelAction) }
                    Spacer()
                    if let done { Button(done.name, action: done.action).buttonStyle(onlyCloses ? .studio : .studioPrimary).disabled(!isReady) }
                }
            }
            .padding(.horizontal, 14).frame(height: 56)
            .background(StudioTheme.bar)
            .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(StudioTheme.panel)
        .foregroundStyle(StudioTheme.text)
        .presentationCornerRadius(12)
    }
}

/// Rows of a sheet in the colours and corners of the studio instead of those of the system settings.
struct StudioForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        List { Group { content }.listRowInsets(EdgeInsets(top: 5, leading: 18, bottom: 5, trailing: 18)).listRowBackground(StudioTheme.bar).listRowSeparatorTint(StudioTheme.hairline)
            // From edge to edge, also below a centred button
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 } }
            .listStyle(.grouped)
            .environment(\.defaultMinListRowHeight, 40)
            .scrollContentBackground(.hidden)
            .background(StudioTheme.panel)
            .font(StudioTheme.ui(13))
            .labelStyle(.compact)
            .tint(StudioTheme.text)
    }
}

/// Part of a sheet under the same kind of heading as in the inspector
struct StudioSection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) { (self.title, self.content) = (title, content()) }

    var body: some View { Section { content } header: { StudioSectionHeader(title: title) } }
}

struct StudioSectionHeader: View {
    let title: String
    var body: some View { Text(title).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text).textCase(nil) }
}

extension View {
    /// Dark well: here something can be typed.
    func studioField() -> some View { padding(8).background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius)) }
}

/// Menu picker over a full row.
struct MenuRow<Value: Hashable, Options: RandomAccessCollection>: View where Options.Element == Value {
    let title: String
    @Binding var selection: Value
    let options: Options
    let label: (Value) -> String

    var body: some View {
        HStack {
            Text(title).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            Spacer()
            MenuPicker(title: title, selection: $selection, options: options, label: label)
        }
        .frame(minHeight: 40)
    }
}

/// Menu with the chosen value in the type size of the studio; the system picker ignores fonts.
struct MenuPicker<Value: Hashable, Options: RandomAccessCollection>: View where Options.Element == Value {
    let title: String
    @Binding var selection: Value
    let options: Options
    let label: (Value) -> String

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(Array(options), id: \.self) { Text(label($0)).tag($0) }
            }
        } label: {
            MenuLabel(text: label(selection))
        }
        .accessibilityLabel(title)
        .accessibilityValue(label(selection))
    }
}

struct MenuLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Text(text).font(StudioTheme.ui(12)).lineLimit(1)
            Image(systemName: "chevron.up.chevron.down").font(StudioTheme.ui(9)).foregroundStyle(StudioTheme.secondary)
        }
        .foregroundStyle(StudioTheme.text)
        .frame(minHeight: 40)
        .contentShape(Rectangle())
    }
}

struct CountRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            Spacer(minLength: 8)
            Button { value = max(range.lowerBound, value - 1) } label: { Image(systemName: "minus").frame(width: 20) }.disabled(value <= range.lowerBound)
            Text("\(value)").font(StudioTheme.number(13)).foregroundStyle(StudioTheme.text).frame(minWidth: 26)
            Button { value = min(range.upperBound, value + 1) } label: { Image(systemName: "plus").frame(width: 20) }.disabled(value >= range.upperBound)
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + 1)
            case .decrement: value = max(range.lowerBound, value - 1)
            default: break
            }
        }
    }
}

struct ToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 8) {
                Text(title).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "checkmark")
                    .font(StudioTheme.ui(11, weight: .bold))
                    .foregroundStyle(isOn ? StudioTheme.background : .clear)
                    .frame(width: 18, height: 18)
                    .background(isOn ? StudioTheme.accent : StudioTheme.well, in: RoundedRectangle(cornerRadius: 2))
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(isOn ? StudioTheme.accent : StudioTheme.edge))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

import SwiftUI

/// Background removal, and for the main film what to show instead.
struct CutoutSection: View {
    @Binding var cutout: Cutout
    /// `nil` for inserts: the main film shows through.
    var backdrop: Binding<Backdrop>?
    let mediaID: UUID
    @Environment(AppState.self) private var state

    var body: some View {
        InspectorSection(title: L.Cutout.title, startsClosed: true) {
            Segments(selection: Binding(get: { cutout.mode }, set: { mode in
                // Removing the background without a new one would only show black, and a blurred green screen stays green.
                if mode != .none, let backdrop, backdrop.wrappedValue.style == .black { backdrop.wrappedValue.style = mode == .screen ? .color : .blur }
                cutout.mode = mode
            }), options: Cutout.Mode.allCases) { L.Cutout.mode($0, isPicture: isPicture) }
            if cutout.mode == .screen {
                ColorRow(title: L.Cutout.screenColor, color: $cutout.key)
                Button { state.detectScreenColor(of: mediaID) { cutout.key = $0 } } label: { Text(L.Cutout.detect).frame(maxWidth: .infinity) }.buttonStyle(.studio)
                ParameterSlider(title: L.Cutout.tolerance, value: $cutout.tolerance, range: 0.05...0.9, neutral: 0.42, format: ParameterSlider.percent)
            }
            if cutout.isActive {
                ParameterSlider(title: L.Cutout.edge, value: $cutout.edge, range: -1...1, neutral: 0)
                ParameterSlider(title: L.Cutout.softness, value: $cutout.softness, range: 0...1, neutral: 0.25, format: ParameterSlider.percent)
            }
            if let backdrop {
                MenuRow(title: L.Cutout.backdrop, selection: backdrop.style, options: Backdrop.Style.allCases, label: L.Cutout.style)
                switch backdrop.wrappedValue.style {
                case .black: EmptyView()
                case .blur: ParameterSlider(title: L.Cutout.blur, value: backdrop.blur, range: 0...1, neutral: 0.5, format: ParameterSlider.percent)
                case .color: ColorRow(title: L.Cutout.color, color: backdrop.color)
                case .picture:
                    let pictures = state.document.media.values.filter { $0.kind == .image }.sorted { $0.title < $1.title }
                    if pictures.isEmpty {
                        Text(L.Cutout.needsPicture).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                    } else {
                        MenuRow(title: L.Cutout.picture, selection: backdrop.pictureID, options: [nil] + pictures.map { Optional($0.id) }) { id in
                            pictures.first { $0.id == id }?.title ?? L.Motion.none
                        }
                    }
                }
            }
        }
    }

    private var isPicture: Bool { state.document.media[mediaID]?.kind == .image }
}

struct ColorRow: View {
    let title: String
    @Binding var color: RGBAColor

    var body: some View {
        ColorPicker(title, selection: Binding(get: { Color(color) }, set: { value in
            var (red, green, blue, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
            UIColor(value).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            func unit(_ value: CGFloat) -> Double { Double(min(max(value, 0), 1)) }
            color = RGBAColor(red: unit(red), green: unit(green), blue: unit(blue), alpha: unit(alpha))
        }))
        .font(StudioTheme.ui(12))
        .foregroundStyle(StudioTheme.secondary)
    }
}

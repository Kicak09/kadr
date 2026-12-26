import SwiftUI

/// Shapes of the film as pictures instead of names.
struct FormatPicker: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let current = state.document.aspect
        let isAutomatic = state.document.aspectIsAutomatic == true && state.document.clips.isEmpty
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(AspectPreset.shapes) { shape in
                    let isActive = !isAutomatic && (shape == current || shape.isPhoneScreen && current.isPhoneScreen)
                    Button { if !isActive { state.setFormat(shape) } } label: { tile(shape, isActive) }.buttonStyle(.plain).hoverEffect()
                        .accessibilityLabel("\(shape.ratioName), \(L.Format.use(shape))")
                        .accessibilityAddTraits(isActive ? .isSelected : [])
                }
            }
            if !isAutomatic, current.isPhoneScreen {
                HStack(spacing: 6) {
                    Text(L.Bar.safeZones).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                    ForEach(AspectPreset.phoneScreens) { screen in
                        Button { state.setFormat(screen) } label: { Text(L.Format.screen(screen)) }.buttonStyle(.studio(active: screen == current))
                    }
                }
            }
            if current.ratio < 1, let item = state.currentVideo, item.width > item.height, item.reframePath.isEmpty {
                Button { state.autoReframe() } label: { Label(L.Motion.reframe, systemImage: "person.crop.rectangle").frame(maxWidth: .infinity) }
                    .buttonStyle(.studio).disabled(state.job != nil)
            }
            if isAutomatic { Text(L.Format.automatic).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
        }
    }

    private func tile(_ shape: AspectPreset, _ isActive: Bool) -> some View {
        let long = 34.0
        let width = shape.ratio >= 1 ? long : long * shape.ratio
        let height = shape.ratio >= 1 ? long / shape.ratio : long
        return VStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).strokeBorder(isActive ? StudioTheme.accent : StudioTheme.secondary, lineWidth: 1.5)
                .frame(width: width, height: height).frame(height: long)
            Text(shape.ratioName).font(StudioTheme.ui(13, weight: .medium)).foregroundStyle(StudioTheme.text)
            Text(L.Format.use(shape)).font(StudioTheme.ui(10)).foregroundStyle(StudioTheme.secondary).lineLimit(1)
        }
        .padding(.vertical, 6).frame(width: StudioTheme.scaled(72)).frame(minHeight: 78)
        .background(isActive ? StudioTheme.raised : StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
        .overlay(RoundedRectangle(cornerRadius: StudioTheme.radius).strokeBorder(isActive ? StudioTheme.accent : StudioTheme.hairline))
        .contentShape(Rectangle())
    }
}

/// Opens the shapes from the top bar.
struct FormatButton: View {
    @Environment(AppState.self) private var state
    @State private var isOpen = false
    var isShort = false

    var body: some View {
        let isAutomatic = state.document.aspectIsAutomatic == true && state.document.clips.isEmpty
        Button { isOpen = true } label: {
            Label(isAutomatic ? L.Format.title : isShort ? state.document.aspect.ratioName : "\(L.Format.title) \(state.document.aspect.ratioName)", systemImage: "aspectratio").lineLimit(1).fixedSize()
        }
        .buttonStyle(.studio)
        .popover(isPresented: $isOpen) {
            FormatPicker().padding(16).background(StudioTheme.panel).environment(state).preferredColorScheme(.dark)
        }
    }
}

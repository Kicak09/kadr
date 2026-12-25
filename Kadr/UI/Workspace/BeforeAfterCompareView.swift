import SwiftUI

/// Hold to see the raw film, or compare both sides with a movable border.
struct BeforeAfterCompareView: View {
    @Environment(AppState.self) private var state
    @State private var isHolding = false

    var body: some View {
        HStack(spacing: 8) {
            Button { state.setCompareSplit(state.renderOptions.compareSplit == nil ? 0.5 : nil) } label: { Image(systemName: "square.split.2x1") }
                .buttonStyle(.studio(active: state.renderOptions.compareSplit != nil))
                .accessibilityLabel(L.Preview.compare)
            Text(isHolding ? L.Preview.before : "\(L.Preview.before) / \(L.Preview.after)")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(isHolding ? StudioTheme.cream.opacity(0.22) : StudioTheme.raised, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !isHolding { isHolding = true; state.setShowsOriginal(true) } }
                    .onEnded { _ in isHolding = false; state.setShowsOriginal(false) })
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(L.Preview.hold)
                .accessibilityAction { state.setShowsOriginal(!state.renderOptions.showsOriginal) }
        }
    }
}

/// Handle on top of the preview; the picture itself is split in the shader.
struct CompareSplitHandle: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let split = state.renderOptions.compareSplit {
            GeometryReader { proxy in
                Image(systemName: "arrow.left.and.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(StudioTheme.background)
                    .frame(width: 36, height: 36)
                    .background(StudioTheme.cream, in: Circle())
                    .frame(width: 60, height: proxy.size.height)
                    .contentShape(Rectangle())
                    .position(x: proxy.size.width * split, y: proxy.size.height / 2)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("compare")).onChanged { value in
                        state.setCompareSplit(min(max(value.location.x / max(proxy.size.width, 1), 0.02), 0.98))
                    })
            }
            .coordinateSpace(.named("compare"))
            .accessibilityElement()
            .accessibilityLabel(L.Preview.compare)
            .accessibilityValue(ParameterSlider.percent(split))
            .accessibilityAdjustableAction { direction in
                state.setCompareSplit(min(max(split + (direction == .increment ? 0.1 : -0.1), 0.02), 0.98))
            }
        }
    }
}

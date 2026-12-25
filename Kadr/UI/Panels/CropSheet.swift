import SwiftUI

/// Choosing the visible part of a shot by pulling its corners.
struct CropSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var target: AppState.CropTarget?
    @State private var picture: Unchecked<CGImage>?
    @State private var area = CropArea.full
    @State private var start: CropArea?
    @State private var shape = Shape.film

    /// Shape of the selection
    private enum Shape: Hashable {
        case film, free, preset(AspectPreset)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                GeometryReader { proxy in
                    if let picture {
                        let size = fitted(proxy.size)
                        editor(picture.value, size).frame(width: size.width, height: size.height)
                            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(20)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        chip(L.Crop.film(state.document.aspect.ratioName), .film)
                        chip(L.Crop.free, .free)
                        ForEach(AspectPreset.shapes) { chip($0.ratioName, .preset($0)) }
                    }
                    .padding(.horizontal, 20)
                }
                Text(L.Crop.hint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.center).padding(.horizontal, 20).padding(.bottom, 14)
            }
            .background(StudioTheme.panel)
            .navigationTitle(L.Crop.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L.Common.cancel) { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button(L.Crop.whole) { shape = .free; area = .full } }
                ToolbarItem(placement: .confirmationAction) { Button(L.Common.done) { state.applyCrop(area); dismiss() } }
            }
        }
        .interactiveDismissDisabled()
        .task {
            guard let target = state.cropTarget else { dismiss(); return }
            self.target = target
            if let saved = target.area {
                area = saved
                shape = abs(log(saved.ratio(source: source) / state.document.aspect.ratio)) < 0.02 ? .film : .free
            } else {
                choose(.film)
            }
            picture = try? await FrameGrabber.picture(of: target.item, at: target.time, maximumSize: 1600)
            if picture == nil { state.message = L.Errors.noFrames; dismiss() }
        }
    }

    private var source: Double { target.map { $0.item.width / max($0.item.height, 1) } ?? 1 }

    private var ratio: Double? {
        switch shape {
        case .film: state.document.aspect.ratio
        case .free: nil
        case .preset(let preset): preset.ratio
        }
    }

    private func fitted(_ size: CGSize) -> CGSize {
        let width = min(size.width, size.height * source)
        return CGSize(width: max(width, 1), height: max(width / source, 1))
    }

    private func chip(_ title: String, _ value: Shape) -> some View {
        Button { choose(value) } label: { Text(title) }.buttonStyle(.studio(active: shape == value))
    }

    private func choose(_ value: Shape) {
        shape = value
        if let ratio { area = .centered(ratio: ratio, source: source) }
    }

    private func editor(_ image: CGImage, _ size: CGSize) -> some View {
        let rect = CGRect(x: area.x * size.width, y: area.y * size.height, width: area.width * size.width, height: area.height * size.height)
        return ZStack(alignment: .topLeading) {
            Image(decorative: image, scale: 1).resizable().frame(width: size.width, height: size.height)
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRect(rect)
            }
            .fill(Color.black.opacity(0.6), style: FillStyle(eoFill: true))
            Path { path in
                for third in [1.0, 2.0] {
                    path.move(to: CGPoint(x: rect.minX + rect.width * third / 3, y: rect.minY))
                    path.addLine(to: CGPoint(x: rect.minX + rect.width * third / 3, y: rect.maxY))
                    path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * third / 3))
                    path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * third / 3))
                }
            }
            .stroke(Color.white.opacity(0.35), lineWidth: 1)
            Rectangle().fill(Color.white.opacity(0.001))
                .overlay { Rectangle().strokeBorder(StudioTheme.accent, lineWidth: 2) }
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
                .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        let from = begin()
                        area = from.moved(x: Double(drag.translation.width / size.width), y: Double(drag.translation.height / size.height))
                    }
                    .onEnded { _ in start = nil })
            ForEach(CropArea.Corner.allCases, id: \.self) { corner in handle(corner, rect, size) }
        }
    }

    private func handle(_ corner: CropArea.Corner, _ rect: CGRect, _ size: CGSize) -> some View {
        let x = corner == .topLeading || corner == .bottomLeading ? rect.minX : rect.maxX
        let y = corner == .topLeading || corner == .topTrailing ? rect.minY : rect.maxY
        return Rectangle().fill(StudioTheme.accent).frame(width: 14, height: 14)
            .frame(width: 48, height: 48).contentShape(Rectangle())
            .position(x: x, y: y)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    let from = begin()
                    area = from.resized(corner, x: Double(drag.translation.width / size.width), y: Double(drag.translation.height / size.height), ratio: ratio, source: source)
                }
                .onEnded { _ in start = nil })
            .accessibilityHidden(true)
    }

    private func begin() -> CropArea {
        if let start { return start }
        start = area
        return area
    }
}

import SwiftUI

/// Areas that Instagram, Shorts or TikTok cover with their own buttons and descriptions.
struct SafeZoneOverlay: View {
    let aspect: AspectPreset

    var body: some View {
        GeometryReader { proxy in
            let insets = aspect.safeInsets
            let size = proxy.size
            let safe = CGRect(x: size.width * insets.leading, y: size.height * insets.top,
                              width: size.width * (1 - insets.leading - insets.trailing), height: size.height * (1 - insets.top - insets.bottom))
            ZStack(alignment: .topLeading) {
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: size))
                    path.addRoundedRect(in: safe, cornerSize: CGSize(width: 6, height: 6))
                }
                .fill(Color.black.opacity(0.42), style: FillStyle(eoFill: true))
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(StudioTheme.cream.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .frame(width: safe.width, height: safe.height)
                    .offset(x: safe.minX, y: safe.minY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

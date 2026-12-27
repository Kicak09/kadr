import SwiftUI

/// All animations side by side, in motion and with the font and colours that are set now.
struct CaptionStylePicker: View {
    let style: CaptionStyle
    @Binding var selection: CaptionAnimationStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CaptionSample(style: style, width: 250, height: 84)
                .frame(maxWidth: .infinity)
                .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            Text(L.Captions.style).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 6) {
                        ForEach(CaptionAnimationStyle.allCases) { animation in card(animation).id(animation) }
                    }
                }
                .frame(height: 92)
                .onAppear { reader.scrollTo(selection, anchor: .center) }
            }
        }
    }

    private func card(_ animation: CaptionAnimationStyle) -> some View {
        let isSelected = animation == selection
        var sample = style
        sample.animation = animation
        return Button { selection = animation } label: {
            VStack(spacing: 4) {
                CaptionSample(style: sample, width: 132, height: 60)
                Text(L.Captions.styleName(animation)).font(StudioTheme.ui(11)).foregroundStyle(isSelected ? StudioTheme.text : StudioTheme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.9)
            }
            .padding(4)
            .frame(width: 140)
            .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            .overlay(RoundedRectangle(cornerRadius: StudioTheme.radius).strokeBorder(isSelected ? StudioTheme.accent : StudioTheme.hairline, lineWidth: isSelected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.Captions.styleName(animation))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A short phrase drawn by the renderer of the film, over and over.
struct CaptionSample: View {
    let style: CaptionStyle
    let width: Int
    let height: Int
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private static let length = 2.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: reducesMotion)) { context in
            // Without motion: a moment in which everything has arrived.
            let time = reducesMotion ? 1.1 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.length)
            Canvas { canvas, size in
                if let image = picture(at: time) { canvas.draw(Image(decorative: image, scale: 1), in: CGRect(origin: .zero, size: size)) }
            }
        }
        .frame(width: CGFloat(width), height: CGFloat(height))
        .accessibilityHidden(true)
    }

    private func picture(at time: Double) -> CGImage? {
        var style = style
        (style.size, style.verticalPosition, style.wrapWidth) = (0.30, 0.5, 1)
        let words = L.Captions.sample.split(separator: " ").enumerated().map { index, text in
            CaptionWord(id: Self.ids[index % Self.ids.count], text: String(text), start: 0.1 + Double(index) * 0.55, end: 0.6 + Double(index) * 0.55, isEmphasized: index == 1)
        }
        let cue = CaptionCue(id: Self.ids[0], words: words, start: 0, end: Self.length - 0.2)
        guard let bitmap = CaptionRenderer.measuring.render(cue: cue, style: style, time: time, canvasWidth: width * 2, canvasHeight: height * 2, aspect: .cinema, motion: MotionSettings()),
              let provider = CGDataProvider(data: bitmap.data as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let band = CGImage(width: bitmap.width, height: bitmap.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bitmap.bytesPerRow, space: space,
                                 bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                                 provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent),
              let context = CGContext(data: nil, width: width * 2, height: height * 2, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.draw(band, in: CGRect(x: bitmap.x, y: height * 2 - bitmap.y - bitmap.height, width: bitmap.width, height: bitmap.height))
        return context.makeImage()
    }

    private static let ids = (0..<4).map { _ in UUID() }
}

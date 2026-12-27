import SwiftUI

/// Words of the tiles in the library. The renderer of the film draws them, so a tile shows exactly what will stand in the picture.
/// They are drawn away from the main thread, one after the other, and kept for the next time their tile comes into sight.
actor TilePictures {
    static let shared = TilePictures()

    private enum Key: Equatable {
        case title(AssetPack.Title, AspectPreset)
        case words(CardWords, Double, AspectPreset)
    }

    /// The ones used last stand at the end. No words = nothing can be drawn.
    private var known: [(key: Key, fonts: Int, words: Words?)] = []
    private let renderer = CaptionRenderer()

    struct Words: @unchecked Sendable {
        var image: CGImage
        /// Place in the drawing, 0...1; it may reach a little beyond
        var box: CGRect
    }

    /// A title in its resting moment, cut out closely
    func title(_ title: AssetPack.Title, _ aspect: AspectPreset) -> Words? {
        kept(.title(title, aspect)) {
            let clip = TitleClip(text: title.text, start: 0, duration: 6, style: title.style)
            return cut(clip, aspect)
        }
    }

    /// Tiles that were scrolled past before their turn are not drawn.
    private func kept(_ key: Key, _ draw: () -> Words?) -> Words? {
        // Another font may have come with a pack.
        let fonts = FontLibraryManager.shared.revision
        if let index = known.lastIndex(where: { $0.fonts == fonts && $0.key == key }) {
            known.append(known.remove(at: index))
            return known[known.count - 1].words
        }
        guard !Task.isCancelled else { return nil }
        let words = draw()
        known.append((key, fonts, words))
        if known.count > 120 { known.removeFirst() }
        return words
    }

    func purge() { known.removeAll() }

    /// The sample on a card, as large and as broken into lines as in the film
    /// - Parameter ratio: width of the shown drawing divided by its height
    func words(_ words: CardWords, ratio: Double, _ aspect: AspectPreset) -> Words? {
        kept(.words(words, ratio, aspect)) { written(words, ratio: ratio, aspect) }
    }

    private func written(_ words: CardWords, ratio: Double, _ aspect: AspectPreset) -> Words? {
        guard ratio > 0 else { return nil }
        let item = MediaItem(kind: .image, fileName: "", title: "", width: 1000 * ratio, height: 1000)
        var (text, card) = (words.text, words.card)
        if let crop = card.crop {
            // Only the shown part counts.
            let area = text.area
            text.area = CropArea(x: (area.x - crop.x) / crop.width, y: (area.y - crop.y) / crop.height, width: area.width / crop.width, height: area.height / crop.height)
            card.crop = nil
        }
        (card.mediaID, card.isMirrored) = (item.id, nil)
        var film = ProjectDocument(name: "")
        film.aspect = aspect
        film.media[item.id] = item
        film.overlays = [card]
        film.titles = [text.title(on: card)]
        AppState.settleWords(in: &film, by: renderer)
        guard let title = film.titles.first, let words = cut(title, aspect) else { return nil }
        let box = words.box
        let place = AppState.restingBox(card, item, aspect)
        guard place.width > 0, place.height > 0 else { return nil }
        // Inside of the drawing the words stand where its room is.
        let room = CGRect(x: text.area.x, y: text.area.y, width: text.area.width, height: text.area.height)
        let size = CGSize(width: box.width / place.width, height: box.height / place.height)
        let edge = 0.45 * title.style.size * Double(min(aspect.canvasWidth, aspect.canvasHeight)) / Double(aspect.canvasWidth) / place.width
        let x: CGFloat = switch title.style.side {
        case .leading: room.minX - edge
        case .trailing: room.maxX + edge - size.width
        case nil: room.midX - size.width / 2
        }
        return Words(image: words.image, box: CGRect(x: x, y: room.midY - size.height / 2, width: size.width, height: size.height))
    }

    /// - Returns: the words with their shadow, and their box in parts of the canvas
    private func cut(_ title: TitleClip, _ aspect: AspectPreset) -> Words? {
        // Enough for a sharp tile
        let part = 640 / Double(max(aspect.canvasWidth, aspect.canvasHeight))
        let (width, height) = (Int(Double(aspect.canvasWidth) * part), Int(Double(aspect.canvasHeight) * part))
        var style = title.style
        style.leader = nil
        let cue = title.cue
        guard let words = renderer.bounds(cue: cue, style: style, canvasWidth: width, canvasHeight: height, aspect: aspect),
              let bitmap = renderer.render(cue: cue, style: style, time: title.start + title.duration * 0.8, canvasWidth: width, canvasHeight: height, aspect: aspect, motion: MotionSettings()),
              let data = CGDataProvider(data: bitmap.data as CFData),
              let whole = CGImage(width: bitmap.width, height: bitmap.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bitmap.bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        let edge = CGFloat(style.size) * CGFloat(min(width, height)) * 0.45
        let region = CGRect(x: bitmap.x, y: bitmap.y, width: bitmap.width, height: bitmap.height)
        let box = words.insetBy(dx: -edge, dy: -edge).intersection(region).integral.intersection(region)
        guard !box.isNull, box.width >= 1, box.height >= 1, let image = whole.cropping(to: box.offsetBy(dx: -CGFloat(bitmap.x), dy: -CGFloat(bitmap.y))) else { return nil }
        return Words(image: image, box: CGRect(x: box.minX / CGFloat(width), y: box.minY / CGFloat(height), width: box.width / CGFloat(width), height: box.height / CGFloat(height)))
    }
}

/// Words and the drawing on which they stand
struct CardWords: Equatable, Sendable {
    var text: PlateText
    var card: OverlayClip

    init?(_ text: PlateText?, _ card: OverlayClip) {
        guard let text else { return nil }
        (self.text, self.card) = (text, card)
        // The same card made again is the same picture.
        self.card.id = FilmEffect.mediaID
    }
}

struct TitlePicture: View {
    let title: AssetPack.Title
    @Environment(AppState.self) private var state
    @State private var picture: CGImage?

    private struct Key: Equatable {
        var title: AssetPack.Title
        var aspect: AspectPreset
    }

    var body: some View {
        ZStack {
            if let picture { Image(decorative: picture, scale: 1).resizable().aspectRatio(contentMode: .fit).rotationEffect(.degrees(title.rotation ?? 0)) }
        }
        .padding(4)
        .task(id: Key(title: title, aspect: state.filmAspect)) {
            let drawn = await TilePictures.shared.title(title, state.filmAspect)
            if !Task.isCancelled { picture = drawn?.image }
        }
    }
}

/// What the letters of a card look like
struct PlateWords: View {
    let words: CardWords
    /// Width of the drawing divided by its height
    let ratio: Double
    @Environment(AppState.self) private var state
    @State private var picture: TilePictures.Words?

    private struct Key: Equatable {
        var words: CardWords
        var aspect: AspectPreset
    }

    var body: some View {
        GeometryReader { place in
            if let picture {
                Image(decorative: picture.image, scale: 1).resizable()
                    .frame(width: place.size.width * picture.box.width, height: place.size.height * picture.box.height)
                    .position(x: place.size.width * picture.box.midX, y: place.size.height * picture.box.midY)
            }
        }
        .allowsHitTesting(false)
        .task(id: Key(words: words, aspect: state.filmAspect)) {
            let drawn = await TilePictures.shared.words(words, ratio: ratio, state.filmAspect)
            if !Task.isCancelled { picture = drawn }
        }
    }
}

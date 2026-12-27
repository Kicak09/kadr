import SwiftUI

/// The only views that follow the playhead. What they contain is made anew at every step of the film, so it has to be little.
struct AtPlayhead<Content: View>: View {
    /// Another moment, while something is held; `nil` = the playhead
    var still: Double?
    @ViewBuilder let content: (Double) -> Content
    @Environment(AppState.self) private var state

    var body: some View { content(still ?? state.preview.currentTime) }
}

/// The whole film in one thin strip. A finger on it goes to any place at once, however long the film is.
struct FilmStrip: View {
    /// Under the words it is the only way through the film, so it is taller and has a handle.
    var isLarge = false
    static let low: CGFloat = 26
    @Environment(AppState.self) private var state

    var body: some View {
        let content = state.timelineContent
        let length = max(content.edl.duration, 0.1)
        GeometryReader { proxy in
            let scale = proxy.size.width / length
            ZStack(alignment: .topLeading) {
                FilmStripPicture(content: content).equatable()
                AtPlayhead { time in mark(time, scale, proxy.size) }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                if state.preview.isPlaying { state.preview.pause() }
                state.preview.scrub(to: min(max(0, value.location.x / max(scale, 0.0001)), content.edl.duration), tolerance: 0.25)
            }.onEnded { _ in
                state.preview.seek(to: state.preview.currentTime)
                state.followText()
            })
        }
        .frame(height: isLarge ? 44 : Self.low)
        .background(StudioTheme.bar)
        .overlay(alignment: isLarge ? .bottom : .top) { StudioTheme.separator.frame(height: 1) }
    }

    /// The playhead, and the part of the film the timeline shows
    @ViewBuilder private func mark(_ time: Double, _ scale: CGFloat, _ size: CGSize) -> some View {
        let place = min(time * scale, size.width - 2)
        ZStack(alignment: .topLeading) {
            Color.clear
            if isLarge {
                RoundedRectangle(cornerRadius: 3).fill(StudioTheme.playhead).frame(width: 14, height: size.height - 20).offset(x: min(max(0, place - 6), size.width - 14), y: 10)
            } else {
                let window = 500 / state.pointsPerSecond
                let (left, right) = (max(0, (time - window) * scale), min(size.width, (time + window) * scale))
                Rectangle().strokeBorder(StudioTheme.text.opacity(0.35), lineWidth: 1).frame(width: max(2, right - left), height: size.height - 2).offset(x: left, y: 1)
            }
            StudioTheme.playhead.frame(width: 2, height: size.height).offset(x: place)
        }
        .accessibilityElement()
        .accessibilityLabel(L.Timeline.overview)
        .accessibilityValue(TimeFormat.short(time))
        .accessibilityAdjustableAction { state.preview.seek(to: time + ($0 == .increment ? 10 : -10)) }
    }
}

/// Shots, inserts and marked places; drawn again only when the film changes
private struct FilmStripPicture: View, Equatable {
    let content: TimelineContent

    nonisolated static func == (left: Self, right: Self) -> Bool { left.content.revision == right.content.revision }

    var body: some View {
        let document = content.document
        let markers = document.markers.filter { $0.isBeat != true }.map(\.time) + document.titles.filter { $0.isChapter == true }.map(\.start)
        Canvas { context, size in
            let scale = size.width / max(content.edl.duration, 0.1)
            for (index, segment) in content.edl.segments.enumerated() {
                let rect = CGRect(x: segment.start * scale, y: 7, width: max(1, (segment.end - segment.start) * scale - 0.5), height: size.height - 10)
                context.fill(Path(rect), with: .color(index.isMultiple(of: 2) ? StudioTheme.raised : StudioTheme.secondary.opacity(0.35)))
            }
            for clip in document.overlays { context.fill(Path(CGRect(x: clip.start * scale, y: 3, width: max(2, clip.duration * scale), height: 3)), with: .color(StudioTheme.secondary)) }
            for marker in markers { context.fill(Path(CGRect(x: marker * scale, y: 3, width: 2, height: size.height - 6)), with: .color(StudioTheme.text)) }
        }
        .accessibilityHidden(true)
    }
}

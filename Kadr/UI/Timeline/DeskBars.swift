import PhotosUI
import SwiftUI

/// What can be done with everything that was chosen
struct PickBar: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let isEmpty = state.picked.isEmpty
        HStack(spacing: 6) {
            Text(isEmpty ? L.Desk.tapToPick : L.Desk.picked(state.picked.count)).font(StudioTheme.ui(13, weight: .medium)).foregroundStyle(StudioTheme.text).lineLimit(1)
            Spacer(minLength: 4)
            Group {
                Button { state.pickFromHere() } label: { Text(L.Desk.fromHere).lineLimit(1) }
                Group {
                    Button { state.movePickedHere() } label: { Text(L.Again.moveHere).lineLimit(1) }
                    Button { state.copyPicked() } label: { Text(L.Again.copy).lineLimit(1) }
                    if state.canPasteLook { Button { state.givePickedLook() } label: { Text(L.Again.pasteLook).lineLimit(1) } }
                    Button { state.deletePicked() } label: { Image(systemName: "trash") }.accessibilityLabel(L.Common.delete)
                }
                .disabled(isEmpty)
            }
            .buttonStyle(.studio)
            Button(L.Common.done) { state.endPicking() }.buttonStyle(.studioPrimary)
        }
        .minimumScaleFactor(0.9)
        .padding(.horizontal, 10).frame(height: 46).background(StudioTheme.panel)
    }
}

/// Appears when the shot under the playhead was filmed by more than one camera. Works while the film runs.
struct CameraBar: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let cameras = state.camerasHere
        if !cameras.isEmpty {
            let shown = state.document.cameraShown(at: state.preview.currentTime)
            HStack(spacing: 6) {
                Image(systemName: "video").foregroundStyle(StudioTheme.secondary).accessibilityHidden(true)
                button(L.Cameras.number(1), nil, shown)
                ForEach(Array(cameras.enumerated()), id: \.element.id) { index, item in button(L.Cameras.number(index + 2), item.id, shown) }
                Text(L.Cameras.hint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(height: 44).background(StudioTheme.panel)
        }
    }

    @ViewBuilder private func button(_ name: String, _ id: UUID?, _ shown: UUID?) -> some View {
        if shown == id {
            Button(name) {}.buttonStyle(.studioPrimary).accessibilityAddTraits(.isSelected)
        } else {
            Button(name) { state.showCamera(id) }.buttonStyle(.studio)
        }
    }
}

/// Names of the tracks. A tap opens what can be done with the whole track.
struct TimelineHeaders: View {
    let layout: TimelineLayout
    @Environment(AppState.self) private var state

    var body: some View {
        ZStack(alignment: .topLeading) {
            StudioTheme.panel.frame(width: layout.headerWidth, height: layout.size.height)
            ForEach(layout.rows, id: \.lane) { row in
                let lane = row.lane
                let isOff = state.document.isOff(lane.code)
                let isLocked = state.document.isLocked(lane.code)
                Menu { actions(lane, isOff, isLocked) } label: {
                    HStack(spacing: 5) {
                        // A track that is off is also darkened, so the lock goes first.
                        let sign = isLocked ? "lock.fill" : isOff ? (lane.isSound ? "speaker.slash.fill" : "eye.slash.fill") : lane.symbol
                        Image(systemName: sign).font(StudioTheme.ui(10)).frame(width: 14).foregroundStyle(isOff || isLocked ? StudioTheme.accent : StudioTheme.secondary)
                        Text(lane.title).font(StudioTheme.ui(11)).foregroundStyle(isOff ? StudioTheme.secondary : StudioTheme.text).lineLimit(1).minimumScaleFactor(0.9)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 6).padding(.trailing, 4)
                    .frame(width: layout.headerWidth, height: row.height)
                    .background(StudioTheme.bar)
                }
                .menuStyle(.button).buttonStyle(.plain)
                .accessibilityLabel(L.Desk.track(lane.title))
                .accessibilityValue([isOff ? L.Desk.off : nil, isLocked ? L.Desk.locked : nil].compactMap { $0 }.joined(separator: ", "))
                .offset(y: row.y)
            }
            // Rows that were pushed up go below it, and cannot be touched there.
            StudioTheme.bar.frame(width: layout.headerWidth, height: TimelineLayout.rulerHeight).contentShape(Rectangle()).onTapGesture {}
        }
        .overlay(alignment: .trailing) { StudioTheme.separator.frame(width: 1) }
        .frame(width: layout.headerWidth)
    }

    @ViewBuilder private func actions(_ lane: TimelineLane, _ isOff: Bool, _ isLocked: Bool) -> some View {
        if lane != .video {
            Button(lane.isSound ? (isOff ? L.Desk.unmute : L.Desk.mute) : (isOff ? L.Desk.show : L.Desk.hide), systemImage: lane.isSound ? (isOff ? "speaker.wave.2" : "speaker.slash") : (isOff ? "eye" : "eye.slash")) { state.toggleLane(lane) }
        }
        if lane.isSound { Button(L.Desk.solo, systemImage: "headphones") { state.listenOnly(to: lane) } }
        if lane != .captions, lane != .voice { Button(isLocked ? L.Desk.unlock : L.Desk.lock, systemImage: isLocked ? "lock.open" : "lock") { state.toggleLock(lane) } }
    }
}

extension TimelineLane {
    var isSound: Bool {
        switch self {
        case .voice, .narration, .music, .ambient, .sfx: true
        case .titles, .captions, .effects, .overlays, .video: false
        }
    }
}

/// Text to read while the commentary is recorded, in large letters over the picture
struct PrompterView: View {
    let script: String
    /// Seconds since the recording began
    let time: Double
    @AppStorage("prompter.pace") private var pace = 130.0

    var body: some View {
        let lines = Prompter.lines(script)
        let current = Prompter.line(at: time, of: lines, wordsPerMinute: pace)
        VStack(spacing: 10) {
            VStack(spacing: 8) {
                ForEach(Array(lines.enumerated().dropFirst(max(0, current - 1)).prefix(4)), id: \.offset) { index, line in
                    Text(line).font(StudioTheme.ui(index == current ? 26 : 20, weight: index == current ? .semibold : .regular))
                        .foregroundStyle(index == current ? StudioTheme.text : StudioTheme.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                Button { pace = max(70, pace - 10) } label: { Image(systemName: "tortoise") }.accessibilityLabel(L.Prompter.slower)
                Text(L.Prompter.pace(Int(pace))).font(StudioTheme.number(13)).foregroundStyle(StudioTheme.secondary)
                Button { pace = min(220, pace + 10) } label: { Image(systemName: "hare") }.accessibilityLabel(L.Prompter.faster)
            }
            .buttonStyle(.studio)
        }
        .padding(16).frame(maxWidth: 640)
        .background(StudioTheme.background.opacity(0.88), in: RoundedRectangle(cornerRadius: StudioTheme.radius))
    }
}

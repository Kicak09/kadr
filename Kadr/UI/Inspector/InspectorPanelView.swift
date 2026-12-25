import SwiftUI

struct InspectorPanelView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(InspectorTab.allCases) { tab in tabButton(tab) }
            }
            .padding(.horizontal, 6)
            .frame(height: 56)
            .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
            ScrollView {
                VStack(spacing: 0) {
                    if state.selection != nil { SelectionInspector() }
                    switch state.inspectorTab {
                    case .presets: PresetsTabView()
                    case .color: ColorFilmTabView()
                    case .captions: CaptionsTabView()
                    case .motion: MotionTabView()
                    case .audio: AudioTabView()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(StudioTheme.panel)
    }

    private func tabButton(_ tab: InspectorTab) -> some View {
        let isActive = state.inspectorTab == tab
        return Button { state.inspectorTab = tab } label: {
            VStack(spacing: 3) {
                Image(systemName: Self.symbol(tab)).font(.body)
                Text(Self.title(tab)).font(.caption2).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(isActive ? StudioTheme.accent : StudioTheme.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private static func symbol(_ tab: InspectorTab) -> String {
        switch tab {
        case .presets: "square.stack"
        case .color: "camera.filters"
        case .captions: "captions.bubble"
        case .motion: "point.topleft.down.to.point.bottomright.curvepath"
        case .audio: "waveform"
        }
    }

    private static func title(_ tab: InspectorTab) -> String {
        switch tab {
        case .presets: L.Presets.title
        case .color: L.Color.title
        case .captions: L.Captions.title
        case .motion: L.Motion.title
        case .audio: L.Audio.title
        }
    }
}

/// Settings of the element selected on the timeline.
private struct SelectionInspector: View {
    @Environment(AppState.self) private var state

    var body: some View {
        switch state.selection {
        case .clip(let id):
            if let index = state.document.clips.firstIndex(where: { $0.id == id }) { clip(state.document.clips[index], index) }
        case .overlay(let id):
            if let overlay = state.document.overlays.first(where: { $0.id == id }) { self.overlay(overlay) }
        case .title(let id):
            if let title = state.document.titles.first(where: { $0.id == id }) { self.title(title) }
        case .audio(let id):
            if let audio = state.document.audioClips.first(where: { $0.id == id }) { self.audio(audio) }
        case nil: EmptyView()
        }
    }

    // Bindings by identifier: an element can disappear while a control is still on screen.
    private func bind<Element: Identifiable, Value>(_ list: WritableKeyPath<ProjectDocument, [Element]>, _ element: Element, _ path: WritableKeyPath<Element, Value>) -> Binding<Value> where Element.ID == UUID {
        Binding(
            get: { (state.document[keyPath: list].first { $0.id == element.id } ?? element)[keyPath: path] },
            set: { value in state.edit("\(element.id)-\(String(describing: path))") { $0[keyPath: list].update(element.id) { $0[keyPath: path] = value } } })
    }

    private func clip(_ clip: VideoClip, _ index: Int) -> some View {
        InspectorSection(title: state.document.media[clip.mediaID]?.title ?? L.Timeline.video) {
            HStack {
                Button { state.moveClip(clip.id, by: -1) } label: { Label(L.Timeline.moveLeft, systemImage: "arrow.left") }.disabled(index == 0)
                Button { state.moveClip(clip.id, by: 1) } label: { Label(L.Timeline.moveRight, systemImage: "arrow.right") }.disabled(index == state.document.clips.count - 1)
            }
            .buttonStyle(.studio)
            if index > 0 {
                MenuRow(title: L.Timeline.transition, selection: bind(\.clips, clip, \.transition.kind), options: TransitionKind.allCases, label: L.Motion.transition)
                if clip.transition.kind != .cut {
                    ParameterSlider(title: L.Timeline.transitionLength, value: bind(\.clips, clip, \.transition.duration), range: 0.15...1.5, neutral: 0.5, format: ParameterSlider.seconds)
                }
                ParameterSlider(title: L.Timeline.audioOffset, value: bind(\.clips, clip, \.audioOffset), range: -1.5...1.5, neutral: 0) { String(format: "%+.2f s", $0) }
                Text(L.Timeline.audioOffsetHint).font(.caption).foregroundStyle(StudioTheme.secondary)
            }
            ParameterSlider(title: L.Common.volume, value: bind(\.clips, clip, \.volume), range: 0...2, neutral: 1, format: ParameterSlider.percent)
            ToggleRow(title: L.Timeline.fit, isOn: bind(\.clips, clip, \.fitsWholeFrame))
        }
    }

    private func overlay(_ overlay: OverlayClip) -> some View {
        InspectorSection(title: state.document.media[overlay.mediaID]?.title ?? L.Timeline.overlays, hint: L.Timeline.overlaysHint) {
            MenuRow(title: L.Timeline.layout, selection: bind(\.overlays, overlay, \.layout), options: OverlayLayout.allCases, label: L.Timeline.layoutName)
            if overlay.layout != .fullscreen, !overlay.layout.isSplit {
                ParameterSlider(title: L.Timeline.size, value: bind(\.overlays, overlay, \.frame.scale), range: 0.4...1, neutral: 0.82, format: ParameterSlider.percent)
                ParameterSlider(title: L.Timeline.corners, value: bind(\.overlays, overlay, \.frame.cornerRadius), range: 0...0.15, neutral: 0.05) { String(format: "%.0f", $0 * 100) }
                ParameterSlider(title: L.Timeline.shadow, value: bind(\.overlays, overlay, \.frame.shadow), range: 0...1, neutral: 0.45, format: ParameterSlider.percent)
                ToggleRow(title: L.Timeline.border, isOn: bind(\.overlays, overlay, \.frame.hasBorder))
            }
            ToggleRow(title: L.Timeline.springIn, isOn: bind(\.overlays, overlay, \.frame.springIn))
            ToggleRow(title: L.Timeline.appliesLook, isOn: bind(\.overlays, overlay, \.frame.appliesLook))
            if state.document.media[overlay.mediaID]?.hasAudio == true {
                ParameterSlider(title: L.Common.volume, value: bind(\.overlays, overlay, \.volume), range: 0...1, neutral: 0, format: ParameterSlider.percent)
            }
        }
    }

    private func title(_ title: TitleClip) -> some View {
        InspectorSection(title: L.Timeline.addTitle) {
            TextField(L.Timeline.titleText, text: bind(\.titles, title, \.text), axis: .vertical)
                .padding(10).background(StudioTheme.raised, in: RoundedRectangle(cornerRadius: 8))
            ToggleRow(title: L.Timeline.titleBehind, isOn: Binding(
                get: { title.style.animation == .behindSpeakerChapter },
                set: { isBehind in state.edit { $0.titles.update(title.id) { $0.style.animation = isBehind ? .behindSpeakerChapter : .fadeLift } } }))
            ParameterSlider(title: L.Timeline.duration, value: bind(\.titles, title, \.duration), range: 0.5...12, format: ParameterSlider.seconds)
        }
    }

    private func audio(_ audio: AudioClip) -> some View {
        InspectorSection(title: audio.asset.title) {
            ParameterSlider(title: L.Common.volume, value: manual(audio, \.volume), range: 0...1.5, neutral: 0.5, format: ParameterSlider.percent)
            ParameterSlider(title: L.Timeline.fadeIn, value: manual(audio, \.fadeIn), range: 0...6, neutral: 0, format: ParameterSlider.seconds)
            ParameterSlider(title: L.Timeline.fadeOut, value: manual(audio, \.fadeOut), range: 0...6, neutral: 0, format: ParameterSlider.seconds)
            if audio.lane != .sfx { ToggleRow(title: L.Timeline.loop, isOn: manual(audio, \.loops)) }
        }
    }

    /// A sound the user has touched is no longer replaced by recipes.
    private func manual<Value>(_ audio: AudioClip, _ path: WritableKeyPath<AudioClip, Value>) -> Binding<Value> {
        let direct = bind(\.audioClips, audio, path)
        return Binding(get: { direct.wrappedValue }, set: { value in
            state.edit("\(audio.id)-\(String(describing: path))") { $0.audioClips.update(audio.id) { $0[keyPath: path] = value; $0.isAutomatic = false } }
        })
    }
}

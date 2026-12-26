import PhotosUI
import SwiftUI

struct InspectorPanelView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        VStack(spacing: 0) {
            PanelTabs(selection: $state.inspectorTab, options: InspectorTab.allCases, label: Self.title)
            ScrollView {
                VStack(spacing: 0) {
                    if state.selection != nil {
                        SelectionInspector()
                        if state.selection != .captions {
                            Button { state.duplicateSelection() } label: { Label(L.Transform.duplicate, systemImage: "plus.square.on.square").frame(maxWidth: .infinity) }
                                .buttonStyle(.studio).padding(.horizontal, 10).padding(.vertical, 6)
                        }
                        TransformSection()
                    }
                    switch state.inspectorTab {
                    case .color: ColorFilmTabView()
                    case .captions: CaptionsTabView()
                    case .motion: MotionTabView()
                    case .audio: AudioTabView()
                    }
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(StudioTheme.panel)
    }

    private static func title(_ tab: InspectorTab) -> String {
        switch tab {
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
            if let index = state.document.clips.firstIndex(where: { $0.id == id }) {
                clip(state.document.clips[index], index)
                ShotColorSection(clip: state.document.clips[index])
                SpeedSection(clip: state.document.clips[index])
                StabilizationSection(clip: state.document.clips[index], strength: bind(\.clips, state.document.clips[index], \.stabilization.strength))
                CutoutSection(cutout: bind(\.clips, state.document.clips[index], \.cutout), backdrop: bind(\.clips, state.document.clips[index], \.backdrop), mediaID: state.document.clips[index].mediaID)
            }
        case .overlay(let id):
            if let overlay = state.document.overlays.first(where: { $0.id == id }) {
                self.overlay(overlay)
                if overlay.isInsert { InsertColorSection(clip: overlay) }
                CutoutSection(cutout: bind(\.overlays, overlay, \.cutout), mediaID: overlay.mediaID)
            }
        case .title(let id):
            if let title = state.document.titles.first(where: { $0.id == id }) { self.title(title) }
        case .audio(let id):
            if let audio = state.document.audioClips.first(where: { $0.id == id }) { self.audio(audio) }
        case .captions, nil: EmptyView()
        }
    }

    // Bindings by identifier: an element can disappear while a control is still on screen.
    private func bind<Element: Identifiable, Value>(_ list: WritableKeyPath<ProjectDocument, [Element]>, _ element: Element, _ path: WritableKeyPath<Element, Value>) -> Binding<Value> where Element.ID == UUID {
        Binding(
            get: { (state.document[keyPath: list].first { $0.id == element.id } ?? element)[keyPath: path] },
            set: { value in state.edit("\(element.id)-\(String(describing: path))") { $0[keyPath: list].update(element.id) { $0[keyPath: path] = value } } })
    }

    /// Transitions overlap the shots, so everything behind them moves.
    private func timed<Value>(_ clip: VideoClip, _ path: WritableKeyPath<VideoClip, Value>) -> Binding<Value> {
        Binding(get: { (state.document.clips.first { $0.id == clip.id } ?? clip)[keyPath: path] },
                set: { value in state.edit("\(clip.id)-\(String(describing: path))") { $0.editTimeline { $0.clips.update(clip.id) { $0[keyPath: path] = value } } } })
    }

    private func clip(_ clip: VideoClip, _ index: Int) -> some View {
        InspectorSection(title: state.document.media[clip.mediaID]?.title ?? L.Timeline.video) {
            HStack {
                Button { state.moveClip(clip.id, by: -1) } label: { Label(L.Timeline.moveLeft, systemImage: "arrow.left") }.disabled(index == 0)
                if state.document.clips.count > 3 {
                    Menu {
                        ForEach(state.document.clips.indices, id: \.self) { place in Button(L.Timeline.placeNumber(place + 1)) { state.moveClip(clip.id, to: place) }.disabled(place == index) }
                    } label: { Text("\(index + 1)/\(state.document.clips.count)").font(StudioTheme.number(12)) }
                        .menuStyle(.button).accessibilityLabel(L.Timeline.place)
                }
                Button { state.moveClip(clip.id, by: 1) } label: { Label(L.Timeline.moveRight, systemImage: "arrow.right") }.disabled(index == state.document.clips.count - 1)
            }
            .buttonStyle(.studio)
            if state.document.clips.count > 1 { Text(L.Timeline.dragHint).font(.caption).foregroundStyle(StudioTheme.secondary) }
            Button { state.beginCrop() } label: { Label(L.Crop.title, systemImage: "crop").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            ShotSource(clip: clip)
            if index > 0 {
                MenuRow(title: L.Timeline.transition, selection: timed(clip, \.transition.kind), options: TransitionKind.allCases, label: L.Motion.transition)
                if clip.transition.kind != .cut {
                    ParameterSlider(title: L.Timeline.transitionLength, value: timed(clip, \.transition.duration), range: 0.15...1.5, neutral: 0.5, format: ParameterSlider.seconds)
                }
                ParameterSlider(title: L.Timeline.audioOffset, value: bind(\.clips, clip, \.audioOffset), range: -1.5...1.5, neutral: 0) { String(format: "%+.2f s", $0) }
                Text(L.Timeline.audioOffsetHint).font(.caption).foregroundStyle(StudioTheme.secondary)
            }
            ParameterSlider(title: L.Common.volume, value: bind(\.clips, clip, \.volume), range: 0...2, neutral: 1, format: ParameterSlider.percent)
            SoundKindRow(mediaID: clip.mediaID)
            ToggleRow(title: L.Timeline.fit, isOn: bind(\.clips, clip, \.fitsWholeFrame))
        }
    }

    @ViewBuilder private func overlay(_ overlay: OverlayClip) -> some View {
        if state.document.media[overlay.mediaID]?.kind == .image { ElementColorSection(clip: overlay) }
        if !overlay.layout.isSplit { ElementAnimationSection(clip: overlay) }
        InspectorSection(title: state.document.media[overlay.mediaID]?.title ?? L.Timeline.overlays, hint: L.Timeline.overlaysHint) {
            Button { state.beginCrop() } label: { Label(L.Crop.title, systemImage: "crop").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            if overlay.isInsert { InsertSource(clip: overlay) }
            MenuRow(title: L.Timeline.layout, selection: bind(\.overlays, overlay, \.layout), options: OverlayLayout.allCases, label: L.Timeline.layoutName)
            if state.document.overlays.filter({ $0.isInsert }).count > 1, overlay.isInsert {
                Button(L.Timeline.layoutForAll) { state.edit { $0.useLayout(of: overlay.id) } }.buttonStyle(.studio)
            }
            if overlay.layout != .fullscreen, !overlay.layout.isSplit {
                ParameterSlider(title: L.Timeline.size, value: bind(\.overlays, overlay, \.frame.scale), range: 0.05...1, neutral: 0.82, format: ParameterSlider.percent)
                ParameterSlider(title: L.Timeline.corners, value: bind(\.overlays, overlay, \.frame.cornerRadius), range: 0...0.15, neutral: 0.05) { String(format: "%.0f", $0 * 100) }
                ParameterSlider(title: L.Timeline.shadow, value: bind(\.overlays, overlay, \.frame.shadow), range: 0...1, neutral: 0.45, format: ParameterSlider.percent)
                ToggleRow(title: L.Timeline.border, isOn: bind(\.overlays, overlay, \.frame.hasBorder))
            }
            ToggleRow(title: L.Timeline.lightOnly, isOn: Binding(get: { overlay.blend == .screen }, set: { isOn in state.edit { $0.overlays.update(overlay.id) { $0.blend = isOn ? .screen : nil } } }))
            ToggleRow(title: L.Timeline.appliesLook, isOn: bind(\.overlays, overlay, \.frame.appliesLook))
            if state.document.media[overlay.mediaID]?.kind == .video {
                SpeedSlider(rate: Binding(get: { overlay.speed.rate }, set: { state.setOverlaySpeed($0, of: overlay.id) }))
            }
            if state.document.media[overlay.mediaID]?.hasAudio == true {
                ParameterSlider(title: L.Common.volume, value: bind(\.overlays, overlay, \.volume), range: 0...1, neutral: 0, format: ParameterSlider.percent)
                if overlay.volume > 0 { SoundKindRow(mediaID: overlay.mediaID) }
            }
        }
    }

    private func title(_ title: TitleClip) -> some View {
        InspectorSection(title: L.Timeline.addTitle) {
            TextField(L.Timeline.titleText, text: bind(\.titles, title, \.text), axis: .vertical)
                .font(StudioTheme.ui(13)).padding(8).background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            ToggleRow(title: L.Timeline.titleBehind, isOn: Binding(
                get: { title.style.animation == .behindSpeakerChapter },
                set: { isBehind in state.edit { $0.titles.update(title.id) { $0.style.animation = isBehind ? .behindSpeakerChapter : .fadeLift } } }))
            MenuRow(title: L.Animation.loop, selection: Binding(get: { title.loop ?? .none }, set: { loop in state.edit { $0.titles.update(title.id) { $0.loop = loop == .none ? nil : loop } }; state.playElement(from: title.start) }),
                    options: ElementLoop.allCases, label: L.Animation.loopName)
            if title.text.contains(where: \.isNumber) {
                ToggleRow(title: L.Animation.countsUp, isOn: Binding(get: { title.countsUp == true }, set: { isOn in state.edit { $0.titles.update(title.id) { $0.countsUp = isOn ? true : nil } } }))
            }
            ToggleRow(title: L.Timeline.isChapter, isOn: Binding(get: { title.isChapter == true }, set: { isOn in state.edit { $0.titles.update(title.id) { $0.isChapter = isOn ? true : nil } } }))
            MatchFilmButton()
            SaveTemplateButton(suggestion: title.text) { state.saveTemplate(title, named: $0) }
            ParameterSlider(title: L.Timeline.duration, value: bind(\.titles, title, \.duration), range: 0.5...12, format: ParameterSlider.seconds)
        }
    }

    private func audio(_ audio: AudioClip) -> some View {
        InspectorSection(title: audio.asset.title) {
            ParameterSlider(title: L.Common.volume, value: manual(audio, \.volume), range: 0...1.5, neutral: 0.5, format: ParameterSlider.percent)
            ParameterSlider(title: L.Timeline.fadeIn, value: manual(audio, \.fadeIn), range: 0...6, neutral: 0, format: ParameterSlider.seconds)
            ParameterSlider(title: L.Timeline.fadeOut, value: manual(audio, \.fadeOut), range: 0...6, neutral: 0, format: ParameterSlider.seconds)
            if audio.lane == .narration { Button { state.captionNarration(audio.id) } label: { Label(L.Audio.captionNarration, systemImage: "captions.bubble").frame(maxWidth: .infinity) }.buttonStyle(.studio).disabled(state.job != nil) }
            if audio.lane.isBed { ToggleRow(title: L.Timeline.loop, isOn: manual(audio, \.loops)) }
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

/// Whether somebody speaks in a recording. Kadr listens for itself; this corrects it.
private struct SoundKindRow: View {
    let mediaID: UUID
    @Environment(AppState.self) private var state

    var body: some View {
        if let item = state.document.media[mediaID], item.hasAudio || item.externalAudio != nil {
            MenuRow(title: L.Timeline.soundKind, selection: Binding(get: { state.document.media[item.id]?.isVoice ?? true }, set: { isVoice in state.edit { $0.media[item.id]?.isAmbience = !isVoice } }),
                    options: [true, false]) { $0 ? L.Timeline.soundVoice : L.Timeline.soundPlace }
            Text(L.Timeline.soundKindHint).font(.caption).foregroundStyle(StudioTheme.secondary)
        }
    }
}

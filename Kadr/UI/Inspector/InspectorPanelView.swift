import PhotosUI
import SwiftUI

struct InspectorPanelView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        VStack(spacing: 0) {
            if let element = state.selectedElement {
                SelectionHeader(kind: element.kind, name: element.name, span: state.selectedSpan)
            } else {
                PanelTabs(selection: $state.inspectorTab, options: InspectorTab.allCases, label: Self.title)
            }
            ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    if state.selectedElement != nil {
                        // Only what belongs to the chosen element. The settings of the film are one tap away.
                        TrimButtons()
                        SelectionInspector()
                        // Font, colours and movement of the chosen text
                        if case .title = state.selection { CaptionsTabView(part: .shape) }
                        if state.selectedElementID != nil { TimeSection() }
                        TransformSection()
                        if state.selectedElementID == nil {
                            Button { state.duplicateSelection() } label: { Label(L.Transform.duplicate, systemImage: "plus.square.on.square").frame(maxWidth: .infinity) }
                                .buttonStyle(.studio).padding(.horizontal, 12).padding(.vertical, 6)
                        }
                    } else {
                        if state.selection == .captions { TransformSection() }
                        switch state.inspectorTab {
                        case .color: ColorFilmTabView()
                        case .captions: CaptionsTabView()
                        case .motion: MotionTabView()
                        case .audio: AudioTabView()
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            // Another element starts at the top again.
            .id(state.selection)
            .scrollDismissesKeyboard(.interactively)
            .task(id: state.wantedSection) {
                guard let wanted = state.wantedSection else { return }
                try? await Task.sleep(for: .milliseconds(200))
                withAnimation(StudioTheme.spring) { reader.scrollTo("section." + wanted, anchor: .top) }
                state.wantedSection = nil
            }
            }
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

/// Says what is being changed and leads back to the settings of the whole film.
private struct SelectionHeader: View {
    let kind: String
    let name: String
    /// When it is seen or heard. That says more than what it is, which its settings show anyway.
    let span: TimeSpan?
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(span.map { L.Again.span(TimeFormat.short($0.start), TimeFormat.short($0.end), TimeFormat.decimal($0.duration)) } ?? kind)
                    .font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary).lineLimit(1).minimumScaleFactor(0.9)
                    .accessibilityLabel(kind)
                Text(name).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            Button(L.Common.done) { state.selection = nil }.buttonStyle(.studio)
        }
        .padding(.leading, 12).padding(.trailing, 8)
        .frame(height: 48)
        .background(StudioTheme.bar)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }
}

/// Stop where it should begin or end and tap: no handles, no aiming. One row, so that the settings of the element itself come next.
private struct TrimButtons: View {
    @Environment(AppState.self) private var state

    var body: some View {
        // A shot is cut. Everything else can also grow up to the playhead.
        let isShot = state.selectedElementID == nil
        HStack(spacing: 6) {
            Button { state.trimToPlayhead(isStart: true) } label: { Text(isShot ? L.Timeline.trimBefore : L.Timeline.startHere).frame(maxWidth: .infinity) }
            Button { state.trimToPlayhead(isStart: false) } label: { Text(isShot ? L.Timeline.trimAfter : L.Timeline.endHere).frame(maxWidth: .infinity) }
            if !isShot { SecondSteps() }
        }
        .buttonStyle(.studioCompact).padding(.horizontal, 12).padding(.vertical, 8)
    }
}

/// Everything else about time and copies. Closed, because it is needed less often than text and colour.
private struct TimeSection: View {
    /// Somebody has touched the timeline with it
    @AppStorage("usesPencil") private var usesPencil = false

    var body: some View {
        InspectorSection(title: L.Again.timeAndCopies, startsClosed: true) {
            ElementActions()
            if usesPencil { Text(L.Timeline.pencilHint).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary) }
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
                // The page "Kolor" is about colour.
                if state.page == .color { ShotColorSection(clip: state.document.clips[index]) }
                clip(state.document.clips[index], index)
                if state.page != .color { ShotColorSection(clip: state.document.clips[index]) }
                SpeedSection(clip: state.document.clips[index])
                StabilizationSection(clip: state.document.clips[index], strength: bind(\.clips, state.document.clips[index], \.stabilization.strength))
                CutoutSection(cutout: bind(\.clips, state.document.clips[index], \.cutout), backdrop: bind(\.clips, state.document.clips[index], \.backdrop), mediaID: state.document.clips[index].mediaID)
                source(of: state.document.clips[index].mediaID)
            }
        case .overlay(let id):
            if let overlay = state.document.overlays.first(where: { $0.id == id }), let effect = overlay.effect {
                EffectSection(clip: overlay, effect: effect)
            } else if let overlay = state.document.overlays.first(where: { $0.id == id }) {
                if let words = state.document.words(on: id) {
                    TitleField(text: bind(\.titles, words, \.text), id: words.id).padding(.horizontal, 12).padding(.bottom, 8)
                    countsUp(words)
                }
                if let chart = overlay.chart { ChartSection(clip: overlay, chart: chart).id(id) }
                if let ink = overlay.writing { InkSection(clip: overlay, ink: ink) }
                self.overlay(overlay)
                if overlay.isInsert {
                    if overlay.needsFilm != true { source(of: overlay.mediaID, insert: id) }
                    InsertColorSection(clip: overlay)
                }
                CutoutSection(cutout: bind(\.overlays, overlay, \.cutout), mediaID: overlay.mediaID)
            }
        case .title(let id):
            if let title = state.document.titles.first(where: { $0.id == id }) {
                self.title(title)
                if let card = state.document.card(below: id) {
                    ElementColorSection(clip: card, matches: false)
                    ElementAnimationSection(clip: card)
                }
            }
        case .audio(let id):
            if let audio = state.document.audioClips.first(where: { $0.id == id }) {
                self.audio(audio)
                SoundSourceSection(clip: audio)
                VolumeChangesSection(clip: audio)
                if audio.lane.isBed { DuckingSection() }
            }
        case .captions, nil: EmptyView()
        }
    }

    private func source(of media: UUID, insert: UUID? = nil) -> some View {
        SourceSection(source: state.document.media[media]?.source, insert: insert) { state.setSource($0, ofMedia: media) }
    }

    // Bindings by identifier: an element can disappear while a control is still on screen.
    private func bind<Element: Identifiable, Value>(_ list: WritableKeyPath<ProjectDocument, [Element]>, _ element: Element, _ path: WritableKeyPath<Element, Value>) -> Binding<Value> where Element.ID == UUID {
        Binding(
            get: { (state.document[keyPath: list].first { $0.id == element.id } ?? element)[keyPath: path] },
            set: { value in state.edit("\(element.id)-\(String(describing: path))") { $0[keyPath: list].update(element.id) { $0[keyPath: path] = value } } })
    }

    private func clip(_ clip: VideoClip, _ index: Int) -> some View {
        InspectorSection(title: L.Timeline.shotSection) {
            HStack {
                Button { state.moveClip(clip.id, by: -1) } label: { Label(L.Timeline.moveLeft, systemImage: "arrow.left").frame(maxWidth: .infinity) }.disabled(index == 0)
                if state.document.clips.count > 3 {
                    Menu {
                        ForEach(state.document.clips.indices, id: \.self) { place in Button(L.Timeline.placeNumber(place + 1)) { state.moveClip(clip.id, to: place) }.disabled(place == index) }
                    } label: { Text("\(index + 1)/\(state.document.clips.count)").font(StudioTheme.number(12)) }
                        .menuStyle(.button).accessibilityLabel(L.Timeline.place)
                }
                Button { state.moveClip(clip.id, by: 1) } label: { Label(L.Timeline.moveRight, systemImage: "arrow.right").frame(maxWidth: .infinity) }.disabled(index == state.document.clips.count - 1)
            }
            .buttonStyle(.studio)
            if state.document.clips.count > 1 { Text(L.Timeline.dragHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
            Button { state.beginCrop() } label: { Label(L.Crop.title, systemImage: "crop").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            TransitionRows(clip: clip, index: index)
            ParameterSlider(title: L.Common.volume, value: bind(\.clips, clip, \.volume), range: 0...2, neutral: 1, format: ParameterSlider.percent)
            ShotSource(clip: clip)
            if index > 0 {
                ParameterSlider(title: L.Timeline.audioOffset, value: bind(\.clips, clip, \.audioOffset), range: -1.5...1.5, neutral: 0) { String(format: "%+.2f s", $0) }
                Text(L.Timeline.audioOffsetHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            }
            SoundKindRow(mediaID: clip.mediaID)
            ToggleRow(title: L.Timeline.fit, isOn: bind(\.clips, clip, \.fitsWholeFrame))
        }
    }

    @ViewBuilder private func overlay(_ overlay: OverlayClip) -> some View {
        let isImage = state.document.media[overlay.mediaID]?.kind == .image
        // A drawing is coloured first, a photo hardly ever.
        if isImage, !overlay.isInsert {
            MatchFilmButton().padding(.horizontal, 12).padding(.bottom, 8)
            ElementColorSection(clip: overlay, matches: false)
            if overlay.isGraphic == true, overlay.live == nil, state.document.words(on: overlay.id) == nil {
                Button { state.writeOn(overlay.id) } label: { Label(L.Plates.write, systemImage: "character.cursor.ibeam").frame(maxWidth: .infinity) }.buttonStyle(.studio).padding(.horizontal, 12).padding(.bottom, 8)
            }
        }
        if let motion = overlay.object { ObjectMotionSection(clip: overlay, motion: motion) }
        if !overlay.layout.isSplit { ElementAnimationSection(clip: overlay) }
        InspectorSection(title: L.Timeline.insertSection, hint: L.Timeline.overlaysHint) {
            Button { state.beginCrop() } label: { Label(L.Crop.title, systemImage: "crop").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            if overlay.isInsert { InsertSource(clip: overlay) }
            MenuRow(title: L.Timeline.layout, selection: bind(\.overlays, overlay, \.layout), options: OverlayLayout.allCases, label: L.Timeline.layoutName)
            if state.document.overlays.filter({ $0.isInsert }).count > 1, overlay.isInsert {
                Button { state.edit { $0.useLayout(of: overlay.id) } } label: { Text(L.Timeline.layoutForAll).frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
            if overlay.layout != .fullscreen, !overlay.layout.isSplit {
                ParameterSlider(title: L.Timeline.size, value: bind(\.overlays, overlay, \.frame.scale), range: 0.05...1, neutral: 0.82, format: ParameterSlider.percent)
                ParameterSlider(title: L.Timeline.corners, value: bind(\.overlays, overlay, \.frame.cornerRadius), range: 0...0.5, neutral: 0.05) { String(format: "%.0f", $0 * 100) }
                ParameterSlider(title: L.Timeline.shadow, value: bind(\.overlays, overlay, \.frame.shadow), range: 0...1, neutral: 0.45, format: ParameterSlider.percent)
                ToggleRow(title: L.Timeline.border, isOn: bind(\.overlays, overlay, \.frame.hasBorder))
            }
            if isImage {
                ToggleRow(title: L.Timeline.wholeFilm, isOn: Binding(get: { overlay.fillsFilm == true }, set: { isOn in
                    let length = state.edl.duration
                    state.edit { $0.overlays.update(overlay.id) { if isOn { ($0.start, $0.duration) = (0, length) }; $0.fillsFilm = isOn ? true : nil } }
                }))
            }
            ToggleRow(title: L.Timeline.lightOnly, isOn: Binding(get: { overlay.blend == .screen }, set: { isOn in state.edit { $0.overlays.update(overlay.id) { $0.blend = isOn ? .screen : nil } } }))
            ToggleRow(title: L.Effects.whiteGone, isOn: Binding(get: { overlay.blend == .multiply }, set: { isOn in state.edit { $0.overlays.update(overlay.id) { $0.blend = isOn ? .multiply : nil } } }))
            if state.document.overlays.count > 1 {
                HStack(spacing: 6) {
                    Button { state.edit { $0.reorder(overlay.id, toFront: true) } } label: { Text(L.Effects.toFront).frame(maxWidth: .infinity) }
                    Button { state.edit { $0.reorder(overlay.id, toFront: false) } } label: { Text(L.Effects.toBack).frame(maxWidth: .infinity) }
                }
                .buttonStyle(.studio)
            }
            ToggleRow(title: L.Timeline.appliesLook, isOn: bind(\.overlays, overlay, \.frame.appliesLook))
            if state.document.media[overlay.mediaID]?.kind == .video {
                SpeedSlider(rate: Binding(get: { overlay.speed.rate }, set: { state.setOverlaySpeed($0, of: overlay.id) }))
            }
            if state.document.media[overlay.mediaID]?.hasAudio == true {
                ParameterSlider(title: L.Common.volume, value: bind(\.overlays, overlay, \.volume), range: 0...1, neutral: 0, format: ParameterSlider.percent)
                if overlay.volume > 0 { SoundKindRow(mediaID: overlay.mediaID) }
            }
        }
        if isImage, overlay.isInsert { ElementColorSection(clip: overlay) }
    }

    /// Beside the number itself
    @ViewBuilder private func countsUp(_ title: TitleClip) -> some View {
        if title.cue.canCount {
            ToggleRow(title: L.Animation.countsUp, isOn: Binding(get: { title.countsUp == true }, set: { isOn in
                state.edit { $0.titles.update(title.id) { $0.countsUp = isOn ? true : nil } }
                if isOn { state.playElement(from: title.start, seconds: min(title.duration, 2.4)) }
            })).padding(.horizontal, 12).padding(.bottom, 4)
        }
    }

    @ViewBuilder private func title(_ title: TitleClip) -> some View {
        // The words themselves stand above all their settings.
        TitleField(text: bind(\.titles, title, \.text), id: title.id).padding(.horizontal, 12).padding(.bottom, 8)
        countsUp(title)
        CaptionsTabView(part: .colours)
        InspectorSection(title: L.Timeline.titleText) {
            if title.plate != nil { Text(L.Plates.hint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
            if !title.text.contains(where: \.isNewline) { Text(L.Captions.returnHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
            ParameterSlider(title: L.Timeline.duration, value: bind(\.titles, title, \.duration), range: 0.5...max(12, title.duration), format: ParameterSlider.seconds)
            ToggleRow(title: L.Timeline.isChapter, isOn: Binding(get: { title.isChapter == true }, set: { isOn in state.edit { $0.titles.update(title.id) { $0.isChapter = isOn ? true : nil } } }))
            let repeated = state.document.captionsVisible ? title.wordsBelow(among: state.captionCues) : []
            if !repeated.isEmpty { Button { state.edit { $0.hideWords(repeated, true) } } label: { Text(L.Captions.hideUnderTitle).frame(maxWidth: .infinity) }.buttonStyle(.studio) }
            BlurBelowButton(title: title.id)
            SaveTemplateButton(suggestion: title.text) { state.saveTemplate(title, named: $0) }
        }
        InspectorSection(title: L.Captions.arrangement) {
            Segments(selection: bind(\.titles, title, \.style.side), options: [.leading, nil, .trailing]) { $0 == .leading ? L.Captions.sideLeft : $0 == .trailing ? L.Captions.sideRight : L.Captions.sideMiddle }
            if title.text.contains(where: \.isNewline) {
                ToggleRow(title: L.Captions.smallerSecond, isOn: Binding(get: { title.style.secondLine != nil }, set: { isOn in state.edit { $0.titles.update(title.id) { $0.style.secondLine = isOn ? SecondLineStyle(fontID: title.style.fontID, weight: min(title.style.weight, 500), textColor: title.style.textColor) : nil } } }))
                if title.style.side == .leading, title.style.secondLine == nil {
                    MenuRow(title: L.Captions.listMark, selection: bind(\.titles, title, \.style.listMark), options: [nil, .dot, .number]) { $0 == .dot ? L.Captions.listDot : $0 == .number ? L.Captions.listNumber : L.Common.none }
                }
                ParameterSlider(title: L.Captions.lineDelay, value: Binding(get: { title.style.lineDelay ?? 0 }, set: { delay in state.edit("lines-\(title.id)") { $0.titles.update(title.id) { $0.style.lineDelay = delay > 0.04 ? delay : nil } } }), range: 0...3, neutral: 0, format: ParameterSlider.seconds)
            }
            if title.plate == nil { ToggleRow(title: L.Timeline.titleBehind, isOn: Binding(
                get: { title.style.animation == .behindSpeakerChapter },
                set: { isBehind in state.edit { $0.titles.update(title.id) { $0.style.animation = isBehind ? .behindSpeakerChapter : .fadeLift } } })) }
            if title.plate == nil { ToggleRow(title: L.Captions.leader, isOn: Binding(get: { title.style.leader != nil }, set: { isOn in state.edit { document in
                var leader = CalloutLeader()
                leader.fit(document.aspect)
                document.titles.update(title.id) { $0.style.leader = isOn ? leader : nil }
            }; state.playElement(from: title.start) })) }
            if title.style.leader != nil { Text(L.Captions.leaderHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
        }
        InspectorSection(title: L.Animation.title) {
            MenuRow(title: L.Animation.loop, selection: Binding(get: { title.loop ?? .none }, set: { loop in state.edit { $0.titles.update(title.id) { $0.loop = loop == .none ? nil : loop } }; state.playElement(from: title.start) }),
                    options: ElementLoop.allCases, label: L.Animation.loopName)
            ParameterSlider(title: L.Animation.length, value: Binding(get: { title.motionLength ?? 0.6 }, set: { length in state.edit("motion-\(title.id)") { $0.titles.update(title.id) { $0.motionLength = length } } }), range: 0.15...2, neutral: 0.6, format: ParameterSlider.seconds)
            Button { state.playElement(from: title.start) } label: { Label(L.Animation.play, systemImage: "play").frame(maxWidth: .infinity) }.buttonStyle(.studio)
        }
    }

    private func audio(_ audio: AudioClip) -> some View {
        InspectorSection(title: L.Timeline.soundSection) {
            ParameterSlider(title: L.Common.volume, value: manual(audio, \.volume), range: 0...1.5, neutral: 0.5, format: ParameterSlider.percent)
            ParameterSlider(title: L.Timeline.fadeIn, value: manual(audio, \.fadeIn), range: 0...6, neutral: 0, format: ParameterSlider.seconds)
            ParameterSlider(title: L.Timeline.fadeOut, value: manual(audio, \.fadeOut), range: 0...6, neutral: 0, format: ParameterSlider.seconds)
            if audio.lane == .narration { Button { state.captionNarration(audio.id) } label: { Label(L.Audio.captionNarration, systemImage: "captions.bubble").frame(maxWidth: .infinity) }.buttonStyle(.studio).disabled(state.job != nil) }
            FrameSteps(title: L.Timeline.edgeStart) { state.stepSound(audio.id, isStart: true, frames: $0) }
            FrameSteps(title: L.Timeline.edgeEnd) { state.stepSound(audio.id, isStart: false, frames: $0) }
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

private struct TitleField: View {
    @Binding var text: String
    /// The text that gets the keyboard when it was tapped twice
    let id: UUID
    @FocusState private var isFocused: Bool
    @Environment(AppState.self) private var state

    var body: some View {
        TextField(L.Timeline.titleText, text: $text, axis: .vertical)
            .font(StudioTheme.ui(13)).padding(8).background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            .focused($isFocused)
            .task(id: state.wantedField) {
                guard state.wantedField == id else { return }
                // The panel may only just be sliding in.
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                isFocused = true
                state.wantedField = nil
            }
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
            Text(L.Timeline.soundKindHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
        }
    }
}

/// How a shot begins; the same rows open at the cut on the timeline.
struct TransitionRows: View {
    let clip: VideoClip
    let index: Int
    @Environment(AppState.self) private var state

    /// Transitions overlap the shots, so everything behind them moves.
    private func timed<Value>(_ path: WritableKeyPath<VideoClip, Value>) -> Binding<Value> {
        Binding(get: { (state.document.clips.first { $0.id == clip.id } ?? clip)[keyPath: path] },
                set: { value in state.edit("\(clip.id)-\(String(describing: path))") { $0.editTimeline { $0.clips.update(clip.id) { $0[keyPath: path] = value } } } })
    }

    var body: some View {
        if index > 0 {
            MenuRow(title: L.Timeline.transition, selection: timed(\.transition.kind), options: TransitionKind.allCases, label: L.Motion.transition)
            if clip.transition.kind != .cut {
                ParameterSlider(title: L.Timeline.transitionLength, value: timed(\.transition.duration), range: 0.15...1.5, neutral: 0.5, format: ParameterSlider.seconds)
            }
        }
    }
}

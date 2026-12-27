import SwiftUI

struct AudioTabView: View {
    @Environment(AppState.self) private var state
    @AppStorage(AppState.strongBeatsKey) private var strongBeats = false
    /// Whose settings are open
    @State private var shownVoice = VoiceKind.camera
    @State private var isPickingMic = false
    @State private var isPickingNarration = false
    /// Middle of the slider for the manual correction: it stays while the slider moves.
    @State private var offsetCenter: (id: UUID, value: Double)?

    var body: some View {
        // Found by itself; the sections below may be closed.
        if let peak = state.mixPeak, peak > 1.12 {
            Label(L.Audio.tooLoud(20 * log10(peak) + 1), systemImage: "exclamationmark.triangle").font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.danger)
                .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        }
        voice.task(id: state.document.modifiedAt) { await state.watchMix() }
        narration
        external
        DuckingSection()
        InspectorSection(title: L.Audio.library) {
            Button { state.showBrowser(.sounds) } label: { Text(L.Audio.libraryOpen).frame(maxWidth: .infinity) }.buttonStyle(.studio)
            ForEach(state.document.audioClips.filter { $0.lane.isBed }) { clip in
                ParameterSlider(title: "\(L.Audio.lane(clip.lane)): \(clip.asset.title)", value: Binding(
                    get: { state.document.audioClips.first { $0.id == clip.id }?.volume ?? clip.volume },
                    set: { value in state.edit("volume-\(clip.id)") { $0.audioClips.update(clip.id) { $0.volume = value } } }),
                    range: 0...1, format: ParameterSlider.percent)
                if let distance = belowVoice(clip) {
                    let isClose = distance <= BedLevel.closest
                    Text(L.Audio.belowVoice(Int(distance.rounded()), isClose: isClose)).font(StudioTheme.ui(12)).foregroundStyle(isClose ? StudioTheme.danger : StudioTheme.secondary)
                        .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        autoSFX
        InspectorSection(title: L.Audio.beats) {
            ToggleRow(title: L.Audio.strongBeats, isOn: $strongBeats)
            Button { state.detectBeats(snapCuts: false) } label: { Text(L.Audio.beatMarkers).frame(maxWidth: .infinity) }.buttonStyle(.studio)
            Button { state.detectBeats(snapCuts: true) } label: { Text(L.Audio.beatSnap).frame(maxWidth: .infinity) }.buttonStyle(.studio)
        }
    }

    /// Known only for a sound that has been measured
    private func belowVoice(_ clip: AudioClip) -> Double? {
        guard let loudness = state.audioLibrary.sound(of: clip.asset)?.loudness else { return nil }
        return state.document.distanceToVoice(of: clip, loudness: loudness)
    }

    private var voice: some View {
        InspectorSection(title: L.Audio.voice) {
            Button { state.measureLoudness() } label: { Label(L.Audio.measure, systemImage: "gauge.with.needle").frame(maxWidth: .infinity) }
                .buttonStyle(.studio).disabled(state.job != nil || state.document.clips.isEmpty)
            ToggleRow(title: L.Audio.mastering, isOn: state.binding(\.voice.masteringEnabled))
            if state.document.voice.masteringEnabled {
                // A microphone close to the mouth is another sound than that of the camera: the same settings, once for each.
                let kinds = VoiceKind.allCases.filter { kind in
                    switch kind {
                    case .camera: true
                    case .recorder: state.document.media.values.contains { $0.externalAudio != nil }
                    case .commentary: state.document.audioClips.contains { $0.lane == .narration }
                    }
                }
                if kinds.count > 1 { Segments(selection: $shownVoice, options: kinds, label: L.Audio.voiceKind) }
                let kind = kinds.contains(shownVoice) ? shownVoice : .camera
                MenuRow(title: L.Audio.preset, selection: Binding(get: { state.document.voice.treatment(kind).preset }, set: { preset in
                    state.edit { $0.voice.choose(preset, for: kind) }
                }), options: VoicePreset.allCases, label: L.Audio.presetName)
                if VoiceIsolator.isAvailable, state.document.voice.treatment(kind).preset != .vocalGuitar {
                    ParameterSlider(title: L.Audio.isolation, value: voice(\.isolation.amount, kind), range: 0...1, neutral: 0, format: ParameterSlider.percent)
                }
                ParameterSlider(title: L.Audio.noise, value: voice(\.noiseReduction, kind), range: 0...1, format: ParameterSlider.percent)
                ParameterSlider(title: L.Audio.deEss, value: voice(\.deEss, kind), range: 0...1, format: ParameterSlider.percent)
                ParameterSlider(title: L.Audio.ratio, value: voice(\.compressorRatio, kind), range: 1...6) { String(format: "%.1f:1", $0) }
                ParameterSlider(title: L.Audio.presence, value: voice(\.presenceDB, kind), range: -3...6, neutral: 0) { String(format: "%+.1f dB", $0) }
                ParameterSlider(title: L.Audio.highPass, value: voice(\.highPassHz, kind), range: 20...160) { String(format: "%.0f Hz", $0) }
            }
            ParameterSlider(title: L.Common.volume, value: state.binding(\.voice.volume), range: 0...1.5, neutral: 1, format: ParameterSlider.percent)
        }
    }

    private func voice(_ path: WritableKeyPath<MasteringSettings, Double>, _ kind: VoiceKind) -> Binding<Double> {
        Binding(get: { state.document.voice.treatment(kind).settings[keyPath: path] },
                set: { value in state.edit("voice-\(kind)-\(String(describing: path))") { $0.voice.set(path, to: value, for: kind) } })
    }

    private func offsetRange(_ offset: Double, _ id: UUID) -> ClosedRange<Double> {
        let center = offsetCenter.flatMap { $0.id == id && abs($0.value - offset) <= 0.25 ? $0.value : nil } ?? offset
        return (center - 0.25)...(center + 0.25)
    }

    private var narration: some View {
        InspectorSection(title: L.Audio.narration, hint: L.Audio.narrationHint) {
            TextField(L.Prompter.placeholder, text: Binding(get: { state.document.script ?? "" }, set: { text in state.edit("script") { $0.script = text.isEmpty ? nil : text } }), axis: .vertical)
                .lineLimit(2...8).studioField().accessibilityLabel(L.Prompter.title)
            Button { state.toggleRecording() } label: { Label(state.recorder == nil ? L.Audio.record : L.Audio.stopRecording, systemImage: state.recorder == nil ? "mic.circle" : "stop.circle").frame(maxWidth: .infinity) }
                .buttonStyle(.studio).disabled(state.document.clips.isEmpty)
            Button { isPickingNarration = true } label: { Label(L.Audio.narrationFile, systemImage: "folder").frame(maxWidth: .infinity) }
                .buttonStyle(.studio).disabled(state.document.clips.isEmpty)
        }
        .fileImporter(isPresented: $isPickingNarration, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result { state.importNarration(url) }
        }
    }

    private var external: some View {
        InspectorSection(title: L.Audio.external, hint: L.Audio.externalHint) {
            if let item = state.currentVideo, let link = item.externalAudio {
                Text(link.fileName).font(StudioTheme.ui(13)).lineLimit(1)
                ParameterSlider(title: L.Audio.externalOffset, value: Binding(
                    get: { state.document.media[item.id]?.externalAudio?.offset ?? link.offset },
                    set: { value in state.edit("sync-offset") { $0.media[item.id]?.externalAudio?.offset = value } }),
                    range: offsetRange(link.offset, item.id)) { String(format: "%.3f s", $0) }
                    .id(link.fileName)
                    .onAppear { offsetCenter = (item.id, link.offset) }
                Button { state.edit { $0.media[item.id]?.externalAudio = nil } } label: { Text(L.Audio.externalRemove).frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
            Button { isPickingMic = true } label: { Label(L.Audio.externalAdd, systemImage: "mic").frame(maxWidth: .infinity) }
                .buttonStyle(.studio).disabled(state.document.clips.isEmpty)
        }
        .fileImporter(isPresented: $isPickingMic, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result { state.importExternalAudio(url) }
        }
    }

    private var autoSFX: some View {
        InspectorSection(title: L.Audio.autoSFX, hint: L.Audio.autoSFXHint) {
            ToggleRow(title: L.Audio.autoSFX, isOn: state.binding(\.sfx.isEnabled))
            if state.document.sfx.isEnabled {
                soundMenu(L.Audio.onOverlay, state.binding(\.sfx.overlaySound))
                soundMenu(L.Audio.onTitle, state.binding(\.sfx.titleSound))
                soundMenu(L.Audio.onKeyword, state.binding(\.sfx.emphasisSound))
                soundMenu(L.Audio.onTransition, state.binding(\.sfx.transitionSound))
                ToggleRow(title: L.Audio.varied, isOn: Binding(get: { state.document.sfx.isVaried != false }, set: { isOn in state.edit { $0.sfx.isVaried = isOn ? nil : false } }))
                ParameterSlider(title: L.Common.volume, value: state.binding(\.sfx.volume), range: 0...1, neutral: 0.25, format: ParameterSlider.percent)
            }
        }
    }

    private func soundMenu(_ title: String, _ selection: Binding<String?>) -> some View {
        let sounds = state.audioLibrary.sounds.filter { $0.lane == .sfx }
        return MenuRow(title: title, selection: selection, options: [nil] + sounds.map { Optional($0.asset.id) }) { id in
            sounds.first { $0.asset.id == id }?.asset.title ?? L.Common.none
        }
    }
}

/// How far music and ambience go back under the voice
struct DuckingSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        InspectorSection(title: L.Audio.ducking) {
            ToggleRow(title: L.Audio.ducking, isOn: state.binding(\.ducking.isEnabled))
            if state.document.ducking.isEnabled {
                ParameterSlider(title: L.Audio.musicReduction, value: state.binding(\.ducking.musicReductionDB), range: -24...0, neutral: -9, format: ParameterSlider.decibels)
                ParameterSlider(title: L.Audio.ambientReduction, value: state.binding(\.ducking.ambientReductionDB), range: -24...0, neutral: -8, format: ParameterSlider.decibels)
                if state.document.audioClips.contains(where: { $0.lane == .narration }) {
                    ParameterSlider(title: L.Audio.voiceReduction, value: Binding(get: { state.document.ducking.voiceReductionDB ?? state.document.ducking.musicReductionDB }, set: { value in state.edit("voiceReduction") { $0.ducking.voiceReductionDB = value } }), range: -30...0, neutral: -12, format: ParameterSlider.decibels)
                }
                ParameterSlider(title: L.Audio.attack, value: state.binding(\.ducking.attackMs), range: 20...500, neutral: 120) { String(format: "%.0f ms", $0) }
                ParameterSlider(title: L.Audio.release, value: state.binding(\.ducking.releaseMs), range: 100...2000, neutral: 650) { String(format: "%.0f ms", $0) }
            }
        }
    }
}

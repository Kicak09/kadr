import SwiftUI

/// Settings of a blur, a mosaic or another effect that lasts for a while
struct EffectSection: View {
    let clip: OverlayClip
    let effect: FilmEffect
    @Environment(AppState.self) private var state

    private func bind<Value: Equatable>(_ path: WritableKeyPath<FilmEffect, Value>) -> Binding<Value> {
        Binding(get: { effect[keyPath: path] }, set: { value in state.setEffect(clip.id, String(describing: path)) { $0[keyPath: path] = value } })
    }

    var body: some View {
        InspectorSection(title: L.Effects.settings) {
            MenuRow(title: L.Effects.kind, selection: bind(\.kind), options: FilmEffect.Kind.allCases, label: L.Effects.name)
            ParameterSlider(title: effect.kind == .magnify ? L.Effects.zoom : L.Effects.amount, value: bind(\.amount), range: 0.02...1, neutral: FilmEffect(effect.kind).amount,
                            format: effect.kind == .magnify ? { _ in String(format: "%.1f×", effect.magnification) } : ParameterSlider.percent)
            if effect.kind != .darken, effect.kind != .brighten {
                ParameterSlider(title: effect.kind == .magnify ? L.Effects.dimAround : L.Effects.dim, value: bind(\.dim), range: 0...0.8, neutral: FilmEffect(effect.kind).dim, format: ParameterSlider.percent)
            }
            ParameterSlider(title: L.Effects.rise, value: bind(\.rise), range: 0...2, neutral: FilmEffect(effect.kind).rise, format: ParameterSlider.seconds)
            ParameterSlider(title: L.Effects.fall, value: bind(\.fall), range: 0...2, neutral: FilmEffect(effect.kind).fall, format: ParameterSlider.seconds)
            if effect.title != nil { Text(L.Effects.tied).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
            Button { state.playElement(from: clip.start, seconds: min(clip.duration + 0.4, 6)) } label: { Label(L.Animation.play, systemImage: "play").frame(maxWidth: .infinity) }.buttonStyle(.studio)
        }
        InspectorSection(title: L.Effects.place) {
            Segments(selection: bind(\.area), options: FilmEffect.Area.allCases, label: L.Effects.areaName)
            if effect.area != .whole {
                if effect.kind != .magnify { Segments(selection: bind(\.isOutside), options: [false, true]) { $0 ? L.Effects.outside : L.Effects.inside } }
                ParameterSlider(title: L.Timeline.size, value: Binding(get: { clip.frame.scale }, set: { size in state.edit("effect-\(clip.id)-size") { $0.overlays.update(clip.id) { $0.frame.scale = size } } }), range: 0.05...1, neutral: 0.45, format: ParameterSlider.percent)
                ParameterSlider(title: L.Effects.proportion, value: bind(\.proportion), range: 0.3...3, neutral: 1) { String(format: "%.1f", $0) }
                if effect.kind != .magnify { ParameterSlider(title: L.Effects.softness, value: bind(\.softness), range: 0...1, neutral: 0.15, format: ParameterSlider.percent) }
                Text(L.Effects.placeHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            }
            if effect.kind != .magnify { ToggleRow(title: L.Effects.sparesPerson, isOn: bind(\.sparesPerson)) }
        }
    }
}

/// All effects as buttons. The names say what they are for.
struct EffectButtons: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.Effects.title).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text)
            Text(L.Effects.hint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                button(L.Effects.blurFilm, "drop") { state.addEffect(.blur) }
                button(L.Effects.blurBehind, "person.and.background.dotted") { state.addEffect(.blur, sparesPerson: true) }
                button(L.Effects.cover, "checkerboard.rectangle") { state.addEffect(.mosaic) }
                button(L.Effects.magnifier, "plus.magnifyingglass") { state.addEffect(.magnify) }
                button(L.Effects.darkenFilm, "sun.min") { state.addEffect(.darken) }
                button(L.Effects.brightenPlace, "sun.max") { state.addEffect(.brighten) }
                button(L.Effects.monoFilm, "circle.lefthalf.filled") { state.addEffect(.mono) }
                button(L.Effects.freeze, "pause.rectangle") { state.freezeFrame() }
            }
            .buttonStyle(.studio).disabled(state.document.clips.isEmpty)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func button(_ name: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(name, systemImage: symbol).lineLimit(2).minimumScaleFactor(0.75).frame(maxWidth: .infinity, alignment: .leading) }
    }
}

/// One tap below a title: the film gets quiet while the words stand.
struct BlurBelowButton: View {
    let title: UUID
    @Environment(AppState.self) private var state

    var body: some View {
        let effect = state.document.effect(for: title)
        Button { state.blurBelow(title) } label: { Label(effect == nil ? L.Effects.blurBelow : L.Effects.sharpBelow, systemImage: "drop").frame(maxWidth: .infinity) }.buttonStyle(.studio(active: effect != nil))
        if let effect { Button { state.selection = .overlay(effect.id) } label: { Text(L.Effects.settings).frame(maxWidth: .infinity) }.buttonStyle(.studio) }
    }
}

/// From black, to black
struct FilmEndsSection: View {
    @Environment(AppState.self) private var state

    private func bind(_ path: WritableKeyPath<FilmEnds, Double>) -> Binding<Double> {
        Binding(get: { state.document.ends?[keyPath: path] ?? 0 }, set: { value in
            state.edit("ends-\(String(describing: path))") { document in
                var ends = document.ends ?? FilmEnds()
                ends[keyPath: path] = value < 0.05 ? 0 : value
                document.ends = ends.isPlain ? nil : ends
            }
        })
    }

    var body: some View {
        InspectorSection(title: L.Effects.ends, hint: L.Effects.endsHint) {
            ParameterSlider(title: L.Effects.opening, value: bind(\.opening), range: 0...4, neutral: 0, format: ParameterSlider.seconds)
            ParameterSlider(title: L.Effects.closing, value: bind(\.closing), range: 0...5, neutral: 0, format: ParameterSlider.seconds)
        }
    }
}

/// Places where one sound is louder or quieter
struct VolumeChangesSection: View {
    let clip: AudioClip
    @Environment(AppState.self) private var state

    private func bind(_ change: VolumeChange, _ path: WritableKeyPath<VolumeChange, Double>) -> Binding<Double> {
        Binding(get: { change[keyPath: path] }, set: { value in
            state.edit("volume-\(change.id)-\(String(describing: path))") { $0.audioClips.update(clip.id) { $0.changes?.update(change.id) { $0[keyPath: path] = value } } }
        })
    }

    var body: some View {
        InspectorSection(title: L.Effects.volumeChanges, hint: L.Effects.volumeHint) {
            HStack(spacing: 6) {
                Button { state.addVolumeChange(to: clip.id, gain: -12) } label: { Label(L.Effects.quieterHere, systemImage: "speaker.wave.1").frame(maxWidth: .infinity) }
                Button { state.addVolumeChange(to: clip.id, gain: 6) } label: { Label(L.Effects.louderHere, systemImage: "speaker.wave.3").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.studio)
            ForEach(clip.changes ?? []) { change in
                HStack {
                    Button { state.preview.seek(to: clip.start + change.start) } label: { Text(L.Effects.from(TimeFormat.short(clip.start + change.start))) }.buttonStyle(.studio)
                    Spacer()
                    Button { state.edit { $0.audioClips.update(clip.id) { $0.changes?.removeAll { $0.id == change.id } } } } label: { Image(systemName: "trash") }.buttonStyle(.tool).accessibilityLabel(L.Common.delete)
                }
                ParameterSlider(title: L.Common.volume, value: bind(change, \.gain), range: -40...12, neutral: 0) { String(format: "%+.0f dB", $0) }
                ParameterSlider(title: L.Timeline.duration, value: bind(change, \.duration), range: 0.5...max(20, change.duration), format: ParameterSlider.seconds)
            }
        }
    }
}

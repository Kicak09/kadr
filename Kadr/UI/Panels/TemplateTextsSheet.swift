import PhotosUI
import SwiftUI

/// Name of the film and all its texts in one place, right after a template was used.
struct TemplateTextsSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var texts: [UUID: String] = [:]
    @State private var wantsCaptions = false
    @State private var wantsShortPauses = false
    @State private var wantsBeat = false

    var body: some View {
        StudioSheet(title: L.Project.new, cancel: (L.Templates.later, { dismiss() }), done: (L.Common.done, { apply() })) {
            StudioForm {
                StudioSection(L.Project.name) { TextField(L.Project.name, text: state.binding(\.name, key: "name")).studioField() }
                shots
                if !photos.isEmpty {
                    StudioSection(L.Templates.photos) { ForEach(photos) { TemplatePhotoRow(clip: $0) } }
                }
                if !titles.isEmpty { Section {
                    ForEach(titles) { title in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(TimeFormat.short(title.start)).font(StudioTheme.number(12)).foregroundStyle(StudioTheme.secondary).frame(width: 48, alignment: .leading)
                            TextField(title.text, text: Binding(get: { texts[title.id] ?? title.text }, set: { texts[title.id] = $0 }), axis: .vertical).studioField()
                        }
                    }
                } header: { StudioSectionHeader(title: L.Templates.texts) } footer: { Text(L.Templates.textsHint) } }
                Section {
                    if needsCaptions { ToggleRow(title: L.Templates.captions, isOn: $wantsCaptions) }
                    if !state.speechSources.isEmpty { ToggleRow(title: L.Templates.pauses, isOn: $wantsShortPauses) }
                    if state.document.clips.count > 1, state.document.audioClips.contains(where: { $0.lane == .music }) { ToggleRow(title: L.Templates.beat, isOn: $wantsBeat) }
                }
            }
        }
        .onDisappear { saveTexts() }
        .onAppear {
            // Next week's film gets the same treatment as this one.
            guard let template = state.usedTemplate else { return }
            wantsCaptions = template.showsCaptions == true && needsCaptions
            // Opened again, nothing that is done already is done twice.
            guard state.isTemplateFresh else { return }
            (wantsShortPauses, wantsBeat) = (template.shortensPauses == true, state.currentRecipe.syncsCutsToBeat || template.recipe?.syncsCutsToBeat == true)
        }
    }

    private var needsCaptions: Bool { state.speechSources.contains(where: \.transcript.isEmpty) }

    /// Which recording went where, and what does not fit.
    @ViewBuilder private var shots: some View {
        if let template = state.usedTemplate {
            let clips = state.document.clips
            let shots = template.shots(in: clips)
            StudioSection(L.Templates.shotsTitle) {
                ForEach(Array(shots.enumerated()), id: \.element.pieces.lowerBound) { index, shot in
                    let scene = shot.place.flatMap { template.scenes.indices.contains($0) ? template.scenes[$0] : nil }
                    let isRepeated = index > 0 && shot.place != nil && shots[index - 1].place == shot.place
                    TemplateShotRow(clip: clips[shot.pieces.lowerBound], pieces: Array(clips[shot.pieces]), number: index + 1, hint: scene?.hint ?? "", wanted: scene?.duration ?? 0, usual: scene?.length ?? 0, isRepeated: isRepeated,
                                    canMoveUp: index > 0 && shot.place != nil && shots[index - 1].place != nil, canMoveDown: index < shots.count - 1 && shot.place != nil && shots[index + 1].place != nil) { offset in
                        saveTexts()
                        state.moveTemplateShot(index, by: offset)
                    }
                }
            }
        }
    }

    private var photos: [OverlayClip] {
        state.document.overlays.filter { $0.isFromTemplate == true && $0.isInsert }.sorted { $0.start < $1.start }
    }

    private var titles: [TitleClip] { state.document.titles.filter { $0.isFromTemplate == true }.sorted { $0.start < $1.start } }

    /// Whatever way the sheet is left, what was typed is in the film.
    private func saveTexts() {
        let changed = texts
        if !changed.isEmpty {
            state.edit { document in
                for (id, text) in changed {
                    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if text.isEmpty { document.titles.removeAll { $0.id == id } } else { document.titles.update(id) { $0.text = text } }
                }
            }
        }
        texts = [:]
    }

    private func apply() {
        saveTexts()
        state.isTemplateFresh = false
        dismiss()
        if wantsShortPauses { state.applyPauses() }
        if wantsBeat { state.detectBeats(snapCuts: true, isQuiet: true, reports: true) }
        if wantsCaptions { state.transcribe(waits: wantsShortPauses || wantsBeat) }
    }
}

private struct TemplateShotRow: View {
    let clip: VideoClip
    /// More than one after the shot was cut
    let pieces: [VideoClip]
    let number: Int
    let hint: String
    let wanted: Double
    /// How long a whole statement was last time
    let usual: Double
    let isRepeated: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let move: (Int) -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        let item = state.document.media[clip.mediaID]
        let length = item?.duration ?? 0
        let seen = pieces.reduce(0) { $0 + $1.map.duration }
        let isOnePiece = pieces.count == 1
        let isWhole = clip.sourceEnd - clip.sourceStart >= length - 0.05
        VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
            MediaPicture(item: item, time: clip.sourceStart)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(number). " + (hint.isEmpty ? L.Templates.shot(number) : hint)).font(StudioTheme.ui(14))
                Text(TimeFormat.short(seen)).font(StudioTheme.number(12)).foregroundStyle(StudioTheme.secondary)
                if isRepeated { Text(L.Templates.repeated).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary) }
                // Somebody is still talking where the shot ends.
                if isOnePiece, wanted > 0, !isWhole, (state.templateSpeech[clip.mediaID] ?? []).contains(where: { $0.start < clip.sourceEnd - 0.05 && $0.end > clip.sourceEnd + 0.2 || $0.start >= clip.sourceEnd && $0.start < clip.sourceEnd + 0.8 }) {
                    Text(L.Templates.speechCut).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.accent)
                }
                if isOnePiece, wanted > 0, seen < wanted - 0.15, length < wanted {
                    Text(L.Templates.tooShort(TimeFormat.decimal(seen), TimeFormat.decimal(wanted))).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.accent)
                }
            }
            Spacer(minLength: 4)
            if isOnePiece, wanted > 0 ? !isWhole || clip.map.duration > wanted + 0.05 : usual > 0 && length > usual + 0.5 {
                ToggleRow(title: L.Templates.whole, isOn: Binding(get: { isWhole }, set: { state.setWhole($0, clip.id) })).fixedSize()
            }
            if canMoveUp || canMoveDown {
                Button { move(-1) } label: { Image(systemName: "arrow.up") }.disabled(!canMoveUp).accessibilityLabel(L.Templates.earlier)
                Button { move(1) } label: { Image(systemName: "arrow.down") }.disabled(!canMoveDown).accessibilityLabel(L.Templates.oneLater)
            }
        }
        .buttonStyle(.tool)
        // Which moment of the recording is taken
        if isOnePiece, !isWhole, length - (clip.sourceEnd - clip.sourceStart) > 0.2 {
            ParameterSlider(title: L.Timeline.slip, value: Binding(get: { clip.sourceStart }, set: { state.slip(clip, to: $0) }), range: 0...(length - (clip.sourceEnd - clip.sourceStart))) { TimeFormat.short($0) }
        }
        }
    }
}

private struct TemplatePhotoRow: View {
    let clip: OverlayClip
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 12) {
            MediaPicture(item: state.document.media[clip.mediaID], time: 0)
            Text(TimeFormat.short(clip.start)).font(StudioTheme.number(12)).foregroundStyle(StudioTheme.secondary)
            if clip.needsFilm == true { Text(L.Templates.chooseFilm).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.accent) }
            Spacer()
            ReplaceInsertButton(clip: clip)
        }
        InsertSlip(clip: clip)
    }
}

/// Another photo or film in the place of an insert.
struct ReplaceInsertButton: View {
    let clip: OverlayClip
    @Environment(AppState.self) private var state
    @State private var picked: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $picked, matching: .any(of: [.images, .videos]), preferredItemEncoding: .current) {
            Label(L.Timeline.replaceInsert, systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity)
        }
        .buttonStyle(.studio)
        .onChange(of: picked) { _, photo in
            if let photo { state.replaceInsert(clip.id, with: photo) }
            picked = nil
        }
    }
}

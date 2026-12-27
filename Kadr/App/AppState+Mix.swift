import Foundation

extension AppState {
    /// Listens to the whole mix in the background, a moment after the last change, so that the panel can say when it is too loud.
    /// The preview plays without the limiter of the export.
    func watchMix() async {
        try? await Task.sleep(for: .seconds(2))
        guard !Task.isCancelled else { return }
        let film = document
        let structure = PreviewStructure(film)
        guard structure != measuredMix else { return }
        (mixPeak, measuredMix) = (nil, nil)
        guard !film.clips.isEmpty else { return }
        // Work somebody waits for comes first, and a voice counts as loud as it will be.
        while isWorking || preview.isPlaying || preview.isBuilding || !CompositionBuilder.pendingMastering(film).isEmpty {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
        }
        guard let build = try? await CompositionBuilder.build(film, requiresMastering: false) else { return }
        guard let result = try? await VideoExporter.loudness(of: build), !Task.isCancelled else { return }
        (mixPeak, measuredMix) = (result.peak, structure)
    }
}

import SwiftUI
import UniformTypeIdentifiers

struct ColorFilmTabView: View {
    @Environment(AppState.self) private var state
    @State private var isImportingLUT = false

    var body: some View {
        InspectorSection(title: L.Bar.autoLook) {
            Button { state.sheet = .autoLook } label: {
                Text(L.Color.auto).lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
            .buttonStyle(.studioPrimary)
            .disabled(state.document.clips.isEmpty)
            ParameterSlider(title: L.Color.intensity, value: state.binding(\.lookIntensity), range: 0...1, neutral: 1, format: ParameterSlider.percent)
        }
        InspectorSection(title: L.Color.basic) {
            slider(L.Color.exposure, \.exposureEV, -2...2) { String(format: "%+.2f EV", $0) }
            slider(L.Color.contrast, \.contrast, 0.6...1.6, neutral: 1) { String(format: "%+.0f", ($0 - 1) * 100) }
            slider(L.Color.highlights, \.highlights, -1...1)
            slider(L.Color.shadows, \.shadows, -1...1)
            slider(L.Color.temperature, \.temperature, -1...1)
            slider(L.Color.tint, \.tint, -1...1)
            slider(L.Color.saturation, \.saturation, 0...2, neutral: 1) { String(format: "%+.0f", ($0 - 1) * 100) }
        }
        InspectorSection(title: L.Color.film) {
            slider(L.Color.bloom, \.bloom, 0...1, format: ParameterSlider.percent)
            slider(L.Color.halation, \.halation, 0...1, format: ParameterSlider.percent)
            slider(L.Color.grain, \.grain, 0...1, format: ParameterSlider.percent)
            slider(L.Color.grainChroma, \.grainChroma, 0...1, neutral: 0.15, format: ParameterSlider.percent)
            slider(L.Color.vignette, \.vignette, 0...1, format: ParameterSlider.percent)
            slider(L.Color.aces, \.acesMix, 0...1, format: ParameterSlider.percent)
            slider(L.Color.shadowWarmth, \.shadowWarmth, -1...1)
            slider(L.Color.highlightWarmth, \.highlightWarmth, -1...1)
        }
        InspectorSection(title: L.Color.lut) {
            if let name = state.document.look.lutFileName {
                HStack {
                    Text(name).font(.footnote).lineLimit(1)
                    Spacer()
                    Button(L.Common.delete) { state.edit { $0.look.lutFileName = nil } }.buttonStyle(.studio)
                }
                slider(L.Color.lutMix, \.lutMix, 0...1, neutral: 1, format: ParameterSlider.percent)
            }
            Button { isImportingLUT = true } label: { Label(L.Color.lutImport, systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }.buttonStyle(.studio)
        }
        .fileImporter(isPresented: $isImportingLUT, allowedContentTypes: [UTType(filenameExtension: "cube") ?? .data, .plainText, .data]) { result in
            if case .success(let url) = result { state.importLUT(url) }
        }
    }

    private func slider(_ title: String, _ path: WritableKeyPath<LookParameters, Double>, _ range: ClosedRange<Double>, neutral: Double = 0,
                        format: @escaping (Double) -> String = { String(format: "%+.0f", $0 * 100) }) -> some View {
        let look: WritableKeyPath<ProjectDocument, LookParameters> = \.look
        return ParameterSlider(title: title, value: state.binding(look.appending(path: path), key: title), range: range, neutral: neutral, format: format)
    }
}

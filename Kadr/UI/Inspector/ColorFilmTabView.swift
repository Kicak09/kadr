import SwiftUI
import UniformTypeIdentifiers

struct ColorFilmTabView: View {
    @Environment(AppState.self) private var state
    @State private var isImportingLUT = false

    var body: some View {
        ScopeView().padding(12)
        InspectorSection(title: L.Color.wheels) { ColorWheelsView() }
        InspectorSection(title: L.Color.basic) {
            ParameterSlider(title: L.Color.intensity, value: state.binding(\.lookIntensity), range: 0...1, neutral: 1, format: ParameterSlider.percent)
            if state.document.look != .neutral { SaveTemplateButton(suggestion: L.Packs.looks) { state.saveLook(named: $0) } }
            slider(L.Color.exposure, \.exposureEV, -2...2) { String(format: "%+.2f", $0) }
            slider(L.Color.contrast, \.contrast, 0.6...1.6, neutral: 1, isCentered: true) { String(format: "%+.0f", ($0 - 1) * 100) }
            slider(L.Color.highlights, \.highlights, -1...1)
            slider(L.Color.shadows, \.shadows, -1...1)
            slider(L.Color.temperature, \.temperature, -1...1)
            slider(L.Color.tint, \.tint, -1...1)
            slider(L.Color.saturation, \.saturation, 0...2, neutral: 1, isCentered: true) { String(format: "%+.0f", ($0 - 1) * 100) }
        }
        InspectorSection(title: L.Hues.title, hint: L.Hues.hint) { HueSection() }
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
                    Text(name).font(StudioTheme.ui(13)).lineLimit(1)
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

    private func slider(_ title: String, _ path: WritableKeyPath<LookParameters, Double>, _ range: ClosedRange<Double>, neutral: Double = 0, isCentered: Bool = false,
                        format: @escaping (Double) -> String = { String(format: "%+.0f", $0 * 100) }) -> some View {
        let look: WritableKeyPath<ProjectDocument, LookParameters> = \.look
        return ParameterSlider(title: title, value: state.binding(look.appending(path: path), key: title), range: range, neutral: neutral, isCentered: isCentered, format: format)
    }
}

/// One range of colour at a time: warmer wood, calmer grass, a deeper sky
struct HueSection: View {
    @Environment(AppState.self) private var state
    @State private var chosen = 1

    var body: some View {
        HStack(spacing: 6) {
            ForEach(HueShift.centers.indices, id: \.self) { index in
                Button { chosen = index } label: {
                    Circle().fill(Color(hue: HueShift.centers[index] / 360, saturation: 0.62, brightness: 0.85)).frame(width: 24, height: 24)
                        .overlay { Circle().strokeBorder(chosen == index ? StudioTheme.text : .clear, lineWidth: 2) }
                        .overlay(alignment: .bottom) { if !shift(index).isNeutral { Circle().fill(StudioTheme.accent).frame(width: 6, height: 6).offset(y: 9) } }
                        .frame(maxWidth: .infinity, minHeight: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(L.Hues.name(index)).accessibilityAddTraits(chosen == index ? .isSelected : [])
            }
        }
        Text(L.Hues.name(chosen)).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
        slider(L.Hues.hue, \.hue)
        slider(L.Color.saturation, \.saturation)
        slider(L.Hues.brightness, \.brightness)
        if state.document.look.hues != nil { Button { state.edit { $0.look.hues = nil } } label: { Text(L.Common.reset).frame(maxWidth: .infinity) }.buttonStyle(.studio) }
    }

    private func shift(_ index: Int) -> HueShift {
        guard let hues = state.document.look.hues, hues.indices.contains(index) else { return HueShift() }
        return hues[index]
    }

    private func slider(_ title: String, _ path: WritableKeyPath<HueShift, Double> & Sendable) -> some View {
        ParameterSlider(title: title, value: Binding(get: { shift(chosen)[keyPath: path] }, set: { value in
            state.edit("hue-\(chosen)-\(title)") { film in
                var hues = film.look.hues ?? [HueShift](repeating: HueShift(), count: HueShift.centers.count)
                guard hues.indices.contains(chosen) else { return }
                hues[chosen][keyPath: path] = value
                film.look.hues = hues.allSatisfy(\.isNeutral) ? nil : hues
            }
        }), range: -1...1, neutral: 0)
    }
}

import SwiftUI

/// The numbers of a chart first, then how it looks and how it grows.
struct ChartSection: View {
    let clip: OverlayClip
    let chart: ChartSpec
    @Environment(AppState.self) private var state
    @FocusState private var focus: ChartSlot?
    /// Everything typed into one field
    @State private var typing: (slot: ChartSlot, gesture: EditGesture)?

    private var kind: ChartSpec.Kind { chart.kind }

    var body: some View {
        numbers
            // The old number is chosen, so that the new one takes its place.
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                guard let field = note.object as? UITextField, field.keyboardType == .numbersAndPunctuation else { return }
                Task { @MainActor in field.selectAll(nil) }
            }
            .onChange(of: focus) { _, slot in if slot != nil { typing = nil } }
            .task(id: state.wantedField) {
                guard state.wantedField == clip.id else { return }
                // The panel may only just be sliding in.
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                focus = kind.isScheme ? .label(0) : .value(0)
                state.wantedField = nil
            }
        look
        growth
    }

    // MARK: Numbers

    private var numbers: some View {
        InspectorSection(title: kind.isScheme ? L.Charts.names : L.Charts.values) {
            ChartField(slot: .title, focus: $focus, value: chart.title ?? "", prompt: L.Charts.title) { text, _ in type(.title) { $0.title = text.isEmpty ? nil : text } }
            if chart.second != nil {
                HStack(spacing: 6) {
                    ForEach(0..<2, id: \.self) { index in
                        ChartField(slot: .name(index), focus: $focus, value: name(index), prompt: L.Charts.lineName(index + 1)) { text, _ in
                            type(.name(index)) { $0.names = [index == 0 ? text : name(0), index == 1 ? text : name(1)] }
                        }
                    }
                }
            }
            ForEach(chart.values.indices, id: \.self) { row($0) }
            if !kind.isSingle {
                HStack(spacing: 6) {
                    Button {
                        let place = chart.values.count
                        state.editChart(clip.id) { chart in
                            chart.values.append(.init(0))
                            chart.second?.append(0)
                        }
                        focus = kind.isScheme ? .label(place) : .value(place)
                    } label: { Label(L.Charts.add, systemImage: "plus").frame(maxWidth: .infinity) }.disabled(chart.values.count >= kind.room.upperBound)
                    Button { paste(UIPasteboard.general.string ?? "") } label: { Label(L.Common.paste, systemImage: "doc.on.clipboard").frame(maxWidth: .infinity) }
                }
                .buttonStyle(.studio)
                Text(kind.isScheme ? L.Charts.pasteNamesHint : L.Charts.pasteHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            }
            if !kind.isScheme { unit }
        }
    }

    private var unit: some View {
        HStack(spacing: 6) {
            Text(L.Charts.unit).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).frame(width: 74, alignment: .leading)
            ChartField(slot: .unit, focus: $focus, value: chart.unit.trimmingCharacters(in: .whitespaces), prompt: L.Common.none) { text, _ in type(.unit) { $0.unit = String(text.prefix(12)) } }
            Menu {
                Button(L.Common.none) { state.editChart(clip.id) { $0.unit = "" } }
                ForEach(["%", "zł", "tys.", "mln", "km", "m", "kg", "godz.", "min", "°C"], id: \.self) { unit in Button(unit) { state.editChart(clip.id) { $0.unit = unit } } }
            } label: { Image(systemName: "chevron.up.chevron.down").font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.text).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel(L.Charts.unit)
        }
    }

    private func name(_ index: Int) -> String { chart.names.flatMap { index < $0.count ? $0[index] : nil } ?? "" }

    @ViewBuilder private func row(_ index: Int) -> some View {
        if index < chart.values.count {
            let value = chart.values[index]
            HStack(spacing: 6) {
                if !kind.isScheme {
                    number(.value(index), value.value, L.Charts.value(index + 1)) { number in { $0.values[index].value = number } }
                        .frame(width: chart.second == nil ? 84 : 66)
                }
                if let second = chart.second, index < second.count {
                    number(.second(index), second[index], L.Charts.secondValue(index + 1)) { number in { $0.second?[index] = number } }.frame(width: 66)
                }
                ChartField(slot: .label(index), focus: $focus, value: value.label ?? "", prompt: kind.isScheme ? L.Charts.place(kind, index) : L.Charts.label) { text, _ in
                    type(.label(index)) { if index < $0.values.count { $0.values[index].label = text.isEmpty ? nil : text } }
                }
                .onSubmit { focus = next(.label(index)) }
                if !kind.isSingle {
                    Button {
                        focus = nil
                        state.editChart(clip.id) { chart in
                            guard index < chart.values.count else { return }
                            chart.values.remove(at: index)
                            if index < chart.second?.count ?? 0 { chart.second?.remove(at: index) }
                            // The same value stays highlighted.
                            if let place = chart.highlight { chart.highlight = place == index ? nil : place > index ? place - 1 : place }
                        }
                    } label: { Image(systemName: "minus.circle").font(StudioTheme.ui(15)).foregroundStyle(StudioTheme.secondary).frame(width: 36, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).disabled(chart.values.count <= kind.room.lowerBound)
                        .accessibilityLabel(kind.isScheme ? L.Charts.removePlace(L.Charts.place(kind, index)) : L.Charts.remove(index + 1))
                }
            }
        }
    }

    /// Return goes to the next number. Several at once fill the rows from here on.
    private func number(_ slot: ChartSlot, _ value: Double, _ name: String, _ change: @escaping (Double) -> (inout ChartSpec) -> Void) -> some View {
        ChartField(slot: slot, focus: $focus, value: ChartSpec.text(value, places: ChartSpec.places(of: [value]), isGrouped: false), prompt: "0", isNumber: true) { text, isDone in
            if !kind.isSingle, let several = ChartSpec.values(text), several.count > 1 {
                if isDone, case .value(let place) = slot { paste(several, from: place) }
                return
            }
            guard let number = ChartSpec.number(text) else { return }
            if number < 0, !kind.allowsNegative {
                // Said when the field is left: until then more may be typed.
                if isDone { state.say(L.Charts.noNegative) }
                return
            }
            type(slot) { change(number)(&$0) }
        }
        .onSubmit { focus = next(slot) }
        .accessibilityLabel(name)
    }

    private func next(_ slot: ChartSlot) -> ChartSlot? {
        switch slot {
        case .value(let index): index + 1 < chart.values.count ? .value(index + 1) : chart.second == nil ? nil : .second(0)
        case .second(let index): index + 1 < chart.values.count ? .second(index + 1) : nil
        case .label(let index): kind.isScheme && index + 1 < chart.values.count ? .label(index + 1) : nil
        default: nil
        }
    }

    private func type(_ slot: ChartSlot, _ change: (inout ChartSpec) -> Void) {
        var gesture = typing.flatMap { $0.slot == slot ? $0.gesture : nil } ?? EditGesture(state.document)
        state.typeChart(clip.id, &gesture, change)
        typing = (slot, gesture)
    }

    private func paste(_ text: String) {
        if kind.isScheme {
            let names = ChartSpec.names(text)
            if !names.isEmpty { paste(names, from: 0) }
            return
        }
        guard let values = ChartSpec.values(text) ?? ChartSpec.number(text).map({ [.init($0)] }) else { state.message = L.Charts.noNumbers; return }
        paste(values, from: 0)
    }

    private func paste(_ values: [ChartSpec.Value], from place: Int) {
        if !kind.allowsNegative, values.contains(where: { $0.value < 0 }) { state.say(L.Charts.noNegative); return }
        state.editChart(clip.id) { chart in
            // Pasted at the beginning they are the whole chart; names stay where the new ones have none.
            let old = chart.values
            let new = values.enumerated().map { offset, value in
                ChartSpec.Value(value.value, value.label ?? (place + offset < old.count ? old[place + offset].label : nil))
            }
            chart.values = Array(old.prefix(place)) + new + (place == 0 ? [] : Array(old.dropFirst(place + new.count)))
        }
        if place + values.count > kind.room.upperBound { state.say(L.Charts.tooMany(kind.room.upperBound)) }
    }

    // MARK: Look

    private func bind<Value: Equatable>(_ path: WritableKeyPath<ChartSpec, Value>, key: String? = nil) -> Binding<Value> {
        Binding(get: { chart[keyPath: path] }, set: { value in if chart[keyPath: path] != value { state.editChart(clip.id, key: key) { $0[keyPath: path] = value } } })
    }

    private var look: some View {
        InspectorSection(title: L.Charts.look) {
            if chart.fitting.count > 1 {
                MenuRow(title: L.Charts.kind, selection: Binding(get: { kind }, set: { state.turnChart(clip.id, into: $0) }), options: chart.fitting, label: L.Charts.kindName)
            }
            if kind == .number { ToggleRow(title: L.Charts.circle, isOn: bind(\.circle)) }
            if kind != .number, !kind.isScheme { ToggleRow(title: L.Charts.showsValues, isOn: bind(\.showsValues)) }
            if kind.isSingle || kind == .venn { ToggleRow(title: L.Charts.accent, isOn: Binding(get: { chart.accent != nil }, set: { isOn in state.editChart(clip.id) { $0.highlight = isOn ? nil : -1 } })) } else {
                MenuRow(title: kind == .line ? L.Charts.accentPoint : L.Charts.accent, selection: Binding(get: { chart.accent ?? -1 }, set: { place in state.editChart(clip.id) { $0.highlight = place } }), options: Array(-1..<chart.values.count)) { place in
                    place < 0 || place >= chart.values.count ? L.Common.none : chart.values[place].label ?? (kind.isScheme ? L.Charts.place(kind, place) : chart.text(chart.values[place].value))
                }
            }
            if kind.hasMaximum {
                HStack(spacing: 6) {
                    Text(L.Charts.maximum).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                    Spacer(minLength: 8)
                    ChartField(slot: .maximum, focus: $focus, value: chart.maximum.map { ChartSpec.text($0, places: ChartSpec.places(of: [$0]), isGrouped: false) } ?? "", prompt: L.Charts.automatic(ChartSpec.text(chart.top, places: ChartSpec.places(of: [chart.top]))), isNumber: true) { text, _ in
                        let number = ChartSpec.number(text)
                        if text.isEmpty || number != nil { type(.maximum) { $0.maximum = number } }
                    }
                    .frame(width: 128).accessibilityLabel(L.Charts.maximum)
                }
                .frame(minHeight: 44)
            }
            if kind == .bars || kind == .line { ToggleRow(title: L.Charts.grid, isOn: bind(\.grid)) }
            if kind == .line {
                ToggleRow(title: L.Charts.area, isOn: bind(\.area))
                ToggleRow(title: L.Charts.secondLine, isOn: Binding(get: { chart.second != nil }, set: { isOn in state.editChart(clip.id) { $0.second = isOn ? $0.values.map(\.value).map { ($0 * 0.7).rounded() } : nil } }))
            }
            MenuRow(title: L.Charts.ground, selection: bind(\.ground), options: ChartSpec.Ground.allCases, label: L.Charts.groundName)
            if !kind.isSingle, let item = state.document.media[clip.mediaID] {
                Segments(selection: Binding(get: { ChartSpec.Shape(ratio: item.width / max(item.height, 1)) }, set: { state.shapeChart(clip.id, $0) }), options: ChartSpec.Shape.allCases, label: L.Charts.shape)
            }
            FontPicker(title: L.Charts.font, selection: Binding(get: { chart.font ?? ChartDrawing.usualFont }, set: { font in state.editChart(clip.id) { $0.font = font } }))
        }
    }

    // MARK: Growth

    private var growth: some View {
        InspectorSection(title: kind.isScheme ? L.Charts.growthOfScheme : L.Charts.growth) {
            ToggleRow(title: kind.isScheme ? L.Charts.drawsItself : L.Animation.countsUp, isOn: Binding(get: { chart.isAnimated }, set: { isOn in state.editChart(clip.id) { $0.isAnimated = isOn }; if isOn { state.playChart(clip.id) } }))
            if chart.isAnimated {
                ParameterSlider(title: L.Charts.length, value: bind(\.length, key: "length"), range: ChartSpec.lengths, neutral: 1.4, format: ParameterSlider.seconds)
                if !kind.isSingle {
                    ParameterSlider(title: L.Charts.pause, value: bind(\.pause, key: "pause"), range: ChartSpec.pauses, neutral: 0, format: ParameterSlider.seconds)
                    Text(L.Charts.pauseHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                }
                Button { state.playChart(clip.id) } label: { Label(L.Animation.play, systemImage: "play").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
        }
    }
}

/// One field of the numbers
enum ChartSlot: Hashable { case title, name(Int), value(Int), second(Int), label(Int), unit, maximum }

private struct ChartField: View {
    let slot: ChartSlot
    let focus: FocusState<ChartSlot?>.Binding
    /// What stands in the film
    let value: String
    let prompt: String
    var isNumber = false
    /// After every letter, and once more when the field is left
    let typed: (String, _ isDone: Bool) -> Void
    @State private var text = ""

    var body: some View {
        TextField(prompt, text: $text)
            .focused(focus, equals: slot)
            .keyboardType(isNumber ? .numbersAndPunctuation : .default).autocorrectionDisabled(isNumber).submitLabel(isNumber ? .next : .done)
            .font(isNumber ? StudioTheme.number(14) : StudioTheme.ui(13)).foregroundStyle(StudioTheme.text)
            .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 40)
            .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            .frame(minHeight: 44).contentShape(Rectangle())
            .onChange(of: value, initial: true) { _, new in if focus.wrappedValue != slot { text = new } }
            .onChange(of: text) { _, new in if focus.wrappedValue == slot, new != value { typed(new, false) } }
            .onChange(of: focus.wrappedValue) { old, new in
                guard old == slot, new != slot else { return }
                if text != value { typed(text, true) }
                // What could not be used gives way to what is in the film.
                text = value
            }
    }
}

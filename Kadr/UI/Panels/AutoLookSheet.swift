import SwiftUI

struct AutoLookSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var proposal: AutoLookProposal?
    @State private var errorText: String?
    @State private var strength = 1.0
    @State private var before: (look: LookParameters, intensity: Double)?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let proposal {
                        result(proposal)
                    } else if let errorText {
                        Text(errorText).foregroundStyle(StudioTheme.danger)
                    } else {
                        HStack(spacing: 12) { ProgressView(); Text(L.Color.analysing) }.frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(20)
            }
            .background(StudioTheme.panel)
            .navigationTitle(L.Bar.autoLook)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.Common.cancel) {
                        restore()
                        dismiss()
                    }
                }
            }
        }
        // The film stays visible behind the sheet, so the result can be judged live.
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        .interactiveDismissDisabled(proposal != nil)
        .task { await analyse() }
    }

    private func analyse() async {
        before = (state.document.look, state.document.lookIntensity)
        do {
            let found = try await state.analyzeLook()
            proposal = found
            preview(found)
        } catch is CancellationError {
            return
        } catch { errorText = error.localizedDescription }
    }

    @ViewBuilder
    private func result(_ proposal: AutoLookProposal) -> some View {
        Text(proposal.report).font(.title3)
        let s = proposal.statistics
        Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
            GridRow { fact(L.Color.median, s.medianLuma); fact(L.Color.range, s.contrastRange) }
            GridRow { fact(L.Color.clipped, s.clippedHighlights); fact(L.Color.deep, s.deepShadows) }
        }
        ParameterSlider(title: L.Color.strength, value: Binding(get: { strength }, set: { strength = $0; preview(proposal) }), range: 0...1, neutral: 1, format: ParameterSlider.percent)
        HStack {
            BeforeAfterCompareView()
            Spacer()
            Button(L.Color.accept) { dismiss() }.buttonStyle(.studioPrimary)
        }
        if let recipe = state.recipes.first(where: { $0.id == proposal.recipeID }) {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(L.Color.bestRecipe): \(recipe.name)").font(.headline)
                Text(recipe.summary).font(.footnote).foregroundStyle(StudioTheme.secondary)
                Button(L.Color.acceptRecipe) {
                    state.applyRecipe(recipe)
                    preview(proposal)
                    dismiss()
                }
                .buttonStyle(.studio)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(StudioTheme.background.opacity(0.6), in: RoundedRectangle(cornerRadius: StudioTheme.radius))
        }
    }

    private func fact(_ title: String, _ value: Double) -> some View {
        HStack(spacing: 6) {
            Text(title).foregroundStyle(StudioTheme.secondary)
            Text(ParameterSlider.percent(value)).monospacedDigit()
        }
        .font(.footnote)
    }

    /// One undo step for the whole visit: every change uses the same key.
    private func preview(_ proposal: AutoLookProposal) {
        let base = before?.look ?? state.document.look
        state.edit("autolook") { document in
            document.look = base.mixed(with: proposal.look, amount: strength)
            document.lookIntensity = 1
        }
    }

    private func restore() {
        guard let before, proposal != nil else { return }
        state.edit("autolook") { document in
            document.look = before.look
            document.lookIntensity = before.intensity
        }
    }
}

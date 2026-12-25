import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// Declared in Info.plist.
    static let kadrPreset = UTType(exportedAs: "pl.kadr.preset", conformingTo: .json)
}

struct PresetsTabView: View {
    @Environment(AppState.self) private var state
    @State private var isNaming = false
    @State private var name = ""
    @State private var isImporting = false

    var body: some View {
        InspectorSection(title: L.Presets.recipes, hint: L.Presets.hint) {
            ForEach(EditingRecipePreset.builtIn) { RecipeCard(recipe: $0) }
        }
        InspectorSection(title: L.Presets.mine) {
            ForEach(state.userRecipes) { recipe in
                RecipeCard(recipe: recipe)
                    .contextMenu {
                        if let url = state.exportRecipe(recipe) { ShareLink(item: url) { Label(L.Common.share, systemImage: "square.and.arrow.up") } }
                        Button(L.Common.delete, systemImage: "trash", role: .destructive) { state.deleteRecipe(recipe) }
                    }
            }
            Button { name = ""; isNaming = true } label: {
                Text(L.Presets.save).lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
            .buttonStyle(.studioPrimary)
            Button { isImporting = true } label: { Label(L.Presets.importFile, systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }.buttonStyle(.studio)
        }
        .alert(L.Presets.name, isPresented: $isNaming) {
            TextField(L.Presets.name, text: $name)
            Button(L.Common.save) {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { state.saveRecipe(named: trimmed) }
            }
            Button(L.Common.cancel, role: .cancel) {}
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.kadrPreset, .json]) { result in
            if case .success(let url) = result { state.importRecipe(url) }
        }
    }
}

/// Shows the caption font, colours and warmth of a recipe, so it can be chosen by eye.
private struct RecipeCard: View {
    let recipe: EditingRecipePreset
    @Environment(AppState.self) private var state

    var body: some View {
        let isActive = state.document.recipeID == recipe.id
        Button { state.applyRecipe(recipe) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(recipe.name)
                        .font(FontLibraryManager.shared.swiftUIFont(recipe.titleStyle, size: 21))
                        .foregroundStyle(Color(recipe.titleStyle.textColor))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    if isActive { Image(systemName: "checkmark").foregroundStyle(StudioTheme.accent) }
                }
                Text(recipe.summary).font(.footnote).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(swatch, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            .overlay(RoundedRectangle(cornerRadius: StudioTheme.radius).strokeBorder(isActive ? StudioTheme.accent : StudioTheme.separator))
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    /// A dark tone that follows the warmth and saturation of the look.
    private var swatch: Color {
        let warmth = (recipe.look.temperature + recipe.look.highlightWarmth) * recipe.look.saturation
        return Color(hue: 0.09, saturation: min(max(warmth, 0), 0.55), brightness: 0.17)
    }
}

extension FontLibraryManager {
    /// Fonts load from files, so SwiftUI gets the ready CTFont.
    func swiftUIFont(_ style: CaptionStyle, size: Double) -> Font {
        Font(font(style.fontID, weight: style.weight, italic: style.italic, size: size))
    }
}

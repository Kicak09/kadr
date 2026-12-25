import SwiftUI

@main
struct KadrApp: App {
    @State private var state = AppState()
    @Environment(\.scenePhase) private var scenePhase

    init() { DiagnosticMonitor.shared.start() }

    var body: some Scene {
        WindowGroup {
            StudioWorkspaceView()
                .environment(state)
                .preferredColorScheme(.dark)
                .tint(StudioTheme.accent)
                .onOpenURL { state.importRecipe($0) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { state.save() }
            DiagnosticMonitor.shared.setActive(phase == .active)
        }
    }
}

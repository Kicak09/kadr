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
                .onOpenURL { state.open($0) }
                .task {
                    AppState.removeOldExports()
                    state.installStarterPack()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { state.save() }
            DiagnosticMonitor.shared.setActive(phase == .active)
        }
    }
}

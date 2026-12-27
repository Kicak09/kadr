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
                    state.installBundledPacks()
                    state.resumeInk()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: state.leave()
            case .inactive: state.saveSoon()
            default: state.comeBack()
            }
            DiagnosticMonitor.shared.setActive(phase == .active)
        }
    }
}

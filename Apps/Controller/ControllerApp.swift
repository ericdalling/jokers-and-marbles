import SwiftUI
import UIKit
@main struct ControllerApp: App {
    @State private var hosting = false
    var body: some Scene {
        WindowGroup {
            #if DEBUG && targetEnvironment(simulator)
            if CommandLine.arguments.contains("--host-and-play-integration") || CommandLine.arguments.contains("--visual-host") {
                HostAndPlayView {}
                    .task {
                        if CommandLine.arguments.contains("--visual-host") {
                            try? await Task.sleep(for: .milliseconds(500))
                            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
                            let orientation: UIInterfaceOrientationMask = CommandLine.arguments.contains("--landscape") ? .landscapeRight : .portrait
                            scene?.requestGeometryUpdate(.iOS(interfaceOrientations: orientation))
                        }
                    }
            } else if CommandLine.arguments.contains("--browser-integration") {
                BrowserGameSimulatorFixture()
            } else if VisualReviewFixture.requested {
                if let fixture = try? VisualReviewFixture.make(), let personal = try? fixture.host.privateState(for: fixture.player) {
                    GameplayControllerView(state: fixture.host.publicState(), personal: personal, player: fixture.player) { _ in }
                } else { Text("Visual fixture failed") }
            } else { normalView }
            #else
            normalView
            #endif
        }
    }
    @ViewBuilder private var normalView: some View {
            if hosting { HostAndPlayView { hosting = false } }
            else { ControllerLobbyView(hostMode: { hosting = true }) }
    }
}

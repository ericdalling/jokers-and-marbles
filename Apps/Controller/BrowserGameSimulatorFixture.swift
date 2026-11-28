#if DEBUG && targetEnvironment(simulator)
import SwiftUI

struct BrowserGameSimulatorFixture: View {
    @StateObject private var host = HostCoordinator()

    var body: some View {
        Group {
            if let state = host.state, state.activeSeat != nil {
                PublicGameplayView(state: state, connected: host.connectedPlayers)
            } else {
                Text("Browser integration fixture")
            }
        }
        .task {
            host.browserSimulatorTest = true
            host.open()
            await host.serveBrowsers(address: "127.0.0.1")
        }
    }
}
#endif

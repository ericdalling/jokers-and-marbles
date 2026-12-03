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
            let arguments = CommandLine.arguments
            let sixPlayers = arguments.contains("--six-browser-seats")
            host.browserSimulatorSeats = sixPlayers ? 6 : (arguments.contains("--movement-review") ? 2 : 1)
            host.open()
            if arguments.contains("--voorhees") { host.configureRuleset(.voorhees) }
            await host.serveBrowsers(address: "127.0.0.1")
        }
    }
}
#endif

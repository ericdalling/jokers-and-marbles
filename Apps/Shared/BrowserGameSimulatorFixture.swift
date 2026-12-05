#if DEBUG && targetEnvironment(simulator)
import SwiftUI

struct BrowserGameSimulatorFixture: View {
    @StateObject private var host = HostCoordinator()

    private var sixSeatTransportOnly: Bool {
        CommandLine.arguments.contains("--six-browser-seats")
    }

    var body: some View {
        Group {
            // The six-seat match checks transport and rules, not host rendering.
            // Keep the actual renderer in the separate movement and visual fixtures.
            if !sixSeatTransportOnly, let state = host.state, state.activeSeat != nil {
                PublicGameplayView(state: state, connected: host.connectedPlayers)
            } else {
                Text("Browser integration fixture")
            }
        }
        .task {
            let arguments = CommandLine.arguments
            host.browserSimulatorSeats = sixSeatTransportOnly ? 6 : (arguments.contains("--movement-review") ? 2 : 1)
            host.open()
            if arguments.contains("--voorhees") { host.configureRuleset(.voorhees) }
            await host.serveBrowsers(address: "127.0.0.1")
        }
    }
}
#endif

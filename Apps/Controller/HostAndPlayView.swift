import SwiftUI
import WebKit
import OSLog
import CoreImage.CIFilterBuiltins
import GameCore

struct HostAndPlayView: View {
    @StateObject private var host = HostCoordinator()
    @Environment(\.scenePhase) private var scenePhase
    @State private var address: String?
    @State private var showingInvite = false
    @State private var confirmingEnd = false
    let close: () -> Void

    private var foreground: Bool { scenePhase != .background }
    private var lanAddress: String? { foreground && host.state != nil ? address : nil }
    private var running: Bool { foreground && host.state != nil }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Invite") { showingInvite = true }.disabled(host.browserURL == nil)
                Spacer()
                if let state = host.state, state.activeSeat == nil {
                    Button("Start game") { host.start() }
                        .disabled(state.members.isEmpty ||
                                  !state.members.allSatisfy { $0.ready && host.connectedPlayers.contains($0.id) })
                }
                Menu {
                    if let state = host.state, state.activeSeat == nil {
                        Picker("Game rules", selection: Binding(get: { state.ruleset }, set: host.configureRuleset)) {
                            ForEach(Ruleset.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        if [4, 6].contains(state.members.count) {
                            Button(state.individual ? "Switch to teams" : "Switch to individual") {
                                host.configureTeams(state.individual)
                            }
                        }
                    }
                    Button("End room", role: .destructive) { confirmingEnd = true }
                } label: {
                    Label("Host settings", systemImage: "ellipsis.circle")
                        .labelStyle(.iconOnly)
                }
            }
            .padding(.horizontal)
            .frame(minHeight: 44)

            if !host.error.isEmpty {
                Text(host.error).font(.footnote).padding(.horizontal)
            }
            if let url = host.localBrowserURL, let token = host.localSeatToken {
                EmbeddedGameController(url: url, token: token)
            } else {
                ProgressView("Opening your seat").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundStyle(.white)
        .background(GameBackdrop().ignoresSafeArea())
        .onAppear {
            if host.state == nil { host.open(localPlayerName: "Host") }
        }
        .task(id: foreground) {
            guard foreground else { host.pauseBrowser(); return }
            #if DEBUG && targetEnvironment(simulator)
            if CommandLine.arguments.contains("--visual-host") {
                address = "127.0.0.1"
                return
            }
            #endif
            while !Task.isCancelled {
                address = HostNetworkAddress.localIPv4()
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
        .task(id: running) {
            host.setEmbeddedBrowserRunning(running)
        }
        .task(id: lanAddress) {
            host.setGuestBrowserAddress(lanAddress)
        }
        .sheet(isPresented: $showingInvite) {
            VStack(spacing: 16) {
                Text("Room \(host.roomCode)").font(.title2.monospacedDigit())
                if let url = host.browserURL {
                    if let code = qrCode(url) {
                        Image(decorative: code, scale: 1).interpolation(.none).resizable()
                            .frame(width: 210, height: 210).padding(12).background(.white)
                            .accessibilityLabel("Room join QR code")
                    }
                    ShareLink(item: url, subject: Text("Join Jokers & Marbles"))
                }
                Button("Done") { showingInvite = false }
            }
            .padding(24)
            .onAppear { if let address { host.renewBrowserLink(address: address) } }
        }
        .alert("Allow a nearby player to join?", isPresented: Binding(get: { host.pendingConnection },
            set: { if !$0 && host.pendingConnection { host.approveConnection(false) } })) {
            Button("Allow") { host.approveConnection(true) }
            Button("Deny", role: .cancel) { host.approveConnection(false) }
        }
        .confirmationDialog("End this room for everyone?", isPresented: $confirmingEnd) {
            Button("End room", role: .destructive) { host.close(); close() }
        }
        .onDisappear { host.close() }
    }

    private func qrCode(_ url: URL) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}

private struct EmbeddedGameController: UIViewRepresentable {
    let url: URL
    let token: UUID

    func makeCoordinator() -> Navigation { Navigation(url: url) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let script = WKUserScript(source: "localStorage.setItem('jokers-seat', '\(token.uuidString)')",
                                  injectionTime: .atDocumentStart, forMainFrameOnly: true)
        configuration.userContentController.addUserScript(script)
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    final class Navigation: NSObject, WKNavigationDelegate {
        let url: URL
        private let logger = Logger(subsystem: "com.ericdalling.jokersandmarbles.browser", category: "webview")
        init(url: URL) { self.url = url }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            logger.info("Embedded controller document loaded")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            let failure = error as NSError
            logger.error("Embedded controller navigation failed with code \(failure.code, privacy: .public)")
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let target = navigationAction.request.url
            decisionHandler(navigationAction.targetFrame?.isMainFrame == true && target == url ? .allow : .cancel)
        }
    }
}

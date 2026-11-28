import SwiftUI
import Darwin
import CoreImage.CIFilterBuiltins
import GameCore

struct HostModeView: View {
    @StateObject private var host = HostCoordinator()
    @State private var confirmClose = false
    #if os(tvOS)
    @State private var choosingRules = false
    #endif
    @State private var showTransportProbe = false
    @State private var showNetworkSettings = false
    @State private var address = ""
    @State private var listenForBrowsers = true
    @State private var automaticAddress: String?
    @State private var manualOverride = false
    @Environment(\.scenePhase) private var scenePhase

    private var browserAddress: String? {
        guard listenForBrowsers, scenePhase == .active, host.state != nil else { return nil }
        return manualOverride ? (validAddress ? address : nil) : automaticAddress
    }

    private var validAddress: Bool {
        let parts = address.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy {
            guard let octet = UInt8($0) else { return false }
            return String(octet) == $0
        } && address != "0.0.0.0"
    }
    let close: () -> Void
    private let colors: [Color] = [.red, .blue, .green, .yellow, .purple, .orange]

    var body: some View {
        GeometryReader { geometry in
        ScrollView {
            VStack(spacing: 14) {
                if host.state?.activeSeat == nil {
                    PremiumLogo().frame(maxWidth: 620)
                    Text("Host Mode").font(.headline)
                }
                if let state = host.state {
                    if state.activeSeat != nil {
                        PublicGameplayView(state: state, connected: host.connectedPlayers)
                            .frame(height: max(220, geometry.size.height - 100))

                    } else {
                        let lobbyLayout = geometry.size.width < 620
                            ? AnyLayout(VStackLayout(spacing: 16))
                            : AnyLayout(HStackLayout(alignment: .top, spacing: 28))
                        lobbyLayout {
                            VStack(spacing: 12) {
                                Text("Join Game").font(.system(.title2, design: .serif))
                                roomQRCode(size: 180, padding: 12)
                                Text(host.browserURL == nil ? "Scan with the native controller" : "Scan with your phone")
                                if host.browserURL != nil {
                                    Text("http://\(browserAddress ?? ""):\(BrowserGameServer.port)").font(.caption)
                                    Button("Refresh browser join code") { if let browserAddress { host.renewBrowserLink(address: browserAddress) } }
                                }
                                Text(host.roomCode).font(.system(.headline, design: .monospaced))
                            }
                            Divider()
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Players (\(state.members.count) of 6)").font(.system(.title2, design: .serif))
                                ForEach(state.members) { member in
                                    HStack {
                                        JewelMarble(color: colors[member.color]).frame(width: 26, height: 26)
                                        VStack(alignment: .leading) {
                                            Text(member.name).lineLimit(1)
                                            if let partner = state.members.first(where: { $0.id == member.partner }) {
                                                Text("With " + partner.name).font(.caption)
                                            }
                                        }
                                        Spacer()
                                        Text(!host.connectedPlayers.contains(member.id) ? "Disconnected" : member.ready ? "Ready" : "Not ready")
                                            .foregroundStyle(member.ready && host.connectedPlayers.contains(member.id) ? Color.green : Color.secondary)
                                    }.padding(8).background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                                }
                                ForEach(state.members.count..<6, id: \.self) { slot in
                                    HStack {
                                        Image(systemName: slot < 3 && !state.members.isEmpty ? "cpu" : "circle.dashed")
                                        Text(slot < 3 && !state.members.isEmpty ? "Robot • auto-fill if needed" : "Open slot")
                                        Spacer()
                                    }.padding(8).foregroundStyle(.secondary)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            #if !os(tvOS)
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Game rules").font(.headline)
                                Picker("Game rules", selection: Binding(get: { state.ruleset }, set: { host.configureRuleset($0) })) {
                                    ForEach(Ruleset.allCases, id: \.self) { rules in
                                        Text(rules.title).tag(rules)
                                    }
                                }.pickerStyle(.menu)
                            }.frame(maxWidth: 320)
                            #endif
                        }.padding(20).modifier(PremiumPanel())
                        Text(state.members.isEmpty ? "Waiting for players to join" : state.members.allSatisfy { $0.ready && host.connectedPlayers.contains($0.id) } ? "Ready to start" : "Waiting for players to be ready")
                        #if os(tvOS)
                        Button {
                            choosingRules = true
                        } label: {
                            Label("Game rules: " + state.ruleset.title, systemImage: "list.bullet")
                        }
                        .buttonStyle(.bordered)
                        .confirmationDialog("Choose game rules", isPresented: $choosingRules, titleVisibility: .visible) {
                            ForEach(Ruleset.allCases, id: \.self) { rules in
                                Button(rules.title) { host.configureRuleset(rules) }
                            }
                            Button("Cancel", role: .cancel) {}
                        }
                        #endif
                        if [4, 6].contains(state.members.count) { Button(state.individual ? "Switch to teams" : "Switch to individual") { host.configureTeams(state.individual) } }
                        if automaticAddress == nil && !manualOverride {
                            Text("Connect to Wi-Fi or Ethernet to enable browser joining.").font(.caption)
                        }
                        Button("Network troubleshooting") { showNetworkSettings = true }
                        Button("Start game") { host.start() }
                            .disabled(state.members.isEmpty || !state.members.allSatisfy { $0.ready && host.connectedPlayers.contains($0.id) })
                    }
                    Button("Close room") { confirmClose = true }
                        .buttonStyle(.bordered).tint(.white)
                } else {
                    Button("Open new room") { host.open() }
                    #if !os(tvOS)
                    Button("Back", action: close)
                    #endif
                }
                if !host.error.isEmpty { Text(host.error).foregroundStyle(.red) }
            }.padding(20).frame(maxWidth: .infinity)
        }.defaultScrollAnchor(.top)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if host.state?.activeSeat != nil {
                HStack(spacing: 16) {
                    #if os(tvOS)
                    roomQRCode(size: 116, padding: 8)
                    #else
                    roomQRCode(size: 96, padding: 8)
                    #endif
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Room code").font(.subheadline)
                        Text(host.roomCode).font(.system(.title2, design: .monospaced).bold())
                            .accessibilityLabel(host.roomCode.map(String.init).joined(separator: " "))
                        Text("Scan to reconnect").font(.caption)
                        if host.browserURL != nil {
                            Text("http://\(browserAddress ?? ""):\(BrowserGameServer.port)").font(.caption)
                        }
                    }
                }
                .modifier(PremiumPanel())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color(red: 0.98, green: 0.88, blue: 0.72))
        .background(GameBackdrop(artwork: host.state?.activeSeat == nil ? "host-background" : nil).ignoresSafeArea())
        .confirmationDialog("End this room for everyone?", isPresented: $confirmClose) {
            Button("End room", role: .destructive) {
                manualOverride = false
                listenForBrowsers = true
                host.close()
                #if os(tvOS)
                host.open()
                #endif
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Allow nearby controller to connect?", isPresented: Binding(get: { host.pendingConnection }, set: { if !$0 && host.pendingConnection { host.approveConnection(false) } })) {
            Button("Allow") { host.approveConnection(true) }
            Button("Deny", role: .cancel) { host.approveConnection(false) }
        } message: { Text("Approve only when someone you know is joining your room.") }
        .sheet(isPresented: $showNetworkSettings) {
            VStack(spacing: 16) {
                Text("Network troubleshooting").font(.headline)
                Toggle("Manual IPv4 address", isOn: $manualOverride)
                if manualOverride {
                    TextField("Host LAN IPv4 address", text: $address)
                }
                Toggle("Browser hosting", isOn: $listenForBrowsers)
                Button("Done") { showNetworkSettings = false }
            }.padding()
        }
        .sheet(isPresented: $showTransportProbe) { BrowserTransportProbeView() }
        .onAppear { if host.state == nil { host.open() } }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                automaticAddress = Self.localIPv4()
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
        .task(id: browserAddress) {
            if let browserAddress { await host.serveBrowsers(address: browserAddress) }
            else { host.pauseBrowser() }
        }
        .onDisappear { host.close() }
    }

    private static func localIPv4() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return nil }
        defer { freeifaddrs(head) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        var candidates: [(String, String)] = []
        while let entry = cursor {
            cursor = entry.pointee.ifa_next
            let item = entry.pointee
            guard let socket = item.ifa_addr, socket.pointee.sa_family == UInt8(AF_INET),
                  item.ifa_flags & UInt32(IFF_UP | IFF_RUNNING) == UInt32(IFF_UP | IFF_RUNNING),
                  item.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            let name = String(cString: item.ifa_name)
            guard name.hasPrefix("en") else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(socket, socklen_t(socket.pointee.sa_len), &buffer,
                              socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let address = String(cString: buffer)
            guard !address.hasPrefix("169.254."), address != "0.0.0.0" else { continue }
            candidates.append((name, address))
        }
        return candidates.sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0 }.first?.1
    }

    @ViewBuilder
    private func roomQRCode(size: CGFloat, padding: CGFloat) -> some View {
        if let image = qr(host.roomCode) {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .frame(width: size, height: size)
                .padding(padding)
                .background(.white, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func qr(_ code: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        let link = host.browserURL?.absoluteString ?? "jokersmarbles://join?code=\(code)&secret=\(host.roomSecret)"
        filter.message = Data(link.utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}

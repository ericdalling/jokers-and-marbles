import Foundation
import Combine
import MultipeerConnectivity
import GameCore
import OSLog

@MainActor
final class HostCoordinator: ObservableObject {
    let transport = SessionTransport()
    @Published private(set) var state: PublicSession?
    @Published private(set) var roomCode = ""
    @Published private(set) var roomSecret = ""
    @Published private(set) var error = ""
    @Published private(set) var connectedPlayers: Set<UUID> = []
    @Published private(set) var pendingConnection = false
    private var usedNonces: Set<UUID> = []
    private var approval: ((Bool) -> Void)?
    private var browserApproval: UUID?
    func approveConnection(_ allow: Bool) {
        let callback = approval; approval = nil; browserApproval = nil; pendingConnection = false; callback?(allow)
    }
    @Published private(set) var browserURL: URL?
    @Published private(set) var localBrowserURL: URL?
    private(set) var localSeatToken: UUID?
    private var browser: BrowserSession?
    private var embeddedListener: Task<Void, Never>?
    private var embeddedListenerRequested = false
    private var guestListener: Task<Void, Never>?
    private var guestListenerAddress: String?
    #if DEBUG && targetEnvironment(simulator)
    var browserSimulatorSeats: Int?
    #endif
    private var browserSockets: [UUID: AsyncStream<BrowserGameOutput>.Continuation] = [:]
    private var host: HostSession?
    private var presentation: DispatchWorkItem?
    private var identities: [MCPeerID: UUID] = [:]
    private var tokens: [UUID: UUID] = [:]

    init() {
        transport.onInvitation = { [weak self] peer, admission, reply in
            guard let self, let state = self.state else { reply(false); return }
            if let token = admission.resumeToken, let id = self.tokens[token],
               self.identities[peer] == id || !self.identities.values.contains(id) {
                reply(true); return
            }
            guard state.activeSeat == nil, state.members.count < 6 else { reply(false); return }
            if let proof = admission.proof {
                guard proof == RoomProof.make(secret: self.roomSecret, nonce: admission.nonce),
                      self.usedNonces.insert(admission.nonce).inserted else { reply(false); return }
                reply(true); return
            }
            guard self.approval == nil else { reply(false); return }
            self.approval = reply; self.pendingConnection = true
        }
        transport.onData = { [weak self] data, peer in self?.receive(data, from: peer) }
        transport.onConnection = { [weak self] peer, connected in
            if !connected { self?.identities.removeValue(forKey: peer) }
            self?.publish()
        }
    }

    func open(localPlayerName: String? = nil) {
        do {
            transport.stop()
            var room = HostSession()
            identities = [:]; tokens = [:]; usedNonces = []
            roomCode = String(format: "%06d", Int.random(in: 0...999999))
            roomSecret = UUID().uuidString + UUID().uuidString
            var browserSession = BrowserSession(code: roomCode)
            if let localPlayerName {
                #if DEBUG && targetEnvironment(simulator)
                if CommandLine.arguments.contains("--visual-host") {
                    localSeatToken = try browserSession.enrollLocalHost(name: VisualReviewFixture.names[0], now: Date(), host: &room)
                    for seat in 1..<VisualReviewFixture.count {
                        try room.join(id: UUID(), name: VisualReviewFixture.names[seat], color: seat)
                    }
                    for member in room.publicState().members { try room.ready(id: member.id, value: true) }
                    try room.start(seed: 42)
                    Logger(subsystem: "com.ericdalling.jokersandmarbles.browser", category: "fixture")
                        .info("Seeded the iPad host game")
                } else {
                    localSeatToken = try browserSession.enrollLocalHost(name: localPlayerName, now: Date(), host: &room)
                }
                #else
                localSeatToken = try browserSession.enrollLocalHost(name: localPlayerName, now: Date(), host: &room)
                #endif
            } else {
                localSeatToken = nil
            }
            browser = browserSession
            host = room
            transport.host(code: roomCode)
            publish()
        } catch { self.error = String(describing: error) }
    }

    func configureRuleset(_ value: Ruleset) {
        do { try host?.configureRuleset(value); publish() } catch { self.error = String(describing: error) }
    }

    func configureTeams(_ enabled: Bool) {
        do { try host?.configureTeams(enabled); publish() } catch { self.error = String(describing: error) }
    }

    func start(seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        do {
            guard let host, host.publicState().members.allSatisfy({ connectedPlayers.contains($0.id) }) else { throw HostSessionError.notReady }
            try self.host?.start(seed: seed)
            publish()
        } catch { self.error = String(describing: error) }
    }

    func close() {
        presentation?.cancel(); presentation = nil
        approveConnection(false)
        transport.stop()
        pauseBrowser()
        browser = nil
        localSeatToken = nil
        host = nil; state = nil; connectedPlayers = []; identities = [:]; tokens = [:]; roomCode = ""
    }

    private func receive(_ data: Data, from peer: MCPeerID) {
        guard var current = host, transport.connected.contains(peer) else { return }
        do {
            let command = try JSONDecoder().decode(SessionCommand.self, from: data)
            switch command {
            case let .challenge(nonce):
                transport.send(SessionReply.proof(RoomProof.make(secret: roomSecret, nonce: nonce)), to: peer)
                transport.send(SessionReply.state(current.publicState(), nil), to: peer)
                return
            case let .join(name, color):
                guard identities[peer] == nil else { throw HostSessionError.unauthorized }
                let id = UUID(), token = UUID()
                try current.join(id: id, name: name, color: color)
                identities[peer] = id; tokens[token] = id
                transport.send(SessionReply.identity(player: id, token: token), to: peer)
            case let .resume(token):
                guard let id = tokens[token],
                      identities[peer] == id || (identities[peer] == nil && !identities.values.contains(id)) else { throw HostSessionError.unauthorized }
                identities[peer] = id
                transport.send(SessionReply.identity(player: id, token: token), to: peer)
            default:
                guard let id = identities[peer] else { throw HostSessionError.unauthorized }
                switch command {
                case let .invite(recipient): try current.invite(from: id, to: recipient)
                case let .respond(sender, accept): try current.respond(recipient: id, sender: sender, accept: accept)
                case .unpair: try current.unpair(id: id)
                case let .ready(value): try current.ready(id: id, value: value)
                case let .play(revision, move): try current.play(id: id, expectedRevision: revision, move: move)
                default: throw HostSessionError.unauthorized
                }
            }
            host = current
            publish()

        } catch {
            transport.send(SessionReply.error(String(describing: error)), to: peer)
        }
    }


    /// Keep the loopback listener tied to the room rather than to a transient
    /// SwiftUI task. A new listener waits for any cancelled one to release its port.
    func setEmbeddedBrowserRunning(_ running: Bool) {
        guard embeddedListenerRequested != running else { return }
        embeddedListenerRequested = running
        let previous = embeddedListener
        previous?.cancel()
        guard running else { return }
        embeddedListener = Task { [weak self] in
            await previous?.value
            guard !Task.isCancelled, let self else { return }
            await self.serveBrowsers(address: "127.0.0.1", local: true)
        }
    }

    func setGuestBrowserAddress(_ address: String?) {
        guard guestListenerAddress != address else { return }
        guestListenerAddress = address
        browserURL = nil
        let previous = guestListener
        previous?.cancel()
        guard let address else { return }
        guestListener = Task { [weak self] in
            await previous?.value
            guard !Task.isCancelled, let self else { return }
            await self.serveBrowsers(address: address)
        }
    }

    func serveBrowsers(address: String, local: Bool = false) async {
        guard browser != nil, let resources = Bundle.main.resourceURL else { return }
        var folder = "BrowserController"
        #if DEBUG && targetEnvironment(simulator)
        if local && CommandLine.arguments.contains("--visual-host-baseline") {
            folder = "BrowserControllerBaseline"
        }
        #endif
        let bundle = resources.appendingPathComponent(folder)
        do {
            try await BrowserGameServer.run(
                address: address, port: local ? BrowserGameServer.embeddedPort : BrowserGameServer.port, bundle: bundle,
                connect: { [weak self] id in await self?.openBrowserSocket(id, local: local) },
                receive: { [weak self] id, request in await self?.receiveBrowser(request, from: id) },
                disconnect: { [weak self] id in await self?.closeBrowserSocket(id) },
                listening: { [weak self] in await self?.browserListenerReady(address: address, local: local) }
            )
        } catch {
            if !Task.isCancelled {
                if local {
                    Logger(subsystem: "com.ericdalling.jokersandmarbles.browser", category: "listener")
                        .error("Embedded listener failed: \(String(reflecting: type(of: error)), privacy: .public)")
                }
                self.error = "Browser hosting failed. Check the host IPv4 address and port."
            }
        }
    }

    private func browserListenerReady(address: String, local: Bool) {
        if local, embeddedListenerRequested, localSeatToken != nil {
            localBrowserURL = URL(string: "http://\(address):\(BrowserGameServer.embeddedPort)/?room=\(roomCode)")
            Logger(subsystem: "com.ericdalling.jokersandmarbles.browser", category: "listener")
                .info("Embedded listener ready")
        } else if !local {
            renewBrowserLink(address: address)
        }
    }

    func renewBrowserLink(address: String) {
        guard browser != nil else { return }
        browser?.renewAdmission(now: Date())
        guard let ticket = browser?.ticket else { return }
        browserURL = URL(string: "http://\(address):\(BrowserGameServer.port)/?room=\(roomCode)#ticket=\(ticket.uuidString)")
        #if DEBUG && targetEnvironment(simulator)
        let fixtureDirectory: FileManager.SearchPathDirectory = CommandLine.arguments.contains("--movement-review") ? .cachesDirectory : .documentDirectory
        if browserSimulatorSeats != nil, let url = browserURL,
           let directory = FileManager.default.urls(for: fixtureDirectory, in: .userDomainMask).first {
            try? url.absoluteString.write(to: directory.appendingPathComponent("browser-fixture-url.txt"),
                                          atomically: true, encoding: .utf8)
        }
        #endif
    }

    func pauseBrowser() {
        setEmbeddedBrowserRunning(false)
        setGuestBrowserAddress(nil)
        browserURL = nil
        localBrowserURL = nil
        if browserApproval != nil { approveConnection(false) }
        for (connection, socket) in browserSockets {
            browser?.disconnect(connection)
            socket.finish()
        }
        browserSockets.removeAll()
        publish()
    }

    private func openBrowserSocket(_ id: UUID, local: Bool) -> AsyncStream<BrowserGameOutput>? {
        guard (local ? localBrowserURL != nil : browserURL != nil), browserSockets.count < 24 else { return nil }
        let (stream, socket) = AsyncStream<BrowserGameOutput>.makeStream(bufferingPolicy: .bufferingNewest(32))
        browserSockets[id] = socket
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(90))
            guard let self, let host = self.host,
                  self.browser?.snapshot(host: host, connection: id) == nil else { return }
            self.closeBrowserSocket(id)
        }
        return stream
    }

    private func closeBrowserSocket(_ id: UUID) {
        if browserApproval == id { approveConnection(false) }
        browserSockets.removeValue(forKey: id)?.finish()
        browser?.disconnect(id)
        publish()
    }

    private func receiveBrowser(_ request: BrowserRequest, from id: UUID, approved: Bool = false) {
        if case let .join(code, ticket, _, _) = request.action, ticket == nil, !approved,
           code == roomCode, state?.activeSeat == nil, approval == nil,
           request.version == BrowserRequest.currentVersion, browserSockets[id] != nil {
            browserApproval = id
            approval = { [weak self] allowed in
                if allowed { self?.receiveBrowser(request, from: id, approved: true) }
                else { self?.browserSockets[id]?.yield(.reply(BrowserGameReply(requestID: request.id, error: .unauthorized))) }
            }
            pendingConnection = true
            return
        }
        guard let socket = browserSockets[id], var current = host, var session = browser else { return }
        do {
            let result = try session.receive(request, on: id, now: Date(), host: &current, manualAdmission: approved)
            if let routes = result.routes {
                socket.yield(.reply(BrowserGameReply(requestID: request.id, routes: routes)))
                return
            }
            browser = session
            #if DEBUG && targetEnvironment(simulator)
            if let token = result.token, token == localSeatToken,
               CommandLine.arguments.contains("--host-and-play-integration") || CommandLine.arguments.contains("--visual-host"),
               let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                try? "Local browser seat authenticated".write(
                    to: directory.appendingPathComponent("native-host-ready.txt"), atomically: true, encoding: .utf8)
            }
            if browserSimulatorSeats == 6 { current.finishPresentation() }
            #endif
            host = current
            if let previous = result.displacedConnection, let old = browserSockets.removeValue(forKey: previous) {
                old.yield(.closeSeat)
                old.finish()
            }
            socket.yield(.reply(BrowserGameReply(requestID: request.id, token: result.token,
                                                snapshot: session.snapshot(host: current, connection: id))))
            publish()
            #if DEBUG && targetEnvironment(simulator)
            if let seats = browserSimulatorSeats, current.publicState().activeSeat == nil,
               current.publicState().members.count == seats, current.publicState().members.allSatisfy(\.ready) {
                start(seed: 42)
            }
            #endif
        } catch {
            socket.yield(.reply(BrowserGameReply(requestID: request.id,
                                                snapshot: session.snapshot(host: current, connection: id),
                                                error: error as? BrowserSessionError ?? .rejected)))
        }
    }

    private func publish() {
        guard let host else { return }
        connectedPlayers = Set(identities.values)
            .union(browser?.connectedPlayers ?? [])
            .union(host.publicState().members.filter { $0.isBot }.map { $0.id })
        for (connection, socket) in browserSockets {
            if let snapshot = browser?.snapshot(host: host, connection: connection) {
                socket.yield(.reply(BrowserGameReply(snapshot: snapshot, connectedPlayers: Array(connectedPlayers))))
            }
        }
        let snapshot = host.publicState()
        state = snapshot
            if snapshot.presentingMove, presentation == nil {
                let duration = snapshot.lastMove?.animationDuration ?? 0.24
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.presentation = nil
                    self.host?.finishPresentation()
                    self.publish()
                }
                presentation = work
                DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
            }
        if host.botTurn, presentation == nil {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.presentation = nil
                do { try self.host?.playBot(); self.publish() } catch { self.error = String(describing: error) }
            }
            presentation = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
        }
        for peer in transport.connected {
            let personal = identities[peer].flatMap { try? host.privateState(for: $0) }
            transport.send(SessionReply.state(snapshot, personal), to: peer)
        }
    }
}

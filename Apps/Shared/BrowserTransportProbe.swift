import Foundation
import GameCore
import Hummingbird
import HummingbirdWebSocket

/// An isolated, opt-in transport probe. It never reads or modifies the live room.
enum BrowserTransportProbe {
    struct Result: Encodable {
        let revision: Int
        let nextSeat: Int?
        let steps: [MarbleStep]
    }

    private actor Admission {
        let credential: UUID
        let expires = Date().addingTimeInterval(300)
        var used = false

        init(credential: UUID) { self.credential = credential }

        func accept(_ token: String) -> Bool {
            guard !used, Date() < expires, UUID(uuidString: token) == credential else { return false }
            used = true
            return true
        }
    }

    static func run(address: String, port: Int, credential: UUID, bundle: URL,
                    listening: @escaping @Sendable () async -> Void) async throws {
        let origin = "http://\(address):\(port)"
        let admission = Admission(credential: credential)
        let router = Router()
        router.addMiddleware(FileMiddleware(bundle.path, searchForIndexHtml: true))
        let server = Application(
            router: router,
            server: .http1WebSocketUpgrade { request, _, _ in
                guard request.path == "/probe", request.headerFields[.origin] == origin,
                      (request.authority ?? request.headerFields[.host]) == "\(address):\(port)" else {
                    return .dontUpgrade
                }
                return .upgrade([:]) { inbound, outbound, _ in
                    var messages = inbound.messages(maxSize: 128).makeAsyncIterator()
                    guard case let .text(token)? = try await messages.next(),
                          await admission.accept(token) else { return }
                    let data = try JSONEncoder().encode(playFixture())
                    try await outbound.write(.text(String(decoding: data, as: UTF8.self)))
                }
            },
            configuration: .init(address: .hostname(address, port: port)),
            onServerRunning: { _ in await listening() }
        )
        try await server.runService(gracefulShutdownSignals: [])
    }

    private static func playFixture() throws -> Result {
        var host = try HostSession(capacity: 3, individual: true)
        let players = (0..<3).map { _ in UUID() }
        for (color, player) in players.enumerated() {
            try host.join(id: player, name: "Probe \(color + 1)", color: color)
            try host.ready(id: player, value: true)
        }
        try host.start(seed: 42)
        let state = host.publicState()
        let hand = try host.privateState(for: players[0])
        guard let move = hand.legalPlays.first(where: { !$0.steps.isEmpty }) else {
            throw HostSessionError.unavailable
        }
        try host.play(id: players[0], expectedRevision: state.revision, move: move)
        host.finishPresentation()
        let after = host.publicState()
        return Result(revision: after.revision, nextSeat: after.activeSeat, steps: move.steps)
    }
}

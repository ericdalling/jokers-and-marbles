import Foundation
import GameCore
import Hummingbird
import HummingbirdWebSocket

struct BrowserGameReply: Encodable, Sendable {
    let version = BrowserRequest.currentVersion
    var requestID: UUID?
    var token: UUID?
    var snapshot: BrowserSnapshot?
    var connectedPlayers: [UUID]?
    var error: BrowserSessionError?
    var routes: [[MarblePosition]]?
}

enum BrowserGameOutput: Sendable {
    case reply(BrowserGameReply)
    case closeSeat
}

enum BrowserGameServer {
    static let port = 8766
    static let embeddedPort = 8767

    static func run(
        address: String, port: Int = BrowserGameServer.port, bundle: URL,
        connect: @escaping @Sendable (UUID) async -> AsyncStream<BrowserGameOutput>?,
        receive: @escaping @Sendable (UUID, BrowserRequest) async -> Void,
        disconnect: @escaping @Sendable (UUID) async -> Void,
        listening: @escaping @Sendable () async -> Void
    ) async throws {
        let authority = "\(address):\(port)"
        let router = Router()
        router.addMiddleware { FileMiddleware(bundle.path, searchForIndexHtml: true) }
        let server = Application(
            router: router,
            server: .http1WebSocketUpgrade { request, _, _ in
                guard request.path == "/game", request.authority == authority,
                      request.headerFields[.origin] == "http://\(authority)" else { return .dontUpgrade }
                return .upgrade([:]) { inbound, outbound, _ in
                    let connection = UUID()
                    guard let stream = await connect(connection) else { return }
                    await withTaskGroup(of: Void.self) { group in
                        group.addTask {
                            do {
                                for await output in stream {
                                    switch output {
                                    case let .reply(reply):
                                        let bytes = try JSONEncoder().encode(reply)
                                        try await outbound.write(.text(String(decoding: bytes, as: UTF8.self)))
                                    case .closeSeat:
                                        try await outbound.close(.unknown(4001), reason: "Seat resumed")
                                        return
                                    }
                                }
                                try await outbound.close(.unknown(4000), reason: "Host unavailable")
                            } catch { return }
                        }
                        group.addTask {
                            do {
                                var interval = ContinuousClock.now
                                var messages = 0
                                for try await message in inbound.messages(maxSize: 8192) {
                                    let now = ContinuousClock.now
                                    if interval.duration(to: now) >= .seconds(1) {
                                        interval = now
                                        messages = 0
                                    }
                                    messages += 1
                                    guard messages <= 24, case let .text(text) = message,
                                          let request = try? JSONDecoder().decode(BrowserRequest.self, from: Data(text.utf8))
                                    else { break }
                                    await receive(connection, request)
                                }
                            } catch {
                                // Disconnect below after a transport or decoding error.
                            }
                        }
                        _ = await group.next()
                        group.cancelAll()
                    }
                    await disconnect(connection)
                }
            },
            configuration: .init(address: .hostname(address, port: port)),
            onServerRunning: { _ in await listening() }
        )
        try await server.runService(gracefulShutdownSignals: [])
    }
}

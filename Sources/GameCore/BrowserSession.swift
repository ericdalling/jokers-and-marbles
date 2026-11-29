import Foundation

public struct BrowserRequest: Codable, Sendable {
    public static let currentVersion = 1
    public let version: Int
    public let id: UUID
    public let action: Action

    public enum Action: Codable, Sendable {
        case join(code: String, ticket: UUID?, name: String, color: Int)
        case resume(token: UUID)
        case ready(revision: Int, value: Bool)
        case invite(revision: Int, recipient: UUID)
        case respond(revision: Int, sender: UUID, accept: Bool)
        case unpair(revision: Int)
        case play(revision: Int, move: GamePlay)
        case preview(revision: Int, index: Int)
    }

    public init(id: UUID = UUID(), action: Action) {
        version = Self.currentVersion
        self.id = id
        self.action = action
    }
}

public struct BrowserSnapshot: Codable, Sendable {
    public let room: PublicSession
    public let player: UUID
    public let personal: PrivateSession
}

public enum BrowserSessionError: String, Codable, Error, Sendable {
    case versionMismatch, unauthorized, staleRevision, rejected
}

/// Call on the host's serialized execution context, alongside its authoritative HostSession.
public struct BrowserSession: Sendable {
    private struct Seat: Sendable {
        let player: UUID
        let expires: Date
        var connection: UUID?
        var lastCommand: UUID?
    }

    private let code: String
    public private(set) var ticket = UUID()
    private var ticketExpires: Date = .distantPast
    private var seats: [UUID: Seat] = [:]
    private var tokensByConnection: [UUID: UUID] = [:]

    public struct Outcome: Sendable {
        public let token: UUID?
        public let displacedConnection: UUID?
        public var routes: [[MarblePosition]]? = nil
    }

    public init(code: String) { self.code = code }

    public mutating func renewAdmission(now: Date) {
        ticket = UUID()
        ticketExpires = now.addingTimeInterval(300)
    }

    /// Enroll the native player before opening the guest listener. The
    /// embedded browser authenticates using the ordinary resume path.
    public mutating func enrollLocalHost(name: String, now: Date, host: inout HostSession) throws -> UUID {
        guard host.publicState().members.isEmpty else { throw BrowserSessionError.rejected }
        let player = UUID()
        try host.join(id: player, name: name, color: 0)
        let token = UUID()
        seats[token] = Seat(player: player, expires: now.addingTimeInterval(86_400), connection: nil)
        return token
    }

    public var connectedPlayers: Set<UUID> {
        Set(tokensByConnection.values.compactMap { seats[$0]?.player })
    }

    public mutating func disconnect(_ connection: UUID) {
        guard let token = tokensByConnection.removeValue(forKey: connection) else { return }
        seats[token]?.connection = nil
    }

    public func snapshot(host: HostSession, connection: UUID, now: Date = Date()) -> BrowserSnapshot? {
        guard let token = tokensByConnection[connection], let seat = seats[token], now < seat.expires,
              let personal = try? host.privateState(for: seat.player) else { return nil }
        return BrowserSnapshot(room: host.publicState(), player: seat.player, personal: personal)
    }

    public mutating func receive(_ request: BrowserRequest, on connection: UUID,
                                 now: Date, host: inout HostSession, manualAdmission: Bool = false) throws -> Outcome {
        guard request.version == BrowserRequest.currentVersion else { throw BrowserSessionError.versionMismatch }
        do {
            switch request.action {
            case let .join(roomCode, presentedTicket, name, color):
                guard tokensByConnection[connection] == nil, roomCode == code,
                      (presentedTicket == ticket && now < ticketExpires) || (presentedTicket == nil && manualAdmission) else { throw BrowserSessionError.unauthorized }
                let player = UUID(), token = UUID()
                try host.join(id: player, name: name, color: color)
                seats[token] = Seat(player: player, expires: now.addingTimeInterval(86_400), connection: connection)
                tokensByConnection[connection] = token
                return Outcome(token: token, displacedConnection: nil)
            case let .resume(token):
                guard tokensByConnection[connection] == nil, var seat = seats[token],
                      now < seat.expires else { throw BrowserSessionError.unauthorized }
                let previous = seat.connection
                if let previous { tokensByConnection.removeValue(forKey: previous) }
                seat.connection = connection
                seats[token] = seat
                tokensByConnection[connection] = token
                return Outcome(token: token, displacedConnection: previous)
            default:
                guard let token = tokensByConnection[connection], let seat = seats[token],
                      now < seat.expires else { throw BrowserSessionError.unauthorized }
                if case let .preview(revision, index) = request.action {
                    return Outcome(token: nil, displacedConnection: nil,
                                   routes: try host.previewRoutes(for: seat.player, revision: revision, index: index))
                }
                if seat.lastCommand != request.id {
                    try apply(request.action, player: seat.player, host: &host)
                    seats[token]?.lastCommand = request.id
                }
                return Outcome(token: nil, displacedConnection: nil)
            }
        } catch let error as BrowserSessionError {
            throw error
        } catch {
            throw BrowserSessionError.rejected
        }
    }

    private func apply(_ action: BrowserRequest.Action, player: UUID, host: inout HostSession) throws {
        let current = host.publicState().revision
        switch action {
        case let .ready(revision, value):
            guard revision == current else { throw BrowserSessionError.staleRevision }
            try host.ready(id: player, value: value)
        case let .invite(revision, recipient):
            guard revision == current else { throw BrowserSessionError.staleRevision }
            try host.invite(from: player, to: recipient)
        case let .respond(revision, sender, accept):
            guard revision == current else { throw BrowserSessionError.staleRevision }
            try host.respond(recipient: player, sender: sender, accept: accept)
        case let .unpair(revision):
            guard revision == current else { throw BrowserSessionError.staleRevision }
            try host.unpair(id: player)
        case let .play(revision, move):
            guard revision == current else { throw BrowserSessionError.staleRevision }
            try host.play(id: player, expectedRevision: revision, move: move)
        default:
            throw BrowserSessionError.unauthorized
        }
    }
}

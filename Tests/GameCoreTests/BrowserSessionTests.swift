import Foundation
import GameCore
import Testing

@Test func browserConnectionsAreSeatScopedAndCanResume() throws {
    var host = HostSession()
    var browser = BrowserSession(code: "123456")
    let now = Date()
    browser.renewAdmission(now: now)
    let first = UUID(), second = UUID(), replacement = UUID()
    let join = BrowserRequest(action: .join(code: "123456", ticket: browser.ticket, name: "One", color: 0))
    let token = try #require(browser.receive(join, on: first, now: now, host: &host).token)
    let original = try #require(browser.snapshot(host: host, connection: first))
    #expect(browser.snapshot(host: host, connection: second) == nil)
    #expect(throws: BrowserSessionError.unauthorized) {
        try browser.receive(join, on: second, now: now.addingTimeInterval(301), host: &host)
    }
    let result = try browser.receive(.init(action: .resume(token: token)), on: replacement, now: now, host: &host)
    #expect(result.displacedConnection == first)
    browser.disconnect(first)
    #expect(browser.snapshot(host: host, connection: first) == nil)
    #expect(browser.snapshot(host: host, connection: replacement)?.player == original.player)
    let ready = BrowserRequest(action: .ready(revision: original.room.revision, value: true))
    _ = try browser.receive(ready, on: replacement, now: now, host: &host)
    let revision = host.publicState().revision
    _ = try browser.receive(ready, on: replacement, now: now, host: &host)
    #expect(host.publicState().revision == revision)
    #expect(throws: BrowserSessionError.staleRevision) {
        try browser.receive(.init(action: ready.action), on: replacement, now: now, host: &host)
    }
}

@Test(arguments: Ruleset.allCases)
func sixBrowserSeatsReachWinner(ruleset: Ruleset) throws {
    var host = HostSession()
    try host.configureRuleset(ruleset)
    var browser = BrowserSession(code: "123456")
    let now = Date()
    browser.renewAdmission(now: now)
    var connections = (0..<6).map { _ in UUID() }
    var tokens: [UUID] = []
    for (color, connection) in connections.enumerated() {
        let join = BrowserRequest(action: .join(code: "123456", ticket: browser.ticket,
                                               name: "Player \(color + 1)", color: color))
        let outcome = try browser.receive(join, on: connection, now: now, host: &host)
        tokens.append(try #require(outcome.token))
        _ = try browser.receive(.init(action: .ready(revision: host.publicState().revision, value: true)),
                                on: connection, now: now, host: &host)
    }
    try host.start(seed: 42)
    #expect(browser.connectedPlayers.count == 6)
    let original = try #require(browser.snapshot(host: host, connection: connections[0]))
    browser.disconnect(connections[0])
    connections[0] = UUID()
    _ = try browser.receive(.init(action: .resume(token: tokens[0])), on: connections[0], now: now, host: &host)
    let resumed = try #require(browser.snapshot(host: host, connection: connections[0]))
    #expect(resumed.player == original.player)
    #expect(resumed.personal.hand == original.personal.hand)

    let firstMove = try #require(resumed.personal.legalPlays.first)
    #expect(throws: BrowserSessionError.rejected) {
        try browser.receive(.init(action: .play(revision: resumed.room.revision, move: firstMove)),
                            on: connections[1], now: now, host: &host)
    }

    for _ in 0..<10_000 {
        let room = host.publicState()
        if room.winner != nil { break }
        let seat = try #require(room.activeSeat)
        let active = try #require(browser.snapshot(host: host, connection: connections[seat]))
        let inactive = try #require(browser.snapshot(host: host, connection: connections[(seat + 1) % 6]))
        #expect(active.personal.hand.count == 5)
        #expect(inactive.personal.legalPlays.isEmpty)
        func score(_ move: GamePlay) -> Int {
            move.steps.reduce(0) { total, step in
                switch step.destination {
                case .home(let index): return total + 100 + index
                case .track: return total + (room.marbles[step.marble].position == .start ? 20 : 1)
                case .start: return total
                }
            }
        }
        let move = try #require(active.personal.legalPlays.max { score($0) < score($1) })
        _ = try browser.receive(.init(action: .play(revision: room.revision, move: move)),
                                on: connections[seat], now: now, host: &host)
        host.finishPresentation()
    }
    let final = host.publicState()
    let winner = try #require(final.winner)
    let winningMarbles = final.marbles.filter { $0.seat == winner }
    #expect(winningMarbles.count == 5)
    #expect(winningMarbles.allSatisfy { if case .home = $0.position { return true }; return false })
}

@Test func nativeHostEnrollsFirstAndAuthenticatesThroughTheBrowserSession() throws {
    var host = HostSession()
    var browser = BrowserSession(code: "123456")
    let now = Date()
    let token = try browser.enrollLocalHost(name: "Host", now: now, host: &host)
    #expect(host.publicState().members.map(\.name) == ["Host"])
    #expect(browser.connectedPlayers.isEmpty)
    let connection = UUID()
    #expect(browser.snapshot(host: host, connection: connection) == nil)
    _ = try browser.receive(.init(action: .resume(token: token)), on: connection, now: now, host: &host)
    #expect(browser.snapshot(host: host, connection: connection)?.player == host.publicState().members[0].id)
    #expect(throws: BrowserSessionError.rejected) {
        try browser.enrollLocalHost(name: "Duplicate", now: now, host: &host)
    }
}

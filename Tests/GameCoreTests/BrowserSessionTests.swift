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

import Foundation
@testable import GameCore
import Testing

@Test func browserPreviewIsSeatScopedAndDoesNotAdvanceTheGame() throws {
    var host = HostSession()
    var browser = BrowserSession(code: "123456")
    let now = Date()
    let connection = UUID()
    let token = try browser.enrollLocalHost(name: "Host", now: now, host: &host)
    _ = try browser.receive(.init(action: .resume(token: token)), on: connection, now: now, host: &host)
    let player = try #require(host.publicState().members.first?.id)
    try host.ready(id: player, value: true)
    try host.start(seed: 42)
    let revision = host.publicState().revision
    let request = BrowserRequest(action: .preview(revision: revision, index: 0))
    let snapshot = try #require(browser.snapshot(host: host, connection: connection))
    let move = try #require(snapshot.personal.legalPlays.first)
    let response = try browser.receive(request, on: connection, now: now, host: &host)
    let routes = try #require(response.routes)
    #expect(routes.compactMap(\.last) == move.steps.map(\.destination))
    #expect(host.publicState().revision == revision)
    #expect(throws: BrowserSessionError.unauthorized) {
        try browser.receive(request, on: UUID(), now: now, host: &host)
    }
    #expect(throws: BrowserSessionError.staleRevision) {
        try browser.receive(.init(action: .preview(revision: revision - 1, index: 0)),
                            on: connection, now: now, host: &host)
    }
}

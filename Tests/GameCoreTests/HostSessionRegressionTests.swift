import Foundation
import Testing
import GameCore

@Test func hostConfigurationsAndPrivateProjection() throws {
    for capacity in 3...6 {
        var host = try HostSession(capacity: capacity, individual: true)
        let ids = (0..<capacity).map { _ in UUID() }
        #expect(throws: HostSessionError.notReady) { try host.start(seed: 7) }
        for (index, id) in ids.enumerated() {
            try host.join(id: id, name: "Player \(index)", color: index)
            try host.ready(id: id, value: true)
        }
        try host.start(seed: 7)
        let snapshot = host.publicState()
        #expect(snapshot.drawCount == 108 - capacity * 5)
        #expect(snapshot.seats == ids)
        #expect(throws: HostSessionError.unauthorized) { try host.privateState(for: UUID()) }
        for id in ids {
            let personal = try host.privateState(for: id)
            #expect(personal.hand.count == 5)
            #expect(personal.seat == ids.firstIndex(of: id))
        }
        let encoded = try JSONEncoder().encode(snapshot)
        let json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(json["hand"] == nil)
        #expect(json["hands"] == nil)
        #expect(json["legalPlays"] == nil)
        #expect(throws: HostSessionError.alreadyStarted) {
            try host.join(id: UUID(), name: "Late", color: 0)
        }
    }
}

@Test(arguments: [4, 5, 6], [Ruleset.classic, .voorhees])
func publicMovementCanReplayFromItsOwnSnapshot(capacity: Int, ruleset: Ruleset) throws {
    var host = try HostSession(capacity: capacity, individual: true)
    try host.configureRuleset(ruleset)
    let ids = (0..<capacity).map { _ in UUID() }
    for (seat, id) in ids.enumerated() {
        try host.join(id: id, name: "Player \(seat)", color: seat)
        try host.ready(id: id, value: true)
    }
    try host.start(seed: 42)
    var lastRevision = 0
    for turn in 0..<160 {
        let state = host.publicState()
        guard state.winner == nil, let seat = state.activeSeat else { break }
        let plays = try host.privateState(for: ids[seat]).legalPlays
        let move = plays[turn % plays.count]
        try host.play(id: ids[seat], expectedRevision: state.revision, move: move)
        let committed = host.publicState()
        let event = try #require(committed.lastMove)
        #expect(event.revision > lastRevision)
        lastRevision = event.revision
        var positions = state.marbles.map(\.position)
        var end = 0
        for segment in event.segments {
            #expect(segment.startMS >= end)
            #expect(segment.durationMS > 0)
            #expect(segment.route.first == positions[segment.marble])
            positions[segment.marble] = try #require(segment.route.last)
            end = segment.startMS + segment.durationMS
            #expect(segment.progress(elapsedMS: Double(end)) == 1)
        }
        #expect(positions == committed.marbles.map(\.position))
        #expect(end <= event.durationMS)
        #expect(host.publicState().lastMove?.revision == lastRevision)
        #expect(throws: HostSessionError.unauthorized) {
            try host.play(id: ids[seat], expectedRevision: state.revision, move: move)
        }
        host.finishPresentation()
        let settled = host.publicState()
        host.finishPresentation()
        #expect(host.publicState().revision == settled.revision)
        #expect(settled.lastMove?.revision == event.revision)
    }
}

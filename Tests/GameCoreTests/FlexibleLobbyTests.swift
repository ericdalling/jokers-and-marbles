import Foundation
import Testing
import GameCore

@Test(arguments: Ruleset.allCases) func flexibleLobbySeats(ruleset: Ruleset) throws {
    for count in 1...6 {
        var host = HostSession()
        try host.configureRuleset(ruleset)
        let ids = (0..<count).map { _ in UUID() }
        for (i, id) in ids.enumerated() {
            try host.join(id: id, name: "Player \(i)", color: i)
            try host.ready(id: id, value: true)
        }
        try host.start(seed: 42)
        let state = host.publicState()
        #expect(state.ruleset == ruleset)
        #expect(state.capacity == max(4, count))
        #expect(state.seats.prefix(count).elementsEqual(ids))
        #expect(state.marbles.count == state.capacity * 5)
        #expect(BoardAssembly.forSeats(state.capacity) != nil)
        #expect(state.members.filter { $0.isBot }.count == max(0, 4-count))
        #expect(state.drawCount == 108 - 5 * max(4, count))
        for id in ids { #expect(try host.privateState(for: id).hand.count == 5) }
        if count == 1 {
            let move = try #require(host.privateState(for: ids[0]).legalPlays.first)
            try host.play(id: ids[0], expectedRevision: state.revision, move: move)
            host.finishPresentation()
            for _ in 0..<3 {
                #expect(host.botTurn)
                try host.playBot()
                #expect(host.publicState().presentingMove)
                host.finishPresentation()
            }
            #expect(!host.botTurn)
            #expect(host.publicState().activeSeat == 0)
        }
    }
}

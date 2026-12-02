#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import GameCore
import UIKit

struct VisualReviewFixture {
    let host: HostSession
    let player: UUID
    static var requested: Bool { ProcessInfo.processInfo.arguments.contains("--visual-review") }
    static var count: Int {
        let args = ProcessInfo.processInfo.arguments
        let requested = args.firstIndex(of: "--players").flatMap { args.indices.contains($0 + 1) ? Int(args[$0 + 1]) : nil } ?? 6
        return min(6, max(3, requested))
    }
    static var names: [String] {
        let names = ["Eric", "Christy", "Sophie", "Isabelle", "Emma", "Charlotte"]
        return ProcessInfo.processInfo.arguments.contains("--long-names")
            ? names.map { $0 + " With A Very Long Player Name" } : names
    }
    static func make() throws -> Self {
        let ids = (0..<count).map { _ in UUID() }
        var host = try HostSession(capacity: count, individual: count % 2 != 0)
        for i in 0..<count { try host.join(id: ids[i], name: names[i], color: i) }
        if count % 2 == 0 {
            for i in 0..<(count / 2) {
                try host.invite(from: ids[i], to: ids[i + count / 2])
                try host.respond(recipient: ids[i + count / 2], sender: ids[i], accept: true)
            }
        }
        for id in ids { try host.ready(id: id, value: true) }
        try host.start(seed: 42)
        if ProcessInfo.processInfo.arguments.contains("--card-face-review") {
            let deck = DeckConfiguration(standardDecks: 1, jokers: 1).makeCards()
            for card in deck {
                precondition(UIImage(named: "card-face-\(card.faceArtworkID)") != nil,
                             "Missing bundled artwork for \(card.faceArtworkID)")
            }
            let move = try host.privateState(for: ids[0]).legalPlays.first { !$0.steps.isEmpty }
            if let move {
                try host.play(id: ids[0], expectedRevision: host.publicState().revision, move: move)
                host.finishPresentation()
            }
            precondition(host.publicState().discard != nil, "Card review requires a visible discard")
        }
        return Self(host: host, player: ids[0])
    }
}
struct VisualHostReview: View {
    let fixture: VisualReviewFixture
    var body: some View {
        PublicGameplayView(state: fixture.host.publicState(), connected: Set(fixture.host.publicState().seats))
            .padding(20).foregroundStyle(.white).background(GameBackdrop())
    }
}
#endif

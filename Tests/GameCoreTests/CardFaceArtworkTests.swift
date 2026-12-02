import Testing
import GameCore

@Test func artworkIDsAreStableUniqueAndIndependentOfDeckCopies() {
    let suits: [CardSuit] = [.hearts, .diamonds, .clubs, .spades]
    let suitIDs = ["hearts", "diamonds", "clubs", "spades"]
    let expected = suitIDs.flatMap { suit in (1...13).map { "\(suit)-\($0)" } } + ["joker"]
    let deck = DeckConfiguration(standardDecks: 1, jokers: 1).makeCards()
    #expect(deck.map(\.faceArtworkID) == expected)
    #expect(Set(deck.map(\.faceArtworkID)).count == 53)
    for suit in suits {
        let queen = PlayingCard.standard(rank: .queen, suit: suit)
        #expect(queen.faceAccessibilityName == "Queen of \(suit.rawValue)")
    }
    #expect(PlayingCard.joker.faceAccessibilityName == "Joker")
    #expect(DeckConfiguration().makeCards().filter { $0.faceArtworkID == "joker" }.count == 4)
}

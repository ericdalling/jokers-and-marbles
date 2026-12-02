extension PlayingCard {
    /// Identifies artwork only. The deck and its Codable representation remain independent of presentation.
    public var faceArtworkID: String {
        switch self {
        case .joker: "joker"
        case let .standard(rank, suit): "\(suit.rawValue)-\(rank.rawValue)"
        }
    }

    public var faceAccessibilityName: String {
        switch self {
        case .joker: return "Joker"
        case let .standard(rank, suit):
            let words: [CardRank: String] = [.ace: "Ace", .jack: "Jack", .queen: "Queen", .king: "King"]
            return "\(words[rank] ?? String(rank.rawValue)) of \(suit.rawValue)"
        }
    }
}

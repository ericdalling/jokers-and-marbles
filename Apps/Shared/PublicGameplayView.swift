import SwiftUI
import GameCore

struct PublicGameplayView: View {
    let state: PublicSession
    let connected: Set<UUID>
    @State private var drawing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let colors: [Color] = [.red, .blue, .green, .yellow, .purple, .orange]
    private var active: Int { state.presentingMove ? (state.lastMove?.seat ?? state.activeSeat ?? 0) : (state.activeSeat ?? 0) }
    private func member(_ seat: Int) -> LobbyMember? {
        guard state.seats.indices.contains(seat) else { return nil }
        return state.members.first { $0.id == state.seats[seat] }
    }
    private func cardLabel(_ card: PlayingCard) -> String {
        switch card {
        case .joker: return "Joker"
        case .standard(let rank, let suit):
            let ranks = [1: "A", 11: "J", 12: "Q", 13: "K"]
            let suits: [CardSuit: String] = [.hearts: "♥", .diamonds: "♦", .clubs: "♣", .spades: "♠"]
            return (ranks[rank.rawValue] ?? String(rank.rawValue)) + (suits[suit] ?? "")
        }
    }
    private func badge(_ player: LobbyMember, active: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: player.isBot ? "cpu" : "person.fill")
            Text(player.name).font(.system(.headline, design: .serif)).lineLimit(1).truncationMode(.tail)
        }.font(.headline).padding(.horizontal, 12).padding(.vertical, 6)
            .background(Color(red: 0.16, green: 0.095, blue: 0.06).opacity(0.92), in: Capsule())
            .overlay(Capsule().strokeBorder(colors[player.color], lineWidth: 2))
            .shadow(color: colors[player.color].opacity(active ? 0.9 : 0), radius: 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(player.name)
            .accessibilityValue(active ? "Current turn" : "")
    }
    private func drawStack(count: Int) -> some View {
        ZStack {
            // Suggest the height of the public draw pile without exposing card faces.
            ForEach(0..<min(5, max(0, count - 1)), id: \.self) { layer in
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(red: 0.83, green: 0.74, blue: 0.57))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(.black.opacity(0.65), lineWidth: 0.75)
                    }
                    .offset(x: CGFloat(layer - 5), y: CGFloat(7 - layer))
                    .accessibilityHidden(true)
            }
            PremiumCardBack()
                .offset(x: drawing ? 12 : 0, y: drawing ? -6 : 0)
        }
        .frame(width: 82, height: 116)
        .shadow(color: .black.opacity(0.62), radius: 6, y: 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Face-down draw pile")
        .accessibilityValue("\(count) cards")
    }

    private func emptyCardSlot() -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(.black.opacity(0.2))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color(red: 0.87, green: 0.75, blue: 0.49).opacity(0.65),
                                  style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            .frame(width: 82, height: 116)
            .overlay(Text("Empty").font(.system(size: 16)).lineLimit(1))
    }

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    PremiumLogo()
                    Divider()
                    Text("\(state.capacity) Players").font(.headline)
                    Text(state.individual ? "Individual game" : "\(state.capacity / 2) Teams")
                    ForEach(0..<state.capacity, id: \.self) { seat in
                        if let player = member(seat), state.individual || seat < state.capacity / 2 {
                            HStack {
                                JewelMarble(color: colors[player.color]).frame(width: 24, height: 24)
                                if let partner = state.members.first(where: { $0.id == player.partner }) {
                                    JewelMarble(color: colors[partner.color]).frame(width: 24, height: 24)
                                }
                                Text(player.name + (state.members.first(where: { $0.id == player.partner }).map { " + " + $0.name } ?? "")).font(.caption).lineLimit(2)
                            }
                        }
                    }
                    Divider()
                    Label("Cards", systemImage: "rectangle.on.rectangle").font(.headline)
                    Text("Draw pile: \(state.drawCount ?? 0)")
                    Text("Discard: " + (state.discard.map(cardLabel) ?? "Empty"))
                }.modifier(PremiumPanel()).frame(width: geo.size.width * 0.19)
                if let layout = ModularBoardLayout(playerCount: state.capacity) {
                    BoardWithSeatPanels(layout: layout) {
                        GeometryReader { board in
                            ZStack {
                                ModularBoardView(playerCount: state.capacity, activePlayer: active, gameMarbles: state.marbles,
                                    seatColors: state.seats.map { id in state.members.first { $0.id == id }?.color ?? 0 }, lastMove: state.lastMove, presentingMove: state.presentingMove, elapsedMoveMS: state.elapsedMoveMS, receivedAt: state.receivedAt)
                                VStack(spacing: 8) {
                                    if state.capacity >= 4 { PremiumLogo().frame(maxWidth: board.size.width * 0.34) }
                                    HStack(spacing: 20) {
                                        VStack {
                                            if let count = state.drawCount, count > 0 {
                                                drawStack(count: count)
                                            } else {
                                                emptyCardSlot()
                                            }
                                            Text("Draw pile").font(.caption2)
                                        }
                                        VStack {
                                            if let card = state.discard {
                                                PremiumCardView(card: card).frame(width: 82, height: 116)
                                            } else {
                                                emptyCardSlot()
                                            }
                                            Text("Discard").font(.caption2)
                                        }
                                    }
                                }.scaleEffect(min(1, layout.scale(in: board.size) * 2.1))
                            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    } panel: { seat in
                        if let player = member(seat) {
                            badge(player, active: seat == active)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("CURRENT TURN").font(.caption)
                    if let player = member(active) { badge(player, active: true) }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Last Move").font(.headline)
                        if let move = state.lastMove {
                            Text(member(move.seat)?.name ?? "Player")
                            Text(cardLabel(move.card))
                            ForEach(move.bumpedMarbles(after: state.marbles), id: \.self) { index in
                                let marble = state.marbles[index]
                                let name = member(marble.seat)?.name ?? "Player"
                                Label("\(name): bumped to " + marble.position.bumpDestinationLabel,
                                      systemImage: "arrow.uturn.backward.circle.fill")
                                    .font(.caption).foregroundStyle(.yellow)
                            }
                        } else { Text("No moves yet"); Text("The game is ready.").font(.caption) }
                        Divider()
                        Text("Next").font(.headline)
                        if state.winner == nil {
                            ForEach(1...min(2, state.capacity - 1), id: \.self) { offset in
                                Text(member((active + offset) % state.capacity)?.name ?? "")
                            }
                        }
                    }.modifier(PremiumPanel())
                }.frame(width: geo.size.width * 0.19)
            }
        }
        .task(id: state.revision) {
            guard !state.presentingMove, state.lastMove != nil, state.winner == nil, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.35)) { drawing = true }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeIn(duration: 0.25)) { drawing = false }
        }
    }
}

extension MarblePosition {
    var bumpDestinationLabel: String {
        switch self {
        case .start: "Start"
        case .home: "Home"
        case .track: "In Spot"
        }
    }
}

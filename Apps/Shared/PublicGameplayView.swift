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
    private var ivory: Color { Color(red: 0.98, green: 0.89, blue: 0.73) }
    private var espresso: Color { Color(red: 0.16, green: 0.095, blue: 0.06) }

    private func portrait(_ player: LobbyMember, size: CGFloat) -> some View {
        Image(systemName: player.isBot ? "cpu" : "person.fill")
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(ivory)
            .frame(width: size, height: size)
            .background(colors[player.color].opacity(0.25), in: Circle())
            .overlay(Circle().strokeBorder(colors[player.color], lineWidth: 1.5))
            .accessibilityHidden(true)
    }

    private func badge(_ player: LobbyMember, active: Bool) -> some View {
        HStack(spacing: 6) {
            portrait(player, size: 22)
            Text(player.name).font(.system(.headline, design: .serif)).lineLimit(1).truncationMode(.tail)
        }.foregroundStyle(ivory).padding(.horizontal, 12).padding(.vertical, 5)
            .background(active ? colors[player.color].opacity(0.28) : espresso.opacity(0.92), in: Capsule())
            .overlay(Capsule().strokeBorder(active ? ivory : colors[player.color], lineWidth: 2))
            .shadow(color: colors[player.color].opacity(active ? 0.9 : 0), radius: 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(player.name)
            .accessibilityValue(active ? "Current turn" : "")
    }

    private func currentTurn(_ player: LobbyMember) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("CURRENT TURN", systemImage: "chevron.right.circle.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(ivory)
            HStack(spacing: 8) {
                portrait(player, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(player.name)
                        .font(.system(.title3, design: .serif).weight(.semibold))
                        .lineLimit(2).truncationMode(.tail)
                    if !state.individual, let partner = state.members.first(where: { $0.id == player.partner }) {
                        Text("With " + partner.name).font(.caption).lineLimit(1)
                    }
                }
                .foregroundStyle(ivory)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            LinearGradient(colors: [colors[player.color].opacity(0.40), espresso],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ivory.opacity(0.75), lineWidth: 1.5))
        .shadow(color: colors[player.color].opacity(0.65), radius: 7)
        .accessibilityElement(children: .combine)
    }
    // Keep all table depth within the existing card footprint so it can't
    // cover a route. Only the visible top card ever uses face artwork.
    private func tableStack<Face: View>(depth: CGFloat, @ViewBuilder face: () -> Face) -> some View {
        ZStack(alignment: .top) {
            if depth > 0 {
                RoundedRectangle(cornerRadius: 6)
                    .fill(.black.opacity(0.65))
                    .frame(width: 76, height: 106)
                    .offset(y: 10)
                    .blur(radius: 4)
                RoundedRectangle(cornerRadius: 6)
                    .fill(LinearGradient(colors: [
                        Color(red: 0.94, green: 0.87, blue: 0.74),
                        Color(red: 0.57, green: 0.44, blue: 0.30),
                        Color(red: 0.25, green: 0.16, blue: 0.09)
                    ], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.black.opacity(0.5), lineWidth: 1))
                    .frame(width: 76, height: 106)
                    .offset(y: depth)
                // The edge bands sit below the face, within the same footprint.
                // Their count follows the visible pile depth, not private cards.
                ForEach(0..<Int(depth / 2), id: \.self) { layer in
                    Capsule()
                        .fill(espresso.opacity(0.65))
                        .frame(width: 66, height: 0.75)
                        .offset(y: 106 + CGFloat(layer) * 2)
                        .accessibilityHidden(true)
                }
            }
            face().frame(width: 76, height: 106)
        }
        .frame(width: 82, height: 116, alignment: .top)
        .clipped()
    }

    private func drawStack(count: Int) -> some View {
        tableStack(depth: min(10, CGFloat(count - 1))) {
            PremiumCardBack()
                .offset(x: drawing ? 3 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Face-down draw pile")
        .accessibilityValue("\(count) cards")
    }

    private func pileLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color(red: 0.98, green: 0.89, blue: 0.73))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.black.opacity(0.65), in: Capsule())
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
                                            pileLabel("Draw pile")
                                        }
                                        VStack {
                                            if let card = state.discard {
                                                tableStack(depth: 2) { PremiumCardView(card: card) }
                                            } else {
                                                emptyCardSlot()
                                            }
                                            pileLabel("Discard")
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
                    if let player = member(active) { currentTurn(player) }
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

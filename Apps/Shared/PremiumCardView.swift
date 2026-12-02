import SwiftUI
import GameCore

struct PremiumCardView: View {
    let card: PlayingCard
    var body: some View {
        #if DEBUG && CARD_FACE_BASELINE && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--baseline-card-face") {
            BaselinePremiumCardView(card: card)
        } else {
            artwork
        }
        #else
        artwork
        #endif
    }

    private var artwork: some View {
        GeometryReader { geometry in
            Image("card-face-\(card.faceArtworkID)")
                .resizable()
                .scaledToFit()
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .shadow(color: .black.opacity(0.45), radius: 3, x: 1, y: 3)
        .accessibilityLabel(card.faceAccessibilityName)
    }
}

struct PremiumCardBack: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.04, green: 0.12, blue: 0.28))
                Canvas { context, size in
                    let step = max(4, size.width / 7)
                    for row in 0..<12 {
                        for col in 0..<8 {
                            let x = CGFloat(col) * step
                            let y = CGFloat(row) * step
                            var diamond = Path()
                            diamond.move(to: CGPoint(x: x, y: y-step/2))
                            diamond.addLine(to: CGPoint(x: x+step/2, y: y))
                            diamond.addLine(to: CGPoint(x: x, y: y+step/2))
                            diamond.addLine(to: CGPoint(x: x-step/2, y: y))
                            diamond.closeSubpath()
                            context.stroke(diamond, with: .color(.white.opacity(0.22)), lineWidth: 0.6)
                        }
                    }
                }.padding(5).clipped()
                RoundedRectangle(cornerRadius: 5).strokeBorder(Color(red: 0.87, green: 0.75, blue: 0.49), lineWidth: 1.5).padding(3)
                Image(systemName: "suit.spade.fill").font(.system(size: geo.size.width * 0.35)).foregroundStyle(Color(red: 0.94, green: 0.85, blue: 0.65))
            }
        }.shadow(color: .black.opacity(0.5), radius: 3, y: 3).accessibilityLabel("Face-down card")
    }
}

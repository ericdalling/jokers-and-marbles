import CoreGraphics
import Foundation
import GameCore

struct ModularBoardLayout {
    let playerCount: Int
    let centerX: CGFloat
    let centerY: CGFloat
    let halfWidth: CGFloat
    let halfHeight: CGFloat

    init?(playerCount: Int) {
        self.playerCount = playerCount
        if let assembly = BoardAssembly.forSeats(playerCount) {
            centerX = CGFloat(assembly.centerX)
            centerY = CGFloat(assembly.centerY)
            halfWidth = CGFloat(assembly.halfWidth)
            halfHeight = CGFloat(assembly.halfHeight)
        } else if playerCount == 3 {
            // Keep rendering existing fixed three-seat sessions.
            centerX = 634
            centerY = 485 / tan(.pi / 3) + 193
            halfWidth = 970 / (2 * sin(.pi / 3)) + 225
            halfHeight = halfWidth
        } else {
            return nil
        }
    }

    func scale(in size: CGSize) -> CGFloat {
        min(size.width / (2 * halfWidth), size.height / (2 * halfHeight))
    }

    func angle(for seat: Int) -> Double {
        .pi + Double(seat) * 2 * .pi / Double(playerCount)
    }
}

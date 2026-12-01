import SwiftUI

/// Allocates identity rails before offering the remaining space to the board renderer.
struct BoardWithSeatPanels<Board: View, Panel: View>: View {
    let layout: ModularBoardLayout
    @ViewBuilder let board: () -> Board
    @ViewBuilder let panel: (Int) -> Panel

    private let gap: CGFloat = 10
    #if os(tvOS)
    private let railWidth: CGFloat = 180
    private let railHeight: CGFloat = 54
    #else
    private let railWidth: CGFloat = 110
    private let railHeight: CGFloat = 38
    #endif

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let sideSpace = CGSize(width: max(0, size.width - 2 * (railWidth + gap)), height: size.height)
            let rowSpace = CGSize(width: size.width, height: max(0, size.height - 2 * (railHeight + gap)))
            let sideScale = layout.scale(in: sideSpace)
            let rowScale = layout.scale(in: rowSpace)
            let sides = sideScale > rowScale
            let scale = max(sideScale, rowScale)
            let boardWidth = 2 * layout.halfWidth * scale
            let boardHeight = 2 * layout.halfHeight * scale
            let seats = splitSeats(sides: sides)
            let arrangement = sides ? AnyLayout(HStackLayout(spacing: gap)) : AnyLayout(VStackLayout(spacing: gap))
            arrangement {
                rail(seats.0, sides: sides)
                board().frame(width: boardWidth, height: boardHeight)
                rail(seats.1, sides: sides)
            }
            .frame(width: sides ? nil : max(boardWidth, min(size.width, railWidth * 3)),
                   height: sides ? boardHeight : nil)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func rail(_ seats: [Int], sides: Bool) -> some View {
        let arrangement = sides ? AnyLayout(VStackLayout(spacing: gap)) : AnyLayout(HStackLayout(spacing: gap))
        return arrangement {
            ForEach(seats, id: \.self) { seat in
                panel(seat).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.frame(width: sides ? railWidth : nil, height: sides ? nil : railHeight)
    }

    private func splitSeats(sides: Bool) -> ([Int], [Int]) {
        let anchors = (0..<layout.playerCount).map { seat in
            let angle = layout.angle(for: seat)
            return (seat: seat, x: Int((sin(angle) * 1000).rounded()), y: Int((-cos(angle) * 1000).rounded()))
        }
        let sorted = anchors.sorted {
            sides ? ($0.x, $0.y) < ($1.x, $1.y) : ($0.y, $0.x) < ($1.y, $1.x)
        }
        let middle = sorted.count / 2
        func along(_ a: (seat: Int, x: Int, y: Int), _ b: (seat: Int, x: Int, y: Int)) -> Bool {
            sides ? (a.y, a.x) < (b.y, b.x) : (a.x, a.y) < (b.x, b.y)
        }
        return (sorted.prefix(middle).sorted(by: along).map(\.seat),
                sorted.dropFirst(middle).sorted(by: along).map(\.seat))
    }
}

//
//  BlockGridView.swift
//  SwiftUI2048_AI
//
//  Created by Trần Lý Nhật Hào on 12/5/25.
//
//  Motion, as on the web board: cubes slide to their cells; the two cubes of
//  a merge meet in one cell and the doubled cube is pressed down over them;
//  the new cube is set down once the slide has landed. With Reduce Motion the
//  cubes jump and only the new and doubled cubes fade in.
//

import SwiftUI

/// Scales a cube about its own centre. Each cube's view fills the board (it is
/// placed with `position`), so a plain `scaleEffect` would scale about the
/// board's centre instead.
private struct AnchoredScale: ViewModifier {

    let scale: CGFloat
    let anchor: UnitPoint

    func body(content: Content) -> some View {
        content.scaleEffect(scale, anchor: anchor)
    }

}

struct BlockGridView : View {

    typealias SupportingMatrix = BlockMatrix<IdentifiedBlock>

    let matrix: Self.SupportingMatrix
    /// Tiles taken up by the last move's merges, at the cell they merged into.
    var absorbed: [IndexedBlock<IdentifiedBlock>] = []
    /// Seconds a cube takes to slide one move; 0 draws each position without motion.
    var slide: TimeInterval = GameLogic.AISpeed.normal.slide
    /// True while the board holds a fresh deal: its cubes come in one after another.
    var dealing = false
    /// Edge length of the whole board, in points.
    var side: CGFloat = 320

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Motion { case slide(TimeInterval), fade, none }

    private var motion: Motion {
        if slide <= 0 { return .none }
        return reduceMotion ? .fade : .slide(slide)
    }

    /// The board's ease-out (`--ease-out` on the web).
    private static func easeOut(_ duration: TimeInterval) -> Animation {
        .timingCurve(0.16, 1, 0.3, 1, duration: duration)
    }

    /// A critically damped spring that covers 95 % of the way in `slide`
    /// seconds; unlike a curve it keeps its speed when the next move retargets it.
    private var slideAnimation: Animation? {
        guard case .slide(let s) = motion else { return nil }
        return .spring(response: s / 0.755, dampingFraction: 1)
    }

    private var spacing: CGFloat { max(6, side * 0.03) }
    private var blockSize: CGFloat { (side - 5 * spacing) / 4 }

    private func center(_ index: IndexedBlock<IdentifiedBlock>.Index) -> CGPoint {
        CGPoint(
            x: CGFloat(index.0) * (blockSize + spacing) + blockSize / 2 + spacing,
            y: CGFloat(index.1) * (blockSize + spacing) + blockSize / 2 + spacing
        )
    }

    // MARK: Cubes

    private struct Placed: Identifiable {
        let block: IdentifiedBlock
        let index: IndexedBlock<IdentifiedBlock>.Index
        /// Taken up by a merge: drawn under the doubled cube until it goes.
        let taken: Bool
        /// Order in a fresh deal.
        let order: Int
        var id: Int { block.id }
    }

    /// The cubes on the board, then the ones the last merges took up. Ids never
    /// repeat: a doubled cube is a new tile, and taken tiles leave the matrix.
    private var placed: [Placed] {
        let live = matrix.flatten.enumerated().map {
            Placed(block: $0.element.item, index: $0.element.index, taken: false, order: $0.offset)
        }
        let gone = absorbed.map {
            Placed(block: $0.item, index: $0.index, taken: true, order: 0)
        }
        return live + gone
    }

    private var mergeCells: Set<Int> {
        Set(absorbed.map { $0.index.0 * 4 + $0.index.1 })
    }

    /// How a cube arrives: a new cube is set down after the slide, a doubled
    /// cube is pressed down just before its two halves stop.
    private func entrance(merged: Bool, order: Int, anchor: UnitPoint) -> AnyTransition {
        switch motion {
        case .none:
            return .identity
        case .fade:
            return AnyTransition.opacity.animation(.easeOut(duration: 0.18))
        case .slide(let s):
            let lift: CGFloat = merged ? 1.07 : 1.06
            let delay = dealing ? Double(order) * 0.04 : (merged ? s * 0.85 : s)
            return AnyTransition.opacity
                .combined(with: .modifier(active: AnchoredScale(scale: lift, anchor: anchor),
                                          identity: AnchoredScale(scale: 1, anchor: anchor)))
                .animation(Self.easeOut(0.18).delay(delay))
        }
    }

    /// Cubes leave only for a new game, faster than they came. A taken cube
    /// is hidden under its doubled cube, so it goes at once.
    private func exit(taken: Bool) -> AnyTransition {
        if taken { return AnyTransition.identity.animation(nil) }
        if case .none = motion { return .identity }
        return AnyTransition.opacity.animation(.easeOut(duration: 0.16))
    }

    private func cube(_ p: Placed) -> some View {
        let position = center(p.index)
        let anchor = UnitPoint(x: position.x / side, y: position.y / side)
        let merged = !p.taken && mergeCells.contains(p.index.0 * 4 + p.index.1)
        return BlockView(block: p.block, side: blockSize)
            .frame(width: blockSize, height: blockSize, alignment: .center)
            .position(x: position.x, y: position.y)
            .zIndex(p.taken ? 500 : 1000)
            .transition(.asymmetric(insertion: entrance(merged: merged, order: p.order, anchor: anchor),
                                    removal: exit(taken: p.taken)))
    }

    private func well(at index: IndexedBlock<IdentifiedBlock>.Index) -> some View {
        let position = center(index)
        return BlockView.blank(side: blockSize)
            .frame(width: blockSize, height: blockSize, alignment: .center)
            .position(x: position.x, y: position.y)
    }

    /// Changes whenever a tile appears, moves or merges; drives the slide.
    private var layoutKey: [Int] {
        matrix.flatten.map { $0.item.id &* 64 &+ $0.index.0 &* 8 &+ $0.index.1 }
    }

    private func cellLabel(col: Int, row: Int) -> String {
        if let block = matrix[(col, row)] {
            return "Row \(row + 1), column \(col + 1): \(block.number)"
        }
        return "Row \(row + 1), column \(col + 1): empty"
    }

    var body: some View {
        ZStack {
            // Empty wells, which also carry the cell labels for VoiceOver:
            ForEach(0..<4) { x in
                ForEach(0..<4) { y in
                    self.well(at: (x, y))
                        .accessibilityElement()
                        .accessibilityLabel(cellLabel(col: x, row: y))
                }
            }
            .zIndex(1)

            // Cubes:
            ForEach(placed) { self.cube($0) }
                .accessibilityHidden(true)
                .animation(slideAnimation, value: layoutKey)
        }
        .frame(width: side, height: side, alignment: .center)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Palette.feltDeep)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Palette.feltLine, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Board")
    }

}

#if DEBUG
struct BlockGridView_Previews : PreviewProvider {

    static var matrix: BlockGridView.SupportingMatrix {
        var _matrix = BlockGridView.SupportingMatrix()
        _matrix.place(IdentifiedBlock(id: 1, number: 2), to: (2, 0))
        _matrix.place(IdentifiedBlock(id: 2, number: 2), to: (3, 0))
        _matrix.place(IdentifiedBlock(id: 3, number: 8), to: (1, 1))
        _matrix.place(IdentifiedBlock(id: 4, number: 4), to: (2, 1))
        _matrix.place(IdentifiedBlock(id: 5, number: 512), to: (3, 3))
        _matrix.place(IdentifiedBlock(id: 6, number: 1024), to: (2, 3))
        _matrix.place(IdentifiedBlock(id: 7, number: 16), to: (0, 3))
        _matrix.place(IdentifiedBlock(id: 8, number: 8), to: (1, 3))
        return _matrix
    }

    static var previews: some View {
        BlockGridView(matrix: matrix, side: 400)
            .padding()
            .background(Palette.felt)
            .previewLayout(.sizeThatFits)
    }

}
#endif

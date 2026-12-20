//
//  BlockView.swift
//  SwiftUI2048_AI
//
//  Created by Trần Lý Nhật Hào on 12/5/25.
//

import SwiftUI

/// One cell of the board: an ivory doubling cube, or an empty well in the felt.
struct BlockView : View {

    // A tile's number never changes: a merge makes a new tile (see GameLogic),
    // so the numeral needs no transition of its own.
    fileprivate let number: Int?

    /// Edge length of the cell, in points.
    let side: CGFloat

    init(block: IdentifiedBlock, side: CGFloat) {
        self.number = block.number
        self.side = side
    }

    fileprivate init(side: CGFloat) {
        self.number = nil
        self.side = side
    }

    static func blank(side: CGFloat) -> Self {
        return self.init(side: side)
    }

    /// Numeral size from the cell, as on the web board.
    fileprivate func fontSize(for text: String) -> CGFloat {
        switch text.count {
        case ...2: return side * 0.44
        case 3: return side * 0.36
        case 4: return side * 0.29
        default: return side * 0.235
        }
    }

    private var corner: CGFloat { side * 0.14 }

    // MARK: Body

    var body: some View {
        if let number = number {
            let style = Palette.tile(number)
            let text = String(number)
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(style.face)
                    .shadow(color: Color.black.opacity(0.32), radius: 1.5, x: 0, y: 2)
                    .shadow(color: Color.black.opacity(0.28), radius: 6, x: 0, y: 5)
                if style.ring {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(Palette.brass.opacity(0.55), lineWidth: 2)
                }
                Text(text)
                    .font(Typeface.serif(fontSize(for: text), .heavy))
                    .foregroundColor(style.numeral)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, side * 0.06)
            }
        } else {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Palette.feltWell)
        }
    }

}

// MARK: - Previews

#if DEBUG
struct BlockView_Previews : PreviewProvider {

    static var previews: some View {
        Group {
            ForEach((1...14).map { Int(pow(2, Double($0))) }, id: \.self) { i in
                BlockView(block: IdentifiedBlock(id: 0, number: i), side: 90)
                    .frame(width: 90, height: 90)
                    .padding(8)
                    .background(Palette.feltDeep)
                    .previewLayout(.sizeThatFits)
            }

            BlockView.blank(side: 90)
                .frame(width: 90, height: 90)
                .previewLayout(.sizeThatFits)
        }
    }

}
#endif

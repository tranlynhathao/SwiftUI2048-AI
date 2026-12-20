//
//  GameView.swift
//  SwiftUI2048_AI
//
//  Created by Trần Lý Nhật Hào on 12/5/25.
//
//  An open backgammon case: the board on the left table, the engine on the
//  right, joined by a brass-hinged bar. On narrow screens the case folds and
//  the engine table follows the board.
//

import SwiftUI

extension GameLogic.Direction {
    var arrowSymbol: String {
        switch self {
        case .up: return "arrow.up"
        case .right: return "arrow.right"
        case .down: return "arrow.down"
        case .left: return "arrow.left"
        }
    }

    /// The board edge a move goes toward.
    var edge: Alignment {
        switch self {
        case .up: return .top
        case .right: return .trailing
        case .down: return .bottom
        case .left: return .leading
        }
    }

    /// One point toward that edge.
    var unit: CGSize {
        switch self {
        case .up: return CGSize(width: 0, height: -1)
        case .right: return CGSize(width: 1, height: 0)
        case .down: return CGSize(width: 0, height: 1)
        case .left: return CGSize(width: -1, height: 0)
        }
    }
}

// MARK: - Motion

/// The board's ease-out (`--ease-out` on the web), for things that arrive.
private func easeOut(_ duration: TimeInterval) -> Animation {
    .timingCurve(0.16, 1, 0.3, 1, duration: duration)
}

/// Presses a control in a little under the finger or pointer. Reduce Motion
/// keeps only the style's own pressed tint.
private struct PressScale: ViewModifier {
    let pressed: Bool
    var scale: CGFloat = 0.97
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed && !reduceMotion ? scale : 1)
            .animation(easeOut(0.14), value: pressed)
    }
}

/// No decoration of its own, only the press: for chips and depth cubes.
private struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PressScale(pressed: configuration.isPressed, scale: scale))
    }
}

/// Brings a line of the game-over card up after the last move has landed.
private struct Rise: ViewModifier {
    let delay: TimeInterval
    let animated: Bool
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown || !animated ? 1 : 0)
            .offset(y: shown || !animated || reduceMotion ? 0 : 6)
            .onAppear {
                guard animated else { return }
                withAnimation(easeOut(0.26).delay(delay)) { shown = true }
            }
    }
}

// MARK: - Buttons

/// Inked ivory: the primary action. Turns brass while the engine is playing.
private struct IvoryButtonStyle: ButtonStyle {
    var engaged = false
    var fill = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typeface.sans(16, .semibold))
            .foregroundColor(engaged ? Palette.walnut900 : Palette.ink)
            .padding(.horizontal, 18)
            .frame(maxWidth: fill ? .infinity : nil, minHeight: 44)
            .background(Capsule().fill(engaged ? Palette.brass : Palette.ivory))
            .shadow(color: Color.black.opacity(0.3), radius: 2, x: 0, y: 2)
            .animation(.easeOut(duration: 0.14), value: engaged)
            .contentShape(Capsule())
            .modifier(PressScale(pressed: configuration.isPressed))
    }
}

/// An uninked outline on the felt, for the secondary actions.
private struct GhostButtonStyle: ButtonStyle {
    var fill = false
    func makeBody(configuration: Configuration) -> some View {
        GhostBody(configuration: configuration, fill: fill)
    }

    private struct GhostBody: View {
        let configuration: ButtonStyleConfiguration
        let fill: Bool
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            configuration.label
                .font(Typeface.sans(15, .semibold))
                .foregroundColor(Palette.ivory.opacity(isEnabled ? 1 : 0.42))
                .padding(.horizontal, 14)
                .frame(maxWidth: fill ? .infinity : nil, minHeight: 44)
                .background(Capsule().fill(Palette.ivory.opacity(configuration.isPressed ? 0.12 : 0)))
                .overlay(Capsule().strokeBorder(Palette.ivory.opacity(isEnabled ? 0.55 : 0.18), lineWidth: 1.5))
                .contentShape(Capsule())
                .modifier(PressScale(pressed: configuration.isPressed))
        }
    }
}

/// A backgammon point lying on its side, `length` of the available width.
private struct PointShape: Shape {
    var length: CGFloat
    var animatableData: CGFloat {
        get { length }
        set { length = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width * max(0, min(1, length))
        guard width > 0.5 else { return path }
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + width, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - The read (ranked moves)

/// The engine's ranking of the four moves, ready to draw.
private struct Read {
    enum Mode { case next, last, none }
    struct Row {
        let direction: GameLogic.Direction
        let rank: Int?          // 1-based, nil when blocked or not ranked
        let length: CGFloat     // 0...1 point length
        let value: String       // "best", "−0.18%", "blocked" or ""
        let isBest: Bool
        let isLegal: Bool
        let spoken: String
    }

    let mode: Mode
    let rows: [Row]
    let caption: String
    let summary: String

    static let order: [GameLogic.Direction] = [.up, .right, .down, .left]

    /// Point length for a move `gap` below the best, on a log scale:
    /// within 0.01% is long, 100% is a stub.
    static func length(gap: Double) -> CGFloat {
        let l = log10(min(1, max(gap, 1e-4)))
        return CGFloat(0.94 - ((l + 4) / 4) * 0.88)
    }

    static func gapText(_ gap: Double) -> String {
        let pct = gap * 100
        if pct < 0.01 { return "<0.01%" }
        let digits = pct < 1 ? 2 : pct < 10 ? 1 : 0
        return "−" + String(format: "%.\(digits)f%%", pct)
    }

    init(game: GameLogic) {
        let current = game.currentBoard
        let analysis = game.analysis
        let mode: Mode
        if let a = analysis, a.board == current {
            mode = .next
        } else if analysis != nil && game.isAIModeEnabled {
            mode = .last
        } else {
            mode = .none
        }
        self.mode = mode

        let legalNow = Set(Read.order.filter { game.isLegal($0) })
        let ranked = mode == .none ? [] : (analysis?.ranked.map { $0.direction } ?? [])
        let top = mode == .none ? 0 : Double(analysis?.ranked.first?.score ?? 0)

        rows = Read.order.map { dir in
            let isLegal = mode == .last ? ranked.contains(dir) : legalNow.contains(dir)
            guard let a = analysis, mode != .none, let rank = ranked.firstIndex(of: dir),
                  let score = a.scores[dir] else {
                return Row(direction: dir, rank: nil, length: 0,
                           value: isLegal ? "" : "blocked", isBest: false, isLegal: isLegal,
                           spoken: isLegal ? "" : ", blocked")
            }
            let isBest = dir == a.best
            let gap = top > 0 ? max(0, 1 - Double(score) / top) : 0
            return Row(direction: dir, rank: rank + 1,
                       length: isBest ? 1 : Read.length(gap: gap),
                       value: isBest ? "best" : Read.gapText(gap),
                       isBest: isBest, isLegal: isLegal,
                       spoken: isBest ? ", the engine's choice" : ", ranked \(rank + 1) of \(ranked.count)")
        }

        switch mode {
        case .last: caption = "For the move just played"
        case .next: caption = "For the position on the board"
        case .none:
            caption = game.isGameOver ? "No moves left"
                : !game.isAIAvailable ? "" : "Searching…"
        }

        if let a = analysis, mode != .none, !ranked.isEmpty {
            let depth = a.depths.values.max() ?? 0
            let call: String
            if ranked.count > 1, top > 0, let second = a.scores[ranked[1]] {
                let margin = 1 - Double(second) / top
                call = margin < 0.001 ? "A close call." : margin < 0.01 ? "A clear preference." : "A decisive choice."
            } else {
                call = "Only one move is open."
            }
            let time = a.milliseconds < 1 ? "under 1"
                : a.milliseconds < 10 ? String(format: "%.1f", a.milliseconds)
                : Int(a.milliseconds.rounded()).formatted()
            summary = "\(call) Searched \(depth) \(depth == 1 ? "move" : "moves") ahead, "
                + "\(a.states.formatted()) positions in \(time) ms."
        } else if !game.isAIAvailable {
            summary = "The engine could not reserve memory for its search, so it is off."
        } else {
            summary = ""
        }
    }
}

// MARK: - Game view

struct GameView : View {

#if DEBUG
    /// Lays the folded case out without its scroll view, so it can be rendered to an image.
    static var snapshotMode = false
#endif

    @State private var ignoreGesture = false
    /// The board's lean toward a refused move, in points.
    @State private var lean: CGSize = .zero
    /// With Reduce Motion a refused move shows its edge in brass instead.
    @State private var refusedEdgeShown = false
    @State private var refusedEdge: GameLogic.Direction = .up
    @EnvironmentObject var gameLogic: GameLogic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let rim: CGFloat = 14

    private var isSnapshot: Bool {
#if DEBUG
        return GameView.snapshotMode
#else
        return false
#endif
    }

    private var isTouch: Bool {
#if os(macOS) || targetEnvironment(macCatalyst)
        return false
#else
        return true
#endif
    }

    private var swipe: some Gesture {
        let threshold: CGFloat = 24
        return DragGesture(minimumDistance: 12)
            .onChanged { v in
                guard !self.ignoreGesture else { return }
                guard abs(v.translation.width) > threshold ||
                    abs(v.translation.height) > threshold else { return }
                self.ignoreGesture = true
                let horizontal = abs(v.translation.width) > abs(v.translation.height)
                let direction: GameLogic.Direction = horizontal
                    ? (v.translation.width > 0 ? .right : .left)
                    : (v.translation.height > 0 ? .down : .up)
                self.gameLogic.playerMove(direction)
            }
            .onEnded { _ in self.ignoreGesture = false }
    }

    // MARK: Layout

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Palette.room.edgesIgnoringSafeArea(.all)
                // The shape of the screen decides, as on the web: landscape
                // opens the case, portrait folds it. A landscape window narrower
                // than 760 pt folds too, unless it is a phone on its side.
                if geo.size.width > geo.size.height
                    && (geo.size.width >= 760 || (geo.size.height < 520 && geo.size.width >= 560)) {
                    openCase(geo.size)
                } else if isSnapshot {
                    foldedCase(geo.size).frame(maxHeight: .infinity, alignment: .top)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        foldedCase(geo.size)
                    }
                }
            }
        }
    }

    /// Wordmark size for a masthead row `width` points wide, so the wordmark
    /// and the two figures always fit without cutting the wordmark short.
    private func wordmarkSize(width: CGFloat) -> CGFloat {
        width >= 310 ? 26 : (width >= 270 ? 22 : 20)
    }

    private func engineLayout(width: CGFloat) -> EngineLayout {
        let inner = width - 52
        return inner >= 450 ? .roomy : (inner >= 330 ? .medium : .compact)
    }

    /// Landscape (a desktop window, an iPad or a phone on its side): board and
    /// engine side by side, the whole case on one screen. The board is as large
    /// as the height allows; the engine scrolls in its own half.
    private func openCase(_ size: CGSize) -> some View {
        // A phone on its side: every point of height goes to the board.
        let short = size.height < 520
        let margin: CGFloat = short ? 8 : 20
        let rim: CGFloat = short ? 8 : self.rim
        let barWidth: CGFloat = short ? 12 : 22
        let caseHeight = min(size.height - 2 * margin, 1000)
        let caseWidth = min(size.width - 2 * margin, max(1240, caseHeight * 1.7))
        let inner = caseWidth - 2 * rim - barWidth
        // The engine never takes more than half, so a narrow landscape window
        // still leaves the board its column.
        let engineWidth = min(max(inner * 0.45, short ? 300 : 400), 580, inner * 0.5)
        let playWidth = inner - engineWidth
        let pad: CGFloat = short ? 12 : 24
        let fullMast = !short && playWidth >= 440
        // What the play table spends around the board: padding, masthead, hint line.
        let around: CGFloat = short ? 2 * pad + 36 + 10
                                    : 2 * pad + (fullMast ? 98 : 44) + 18 + 38
        let boardSide = max(160, min(playWidth - 2 * pad, caseHeight - 2 * rim - around, 760))
        return HStack(spacing: 0) {
            playTable(boardSide: boardSide, fullMast: fullMast,
                      wordmark: wordmarkSize(width: playWidth - 2 * pad), pad: pad, hint: !short)
                .frame(width: playWidth)
                .frame(maxHeight: .infinity)
                .background(table)
            bar(vertical: true)
                .frame(width: barWidth)
            Group {
                if isSnapshot {
                    engineTable(layout: engineLayout(width: engineWidth))
                        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
                        .clipped()
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        engineTable(layout: engineLayout(width: engineWidth))
                    }
                }
            }
            .frame(width: engineWidth)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(table)
        }
        .padding(rim)
        .background(walnutCase(radius: short ? 14 : 22))
        .frame(width: caseWidth, height: max(0, caseHeight))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Portrait (a phone, an iPad held upright, a narrow window): the case
    /// folds and the engine follows the board. The board leaves room under it
    /// for Play and the other actions in the first screen.
    private func foldedCase(_ size: CGSize) -> some View {
        let tight = size.width < 360
        let shortScreen = size.height < 600
        let margin: CGFloat = tight ? 8 : 12
        let rim: CGFloat = tight ? 10 : self.rim
        let pad: CGFloat = 14
        let caseWidth = min(size.width - 2 * margin, 760)
        let byWidth = caseWidth - 2 * rim - 2 * pad
        let byHeight = size.height - (shortScreen ? 300 : 330)
        let boardSide = max(min(byWidth, 220), min(byWidth, byHeight, 680))
        return VStack(spacing: 0) {
            playTable(boardSide: boardSide, fullMast: false, wordmark: wordmarkSize(width: byWidth),
                      pad: pad, hint: !shortScreen)
                .frame(maxWidth: .infinity)
                .background(table)
            bar(vertical: false)
                .frame(height: 20)
            engineTable(layout: engineLayout(width: caseWidth - 2 * rim))
                .frame(maxWidth: .infinity)
                .background(table)
        }
        .padding(rim)
        .background(walnutCase(radius: 22))
        .frame(width: max(0, caseWidth))
        .padding(margin)
        .frame(maxWidth: .infinity)
    }

    private func walnutCase(radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Palette.walnut700)
            .shadow(color: Palette.walnut900.opacity(0.3), radius: 2, x: 0, y: 2)
            .shadow(color: Palette.walnut900.opacity(0.45), radius: 24, x: 0, y: 18)
    }

    private var table: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Palette.felt)
    }

    /// The walnut strip between the tables, with two brass hinges.
    private func bar(vertical: Bool) -> some View {
        ZStack {
            Palette.walnut800
            if vertical {
                VStack {
                    hinge.frame(width: 8, height: 64)
                    Spacer()
                    hinge.frame(width: 8, height: 64)
                }
                .padding(.vertical, 60)
            } else {
                HStack {
                    hinge.frame(width: 64, height: 8)
                    Spacer()
                    hinge.frame(width: 64, height: 8)
                }
                .padding(.horizontal, 48)
            }
        }
        .accessibilityHidden(true)
    }

    private var hinge: some View {
        RoundedRectangle(cornerRadius: 3).fill(Palette.brass)
    }

    // MARK: Play table

    /// The board with its masthead: the wordmark over all four figures when
    /// there is room, else one row with the score and the best.
    private func playTable(boardSide: CGFloat, fullMast: Bool, wordmark size: CGFloat,
                           pad: CGFloat, hint: Bool) -> some View {
        VStack(alignment: .leading, spacing: fullMast ? 18 : (hint ? 12 : 10)) {
            if fullMast {
                VStack(alignment: .leading, spacing: 12) {
                    wordmark(size: 40)
                    tally(compact: false)
                }
            } else {
                HStack(alignment: .center, spacing: size < 24 ? 8 : 12) {
                    wordmark(size: size)
                    Spacer(minLength: 4)
                    tally(compact: true, figure: size < 24 ? 18 : 20).fixedSize().layoutPriority(1)
                }
            }
            boardArea(side: boardSide)
                .frame(maxWidth: .infinity)
            if hint {
                Text(isTouch ? "Swipe on the board, or tap a move in the list."
                             : "Arrow keys move. Or click a move in the list.")
                    .font(Typeface.sans(14))
                    .foregroundColor(Palette.ivoryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(pad)
    }

    private func wordmark(size: CGFloat) -> some View {
        HStack(spacing: size * 0.3) {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                    .fill(Palette.ivory)
                RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                    .strokeBorder(Palette.ink.opacity(0.35), lineWidth: 1.5)
                    .padding(size * 0.08)
                Text("2048")
                    .font(Typeface.serif(size * 0.3, .heavy))
                    .foregroundColor(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(size * 0.12)
            }
            .frame(width: size * 1.1, height: size * 1.1)
            .shadow(color: Color.black.opacity(0.3), radius: 2, x: 0, y: 2)
            HStack(alignment: .firstTextBaseline, spacing: size * 0.22) {
                Text("2048").font(Typeface.serif(size, .heavy)).foregroundColor(Palette.ivory)
                Text("AI").font(Typeface.serif(size, .medium)).foregroundColor(Palette.brassHi)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("2048 AI")
        .accessibilityAddTraits(.isHeader)
    }

    private func tally(compact: Bool, figure size: CGFloat = 20) -> some View {
        HStack(alignment: .top, spacing: compact ? (size < 20 ? 12 : 18) : 26) {
            figure(gameLogic.score.formatted(), "Score", size: size)
            figure(gameLogic.bestScore.formatted(), "Best", size: size)
            if !compact {
                figure(gameLogic.moveCount.formatted(), "Moves")
                figure(gameLogic.maxTile > 0 ? String(gameLogic.maxTile) : "—", "Top tile")
            }
        }
    }

    private func figure(_ value: String, _ label: String, size: CGFloat = 20) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Typeface.serif(size, .bold).monospacedDigit())
                .foregroundColor(Palette.ivory)
                .lineLimit(1)
                .fixedSize()
            Text(label.uppercased())
                .font(Typeface.sans(11, .semibold))
                .tracking(0.6)
                .foregroundColor(Palette.ivoryInk)
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }

    private func boardArea(side: CGFloat) -> some View {
        BlockGridView(matrix: gameLogic.blockMatrix,
                      absorbed: gameLogic.absorbed,
                      slide: isSnapshot ? 0 : gameLogic.slideDuration,
                      dealing: gameLogic.moveCount == 0,
                      side: side)
            .overlay(refusedEdgeMark)
            .offset(lean)
            .overlay(hintMarker(side: side))
            .overlay(gameOverVeil)
            .highPriorityGesture(swipe, including: isTouch ? .all : .subviews)
            .frame(width: side, height: side)
            .onChange(of: gameLogic.refusedSerial) { _ in
                showRefused(gameLogic.refusedDirection)
            }
    }

    /// A move that changes nothing: the board leans 5 pt toward it and comes
    /// back (220 ms in all, as on the web), or its edge shows once in brass.
    private func showRefused(_ direction: GameLogic.Direction) {
        if reduceMotion {
            refusedEdge = direction
            withAnimation(.easeOut(duration: 0.11)) { refusedEdgeShown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
                withAnimation(.easeOut(duration: 0.25)) { refusedEdgeShown = false }
            }
        } else {
            let toward = CGSize(width: direction.unit.width * 5, height: direction.unit.height * 5)
            withAnimation(easeOut(0.088)) { lean = toward }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.088) {
                withAnimation(easeOut(0.132)) { lean = .zero }
            }
        }
    }

    private var refusedEdgeMark: some View {
        let across = refusedEdge == .up || refusedEdge == .down
        return Palette.brass
            .frame(width: across ? nil : 3, height: across ? 3 : nil)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: refusedEdge.edge)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(refusedEdgeShown ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The hint arrow comes in 8 pt inward and travels to its edge; it leaves
    /// faster than it came. Reduce Motion keeps the fade.
    private func hintTransition(_ direction: GameLogic.Direction) -> AnyTransition {
        let leave = AnyTransition.opacity.animation(.easeOut(duration: 0.16))
        if reduceMotion {
            return .asymmetric(insertion: AnyTransition.opacity.animation(.easeOut(duration: 0.26)),
                               removal: leave)
        }
        let inward = CGSize(width: -direction.unit.width * 8, height: -direction.unit.height * 8)
        return .asymmetric(insertion: AnyTransition.opacity.combined(with: .offset(inward))
                                .animation(easeOut(0.26)),
                           removal: leave)
    }

    /// A brass arrow at the edge the engine would move toward.
    @ViewBuilder
    private func hintMarker(side: CGFloat) -> some View {
        if let hint = gameLogic.hintDirection, !gameLogic.isGameOver {
            Image(systemName: hint.arrowSymbol)
                .font(.system(size: side * 0.06, weight: .bold))
                .foregroundColor(Palette.walnut900)
                .frame(width: side * 0.12, height: side * 0.12)
                .background(Circle().fill(Palette.brass))
                .shadow(color: Color.black.opacity(0.35), radius: 3, x: 0, y: 2)
                .padding(-side * 0.025)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: hint.edge)
                .allowsHitTesting(false)
                .id(hint.name)
                .transition(hintTransition(hint))
                .accessibilityLabel("Hint: move \(hint.name.lowercased())")
        }
    }

    /// The veil waits for the last move to land, then its lines come up in
    /// turn (all at once with Reduce Motion); it leaves faster than it came.
    @ViewBuilder
    private var gameOverVeil: some View {
        if gameLogic.isGameOver {
            let slide = gameLogic.slideDuration
            let wait = slide > 0 ? slide + 0.18 : 0
            let animated = !isSnapshot
            let step = reduceMotion ? 0 : 0.05
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Palette.walnut900.opacity(0.78))
                VStack(spacing: 16) {
                    Text("No moves left")
                        .font(Typeface.serif(28, .bold))
                        .foregroundColor(Palette.ivory)
                        .modifier(Rise(delay: wait + step, animated: animated))
                    HStack(alignment: .top, spacing: 22) {
                        figure(gameLogic.score.formatted(), "Score")
                        figure(String(gameLogic.maxTile), "Top tile")
                        figure(gameLogic.moveCount.formatted(), "Moves")
                        figure(formatTime(gameLogic.elapsed), "Time")
                    }
                    .modifier(Rise(delay: wait + 2 * step, animated: animated))
                    Button(action: newGame) {
                        Label("New game", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(IvoryButtonStyle())
                    .modifier(Rise(delay: wait + 3 * step, animated: animated))
                }
                .padding(20)
            }
            .transition(.asymmetric(
                insertion: AnyTransition.opacity.animation(animated ? easeOut(0.26).delay(wait) : nil),
                removal: AnyTransition.opacity.animation(.easeOut(duration: 0.16))))
        }
    }

    private func formatTime(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: Engine table

    private var stateText: (String, Bool) {
        if !gameLogic.isAIAvailable { return ("Engine unavailable", false) }
        switch gameLogic.status {
        case .gameOver: return ("Game over", false)
        case .running: return ("Playing · \(gameLogic.aiSpeed.label)", true)
        case .thinking: return (gameLogic.isAIModeEnabled ? "Playing · \(gameLogic.aiSpeed.label)" : "Thinking…", true)
        case .manual: return ("Ready", false)
        }
    }

    enum EngineLayout { case roomy, medium, compact }

    private func engineTable(layout: EngineLayout) -> some View {
        let read = Read(game: gameLogic)
        let compact = layout == .compact
        return VStack(alignment: .leading, spacing: compact ? 16 : 18) {
            HStack(alignment: .firstTextBaseline) {
                Text("The engine")
                    .font(Typeface.serif(compact ? 24 : 28, .bold))
                    .foregroundColor(Palette.ivory)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                HStack(spacing: 7) {
                    Circle()
                        .fill(stateText.1 ? Palette.brassHi : Palette.ivoryInk.opacity(0.6))
                        .frame(width: 8, height: 8)
                    Text(stateText.0)
                        .font(Typeface.sans(14))
                        .foregroundColor(Palette.ivoryInk)
                }
                .accessibilityElement(children: .combine)
            }

            actions(layout: layout)

            hairline

            readView(read, compact: compact)

            dials(stacked: layout != .roomy)

            hairline

            VStack(alignment: .leading, spacing: 6) {
                Text("Each move is valued by the engine's expected evaluation of the position after it; the percentage is how far a move falls below the best one.")
                Text("Expectimax search written in C++, running on this device.")
                if !isTouch {
                    Text("Arrows move · Space plays or pauses · S steps · H hints · N starts a new game")
                }
            }
            .font(Typeface.sans(13))
            .foregroundColor(Palette.ivoryInk)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(compact ? 16 : 26)
    }

    private var hairline: some View {
        Rectangle().fill(Palette.feltLine).frame(height: 1)
    }

    private func playButton(fill: Bool) -> some View {
        Button(action: togglePlay) {
            Label(gameLogic.isAIModeEnabled ? "Pause" : "Play",
                  systemImage: gameLogic.isAIModeEnabled ? "pause.fill" : "play.fill")
                .frame(minWidth: 96)
        }
        .buttonStyle(IvoryButtonStyle(engaged: gameLogic.isAIModeEnabled, fill: fill))
        .disabled(gameLogic.isGameOver || !gameLogic.isAIAvailable)
        .accessibilityHint("The engine plays until you pause it or make a move.")
    }

    @ViewBuilder
    private func actions(layout: EngineLayout) -> some View {
        let canStep = !gameLogic.isGameOver && !gameLogic.isAIThinking && gameLogic.isAIAvailable
        let canHint = canStep && !gameLogic.isAIModeEnabled
        switch layout {
        case .compact:
            VStack(spacing: 10) {
                playButton(fill: true)
                HStack(spacing: 10) {
                    stackedGhost("Step", "forward.end", enabled: canStep, action: gameLogic.stepAI)
                    stackedGhost("Hint", "lightbulb", enabled: canHint, action: gameLogic.requestHint)
                    stackedGhost("New game", "arrow.counterclockwise", enabled: true, action: newGame)
                }
            }
        case .medium:
            VStack(spacing: 10) {
                playButton(fill: true)
                HStack(spacing: 10) {
                    Button(action: gameLogic.stepAI) { Label("Step", systemImage: "forward.end").fixedSize() }
                        .buttonStyle(GhostButtonStyle(fill: true)).disabled(!canStep)
                    Button(action: gameLogic.requestHint) { Label("Hint", systemImage: "lightbulb").fixedSize() }
                        .buttonStyle(GhostButtonStyle(fill: true)).disabled(!canHint)
                    Button(action: newGame) { Label("New game", systemImage: "arrow.counterclockwise").fixedSize() }
                        .buttonStyle(GhostButtonStyle(fill: true))
                }
            }
        case .roomy:
            HStack(spacing: 10) {
                playButton(fill: false)
                Button(action: gameLogic.stepAI) { Label("Step", systemImage: "forward.end") }
                    .buttonStyle(GhostButtonStyle()).disabled(!canStep)
                Button(action: gameLogic.requestHint) { Label("Hint", systemImage: "lightbulb") }
                    .buttonStyle(GhostButtonStyle()).disabled(!canHint)
                Button(action: newGame) { Label("New game", systemImage: "arrow.counterclockwise") }
                    .buttonStyle(GhostButtonStyle())
            }
            .fixedSize()
        }
    }

    private func stackedGhost(_ title: String, _ symbol: String, enabled: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .frame(height: 20)
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(StackedGhostStyle())
        .disabled(!enabled)
    }

    private func readView(_ read: Read, compact: Bool) -> some View {
        let title = Text("Moves, ranked")
            .font(Typeface.serif(19, .semibold))
            .foregroundColor(Palette.ivory)
            .accessibilityAddTraits(.isHeader)
        let caption = Text(read.caption)
            .font(Typeface.sans(13))
            .foregroundColor(Palette.ivoryInk)
            .lineLimit(1)
        return VStack(alignment: .leading, spacing: 4) {
            if compact {
                VStack(alignment: .leading, spacing: 2) { title; caption }
                    .padding(.bottom, 4)
            } else {
                HStack(alignment: .firstTextBaseline) { title; Spacer(); caption }
                    .padding(.bottom, 4)
            }
            ForEach(read.rows, id: \.direction) { row in
                pointRow(row, mode: read.mode, tight: compact)
            }
            Text(read.summary)
                .font(Typeface.sans(14))
                .foregroundColor(Palette.ivoryInk)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 36, alignment: .topLeading)
                .padding(.top, 6)
        }
    }

    /// `tight` narrows the fixed columns so the point keeps a usable length
    /// in a narrow engine table.
    private func pointRow(_ row: Read.Row, mode: Read.Mode, tight: Bool = false) -> some View {
        let isHint = gameLogic.hintDirection == row.direction
        let textColor = row.isLegal ? Palette.ivory : Palette.ivory.opacity(0.55)
        let playable = row.isLegal && mode != .last && !gameLogic.isGameOver
        return Button(action: { gameLogic.playerMove(row.direction) }) {
            HStack(spacing: tight ? 6 : 10) {
                Text(row.rank.map(String.init) ?? "")
                    .font(Typeface.serif(17, .bold))
                    .frame(width: 18, alignment: .center)
                Image(systemName: row.direction.arrowSymbol)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 18)
                Text(row.direction.name)
                    .font(Typeface.sans(16, row.isBest ? .bold : .semibold))
                    .frame(width: tight ? 50 : 56, alignment: .leading)
                PointShape(length: row.length)
                    .fill(row.isBest ? Palette.oxblood : Palette.ivory2)
                    .overlay(
                        PointShape(length: row.length)
                            .stroke(Palette.ivory, lineWidth: row.isBest ? 1.5 : 0)
                    )
                    .frame(height: 18)
                    .frame(maxWidth: .infinity)
                    .animation(reduceMotion ? nil : easeOut(0.18), value: row.length)
                Text(row.value)
                    .font(Typeface.sans(14, row.isBest ? .bold : .regular).monospacedDigit())
                    .foregroundColor(row.isBest ? Palette.ivory : Palette.ivoryInk)
                    .frame(width: tight ? 58 : 66, alignment: .trailing)
            }
            .foregroundColor(textColor)
            .padding(.horizontal, tight ? 4 : 8)
            .frame(minHeight: 40)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Palette.brass.opacity(isHint ? 0.18 : 0))
                    .animation(.easeOut(duration: 0.18), value: isHint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Palette.brass.opacity(isHint ? 1 : 0), lineWidth: 1.5)
                    .animation(.easeOut(duration: 0.18), value: isHint)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(!playable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.rank.map { "\($0) " } ?? "")\(row.direction.name)\(row.value.isEmpty || row.value == "blocked" ? "" : ", \(row.value)")\(row.spoken)")
        .accessibilityAddTraits(playable ? .isButton : [])
    }

    @ViewBuilder
    private func dials(stacked: Bool) -> some View {
        let speed = VStack(alignment: .leading, spacing: 8) {
            Text("Speed").font(Typeface.serif(19, .semibold)).foregroundColor(Palette.ivory)
            HStack(spacing: 6) {
                ForEach(GameLogic.AISpeed.allCases) { s in
                    chip(s.label, selected: gameLogic.aiSpeed == s) { gameLogic.aiSpeed = s }
                }
            }
        }
        let depth = VStack(alignment: .leading, spacing: 8) {
            Text("Search depth").font(Typeface.serif(19, .semibold)).foregroundColor(Palette.ivory)
            HStack(spacing: 6) {
                ForEach(1...3, id: \.self) { d in
                    cube(d, selected: gameLogic.aiDepth == d) { gameLogic.aiDepth = d }
                }
            }
        }
        if stacked {
            VStack(alignment: .leading, spacing: 16) { speed; depth }
        } else {
            HStack(alignment: .top, spacing: 28) { speed; depth; Spacer(minLength: 0) }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Typeface.sans(14, .semibold))
                .foregroundColor(selected ? Palette.ink : Palette.ivory)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .background(Capsule().fill(selected ? Palette.ivory : Color.clear))
                .overlay(Capsule().strokeBorder(Palette.ivory.opacity(selected ? 0 : 0.4), lineWidth: 1.5))
                .animation(.easeOut(duration: 0.14), value: selected)
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Speed \(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func cube(_ depth: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("\(depth)")
                .font(Typeface.serif(18, .heavy))
                .foregroundColor(selected ? Palette.ink : Palette.ivory)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Palette.ivory : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Palette.ivory.opacity(selected ? 0 : 0.4), lineWidth: 1.5))
                .animation(.easeOut(duration: 0.14), value: selected)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Search depth \(depth)\(depth == 1 ? ", fastest" : depth == 3 ? ", strongest" : "")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Actions

    private func togglePlay() {
        gameLogic.isAIModeEnabled.toggle()
    }

    private func newGame() {
        gameLogic.newGame()
    }

}

/// The ghost style with the icon above the label, for the folded layout.
private struct StackedGhostStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        StackedBody(configuration: configuration)
    }

    private struct StackedBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            configuration.label
                .font(Typeface.sans(15, .semibold))
                .foregroundColor(Palette.ivory.opacity(isEnabled ? 1 : 0.42))
                .background(Capsule().fill(Palette.ivory.opacity(configuration.isPressed ? 0.12 : 0)))
                .overlay(Capsule().strokeBorder(Palette.ivory.opacity(isEnabled ? 0.55 : 0.18), lineWidth: 1.5))
                .contentShape(Capsule())
                .modifier(PressScale(pressed: configuration.isPressed))
        }
    }
}

#if DEBUG
struct GameView_Previews : PreviewProvider {

    static var previews: some View {
        Group {
            GameView()
                .environmentObject(GameLogic())
                .frame(width: 1000, height: 680)
            GameView()
                .environmentObject(GameLogic())
                .frame(width: 390, height: 844)
        }
    }

}
#endif

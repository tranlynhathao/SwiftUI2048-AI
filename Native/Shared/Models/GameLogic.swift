//
//  GameLogic.swift
//  SwiftUI2048_AI
//
//  Created by Trần Lý Nhật Hào on 12/5/25.
//

import Foundation
import SwiftUI
import Combine

final class GameLogic : ObservableObject {

    enum Direction: CaseIterable {
        case left
        case right
        case up
        case down

        /// Inverse of `aiCode`.
        init(aiCode: Int) {
            switch aiCode {
            case 0: self = .up
            case 1: self = .right
            case 2: self = .down
            default: self = .left
            }
        }

        /// Spoken name, for VoiceOver and labels.
        var name: String {
            switch self {
            case .up: return "Up"
            case .right: return "Right"
            case .down: return "Down"
            case .left: return "Left"
            }
        }

        /// Direction code understood by the C++ AI / AIBridge (0=up,1=right,2=down,3=left).
        var aiCode: Int {
            switch self {
            case .up: return 0
            case .right: return 1
            case .down: return 2
            case .left: return 3
            }
        }

        var symbol: String {
            switch self {
            case .up: return "↑"
            case .right: return "→"
            case .down: return "↓"
            case .left: return "←"
            }
        }
    }

    /// AI pacing presets. `delay` is the gap between moves; turbo runs as fast
    /// as the search allows (still one move at a time, never overlapping).
    enum AISpeed: String, CaseIterable, Identifiable {
        case slow, normal, fast, turbo
        var id: String { rawValue }
        var delay: TimeInterval {
            switch self {
            case .slow: return 0.5
            case .normal: return 0.2
            case .fast: return 0.08
            case .turbo: return 0.0
            }
        }
        /// How long a cube takes to slide one move at this pace, in seconds
        /// (as on the web board); Turbo draws each position without motion.
        var slide: TimeInterval {
            switch self {
            case .slow: return 0.17
            case .normal: return 0.12
            case .fast: return 0.075
            case .turbo: return 0
            }
        }
        var label: String {
            switch self {
            case .slow: return "Slow"
            case .normal: return "Normal"
            case .fast: return "Fast"
            case .turbo: return "Turbo"
            }
        }
    }

    /// High-level status for the UI.
    enum AIStatus {
        case manual, running, thinking, gameOver

        var label: String {
            switch self {
            case .manual: return "Manual"
            case .running: return "Running"
            case .thinking: return "Thinking…"
            case .gameOver: return "Game Over"
            }
        }
    }

    typealias BlockMatrixType = BlockMatrix<IdentifiedBlock>

    let objectWillChange = PassthroughSubject<GameLogic, Never>()

    fileprivate var _blockMatrix: BlockMatrixType!
    var blockMatrix: BlockMatrixType {
        return _blockMatrix
    }

    @Published fileprivate(set) var lastGestureDirection: Direction = .up

    // MARK: - Score / stats model

    @Published fileprivate(set) var score: Int = 0
    @Published fileprivate(set) var bestScore: Int = 0
    @Published fileprivate(set) var moveCount: Int = 0
    @Published fileprivate(set) var maxTile: Int = 0
    /// True once no move can change the board.
    @Published fileprivate(set) var isGameOver: Bool = false
    /// Latches true when a 2048 tile is reached (play continues).
    @Published fileprivate(set) var hasWon: Bool = false
    /// The most recent move chosen by the AI (nil for manual moves / fresh game).
    @Published fileprivate(set) var lastAIDirection: Direction?

    /// Tiles taken up by the last move's merges, at the cell they merged into.
    /// The board draws them sliding in under the merged tile, then they go.
    @Published private(set) var absorbed: [IndexedBlock<IdentifiedBlock>] = []
    private var absorbedGeneration = 0

    /// True when the engine made the last move; its pace then sets the slide.
    private(set) var movedByAI = false

    /// Slide time of the last move: the engine's pace, or Normal for the player's.
    var slideDuration: TimeInterval {
        movedByAI ? aiSpeed.slide : AISpeed.normal.slide
    }

    /// Bumped when a player's move is refused because nothing would slide;
    /// the board leans toward `refusedDirection`.
    @Published private(set) var refusedSerial = 0
    private(set) var refusedDirection: Direction = .up
    private var refusedAt = Date.distantPast

    private let bestScoreKey = "com.swiftui2048.bestScore"
    private let speedKey = "com.swiftui2048.aiSpeed"
    private let depthKey = "com.swiftui2048.aiDepth"
    private(set) var gameStartDate = Date()
    private(set) var gameEndDate: Date?

    /// Duration of the current (or finished) game.
    var elapsed: TimeInterval {
        (gameEndDate ?? Date()).timeIntervalSince(gameStartDate)
    }

    var movesPerSecond: Double {
        let t = elapsed
        return t > 0 ? Double(moveCount) / t : 0
    }

    @Published var isAIModeEnabled: Bool = false {
        didSet {
            guard isAIModeEnabled != oldValue else { return }
            if isAIModeEnabled {
                startAIPlaying()
            } else {
                stopAIPlaying()
            }
        }
    }

    @Published var aiSpeed: AISpeed = .normal {
        didSet {
            aiMoveDelay = aiSpeed.delay
            UserDefaults.standard.set(aiSpeed.rawValue, forKey: speedKey)
            objectWillChange.send(self)
        }
    }

    /// Search depth / strength. Changing it rebuilds the AI instance.
    @Published var aiDepth: Int = 1 {
        didSet {
            guard aiDepth != oldValue else { return }
            UserDefaults.standard.set(aiDepth, forKey: depthKey)
            rebuildAI()
            objectWillChange.send(self)
        }
    }

    var status: AIStatus {
        if isGameOver { return .gameOver }
        if isAIThinking { return .thinking }
        if isAIModeEnabled { return .running }
        return .manual
    }

    fileprivate var _globalID = 0
    fileprivate var newGlobalID: Int {
        _globalID += 1
        return _globalID
    }

    // MARK: - AI state

    /// True while a search is in flight; guards against overlapping AI calls.
    @Published private(set) var isAIThinking = false
    /// Delay between AI moves (seconds), derived from `aiSpeed`.
    private(set) var aiMoveDelay: TimeInterval = AISpeed.normal.delay

    /// The engine's view of the current position, when it has been searched.
    /// Shown by the analysis panel; also the source of a hint in manual play.
    @Published private(set) var analysis: AIAnalysis?
    /// Direction suggested by the last hint, cleared by the next move.
    @Published private(set) var hintDirection: Direction?
    /// False when the engine could not allocate its search table.
    private(set) var isAIAvailable = true
    /// Set by Hint while a search for this position is still running.
    private var hintRequested = false

    /// The current position in the engine's encoding.
    var currentBoard: UInt64 { AIBoard.encode(matrix: _blockMatrix) }

    /// True when `direction` would change the board.
    func isLegal(_ direction: Direction) -> Bool {
        !isGameOver && AI_IsMoveLegal(currentBoard, Int32(direction.aiCode)) != 0
    }

    private var aiPlayer: AIPlayer?
    /// Background queue so the (potentially slow) C++ search never blocks the UI.
    private let aiQueue = DispatchQueue(label: "com.swiftui2048.ai", qos: .userInitiated)
    /// True when a delayed step is already queued (prevents double scheduling).
    private var aiStepPending = false
    /// Bumped by every move and new game; a search result for an older
    /// position is discarded instead of being played on the new one.
    private var positionGeneration = 0

    init() {
        let defaults = UserDefaults.standard
        bestScore = defaults.integer(forKey: bestScoreKey)
        if let raw = defaults.string(forKey: speedKey), let speed = AISpeed(rawValue: raw) {
            aiSpeed = speed
            aiMoveDelay = speed.delay
        }
        let depth = defaults.integer(forKey: depthKey)
        if (1...3).contains(depth) { aiDepth = depth }
        aiPlayer = AIPlayer(depth: aiDepth)
        isAIAvailable = aiPlayer?.isAvailable ?? false
        newGame()
    }

    deinit {
        isAIModeEnabled = false
    }

    func newGame() {
        // Pause the AI loop while we reset, then resume if it was on.
        let wasAIEnabled = isAIModeEnabled
        isAIModeEnabled = false

        _blockMatrix = BlockMatrixType()
        absorbed = []
        movedByAI = false
        resetLastGestureDirection()
        score = 0
        moveCount = 0
        isGameOver = false
        hasWon = false
        lastAIDirection = nil
        analysis = nil
        hintDirection = nil
        positionGeneration += 1
        gameStartDate = Date()
        gameEndDate = nil
        generateNewBlocks(count: 2) // Start with 2 blocks
        maxTile = currentMaxTile()

        objectWillChange.send(self)

        if wasAIEnabled {
            isAIModeEnabled = true
        } else {
            rankPosition()
        }
    }

    func resetLastGestureDirection() {
        lastGestureDirection = .up
    }

    func resetBestScore() {
        bestScore = 0
        UserDefaults.standard.set(0, forKey: bestScoreKey)
        objectWillChange.send(self)
    }

    // MARK: - Board snapshot helpers

    /// Current board as a plain value grid (row-major, 0 = empty).
    private func valueGrid() -> [[Int]] {
        var grid = Array(repeating: Array(repeating: 0, count: 4), count: 4)
        for row in 0..<4 {
            for col in 0..<4 {
                if let block = _blockMatrix[(col, row)] {
                    grid[row][col] = block.number
                }
            }
        }
        return grid
    }

    private func currentMaxTile() -> Int {
        valueGrid().flatMap { $0 }.max() ?? 0
    }

    // MARK: - Moves

    /// Apply a move. A new tile is spawned only when the board actually changed,
    /// and the score increases by the value of each merged tile.
    func move(_ direction: Direction) {
        defer {
            objectWillChange.send(self)
        }

        guard !isGameOver else { return }

        lastGestureDirection = direction

        // Snapshot before mutating so we can detect a real change robustly.
        let before = valueGrid()
        var gainedScore = 0
        var taken = [IndexedBlock<IdentifiedBlock>]()

        let axis = direction == .left || direction == .right
        for row in 0..<4 {
            var compactRow = [IdentifiedBlock]()
            for col in 0..<4 {
                // Transpose if necessary.
                if let block = _blockMatrix[axis ? (col, row) : (row, col)] {
                    compactRow.append(block)
                }
            }

            var lineTaken = [(IdentifiedBlock, Int)]()
            gainedScore += merge(blocks: &compactRow, reverse: direction == .down || direction == .right,
                                 absorbed: &lineTaken)
            // Where each absorbed tile ends up: the merged tile's cell in this line.
            let offset = (direction == .left || direction == .up) ? 0 : 4 - compactRow.count
            for (block, slot) in lineTaken {
                let pos = slot + offset
                taken.append(IndexedBlock(index: axis ? (pos, row) : (row, pos), item: block))
            }

            var newRow = [IdentifiedBlock?]()
            compactRow.forEach { newRow.append($0) }
            if compactRow.count < 4 {
                for _ in 0..<(4 - compactRow.count) {
                    if direction == .left || direction == .up {
                        newRow.append(nil)
                    } else {
                        newRow.insert(nil, at: 0)
                    }
                }
            }

            newRow.enumerated().forEach {
                _blockMatrix.place($1, to: axis ? ($0, row) : (row, $0))
            }
        }

        let moved = valueGrid() != before
        if moved {
            if slideDuration > 0 {
                absorbed = taken
                clearAbsorbedSoon()
            } else if !absorbed.isEmpty {
                absorbed = []
            }
            positionGeneration += 1
            hintDirection = nil
            hintRequested = false
            score += gainedScore
            moveCount += 1
            if score > bestScore {
                bestScore = score
                UserDefaults.standard.set(bestScore, forKey: bestScoreKey)
            }
            generateNewBlocks(count: 1) // Add 1 block after a real move
        }

        maxTile = currentMaxTile()
        if maxTile >= 2048 { hasWon = true }

        // Update game-over state after the board settles.
        isGameOver = !anyMovePossible()
        if isGameOver { gameEndDate = Date() }
    }

    /// Slide+merge one line. Returns the score gained (sum of merged tile values).
    /// Each tile taken up by a merge is added to `absorbed` with the slot, in the
    /// merged line, of the tile it merged into.
    @discardableResult
    fileprivate func merge(blocks: inout [IdentifiedBlock], reverse: Bool,
                           absorbed: inout [(IdentifiedBlock, Int)]) -> Int {
        if reverse {
            blocks = blocks.reversed()
        }

        var gained = 0
        var out = [(merged: Bool, block: IdentifiedBlock)]()
        var taken = [(IdentifiedBlock, Int)]()
        for item in blocks {
            if let last = out.last, !last.merged, last.block.number == item.number {
                // Both tiles are taken up and slide into the cell; the doubled
                // tile is a new one, set down over them once they meet.
                let under = out.removeLast().block
                let mergedBlock = IdentifiedBlock(id: newGlobalID, number: item.number * 2)
                gained += mergedBlock.number
                taken.append((under, out.count))
                taken.append((item, out.count))
                out.append((true, mergedBlock))
            } else {
                out.append((false, item))
            }
        }
        blocks = out.map { $0.block }

        if reverse {
            blocks = blocks.reversed()
            taken = taken.map { ($0.0, blocks.count - 1 - $0.1) }
        }
        absorbed.append(contentsOf: taken)
        return gained
    }

    /// The absorbed tiles are hidden under their merged tile once it has landed;
    /// drop them after the slowest slide and its press.
    private func clearAbsorbedSoon() {
        absorbedGeneration += 1
        let generation = absorbedGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self = self, generation == self.absorbedGeneration, !self.absorbed.isEmpty else { return }
            self.absorbed = []
            self.objectWillChange.send(self)
        }
    }

    @discardableResult fileprivate func generateNewBlocks(count: Int = 1) -> Bool {
        var blankLocations = [BlockMatrixType.Index]()
        for rowIndex in 0..<4 {
            for colIndex in 0..<4 {
                let index = (colIndex, rowIndex)
                if _blockMatrix[index] == nil {
                    blankLocations.append(index)
                }
            }
        }

        guard blankLocations.count >= count else {
            return false
        }

        // Don't forget to sync data.
        defer {
            objectWillChange.send(self)
        }

        // Place blocks (usually 1 after a move, 2 at game start)
        for _ in 0..<count {
            guard !blankLocations.isEmpty else { break }
            let placeLocIndex = Int.random(in: 0..<blankLocations.count)
            let location = blankLocations[placeLocIndex]
            // 90% chance of 2, 10% chance of 4
            let value = Int.random(in: 0..<10) == 0 ? 4 : 2
            _blockMatrix.place(IdentifiedBlock(id: newGlobalID, number: value), to: location)
            blankLocations.remove(at: placeLocIndex)
        }

        return true
    }

    /// True if any of the four directions would change the current board.
    private func anyMovePossible() -> Bool {
        let grid = valueGrid()
        let directions: [Direction] = [.up, .right, .down, .left]
        return directions.contains { GameLogic.transform(grid: grid, direction: $0).changed }
    }

    // MARK: - Pure reference slide/merge (standard 2048)

    /// Pure standard-2048 slide+merge on a value grid (0 = empty), no spawning.
    /// Used for no-op/game-over checks and for the orientation equivalence test.
    static func transform(grid: [[Int]], direction: Direction) -> (grid: [[Int]], changed: Bool) {
        func slideMerge(_ line: [Int]) -> [Int] {
            let tiles = line.filter { $0 != 0 }
            var result = [Int]()
            var i = 0
            while i < tiles.count {
                if i + 1 < tiles.count && tiles[i] == tiles[i + 1] {
                    result.append(tiles[i] * 2)
                    i += 2
                } else {
                    result.append(tiles[i])
                    i += 1
                }
            }
            while result.count < 4 { result.append(0) }
            return result
        }

        var g = grid
        switch direction {
        case .left:
            for r in 0..<4 { g[r] = slideMerge(g[r]) }
        case .right:
            for r in 0..<4 { g[r] = Array(slideMerge(Array(g[r].reversed())).reversed()) }
        case .up:
            for c in 0..<4 {
                let col = (0..<4).map { g[$0][c] }
                let merged = slideMerge(col)
                for r in 0..<4 { g[r][c] = merged[r] }
            }
        case .down:
            for c in 0..<4 {
                let col = (0..<4).map { g[$0][c] }
                let merged = Array(slideMerge(Array(col.reversed())).reversed())
                for r in 0..<4 { g[r][c] = merged[r] }
            }
        }
        return (g, g != grid)
    }

    // MARK: - AI control

    private func startAIPlaying() {
        guard aiPlayer?.isAvailable == true, !isGameOver else { return }
        scheduleNextAIStep()
    }

    private func stopAIPlaying() {
        // Pacing is driven by the isAIModeEnabled guard inside the scheduled
        // block and the completion handler; any in-flight search finishes, then
        // the loop simply stops rescheduling.
    }

    /// Perform a single AI move on demand (used by the "Step" control). Works
    /// whether the AI loop is running or paused; it never overlaps a search.
    func stepAI() {
        search(apply: true)
    }

    /// A move made by the player (keys, swipe or the move list). It takes over
    /// from the AI, then ranks the new position for the analysis panel.
    /// A move that would change nothing is refused: the board leans toward it,
    /// at most about three times a second and never for a held key.
    func playerMove(_ direction: Direction, held: Bool = false) {
        if isAIModeEnabled { isAIModeEnabled = false }
        movedByAI = false
        if !isGameOver && !isLegal(direction) {
            let now = Date()
            if !held && now.timeIntervalSince(refusedAt) >= 0.34 {
                refusedAt = now
                refusedDirection = direction
                refusedSerial += 1
                objectWillChange.send(self)
            }
            rankPosition()
            return
        }
        move(direction)
        rankPosition()
    }

    /// Ask the engine for its move without playing it (manual play).
    func requestHint() {
        if let a = analysis, a.board == currentBoard {
            hintDirection = a.best
            objectWillChange.send(self)
            return
        }
        hintRequested = true
        search(apply: false)
    }

    /// Searches the current position for the analysis panel when the AI is not
    /// playing. If a search is already running, its completion calls this again.
    private func rankPosition() {
        guard !isAIModeEnabled, !isGameOver, analysis?.board != currentBoard else { return }
        search(apply: false)
    }

    private func rebuildAI() {
        // Safe even if a search is in flight: the in-flight closure retains the
        // old AIPlayer instance until it completes, and its result is dropped.
        aiPlayer = AIPlayer(depth: aiDepth)
        isAIAvailable = aiPlayer?.isAvailable ?? false
        positionGeneration += 1
        analysis = nil
        rankPosition()
    }

    /// Schedule the next AI step after the configured delay.
    private func scheduleNextAIStep() {
        guard isAIModeEnabled, !aiStepPending else { return }
        aiStepPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + aiMoveDelay) { [weak self] in
            guard let self = self else { return }
            self.aiStepPending = false
            guard self.isAIModeEnabled else { return }
            self.search(apply: true)
        }
    }

    /// Run the search off the main thread, then use the result on the main
    /// thread: play it (`apply`), or keep it as the analysis (and the hint, if
    /// one was asked for). One search at a time.
    private func search(apply: Bool) {
        guard let ai = aiPlayer, ai.isAvailable, !isAIThinking, !isGameOver else { return }

        // The position was already searched for the move list: play that result.
        if apply, let known = analysis, known.board == currentBoard, let direction = known.best {
            lastAIDirection = direction
            movedByAI = true
            move(direction)
            if isAIModeEnabled && !isGameOver { scheduleNextAIStep() }
            objectWillChange.send(self)
            return
        }

        isAIThinking = true
        objectWillChange.send(self)
        let board = AIBoard.encode(matrix: _blockMatrix)
        let generation = positionGeneration

        aiQueue.async { [weak self] in
            let result = ai.analyze(board: board)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isAIThinking = false
                defer {
                    // Keep the loop going while the AI is on and the game is live;
                    // otherwise make sure the position on the board gets ranked.
                    if self.isAIModeEnabled && !self.isGameOver {
                        self.scheduleNextAIStep()
                    } else {
                        self.rankPosition()
                    }
                    self.objectWillChange.send(self)
                }

                // The position changed while the engine searched (a manual
                // move, a new game or a depth change): drop the stale result.
                guard generation == self.positionGeneration, let result = result else { return }
                self.analysis = result

                guard let direction = result.best else {
                    // No legal move: game over.
                    self.isGameOver = true
                    self.gameEndDate = Date()
                    self.isAIModeEnabled = false
                    return
                }
                if apply {
                    self.lastAIDirection = direction
                    self.movedByAI = true
                    self.move(direction)
                } else if self.hintRequested {
                    self.hintRequested = false
                    self.hintDirection = direction
                }
            }
        }
    }
}

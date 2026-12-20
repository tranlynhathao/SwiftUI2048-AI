//
//  AIPlayer.swift
//  SwiftUI2048_AI
//
//  Swift wrapper for the C++ AI, reached through the C bridge declared in
//  cpp/AIBridge.h and exposed to Swift via SwiftUI2048-Bridging-Header.h.
//
//  The C functions (AI_Init, AI_Release, AI_Analyze, AI_ApplyMove,
//  AI_IsMoveLegal, ...) are imported automatically from the bridging header.
//  Do NOT redeclare them here.
//

import Foundation

/// Canonical board-encoding contract between Swift and the C++ AI.
///
/// The C++ engine stores the board as a 64-bit value, one 4-bit nibble per
/// cell, nibble value = rank (0 = empty, 1 = 2, 2 = 4, 3 = 8, ...).
/// The C++ move tables slide "left" toward the high nibble of a row and "up"
/// toward the high row. To make C++ direction i correspond spatially to
/// `GameLogic.Direction` i, Swift cell (row, col) maps to nibble
/// index `(3 - row) * 4 + (3 - col)`. This is verified by the orientation
/// self-test (see `AIBridgeSelfTest`) and the standalone CLI test in scripts/.
enum AIBoard {

    static let size = 4

    /// Nibble index (0...15) for a Swift grid cell.
    @inline(__always)
    static func nibbleIndex(row: Int, col: Int) -> Int {
        return (3 - row) * 4 + (3 - col)
    }

    /// Integer-safe rank for a tile face value. Returns nil if the value is
    /// not a positive power of two within the encodable range.
    static func rank(forValue value: Int) -> Int? {
        guard value > 0, (value & (value - 1)) == 0 else { return nil } // power of two
        let r = value.trailingZeroBitCount // 2 -> 1, 4 -> 2, 8 -> 3, ...
        guard r >= 1 && r < 16 else { return nil }
        return r
    }

    /// Encode a value grid (0 = empty) into the C++ board representation.
    static func encode(grid: [[Int]]) -> UInt64 {
        var board: UInt64 = 0
        for row in 0..<size {
            for col in 0..<size {
                let value = grid[row][col]
                guard value > 0, let r = rank(forValue: value) else { continue }
                let shift = UInt64(nibbleIndex(row: row, col: col) * 4)
                board |= UInt64(r) << shift
            }
        }
        return board
    }

    /// Decode the C++ board representation back into a value grid (0 = empty).
    static func decode(board: UInt64) -> [[Int]] {
        var grid = Array(repeating: Array(repeating: 0, count: size), count: size)
        for row in 0..<size {
            for col in 0..<size {
                let shift = UInt64(nibbleIndex(row: row, col: col) * 4)
                let r = Int((board >> shift) & 0xf)
                grid[row][col] = r == 0 ? 0 : (1 << r)
            }
        }
        return grid
    }

    /// Encode the live block matrix into the C++ board representation.
    static func encode(matrix: BlockMatrix<IdentifiedBlock>) -> UInt64 {
        var board: UInt64 = 0
        for row in 0..<size {
            for col in 0..<size {
                guard let block = matrix[(col, row)], block.number > 0,
                      let r = rank(forValue: block.number) else { continue }
                let shift = UInt64(nibbleIndex(row: row, col: col) * 4)
                board |= UInt64(r) << shift
            }
        }
        return board
    }
}

/// What one search found: the move it picked and how it valued each direction.
struct AIAnalysis: Equatable {
    /// The move the engine picks, or nil when no move changes the board.
    let best: GameLogic.Direction?
    /// Expected heuristic value per legal direction (higher is better).
    let scores: [GameLogic.Direction: Float]
    /// Search depth reached per legal direction.
    let depths: [GameLogic.Direction: Int]
    /// Positions evaluated.
    let states: Int64
    /// Wall time of the search.
    let milliseconds: Double
    /// The board that was searched (engine encoding).
    let board: UInt64

    /// Directions ranked best first, legal ones only.
    var ranked: [(direction: GameLogic.Direction, score: Float)] {
        scores.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    /// Value of a direction relative to the best one, 0...1, for bars.
    func share(of direction: GameLogic.Direction) -> Double {
        guard let s = scores[direction], let top = scores.values.max(), top > 0 else { return 0 }
        return Double(max(0, s) / top)
    }
}

/// Owns one C++ engine. Not thread-safe: call it from one serial queue.
final class AIPlayer {

    private var aiInstance: UnsafeMutableRawPointer?
    let searchDepth: Int

    init(depth: Int = 1) {
        self.searchDepth = max(1, depth)
        self.aiInstance = AI_Init(Int32(self.searchDepth))
    }

    deinit {
        if let ai = aiInstance {
            AI_Release(ai)
            aiInstance = nil
        }
    }

    /// False when the engine could not allocate its search table.
    var isAvailable: Bool { aiInstance != nil }

    /// Searches the board and reports every direction's value.
    func analyze(board: UInt64) -> AIAnalysis? {
        guard let ai = aiInstance else { return nil }
        var out = AI_Analysis()
        let start = DispatchTime.now().uptimeNanoseconds
        let move = Int(AI_Analyze(ai, board, &out))
        let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000

        let rawScores = [out.scores.0, out.scores.1, out.scores.2, out.scores.3]
        let rawDepths = [out.depths.0, out.depths.1, out.depths.2, out.depths.3]
        var scores: [GameLogic.Direction: Float] = [:]
        var depths: [GameLogic.Direction: Int] = [:]
        for code in 0..<4 where rawDepths[code] > 0 {
            let dir = GameLogic.Direction(aiCode: code)
            scores[dir] = rawScores[code]
            depths[dir] = Int(rawDepths[code])
        }
        let best = (0...3).contains(move) ? GameLogic.Direction(aiCode: move) : nil
        return AIAnalysis(best: best, scores: scores, depths: depths,
                          states: out.states, milliseconds: ms, board: board)
    }

    /// Best move for the current board, or nil if no move changes it.
    func bestMove(forMatrix matrix: BlockMatrix<IdentifiedBlock>) -> GameLogic.Direction? {
        analyze(board: AIBoard.encode(matrix: matrix))?.best
    }
}

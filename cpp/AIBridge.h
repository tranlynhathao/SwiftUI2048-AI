//
//  AIBridge.h
//  SwiftUI2048_AI
//
//  C interface to the C++ engine for the native apps (Swift imports it through
//  the bridging header). Only C types, so Swift can call it directly.
//
//  Board: 64-bit, one 4-bit nibble per cell, value = rank (0 empty, n -> 2^n).
//  Cell (row, col) is nibble (3 - row) * 4 + (3 - col).
//  Directions: 0 = up, 1 = right, 2 = down, 3 = left.
//

#ifndef AIBridge_h
#define AIBridge_h

#ifdef __cplusplus
extern "C" {
#endif

// What the search found for one board.
typedef struct {
  int bestMove;               // 0..3, or -1 if no move changes the board
  float scores[4];            // expected heuristic value per direction; -1 if illegal
  int depths[4];              // search depth reached per direction; 0 if illegal
  long long states;           // positions evaluated, all directions together
} AI_Analysis;

// Creates an AI with the given minimum search depth (values below 1 become 1).
// Returns NULL if memory for the transposition table cannot be allocated.
void *AI_Init(int depth);

// Frees an AI created by AI_Init. NULL is ignored.
void AI_Release(void *ai);

// Best move for the board: 0..3, or -1 if no move changes the board or ai is NULL.
int AI_GetBestMove(void *ai, unsigned long long board);

// Same search as AI_GetBestMove, also reporting each direction's value. Returns
// the best move; fills *out when out is not NULL.
int AI_Analyze(void *ai, unsigned long long board, AI_Analysis *out);

// Slide and merge in a direction without spawning a tile. Pure function.
unsigned long long AI_ApplyMove(unsigned long long board, int direction);

// 1 if the direction changes the board, else 0.
int AI_IsMoveLegal(unsigned long long board, int direction);

// Points a move earns (sum of the merged tiles), 0 if it is illegal.
int AI_MoveScore(unsigned long long board, int direction);

// Hex form of a board, for logs. Returns a static buffer (not thread-safe).
const char *AI_BoardToString(unsigned long long board);

#ifdef __cplusplus
}
#endif

#endif /* AIBridge_h */

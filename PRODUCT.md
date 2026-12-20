# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

The same product also ships as native SwiftUI apps for macOS and iOS (`Native/`), which follow Apple's platform conventions rather than the web's.

## Users

Two audiences, weighted equally (owner decision, 2026-12-20):

- Watchers: people who open the page to see the AI play 2048 by itself and to understand what it is thinking.
- Players: people who play 2048 themselves, by keyboard or by swiping on a phone, and call on the AI for a hint or to take over.

Both arrive on desktop and on phones, usually for a short session.

## Product Purpose

2048 with an AI that plays it well. The AI is an Expectimax search written in C++. The page lets a visitor play, watch the AI play, or switch between the two at any moment, and see why the AI chose each move. Success: a watcher understands what the AI is doing within one game, and a player can hand control to the AI and take it back without losing their game.

## Positioning

One C++ engine runs everywhere: compiled natively into the macOS and iOS apps and compiled to WebAssembly for the browser, where it searches in a Web Worker on the visitor's own machine. The web version is not a JavaScript reimplementation.

## Operating Context

- Web: static site on GitHub Pages under `/SwiftUI2048-AI/`, built by Vite from `web/`, WASM built by Emscripten in CI. No server and no cross-origin isolation headers, so no WASM threads.
- Native: Xcode project with a macOS target (`2048(macOS)`) and an iOS/iPadOS target (`2048`).

## Capabilities and Constraints

- Standard 2048 rules: 4x4 board, a new tile after each move that changes the board (2 with probability 0.9, 4 with probability 0.1), score is the sum of merged tiles.
- Board encoding is 4 bits per cell, so the largest representable tile is 32768.
- AI controls: start or pause autoplay, take one AI step, speed (Slow, Normal, Fast, Turbo), search depth (1 to 3, a minimum; the search deepens further on its own).
- Best score is stored locally (localStorage on the web, UserDefaults natively).
- Keyboard play on desktop. Touch play on phones (to be added on the web).

## Brand Commitments

- Name: "2048 AI".
- The visual identity is replaced: the original 2048 game's palette and look are not used (owner decision, 2026-12-20). Game rules and functions stay.

## Evidence on Hand

- `input.gif`: a recording of manual play without the AI.
- The README states that the AI reached the 32768 tile in the browser after 5 attempts with a score of 630032. This has not been re-measured; do not repeat it in the interface as a claim.
- No user counts, testimonials or benchmarks exist; none may be invented. Engine benchmarks produced in this repository may be cited with their method.

## Product Principles

1. Show the reasoning, not only the moves: the AI's evaluation of each direction is visible.
2. Playing and watching are equals; switching between them is one action and never loses the game.
3. Everything runs locally and instantly: no install, no account, no network after load.
4. Claims about AI strength come from measurements in this repository, with their method.
5. One engine and one set of rules on every platform.

## Accessibility & Inclusion

WCAG 2.2 AA on the web: every cell has an accessible name, small text has at least 4.5:1 contrast, pinch zoom stays enabled (work merged in PR #1). Reduced motion must be honoured.

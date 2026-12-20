# 2048 Game (SwiftUI app)

This is a simple game to demonstrate the new SwiftUI framework.

> Note that the game algorithm may have issues, and this is still WIP.

# 2048 AI

An AI made for the game 2048.
The AI can reach 16384 most of the time and sometimes even reach 32768.

The AI reached the 32768 tile in the browser version after 5 attempts and achieved the score of 630032. Below is the screenshot of that game.

> Note Demo without AI
> ![Demo](input.gif)

## Supported Platforms

- iOS 15.0+ (iPhone and iPad, with the AI)
- macOS 12.0+
- Web (WebAssembly), see below

All three use the same C++ engine and the same interface: the board on one side, and on the other the engine's four moves ranked by value, with Play/Pause, Step, Hint, speed and search depth. The visual design is described in [`DESIGN.md`](DESIGN.md).

## Engine strength and speed

Measured on the same seeded games before and after the December 2026 engine rewrite (method and full results in [`cpp/BENCHMARK.md`](cpp/BENCHMARK.md)):

| Search depth | Games | Mean score | Reached 8192 | Reached 16384 | Time per move (fixed positions) |
|---|---|---|---|---|---|
| 1 | 200 | 201,707 | 82.0% | 38.0% | 0.196 ms (was 0.235 ms) |
| 2 | 200 | 291,792 | 94.5% | 68.0% | 0.510 ms (was 0.639 ms) |
| 3 | 96 | 347,462 | 99.0% | 86.5% | 2.001 ms (was 2.473 ms) |

The rewrite picks the same move as before on all 600 fixed test positions. On whole games no depth shows a measurable loss; the report gives the paired intervals.

## Keyboard and touch

- Arrow keys move. On iPhone and iPad, swipe on the board.
- Click or tap a move in the ranked list to play it.
- Space plays or pauses the engine, S plays one engine move, H asks for a hint, N starts a new game, + and − change the speed.
- A move of your own while the engine is playing takes over from it.

## Project Layout

```
Native/                     Native Swift app
  Shared/                   code shared by macOS + iOS
    Models/                 GameLogic, BlockMatrix, IdentifiedBlock
    Views/                  GameView, BlockGridView, BlockView
    AI/                     AIPlayer, AIBridgeSelfTest, SwiftUI2048-Bridging-Header.h
    Theme/                  Palette and type roles (see DESIGN.md)
    Support/                FunctionalUtils, SwiftUIExtensions
  macOS/                    macOS-only
    App/                    AppDelegate (AppKit), GameMainHostingView
    Resources/              Assets.xcassets, Main.storyboard, Preview Content
    Config/                 Info.plist, entitlements
  iOS/                      iOS-only
    App/                    AppDelegate
    Resources/              Assets.xcassets, LaunchScreen.storyboard, Preview Content
    Config/                 Info.plist, entitlements
cpp/                        Shared C++ AI core + bridges (AIBridge = native, WasmBridge = web)
web/                        Vite + TypeScript WebAssembly demo
scripts/                    C++ test harnesses (orientation, autoplay) and the engine benchmark
DESIGN.md                   Visual design system (colours, type, components)
SwiftUI2048_AI.xcodeproj/   Xcode project (2 app targets)
```

Targets / schemes:

- `2048(macOS)` — **macOS** native app (AppKit lifecycle). Builds and runs; uses the C++ AI.
- `2048` — **iOS** native app (shares all `Native/Shared` code, including the C++ AI).

Build commands:

```sh
# C++ native bridge
clang++ -std=gnu++14 -c cpp/AIBridge.cpp -o /tmp/AIBridge.o

# C++ engine tests and benchmark
clang++ -std=gnu++14 scripts/orientation_test.cpp cpp/AIBridge.cpp -o /tmp/otest && /tmp/otest
clang++ -std=gnu++17 -O2 scripts/bench_engine.cpp cpp/AIBridge.cpp -o /tmp/bench && /tmp/bench positions --depth 2

# macOS app
xcodebuild -project SwiftUI2048_AI.xcodeproj -scheme "2048(macOS)" -destination 'platform=macOS' build

# iOS app (requires the iOS platform installed in Xcode)
xcodebuild -project SwiftUI2048_AI.xcodeproj -scheme "2048" -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO

# Web demo
cd web && npm install && npm run build:wasm && npm run build
```

The current Xcode supports macOS 12.0 and iOS 15.0 as the lowest deployment targets, so those are the minimums.

## Running in Xcode

The project has two app targets/schemes with distinct, non-overlapping roles
(target `2048` is iOS/iPadOS only — Mac Catalyst is disabled):

**Native macOS**
- Scheme: `2048(macOS)`
- Destination: **My Mac**

**Native iOS / iPadOS**
- Scheme: `2048`
- Destination: an **iPhone/iPad Simulator** or a **physical iOS device**
- A physical device requires setting an Apple Development Team under
  *Signing & Capabilities* (this is normal for on-device runs and is not committed
  to the repo — `DEVELOPMENT_TEAM` is intentionally left empty).

**Do not** select `2048 > My Mac (Mac Catalyst)` — Catalyst is disabled, so the
native `2048(macOS)` target is the only macOS app. If you previously saw both iOS
and macOS signing sections on `2048`, that was Mac Catalyst; it has been turned off.

## Web Demo (WebAssembly)

A browser version of the demo lives in [`web/`](web/). The 2048 board operations and the AI move selection run in **WebAssembly**, compiled by Emscripten from the same C++ Expectimax engine in [`cpp/`](cpp/) — it is not a JS reimplementation. TypeScript (Vite) handles the UI, random tile spawning, and persistence.

- WASM bridge: `cpp/WasmBridge.cpp` (compiled only by Emscripten; the native Xcode targets are untouched).
- Build/run: see [`web/README.md`](web/README.md).

```sh
cd web
npm install
npm run build:wasm   # C++ -> WASM (requires em++ from emsdk)
npm run test         # WASM boundary self-tests
npm run dev          # local dev at /SwiftUI2048-AI/
```

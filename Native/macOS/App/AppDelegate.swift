//
//  AppDelegate.swift
//  SwiftUI2048_AI-mac
//
//  Created by Trần Lý Nhật Hào on 12/5/25.
//

import Cocoa
import SwiftUI

@NSApplicationMain
class AppDelegate: NSObject, NSApplicationDelegate {

    var window: NSWindow!

    func applicationDidFinishLaunching(_ aNotification: Notification) {
#if DEBUG
        // Verify the Swift <-> C++ board encoding / direction mapping at launch.
        AIBridgeSelfTest.runAndLog()

        // Optional headless autoplay smoke test exercising the real GameLogic
        // AI loop (off-main search + main-thread apply). Enable with:
        //   AI_HEADLESS_TEST=1 ./<app binary>
        if ProcessInfo.processInfo.environment["AI_HEADLESS_TEST"] != nil {
            runHeadlessAITest()
            return
        }

        // Renders the main view to PNG files and quits, for visual checks
        // without a screen capture permission. AI_SNAPSHOT_DIR=/path ./<app binary>
        if let dir = ProcessInfo.processInfo.environment["AI_SNAPSHOT_DIR"] {
            runSnapshots(into: dir)
            return
        }
#endif

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.center()
        window.contentMinSize = NSSize(width: 420, height: 640)
        window.setFrameAutosaveName("Main Window v2")

        window.contentView = GameMainHostingView()

        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(window.contentView)
    }

    func applicationWillTerminate(_ aNotification: Notification) {
    }

    @objc func newGame(_ sender: Any?) {
        (window.contentView as? GameMainHostingView)?.newGame()
    }

#if DEBUG
    private var headlessGame: GameLogic?

    /// Drives the real GameLogic AI loop for a few seconds and logs progress,
    /// proving the in-app integrated autoplay path works and stays responsive.
    private func runHeadlessAITest() {
        let game = GameLogic()
        game.aiSpeed = .turbo
        headlessGame = game
        game.isAIModeEnabled = true
        NSLog("HeadlessAITest: started")

        func maxTile() -> Int {
            game.blockMatrix.flatten.map { $0.item.number }.max() ?? 0
        }

        // Sample a few times to confirm the main thread keeps running (not frozen)
        // while the background search produces moves.
        for i in 1...5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.6) {
                NSLog("HeadlessAITest: t=%.1fs score=%d moves=%d maxTile=%d won=%@ gameOver=%@ thinking=%@",
                      Double(i) * 0.6, game.score, game.moveCount, maxTile(),
                      game.hasWon ? "true" : "false",
                      game.isGameOver ? "true" : "false",
                      game.isAIThinking ? "true" : "false")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) {
            NSLog("HeadlessAITest: DONE score=%d best=%d moves=%d maxTile=%d",
                  game.score, game.bestScore, game.moveCount, maxTile())
            NSApplication.shared.terminate(nil)
        }
    }

    @MainActor
    private func runSnapshots(into dir: String) {
        guard #available(macOS 13.0, *) else {
            NSLog("Snapshots need macOS 13 (ImageRenderer)")
            NSApplication.shared.terminate(nil)
            return
        }
        let game = GameLogic()
        let picker = AIPlayer(depth: 1)
        for _ in 0..<700 {
            guard !game.isGameOver, let move = picker.analyze(board: game.currentBoard)?.best else { break }
            game.move(move)
        }
        game.requestHint()
        // Let the off-main search finish and deliver its result.
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))

        var sizes: [(String, CGSize)] = [("wide", CGSize(width: 1180, height: 820)),
                                         ("mid", CGSize(width: 1000, height: 720)),
                                         ("narrow", CGSize(width: 390, height: 1500))]
        // AI_SNAPSHOT_SIZES="name:WxH,name:WxH" renders those sizes instead.
        if let list = ProcessInfo.processInfo.environment["AI_SNAPSHOT_SIZES"] {
            sizes = list.split(separator: ",").compactMap { item in
                let parts = item.split(separator: ":")
                let wh = parts.last?.split(separator: "x").compactMap { Double($0) } ?? []
                guard parts.count == 2, wh.count == 2 else { return nil }
                return (String(parts[0]), CGSize(width: wh[0], height: wh[1]))
            }
        }
        for (name, size) in sizes {
            for dark in [false, true] {
                let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
                appearance.performAsCurrentDrawingAppearance {
                    GameView.snapshotMode = true
                    let view = GameView()
                        .environmentObject(game)
                        .environment(\.colorScheme, dark ? .dark : .light)
                        .frame(width: size.width, height: size.height)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 2
                    if let image = renderer.cgImage {
                        let rep = NSBitmapImageRep(cgImage: image)
                        let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(dark ? "dark" : "light").png")
                        try? rep.representation(using: .png, properties: [:])?.write(to: url)
                        NSLog("Snapshot: wrote %@", url.path)
                    }
                }
            }
        }
        NSApplication.shared.terminate(nil)
    }
#endif

}


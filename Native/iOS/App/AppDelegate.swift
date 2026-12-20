//
//  AppDelegate.swift
//  SwiftUI2048_AI
//
//  Created by Trần Lý Nhật Hào on 13/5/25.
//

import UIKit
import SwiftUI

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var gameLogic: GameLogic!
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {

        gameLogic = GameLogic()

        window = UIWindow(frame: UIScreen.main.bounds)
        window!.rootViewController = UIHostingController(rootView:
            GameView().environmentObject(gameLogic)
        )
        window!.makeKeyAndVisible()

        return true
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Called when the application is about to terminate. Save data if appropriate. See also applicationDidEnterBackground:.
    }

    @objc func newGame(_ sender: AnyObject?) {
        gameLogic.newGame()
    }

    override func buildMenu(with builder: UIMenuBuilder) {
        builder.remove(menu: .edit)
        builder.remove(menu: .format)
        builder.remove(menu: .view)

        builder.replaceChildren(ofMenu: .file) { oldChildren in
            var newChildren = oldChildren
            let newGameItem = UIKeyCommand(input: "N", modifierFlags: .command, action: #selector(newGame(_:)))
            newGameItem.title = "New Game"
            newChildren.insert(newGameItem, at: 0)
            return newChildren
        }
    }

#if targetEnvironment(macCatalyst)
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let key = presses.first?.key else {
            return
        }

        // A move by hand, as on the Mac: it takes over from the engine, and the
        // board sets the timing of its own motion.
        switch key.keyCode {
        case .keyboardDownArrow:
            gameLogic.playerMove(.down)
        case .keyboardLeftArrow:
            gameLogic.playerMove(.left)
        case .keyboardRightArrow:
            gameLogic.playerMove(.right)
        case .keyboardUpArrow:
            gameLogic.playerMove(.up)
        default:
            return
        }
    }
#endif

}


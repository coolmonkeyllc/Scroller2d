// Copyright (c) 2026 Cool Monkey LLC
// SPDX-License-Identifier: MIT
// Demo Swift source only; see ../LICENSE.

import SpriteKit
import UIKit
import Scroller2d

/// UIKit entry point for the Scroller2d scene host.
@main
final class SkypiratesApp: UIResponder, UIApplicationDelegate {
}

final class SkypiratesWindowScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    /// Creates the app window, installs the game view controller, and displays it for the connected scene.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

		let build = String(format: "%04d", LibraryVersion.getBuildNumber())
		print("Scroller2d Api Library Version: \(LibraryVersion.getVersion()) (build \(build))")
		print("Scroller2d Api Schema Version: \(LibraryVersion.getSchemaVersion())")

		let window = UIWindow(windowScene: windowScene)
        let controller = Scroller2dViewController { try GameScene(data: LevelData()) }
        controller.phoneOrientations = .landscape
        window.rootViewController = controller
        self.window = window
        window.makeKeyAndVisible()
    }

    private var host: Scroller2dViewController? {
        window?.rootViewController as? Scroller2dViewController
    }

    func sceneWillResignActive(_ scene: UIScene) { host?.setActive(false) }
    func sceneDidBecomeActive(_ scene: UIScene) { host?.setActive(true) }
    func sceneDidDisconnect(_ scene: UIScene) { host?.stop() }
}

#if DEBUG && targetEnvironment(simulator)
import SwiftUI

#Preview("Synced Sky Pirates Level", traits: .landscapeLeft) {
    Scroller2dLevelPreview(levelPath: "Levels/Skypirates.plist") { try GameScene(data: LevelData(resourceRoot: $0)) }
}
#endif

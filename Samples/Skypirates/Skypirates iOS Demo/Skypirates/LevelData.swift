// Copyright (c) 2026 Cool Monkey LLC
// SPDX-License-Identifier: MIT
// Demo Swift source only; see ../LICENSE.

import SpriteKit
import UIKit
import Scroller2d

@MainActor
final class LevelData {
    let resources: LevelAssemblyHelper.Resources
    let bounds: WorldBounds
    let map: MinimapHelper
    var sceneSize: CGSize { resources.sceneSize ?? CGSize(width: 960, height: 540) }

    init(resourceRoot: URL? = Bundle.main.resourceURL) throws {
        guard let root = resourceRoot else { throw CocoaError(.fileNoSuchFile) }
        bounds = try WorldBounds(CGRect(x: -1600, y: -1600, width: 3200, height: 3200), inset: 75)
        map = try MinimapHelper(world: bounds, mapBounds: CGRect(x: -45, y: -45, width: 90, height: 90))
        resources = try LevelAssemblyHelper.Resources(levelNamed: "Skypirates", resourceRoot: root)
    }

    /// Small original blade frames; Scroller2d handles the repeated playback action.
    func propellerFrames() -> [SKTexture] {
        (0..<6).map { index in
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 12))
            let image = renderer.image { context in
                let width = max(4, abs(cos(CGFloat(index) * .pi / 6)) * 60)
                UIColor(white: 0.95, alpha: 0.65).setFill()
                UIBezierPath(roundedRect: CGRect(x: 32-width/2, y: 3, width: width, height: 6), cornerRadius: 3).fill()
            }
            return SKTexture(image: image)
        }
    }
}

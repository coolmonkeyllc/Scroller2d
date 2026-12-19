import Scroller2d
import SpriteKit
import UIKit

enum LevelError: LocalizedError {
    case missing(String)
    case invalid(String)

    /// Converts resource and Scroller2d decoding failures into user-facing messages.
    var errorDescription: String? {
        switch self {
        case .missing(let name): "Missing resource: \(name)"
        case .invalid(let name): "Invalid Scroller2D data: \(name)"
        }
    }
}

/// Loads editor exports into Scroller2d model objects and resolves their runtime assets.
///
/// Scroller2d API usage in this type is called out with `Scroller2d API:` comments.
@MainActor
final class LevelData {
    // Scroller2d public models decoded from the LevelEditor property lists.
    let resources: LevelAssemblyHelper.Resources
    var config: SceneConfig { resources.config }
    var level: Level { resources.level }
    let sceneSize: CGSize
    let soundDirectory: URL
    let audioEnabled: Bool

    /// Loads the level and catalogs, using Scroller2d's config loader for its native data formats.
    init(resourceRoot: URL? = Bundle.main.resourceURL, audioEnabled: Bool = true) throws {
        self.audioEnabled = audioEnabled
        guard let root = resourceRoot else { throw LevelError.missing("App resources") }
        soundDirectory = root.appendingPathComponent("Assets/Sounds", isDirectory: true)
        resources = try LevelAssemblyHelper.Resources(levelNamed: "DesertRuins", resourceRoot: root)
        guard let sceneSize = resources.sceneSize,
              sceneSize.width > 0, sceneSize.height > 0,
              resources.level.settings.scrollOrientation == "horizontal" else {
            throw LevelError.invalid("DesertRuins.plist")
        }
        self.sceneSize = sceneSize
    }


}

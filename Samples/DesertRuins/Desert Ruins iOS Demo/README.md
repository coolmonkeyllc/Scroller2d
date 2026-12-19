# Desert Ruins for iOS

Run the Scroller2D LevelEditor sample as a landscape SpriteKit game on iPhone or iPad. The demo bundles the same level plist and artwork used by the editor.

## Build and run

1. Keep this demo beside the supplied `Scroller2d Api` folder. The project references `../Scroller2d Api/Scroller2d.xcframework` using a relative path. Use the bundled binary containing `ClimbableAttachmentController`. If replacing an older API in an existing checkout, choose **Product → Clean Build Folder** before rebuilding.
2. Open `DesertRuins.xcodeproj` in Xcode 27.2 or later. Select the **DesertRuins** scheme and an iPhone or iPad simulator, then Run. The target’s deployment setting is iOS 26.6.
3. For hardware, select your development team under **Signing & Capabilities**, then choose your device. If signing requires a different bundle ID, you’ll need a separate SDK key for that ID.

The ZIP contains the demo source, assets, editable workspace, and a matching Scroller2d XCFramework. This sample uses the SDK’s data models, scene class, and node helpers.

## Preview a synced level in Xcode

Select the **DesertRuins** scheme and an iOS simulator destination. Open
`DesertRuinsApp.swift`, show **Editor → Canvas**, and resume **Synced Desert
Ruins Level**. The preview uses the game’s SpriteKit scene and mutes audio.

Open the Desert Ruins workspace in LevelEditor and link it to this Xcode target.
Move or add a coin near the start, save the level, then choose **Sync Level to
Xcode…** and confirm. The running preview checks the Xcode project’s level plist
and object lists about once per second and rebuilds the scene after a change.
Resume the canvas first if Xcode has paused it.

## Play

| Action | Touch | Hardware keyboard or Simulator |
|---|---|---|
| Move | Hold either arrow | Left/right arrows or A/D |
| Jump or release a rope | Tap **JUMP** | Space |
| Climb while hanging | Hold **UP** or **DOWN** | Up/down arrows or W/S |
| Slash | Tap **SLASH** | J |
| Reset the run | **RESET** | R |
| Toggle audio | **SOUND** | M |

Jump the crate and run past the beacon. Its teal flag and **BEACON LIT** indicator
show that it saved your position. Drop near the entrance side of the short gap
to respawn, or drop near its far edge to enter the underground passage. Follow
the passage right, collect the coin, and touch the hatch to return on the far
side of the gap. The clock, coin count, and last checkpoint carry through both
transitions. Continue past the saw, guardian, and spikes.

At the wide gap, jump toward the first rope to grab it automatically. Use **UP**
or **DOWN** to change your grip and **JUMP** to release. The first rope swings
as a straight sprite. The second bends and stretches across six connected pieces.
Transfer to the second rope, then jump to the far ledge. Walk onto the flexible
plank bridge and try jumping from its moving deck before continuing to the Sun
Relic. **Play Again** or **R** restores coins, the beacon, and enemies.

## Where Scroller2D is used

- `LevelData.swift` loads the level and all three catalogs with `LevelAssemblyHelper.Resources`. The helper exposes the existing SDK models and throws decoding errors. Catalog defaults and non-nil placement overrides merge recursively, with device records matched by exact `deviceName`.
- `GameScene` subclasses `AppSharedSceneBase`. Its lifecycle and contact delegates drive the demo. The scene’s ground-height helper seats the beacon and finds the respawn height. The scene also caches the animated textures.
- `CreateObstacleHelper` places the obstacles, creates their physics bodies, and animates the saw. `CreateCharacterHelper` builds the guardian as an `SKSpriteNodeEnemy2dBase`, and the SDK’s enemy update handles its idle animation and facing. The player uses `SKSpriteNode2dBase` with the SDK’s rectangle physics helper and `SKAction.manualAnimate` for its poses.
- `LevelAssemblyHelper.build` constructs a detached level root with ground, obstacles, and the configured guardian factory. The demo maps catalog image names in `configureObstacle`, reads ground collision masks from the level plist, and keeps a two-point ground collision inset. `assembly.install` attaches the root, applies scene settings, and commits the ground lookup and end point. The demo uses `aspectFill` to cover the view and anchors its HUD in the safe area. Its `hudLayoutReferenceSize` scales anchored controls on narrow screens.
- `CreateGroundHelper` creates repeated ground tiles, gaps, and merged static collision surfaces. The sandstone ramp uses the `angle` ground physics setting, which traces the top of the tile from its alpha channel. The plateau sets `stack` to true and lists its tiles bottom to top in the comma-separated `image` field (`sandstone_foundation,sandstone`). Its `angle` setting follows the top surface across both stacked columns. Each descending step stacks a collidable sandstone cap over a decorative foundation tile using `imageBottomLayer`. The device offset raises the cap and its collision body while the foundation fills in the space below. The demo samples the installed ground lookup across the player’s feet for grounded checks.
- `CreateObstacleHelper` builds the straight pendulum and the segmented rope from their entries in `ObstacleList.plist` and their placements in the level. `ClimbableAttachmentController` handles grabbing, moving the hero along the span, and returning the rope’s momentum on release. The scene delegate’s `didEvaluateSceneActions()` hook supplies climb input and a jump boost after the pendulum advances. The controller’s grab, release, and detach events drive the touch controls and switch movement modes. The demo preserves the launch velocity in the air and resets the controller on respawn.
- The walkable bridge is assembled from six child planks with a second anchor at the final joint. Its collision masks match the sample’s solid terrain and hero. The demo samples `bridgeSurfaceY(at:near:tolerance:)` across the hero’s feet so the ordinary jump logic also works on the moving deck.
- `CameraFollowHelper` follows the player after physics with a 90-point look-ahead and level limits. Zero smoothing preserves the original camera response; the API also supports smoothing and vertical following. Refresh the visible world viewport size after resizing or camera zoom.
- `ParallaxLayer` shifts three camera-attached tiles at the exported speed and wraps the shift at one tile width.
- `GameInputState` tracks keyboard and touch bindings independently, combines held walking and climbing actions, and clears them when the game loses focus.
- The demo supplies controls, player movement, and combat rules. The SDK assembles the ground, checkpoints, and pickups, then sends collection events. The demo updates the coin counter and completes the level when the player collects the Sun Relic.

## Level End

Open the level’s **Level End** properties in LevelEditor to edit the results title, description, item positions, and finish sound. The SDK displays the level’s `levelEnd.windowItems` and captures the elapsed time. The demo supplies the coin and relic counts and reports a win when the player picks up the Sun Relic. PLAY AGAIN rebuilds the same level and resets the timer, beacons, enemies, and pickups.

## Share artwork between LevelEditor and Xcode

### Copy assets with the sample script

From the demo directory, run `./sync-level.sh "/path/to/Desert Ruins Workspace"`, then build and run again. The script copies the saved level, object lists, and WAV files into the iOS project. It uses Python 3 to copy the source PNGs into a regenerated `DesertRuins/LevelArt.xcassets`. Standalone PNGs become image sets, and folders of numbered frames become SpriteKit atlases. For a quick editor-to-game test, move a coin in LevelEditor, save, and run the script to see the new position in the app.

### Use existing Xcode artwork in place

In LevelEditor, choose **File → Manage Image Sources… → Add Folder** and select the artwork folder inside your Xcode project. You can link a regular image folder, a source `.xcassets` catalog or one of its subfolders, or a SpriteKit `.atlas` or `.spriteatlas` folder. The editor reads the project artwork from that location, so a separate copy of those images in the workspace is optional.

Use **Available for** to assign each source to the relevant editor category, such as Characters or Backgrounds. Under **Atlas interpretation**, choose **Animation** to expose an atlas as one animation or **Individual Images** to expose its members. **Automatic** recognizes a continuous sequence named after its atlas, such as `dune_explorer_Idle_00`, `dune_explorer_Idle_01`, and so on in `dune_explorer_Idle.spriteatlas`. Click **Refresh** after changing the files.

Match the names saved in the level to the names your game resolves at runtime. This demo’s generated catalog uses category-prefixed names such as `Characters_dune_explorer_Idle`, while its existing level refers to `dune_explorer_Idle`. When adopting the in-place workflow for this demo, keep that mapping in mind and manage the linked catalog directly. The sync script rebuilds `LevelArt.xcassets` from the workspace images, so use it only when you want to regenerate that catalog.

### Development verification

The distributed demo runs normally without automated input. The optional
verification scripts live in `DesertRuins/Development/SceneVerification.swift`.

To enable them, add `DESERT_RUINS_AUTOMATION` to the Debug configuration’s
**Swift Active Compilation Conditions** in Xcode. Then add
`--verify-gameplay` or `--verify-scene-route` under the scheme’s
**Run → Arguments Passed On Launch**. Results are written to the Xcode console.

Remove the launch argument and compilation condition for ordinary development.
Release builds exclude the verification code.

The original sample art and audio may be reused without attribution. Scroller2D’s software and API license terms are separate.

## Licensing and artwork

The [MIT license](LICENSE) covers the demo’s Swift source code only. It excludes
the Scroller2d SDK, LevelEditor, artwork and other repository content.

LevelEditor is free to use. You can create, edit and save complete levels and
read exported plists with Foundation and your own types without an SDK license.

The included SDK key is valid only for the Desert Ruins demo and its original
bundle ID. You cannot reuse it for any other purpose.

Using any part of the Scroller2d SDK in your own app requires a paid license.
This includes the Swift data models, scene classes and runtime helpers.
Generate your own `api_license.plist` in LevelEditor for your app’s bundle ID.
Add it to the target’s **Copy Bundle Resources** at the bundle root and keep
it out of version control. See [SDK pricing and licensing](https://scroller2d.com/Pricing).

The concept and sprite artwork were AI-generated specifically for Desert Ruins using
OpenAI's built-in image-generation tool. No third-party asset pack was imported.
See [ARTWORK.md](ARTWORK.md) for prompts and provenance. Do not describe the artwork
as hand-drawn or guarantee that AI-generated images are unique or copyright-free.

## Configure actor gameplay

The explorer’s health, platform movement, and slash settings are defined in CharacterList. The surface explorer placement overrides jump velocity. Level Properties → Objectives counts coins and completes the level when the Sun Relic is collected.

The explorer’s rectangle, gravity, collision masks, and body tuning are also
authored in CharacterList. The SDK uses the same body dimensions for the hero’s
ground tracking and checkpoint clearance.


### Viewport framing

The level plist supplies framing through Scene Sizes in LevelEditor. The SDK
applies it on installation and updates camera scale when the view changes.
A zoom limit can leave some of the requested area cropped. Check artwork
coverage and HUD readability on both narrow and wide displays.

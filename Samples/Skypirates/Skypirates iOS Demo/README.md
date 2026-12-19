# Skypirates for iOS

A top-down, free-roaming propeller-plane game demonstrating Scroller2d camera follow
in all 2D directions. Fly across an ocean archipelago, shoot down six raiders, destroy
three patrol boats, and replay the mission. The rounded artwork follows the included
[visual concept](Artwork/skypirates-concept.png).

![Skypirates running in the iPhone simulator](Artwork/skypirates-gameplay.png)

## Build and run

1. Keep this folder beside `Scroller2d Api` and `Skypirates Workspace`.
2. Open `Skypirates.xcodeproj` using Xcode 27.2 or later.
3. Select the **Skypirates** scheme and an iPhone or iPad simulator, then Run.
4. For a physical device, select your development team. If signing requires a different bundle ID, you’ll need a separate SDK key for that ID.

The deployment target is iOS 26.6. The framework is referenced relatively as
`../Scroller2d Api/Scroller2d.xcframework`. No machine-specific framework path is needed.
If replacing an older API, use **Product → Clean Build Folder** before rebuilding.

## Preview a synced level in Xcode

With an iOS simulator selected, open `SkypiratesApp.swift`, choose **Editor → Canvas**,
and resume **Synced Sky Pirates Level**. The preview uses the same SpriteKit scene as
the game and reloads when the project’s level plist or object lists change.

Open the Sky Pirates sample walkthrough in LevelEditor. Change the selected
patrol boat’s **Cooldown (s)** in the **Ranged attack** inspector, save, and confirm
**Sync Level to Xcode…**. Keep the canvas live to see the scene reload automatically.

## Controls

| Action | Touch | Keyboard |
| --- | --- | --- |
| Steer in any direction | Drag the left joystick | WASD or arrow keys |
| Twin bullets | Hold FIRE for manual firing | Space |
| Blue rocket | Tap ROCKET for one launch attempt | 1 |
| Orange homing rocket | Tap HOMING for one launch attempt | 2 |
| Toggle automatic bullet fire | AUTO ON/OFF | F |
| Replay or restart | RESTART, or tap FLY AGAIN | R |

The aircraft keeps flying when steering is released, retaining its last heading.
Weapons fire along the nose; lead moving targets. Boats require five hits and aircraft
two. Collisions or hostile shots remove 20% hull with a brief protection interval.
Destroy all targets to win, or restart after losing the aircraft.

## How scrolling works

The ocean and islands have stable world coordinates. `CameraFollowHelper` follows
both axes with smoothing and heading-relative look-ahead. Camera motion makes world
objects move opposite to the plane's flight on screen, including diagonal flight.
Clouds use a separate camera-relative offset controlled by the cloud obstacle’s
`parallaxSpeed`, so the foreground moves at a different apparent rate. The camera stays
unrotated; the plane itself turns. Near the map boundary, the camera clamps and the
plane can move away from screen center. `LevelData.worldBounds` defines the playable
3,200 × 3,200 world; the scene's 960 × 540 design size defines the view and HUD.

## Scroller2d API responsibilities

| API | Used for |
| --- | --- |
| `Level`, `LevelSettings`, `ObstacleConfig`, `CharacterConfig`, `BackgroundImage`, and device properties | Editable placements, image names, sizes, cloud speed, and scene settings |
| `LevelAssemblyHelper.Resources` | Loading existing level and catalog formats and resolving catalog/placement overrides |
| `LevelAssemblyHelper.buildWorld` | Constructing islands, raiders, boats, and clouds from resolved placements without a ground pass |
| `SKSpriteNode2dBase` | Player and configured world sprites |
| `AppSharedSceneBase` and lifecycle delegates | Startup, updates, and camera updates after simulation |
| Actor-owned weapons | Independent player triggers and obstacle ranged attacks using resolved projectile and timing settings |
| `AppSharedSceneBase.spawnProjectile` | Aiming and launching shots, registering their impact rules, and expiring them automatically |
| Projectile impact helper | Target filtering, hit counting for raiders and boats, removal on impact, and a post-physics event |
| Contact delegate | Direct aircraft collisions |
| `CameraFollowHelper` | Both-axis following, smoothing, look-ahead, and bounds |
| `ParallaxLayer` | Two-axis cloud displacement using each placement’s resolved speed |
| `GameInputState` | Combines joystick and keyboard steering, shares the held Fire action, and resets input on pause |
| `SKAction.manualAnimate` | Repeated propeller-frame playback |
| `SKAction.blink` | Reusable player damage feedback |

The demo supplies aircraft steering, projectile catalog values,
hull protection, score rules, and controls. The SDK presents the configured results and handles Replay.
World assembly and camera follow work independently. The demo sets the camera
bounds and enables following on both axes.

## Level End

Defeat the raiders and patrol boats to see the configured **SKIES SECURED**
screen. In LevelEditor, open **Level End → WindowItems** to edit the screen.
The **Other** items use the extra property `resultKey` to show `score` and
`targets`. **FLY AGAIN** rebuilds the same level and restores enemies, hull,
score, checkpoints, and the timer.

## Configure enemy fire

In Object Editor, open the raider or ship. **Target Distances → Attack** sets the
range using the X field in scene points. Under **Ranged Attack**, set **Targeting**
to `radial` to measure straight-line distance in any direction. Windup, recovery,
and cooldown set the timing. The raider steers in Swift and the patrol boat stays
in place. Both use the SDK node’s ranged-attack update to check the target and fire their configured volley.

To change just one boat, select its placement on the canvas. In the Primary
inspector, open **Ranged Attack**, enable **Override base ranged attack**, and enter
a **Cooldown (s)** value. For a different shot on that same boat, enable
**Override base projectiles** and edit its projectile entries. Save and sync the
level. Other boats keep their catalog settings.

## Configure projectile hits

In Object Editor, open the pilot, raider, or ship and expand **Projectiles → Impact**.
The pilot’s rounds target the enemy category and record hits against each enemy’s
**Allowed Times To Hit**. Raider and ship rounds target the player category and
leave **Applies Hit** off so the demo can enforce its brief hull protection period.
All three definitions consume the projectile on impact.

The pilot’s FIRE control shoots twin bullets with a 0.17-second interval.
Bullet auto-fire starts on. The separate ROCKET control fires the blue rocket on
demand, with a 0.95-second cooldown.
The center-mounted blue rocket starts at 120 points per second and uses thrust
of 4. Its artwork grows to 135% at 0.6 seconds and returns to normal at 1.2
seconds. Its hitbox retains its original size. Raider and ship entries each
configure one straight-flying round with a 2.6-second lifetime. Their ranged
attack policies determine when they fire.

Tap HOMING to fire the orange rocket, which has a 2.3-second cooldown. It initially
leaves along the aircraft's heading, then turns toward the nearest enemy in a
160-degree forward cone and within 1,000 points. Its turn limit is 210 degrees
per second. If it loses its target, it searches again from its current heading. A hit applies splash damage to other enemies within
300 points of contact. Fly toward the nearby raider and patrol boat to see the
orange blast ring and damage to both targets.

The SDK installs one weapon on the pilot for each catalog entry. In **Base Objects
Editor → Characters → pilot → Projectiles**, open the second entry to tune
the blue rocket’s `peakScale`, `scaleDuration`, or `fireInterval`. Open the
third entry to tune the orange rocket’s `homingTargeting`, `homingAimCone`,
`homingAcquisitionRange`, `homingReacquire`, and `Impact → splashRadius`. The demo gives each enemy the current target and the SDK fires its configured volley:

```swift
enemy.node.updateObstacleRangedAttack(at: clock.elapsedPlayTime, target: player,
                                     projectileParent: projectiles, rotation: enemy.node.zRotation)
```

Edit the projectile in **Object Editor**, save its catalog, and sync to Xcode.
Use an image already in the Xcode asset catalog or import new artwork before
running the game. The sample’s `sync-level.sh` also copies the supplied shot images.

The scene receives `didResolveProjectileImpact(_:)` after physics. It uses
`reachedHitLimit` to award points and trigger an explosion when an enemy goes down.
The demo still controls hull damage, score, and feedback.

## Edit the level

Open the sibling **Skypirates Workspace** folder in LevelEditor, then open
`Levels/Skypirates.plist`. Move a boat, island, raider, or pilot start and save.
From this demo folder run:

```sh
./sync-level.sh "../Skypirates Workspace"
```

The script copies the level and catalogs and updates five image sets in
`Skypirates/LevelArt.xcassets`. It requires Python 3. The hero and red-tinted enemy
share the `hero_plane` image set; its canonical source is `Assets/Images/Characters`.
The workspace also includes a matching copy under Obstacles for editor preview.
The enemy tint and flight rules are game-specific. Cloud placement and the ocean artwork
come from the workspace. The playable map bounds are defined in Swift. The demo is silent; it includes no music or sounds.

## Screen layout

The level uses `aspectFill` to cover the view while preserving proportions.
Different aspect ratios crop some scenery. HUD elements use safe-area anchors
and `hudLayoutReferenceSize` to scale on narrow displays.

## Development verification

The optional verification scripts live in
`Skypirates/Development/SceneVerification.swift`. Normal demo builds run without
automated input.

To enable verification, add `SKY_PIRATES_AUTOMATION` to the Debug configuration’s
**Swift Active Compilation Conditions** in Xcode. Add `--verify-gameplay` under
the scheme’s **Run → Arguments Passed On Launch**. Results are written to the
Xcode console. Remove the launch argument and compilation condition for ordinary
development. Release builds exclude the verification code.

## Licensing and artwork

The [MIT license](LICENSE) covers the demo’s Swift source code only. It excludes
the Scroller2d SDK, LevelEditor, artwork and other repository content.

LevelEditor is free to use. You can create, edit and save complete levels and
read exported plists with Foundation and your own types without an SDK license.

The included SDK key is valid only for the Skypirates demo and its original
bundle ID. You cannot reuse it for any other purpose.

Using any part of the Scroller2d SDK in your own app requires a paid license.
This includes the Swift data models, scene classes and runtime helpers.
Generate your own `api_license.plist` in LevelEditor for your app’s bundle ID.
Add it to the target’s **Copy Bundle Resources** at the bundle root and keep
it out of version control. See [SDK pricing and licensing](https://scroller2d.com/Pricing).

The concept and sprite artwork were AI-generated specifically for Skypirates using
OpenAI's built-in image-generation tool. No third-party asset pack was imported.
See [ARTWORK.md](ARTWORK.md) for prompts and provenance. Do not describe the artwork
as hand-drawn or guarantee that AI-generated images are unique or copyright-free.

## Rally beacon and all-direction respawn

Fly straight from launch through the gold rally beacon before the first patrol boat.
It lights up when activated. If the pilot loses the plane, the SDK checkpoint
controller returns the pilot to the last reached beacon, or to the launch point
if no beacon has been reached. The game restores the hull and gives the pilot a
short recovery window. The plane keeps its heading and the remaining enemies and
score carry forward.

Move the beacon in the editable workspace and sync the level to Xcode to change
the recovery point. Choose open water with room to continue in any direction.

## Configure actor gameplay

The pilot’s hull, protection windows, and flight controls read settings from CharacterList. The raider’s movement reads ObstacleList. Level Properties → Objectives assigns different score awards to raiders and ships and sets the victory goal.


### Viewport framing

The level plist supplies framing through Scene Sizes in LevelEditor. The SDK
applies it on installation and updates camera scale when the view changes.
A zoom limit can leave some of the requested area cropped. Check artwork
coverage and HUD readability on both narrow and wide displays.

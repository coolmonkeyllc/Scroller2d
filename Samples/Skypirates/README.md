# Skypirates

A top-down iPhone/iPad game demonstrating Scroller2d camera following in all 2D
directions, with propeller aircraft, enemy raiders, patrol boats, islands, and clouds.

![Actual Skypirates gameplay](Skypirates%20iOS%20Demo/Artwork/skypirates-gameplay.png)

## Run

1. Open [Skypirates.xcodeproj](Skypirates%20iOS%20Demo/Skypirates.xcodeproj) in Xcode 27.2 or later.
2. Choose the **Skypirates** scheme and an iPhone or iPad simulator, then Run.
3. Steer with the left joystick or WASD/arrows. Automatic firing starts enabled;
   tap AUTO to toggle bullet auto-fire. Hold FIRE/Space for bullets, tap ROCKET/1 or HOMING/2 for rockets, and use RESTART/R to replay.

The project uses the matching API in the sibling `Scroller2d.xcframework`.
Keep it beside the demo and workspace folders when cloning or downloading the repository.

## Explore

- [Watch the firing cooldown edit and follow along](https://www.scroller2d.com/Articles/spritekit-ranged-enemies-projectiles#firing-cooldown-demo)
- [Override and restore one patrol boat’s projectile](https://www.scroller2d.com/Articles/spritekit-ranged-enemies-projectiles#skypirates-patrol-projectile-override)

- [Full setup, controls, API integration, and verification](Skypirates%20iOS%20Demo/README.md)
- [Editable LevelEditor workspace](Skypirates%20Workspace/README.md)
- [Artwork provenance and prompts](Skypirates%20iOS%20Demo/ARTWORK.md)
- [Approved visual concept](Skypirates%20iOS%20Demo/Artwork/skypirates-concept.png)
- [Demo Swift MIT license](Skypirates%20iOS%20Demo/LICENSE)

The API's data models, catalog resolver, object creation, scene/contact delegates,
animation helpers, and both-axis camera follower are used directly. Configured
projectile impacts handle hit counting and bullet removal. The demo supplies
flight, hull protection, score, and feedback. The API's horizontal terrain builders are not used here.

The sample includes a signed runtime SDK license for the Skypirates demo bundle
identifier. If you change the bundle identifier for your own game, generate a
license for that identifier in LevelEditor.
The artwork is AI-generated and is separate from the demo code's MIT license.

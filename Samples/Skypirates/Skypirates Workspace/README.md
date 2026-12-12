# Skypirates workspace

Open this folder in Scroller2d LevelEditor, then open `Levels/Skypirates.plist`.
The level uses a 960 × 540 design scene with `scrollOrientation` set to `both`.
Positions extend across a 3,200 × 3,200 playable map. Use the canvas navigation controls to pan to distant placements.

- **Characters:** the pilot's start, image, and size.
- **Obstacles:** islands, six raiders, three patrol boats, and decorative clouds. The raider and ship catalog entries include their ranged attack, projectile impact, and hit-count settings.
- **Background:** the ocean sits beneath every placement. The cloud obstacle’s `parallaxSpeed` controls its drift in the game.

The iOS demo reads the existing Scroller2d model and catalog formats. Raider artwork
is tinted red by game code; its editor preview uses the shared green airplane image.
Cloud positions and sizes are editable placements. The demo sets the playable world boundaries in Swift.

After editing and saving, run `./sync-level.sh "../Skypirates Workspace"` from the
sibling Skypirates iOS Demo folder, then build and run the app again. The script's
canonical hero artwork source is `Assets/Images/Characters/hero_plane.png`; the copy
under Obstacles is supplied for editor preview.

If the canvas shows placeholders, open **File → Manage Image Sources** and verify
that the workspace's **Backgrounds**, **Characters**, and **Obstacles** folders are
available. Use **Relink** for any unavailable source.

The artwork is AI-generated; provenance and software licensing are documented in the
sibling demo's README and ARTWORK.md. No personal API license is included.

In Base Objects Editor, open **Characters → pilot → Projectiles**. The first entry fires twin bullets, and the second fires a powered rocket with a 135% visual peak over a 1.2-second scale cycle. The third entry fires an orange homing rocket with splash damage. FIRE, ROCKET, and HOMING fire the three entries independently. Only the twin bullets start in automatic mode.

## Try a projectile override on one patrol boat

1. Open the Sky Pirates sample in LevelEditor and click **Show Object** in the walkthrough.
2. In the right inspector, expand **Ranged attack** and turn on **Override base projectiles**.
3. In **Item 0**, set `flight` to `powered` and `launchSpeed` to 150. Keep the `enemy_round` image and click **Apply**.
4. Save the level, choose **Sync Level to Xcode…**, and run the demo. This edit is stored in `Skypirates.plist`. The other boats inherit their projectiles from `ObstacleList.plist`.

To restore the original shot, select the same boat, turn off **Override base projectiles**, then save, sync, and run again. The boat inherits straight flight at 270 points per second from the supplied base definition. The ranged attack timing override is separate.

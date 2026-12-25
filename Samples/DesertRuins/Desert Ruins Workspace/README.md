# Desert Ruins

Desert Ruins is a horizontal 874 × 402 landscape sample for Scroller2d LevelEditor. The explorer starts beside a flowering cactus, passes a supply crate and checkpoint beacon, jumps a 120-point gap along a coin trail, then passes the saw, guardian, and spikes before crossing a wider gap on two swinging ropes.

## Open the level

1. In LevelEditor, choose **File → Open Workspace…** and select the **Desert Ruins Workspace** folder.
2. Choose **File → Open Level…** and open **Levels/DesertRuins.plist**.
3. Pan right with the canvas navigation controls to see the saw, guardian, swinging ropes, and relic gate.

Keep the workspace folder together when moving or sharing it. Its file layout follows the editor's bundled Sample Workspace.

## Assets

- **Assets/Images/Backgrounds** contains an opaque sky and three transparent ridge layers with separate scroll speeds.
- **Assets/Images/Ground** contains repeating sandstone, left and right edge tiles, and the transparent gap tile.
- **Assets/Images/Obstacles** contains a cactus, crate, spikes, gate, crossing rope, and the eight-frame `watch_saw` sequence.
- **Assets/Images/Checkpoints** contains the three-frame Desert Ruins beacon. The checkpoint sits 49 scene points before the first gap.
- **Assets/Images/Coins** and **Artifacts** contain the Sundrop coin and Sun Relic.
- **Assets/Images/Characters** contains four sequences each for `dune_explorer` and `ruin_guardian`. All character frames use a 128 × 96 transparent canvas. Frame filenames start at `_00` and are in playback order.
- **Assets/Sounds** contains the 20-second `desertruins_theme.wav` loop, `blade_slash.wav`, `stone_hit.wav`, and `checkpoint_chime.wav`. The theme is referenced by the level background and the effects by the relevant object properties.

| Character sequence suffix | Frames | Suggested timing |
|---|---:|---|
| `Idle` | 6 | 0.17 s per frame, loop |
| `Running` | 8 | 0.08 s per frame, loop |
| `Jumping` | 6 | 0.09 s per frame, once |
| `Slash` | 6 | 0.07 s per frame, once |

The editor canvas displays the placed assets. The iOS sample provides player input, switch character states (including Jumping), play sounds in response to game events, and exercise collision and scrolling behavior. For the checkpoint demo, activate the beacon, miss the jump, and respawn at the beacon.

The explorer's platform movement sets `maximumJumps` to 2 to demonstrate a
double jump. Leave it unset or set it to 1 for a single jump.

## Edit the rope crossing

The first rope uses the `crossing_rope` obstacle entry and swings as one
straight sprite. The second uses `segmented_crossing_rope`. Its six catalog
children hang from a fixed anchor and bend and stretch under SpriteKit
physics. Both anchors are above the visible playfield.

Select a rope and move it to reposition its anchor. Use **Climbable span** to
change the grip area. On the second rope, **Segmented motion** controls stretch,
stiffness, damping, and connection points. The canvas shows the starting pose.
Save and run the iOS demo's sync script to try the changed motion in the simulator.

## Edit the flexible bridge

After the two ropes, the explorer crosses a 238-point ravine on the `plank_bridge`
obstacle. Its six 40-point planks are ordered catalog children. The near anchor is
the placement origin, and the far anchor is joint 6 at `(238, 0)`. The small
amount of slack gives the deck its starting sag. The links pivot under the
explorer's weight.

Select **Flexible rope bridge** and open **Segmented motion** to move the far
anchor or change walkability. The canvas shows the starting sag. Save and run
the iOS demo's sync script to try the bridge under load.

## Level End

The Level End section defines the results panel shown after the player takes the Sun Relic in the iOS demo. It includes a title, description, coin and relic totals, elapsed time, a replay item, and the synthesized `level_complete.wav` sound in `Assets/Sounds`.

## Reuse

The sample began with procedural artwork and synthesized audio. Its visuals were later refined with AI assistance toward rounded, outlined cartoon sprites. See [ARTWORK.md](../Desert%20Ruins%20iOS%20Demo/ARTWORK.md) for the current inventory, provenance notes, and asset workflow. The explorer is an original adventure character.

The art and audio in this workspace may be copied, edited, used commercially, and redistributed without attribution. To the extent any rights in those assets are held by the creator of this package, they are waived to the extent permitted by law. This applies to the supplied art and audio. Scroller2d software and API license terms are separate.

## Surface and underground scenes

Both scenes are stored in `Levels/DesertRuins.plist`. In Level Properties,
use **Scene & Arrivals** to inspect `surface / shaftExit` and
`underground / shaftLanding`. Select **Underground shaft** or **Return hatch**
to see the corresponding destination in the right inspector’s **Scene transition**
section. Save the level and use **Sync Level to Xcode** to test the round trip.

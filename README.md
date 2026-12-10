# Soundings

Browser playtest of a 2D maritime salvage game. The game is served directly from `docs/` on GitHub Pages and uses Canvas, HTML and CSS. There is no installation or asset build step.

The camera scrolls across continuous scene paintings. The chart is composed once from the depth map, a single sea texture, island art and docks. Gameplay sprites and HTML controls are separate from that artwork.

## Godot shooting test

[Play Soundings](https://onurozdi.github.io/idlebattle/character-test/). New Game places two finds along the cave floor for that run. Load Game restores the local checkpoint, including the positions and excavation state of those finds. The game saves periodically and when you use Menu. The center of the bottom bar shows the current action for E/X.

Choose Deer, Bear, Snake, or Boar with 1 / 2 / 3 / 4 or the target menu. Q/RB switches between the 12-round pistol and the 30-round G3. Use the mouse, Space, or RT to fire. The G3 fires continuously while held and its spread resets when released. Move with A/D, the arrow keys, or the left stick. Hold Shift/LT to run. Use the right stick to aim on a controller. R/LB reloads the equipped weapon, and its last shot starts an automatic reload. Backspace/Y resets the scene. F/B tests the human ragdoll in the combat area.

Use Lv. 2 as the reference for every new item with three levels. Finish gameplay tuning at Lv. 2 before deriving the weaker Lv. 1 and stronger Lv. 3 variants.

Equip the casting rod from the backpack, walk onto the water section of the lake deck, and face along the water. Use E/X to cast. Only a clear stretch of water between the player and the float starts fishing. Use E/X to set a bite or reel, including before a bite. F/B reels the float back automatically while waiting, cuts the line during a fight, or releases a landed fish. Once the float is back in hand you can move again. The first bite roll happens after 7–13 seconds. Further rolls use 4–8 second intervals, and bites can occur while the float is coming in. Fish above the rod's level build tension faster and take longer to reel in. Use short pulls and release to lower line tension, or use a higher-level rod to make the catch easier. Ripples follow the line while the fish stays submerged, and a lifted fish swings on the taut line. Lake Perch, Lake Trout, and Northern Pike can bite on any rod, with the latter two appearing more often on higher-level rods. Each species has Lv. 1 Small (58%), Lv. 2 Medium (34%), and Lv. 3 Trophy (8%) sizes. The catch display shows the size, weight, and sale price before you keep or release it. Keep opens the backpack placement preview. Pick a cell with the pointer or arrows/D-pad, rotate with R/RB, and place with E/X. Red cells show a blocked placement.

At full tension the line gives a 1.5-second warning before it snaps. When tension stays at zero for one second, the empty bar gives a 1.5-second warning before the fish escapes. The species determines the backpack shape across all three sizes. Lake Perch uses one cell, Lake Trout uses two, and Northern Pike uses three. Larger catches scale the same silhouette and command a higher sale price.

Small, medium, and trophy Perch weigh 0.24, 0.66, and 1.45 kg and sell for $14, $18, and $23. The packing reference is [Black Salt Games' DREDGE inventory design walkthrough](https://www.youtube.com/watch?v=m2ksh6rFsYA).

Use G/LB or click the reel to cycle 40%, 60%, and 80% with the rod in hand or the line in the water. The reel's outer arc shows tension. A run pays out line only when the fish overcomes the selected drag setting. Trophy fish run as soon as they are hooked, including close to the pier. Reeling during a run adds tension, especially with a rod below the fish's level. Between runs the tension eases when you release the reel. If the fish reaches the bank or gets 20 m away, the line breaks and the angler can cast again.

Tap Cast/E/X for the standard cast. Hold it to draw the rod farther back, then release to cast at the charged distance. At five seconds the rod casts automatically at twice the standard distance.

Open the demo panel with Tab or the controller's Start button. Use the arrow keys or D-pad to choose a row and E/X to apply it. Rod and animal selection live there, separate from the location, health, and money HUD.

Walk to the left edge of the woods and use E/X to enter Harbor Town. The right edge of town leads back to the woods. The fish market buys fish stored in the backpack. Living wildlife returns to its starting position and heals over the same travel time while you are in town. Toggle crouch with C/L3 to walk slowly and halve the distance at which bears, boars, and snakes notice you. Shots still provoke them.

Open the right-side backpack with I or the controller's Back button. Click an item or move the cursor to select it. Use Equip/E/X to hold it and free its cells. Use Stow/G/Y to put the held item back. Right-click or use Move/M/LB to start moving the selected item. Drop/F/B also releases the item in hand when no item is selected. Items splash and sink in the water. On dry ground they can be picked up with the Take action for 30 seconds before they fade. Choose a cell and confirm placement to put the item back in the backpack.

The starter pistol occupies one cell and the casting rod occupies four cells in a row while packed. Both can be moved or dropped. Pick up and equip dropped gear to use it again.

The source project is in `godot/` and uses Godot 4.7, GDScript, and the Compatibility renderer with no add-ons. Shots can deviate to either side of the aim. Every four hits on a live target raises Shooting by one level, up to Lv. 5, and narrows the spread. Scene reset keeps the current skill for that session.

Weapon damage values are defined at full strength within two metres. Damage then falls linearly by one fifteenth of its base value per additional metre, reaching one third at twelve metres and zero at seventeen metres.

The deer has 100 health. A close body hit deals 10 damage and reveals the health bar. A close head hit is lethal. The deer flees on a non-lethal hit or inside twelve metres. The bear charges when it sees the player within twelve metres or survives a bullet hit at any distance. Each connected swipe removes 33% of player health. Close shots deal 2 damage to the bear's body and 34 to its head. Entry marks follow the struck parts, and both animals lose their movement velocity on death and collapse under gravity at that location.

The snake slithers and gives chase within five metres or after surviving a bullet hit. Its lunge deals 15 damage on contact. Projectiles crossing its body have a 33% chance to register as a hit, dealing 40 damage within two metres. The snake rolls belly-up when killed.

The boar charges within ten metres or after surviving a bullet hit. A ram stops on contact, deals 28 damage and leaves a red tusk scratch. The living boar blocks passage. Close hits deal 2.5 damage to the boar's body and 40 to its head.

With matching export templates installed, build and test locally from the repository root:

```powershell
New-Item -ItemType Directory -Force godot/build/web
godot --headless --path godot --editor --import
godot --headless --path godot --fixed-fps 60 -- --self-test
godot --headless --path godot --export-release Web build/web/index.html
py -m http.server 8737 --bind 127.0.0.1 --directory godot/build/web
```

## Play

The red-and-white buoy east of the starting location marks a shallow salvage pickup. Pine Island's dock is west of the boat. The other three islands are farther out and can be reached by sailing.

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Move or steer | WASD / arrows | Left stick / D-pad |
| Jump or pay out crane chain | Space | A |
| Interact or retrieve chain | E | X |
| Cycle nearby actions | R | RB |
| Secondary action | F | B |
| Inventory | I | Y |
| Settings | Esc | Menu |

The same actions can be operated with touch or mouse. Tap an inventory cell to preview a placement, then tap it again or select Place. Tap the pending item to rotate it. The Deck's trackpad also works for aiming and inventory.

## First recovery

1. Steer east toward the nearby buoy and choose **Start Salvage**.
2. At the crane, select **Crane Controls**. Extend left toward the stern, then hold Jump to unspool the chain. Select **Exit Crane** and move to the stern to dive.
3. Swim down. Equip the Hooker with the secondary action, touch the jar and select **Tie Rope**, then swim to the hook and select **Hook**.
4. Swim up to **Climb Aboard**. Select the crane and hold Interact to lift the load. Retract toward the deck with Right, then hold Jump briefly and press Interact to secure it.
5. Return to Pine Island and sell the recovered cargo at the Shipyard. The price reflects its damage.

The starting boat carries a casting rod, jigging rod, beginner dive gear and one rope. Prices and physics constants are playtest values. Save data lives in the current browser profile and reloads at the last chart position.

## Run locally

```powershell
py -m http.server 8736 --bind 127.0.0.1 --directory docs
```

Open `http://127.0.0.1:8736/` in a browser.

# Soundings

Browser playtest of a 2D maritime salvage game. The game is served directly from `docs/` on GitHub Pages and uses Canvas, HTML and CSS. There is no installation or asset build step.

The camera scrolls across continuous scene paintings. The chart is composed once from the depth map, a single sea texture, island art and docks. Gameplay sprites and HTML controls are separate from that artwork.

## Godot shooting test

[Play the Godot test](https://onurozdi.github.io/idlebattle/character-test/). Choose Deer, Bear, Snake, or Boar with 1 / 2 / 3 / 4 or the target menu. Q/RB switches between the 12-round pistol and the 30-round G3. Use the mouse, Space, or RT to fire. The G3 fires continuously while held and its spread resets when released. Move with A/D, the arrow keys, or the left stick. Use the right stick to aim on a controller. R/LB reloads the equipped weapon, and its last shot starts an automatic reload. Backspace/Y resets the scene. F/B tests the human ragdoll in the combat area.

Use E/X anywhere on the lake deck to cast in the main scene, set the hook on a bite, and reel in the catch. Fish above the rod's level build tension faster and take longer to reel in. Use short pulls and release to lower line tension, or use a higher-level rod to make the catch easier. Ripples follow the line while the fish stays submerged, and a lifted fish swings on the taut line. Lake Perch, Lake Trout, and Northern Pike can bite on any rod, with the latter two appearing more often on higher-level rods. Each species has Lv. 1 Small (58%), Lv. 2 Medium (34%), and Lv. 3 Trophy (8%) sizes. The catch display shows the size, weight, and sale price before you keep or release it. Keep opens the backpack placement preview. Pick a cell with the pointer or arrows/D-pad, rotate with R/RB, and place with E/X. Red cells show a blocked placement. F/B cuts the line or releases a landed fish.

At full tension the line gives a 1.5-second warning before it snaps. When tension stays at zero for one second, the empty bar gives a 1.5-second warning before the fish escapes. Small, medium, and trophy fish take one, two, and three backpack cells respectively. Use comparable base value per cell for fish with similar catch odds. Rarer sizes get a modest premium per cell, currently 10% for medium fish and 20% for trophies of the same species.

Walk to the left edge of the woods and use E/X to enter Harbor Town. The right edge of town leads back to the woods. The fish market buys fish stored in the backpack. Living wildlife returns to its starting position and heals over the same travel time while you are in town. Toggle crouch with C/L3 to walk slowly and halve the distance at which bears, boars, and snakes notice you. Shots still provoke them.

Open the backpack with I or the controller's Back button. Select a stored item and use Drop or F/B. It splashes and sinks in the water. On dry ground it can be picked up with the Take action for 30 seconds before it fades. Choose a cell and confirm placement to put the item back in the backpack.

The starter pistol occupies one cell and the casting rod occupies four cells in a row. Both can be moved or dropped. Pick dropped gear back up to use it again.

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

# Bedrock touch rules in Cofre

Goal: with and without action buttons, touch acts like Bedrock's touch controls, and the action buttons show what they will do. Cofre sends only raw gestures. The **Cofre Touch** mod (`tools/cofre-touch`) applies the rules, because only the game knows the held item, hunger, game mode and crosshair target. Vanilla can't load mods, so it keeps the old fallback: tap = right click, hold = left button, buttons = mouse buttons.

## 1. What Bedrock does (sources)

| Fact | Source |
|---|---|
| "Tap and hold blocks to interact with them" (tap-to-interact modes). Crosshair mode: aim, then use the buttons. | [Controls][c] |
| Place block: tap the spot. Break block: hold on it (time depends on the tool, a ring shows progress). Use block: tap it. | [Controls][c] |
| Attack button: "Attack mobs and destroy blocks". Interact button: places, uses blocks/entities/items; when both the block and the item can be used, "the block overrules the item". | [Controls][c] |
| Entity extra actions run "when either long-pressing on the target or tapping the interaction button, located on top of the hotbar". Labels include Ignite, Feed, Milk, Shear, Board, Ride, Sit/Stand, Trade, Leash/Unleash, Saddle, Mount, Pose, Equip, Barter, Brush, Spawn Baby. | [Controls][c], [HUD][h] |
| Hold to eat, drink, draw a bow/crossbow, throw a trident. | [Food][f], [How to play][p] |
| Foods edible at full hunger: golden apple, enchanted golden apple, chorus fruit, honey bottle, suspicious stew. Anything goes in Creative. | [Food][f] |
| A shield rises while **sneaking**. | [Shield][s] |
| Sneak double-tap toggles; Sneak dismounts horses, boats and minecarts. | [Controls][c] |
| Long-press a hotbar slot for about 2 s to drop the stack. | [Controls][c] |
| Touch schemes came in 1.18.30 previews (2022) and became the default in 1.19.50. Later releases fixed details: Creative single-tap destroy (1.21.40), Pick Block button (1.21.60). | [1.19.50][r1], [1.21.40.22][r2], [1.21.60][r3] |

Not documented anywhere we found: the hold threshold, whether holding on a mob repeats hits, and air taps for every item. For these, Cofre picks the Java-faithful option (below).

[c]: https://minecraft.wiki/w/Controls
[h]: https://minecraft.wiki/w/Heads-up_display
[f]: https://minecraft.wiki/w/Food
[p]: https://minecraft.fandom.com/wiki/How_to_play
[s]: https://minecraft.wiki/w/Shield
[r1]: https://feedback.minecraft.net/hc/en-us/articles/10833168748557-Minecraft-1-19-50-Bedrock
[r2]: https://feedback.minecraft.net/hc/en-us/articles/30356048742413-Minecraft-Beta-Preview-1-21-40-22
[r3]: https://feedback.minecraft.net/hc/en-us/articles/34034576387469-Minecraft-1-21-60-Bedrock

## Game behavior

The mod chooses an action from the current target, held item and player state.
Once a hold starts, keep its action until release. Keep item and block actions
in Java's interaction order and drop held gestures when a screen opens. The
implementations and fixture cases are in [Cofre Touch](../tools/cofre-touch)
and [the touch tests](../tests/touch).

## 3. Gesture keys

Four keys that nobody binds and Apple keyboards don't have. Air sends each to the right GLFW key (26.2) and SDL scancode (26.3), on the same code path as Pause. F13–F25 aren't used because Air maps them to the wrong SDL scancodes (F15 becomes Pause).

| Gesture | Key | GLFW / SDL | Mod mapping |
|---|---|---|---|
| World tap | Pause | 284 / 72 | Cofre tap |
| World hold (down/up) | Scroll Lock | 281 / 71 | Cofre hold |
| Attack button (down/up) | Insert | 260 / 73 | Cofre attack button |
| Use button (down/up) | Print Screen | 283 / 70 | Cofre use button |

The mod reads the key codes from `InputConstants` at run time, and presses the player's `keyAttack` and `keyUse` (`KeyMapping.click` plus `setDown`). It reasserts held presses each tick, because closing a screen re-reads the physical keys. Everything runs on the client thread at the start of `handleKeybinds`.

## 4. State channel

**Choice: one UDP datagram to `127.0.0.1:47821`.** It's sent at the end of a client tick when the state changes, and every second as a heartbeat. Why:

- The JVM runs inside Cofre's own process, so loopback is instant. It needs no network permission, writes nothing to disk, and needs no polling.
- Java's `DatagramSocket` is in the standard library. On the Swift side, a BSD socket with a `DispatchSource` on the main queue is about 30 lines (`CofreGameInput.listenForTouchState`). Network.framework's UDP listener adds per-flow connection objects, which this doesn't need.
- A file in the game folder would mean about 20 writes a second to flash, plus polling.
- The heartbeat means Cofre drops the state after 3 s of silence (game closed, vanilla) and falls back to generic icons.

Format version 1 is one line of `key=value` pairs. Unknown keys are ignored, and another version is refused (`TouchState(datagram:)`).

| Key | Values |
|---|---|
| `v` | `1` |
| `t` | target: `none`, `block`, `entity` |
| `i` | `1` if using the target does something (container, door, bed, entity action, item frame) |
| `m`, `o` | main-hand and off-hand kinds: `empty food drink bow crossbow trident shield spyglass horn brush spear sword pickaxe axe shovel hoe shears bucket fire bonemeal egg lead tag fish throw block other` |
| `e` | `1` if hungry enough for ordinary food |
| `g` | `survival creative adventure spectator`, or `none` before a world |
| `a`, `u` | suggested Attack and Use icons (`none` means generic) |
| `h` | chip action or `-` |
| `s` | `1` while a game screen is open |
| `k` | open screen: `none container chat sign book other` |
| `gs` | GUI scale (with a screen open) |
| `p` | container panel `left,top,width,height` in GUI pixels; creative inventory includes its tabs |
| `tf` | `1` while chat, a sign, or a focused text field takes typing |
| `xs` | `1` on container screens when JEI, EMI or REI is installed (their search box focus isn't visible) |

Log markers: `[CofreTouch] state channel udp 127.0.0.1:47821 first=…` from the mod, and `[Cofre] touch state listening port=47821` then `[Cofre] touch state connected first=…` from Cofre. Each gesture decision logs, e.g. `[CofreTouch] tap -> ATTACK target=ENTITY main=sword` or `[CofreTouch] use button -> PRESS target=BLOCK main=block` (the first 200 per session). Cofre's Swift markers go to stdout (`CofreGameInput.gameLog`): Air sends stdout to `latestlog.txt` while the game runs, but Swift's `NSLog` doesn't get there.

## 5. Icons (`TouchIcons.swift`)

Context icon precedence lives in the mod and the icon art lives in CofreUI.

Without state (vanilla, or the mod silent for 3 s), Attack shows a **sword** (Bedrock's own generic Attack button) and Use shows a **hand**. Bedrock's generic Interact is a crosshair, but the owner found a "+" unclear (2026-11-26 screenshot), so Cofre uses the hand. No chip appears. Context icons fill 70% of the button face, like Bedrock's bold action-button icons; the small control glyphs stay at half. VoiceOver reads the action (Break, Eat, Place…) as the button's value. In no-button mode, the chip is the only context hint, as in Bedrock.

**Placement:** Bedrock's wiki and changelogs don't document where the default action buttons sit, and Bedrock lets players move every control. The only published reference is the button art: a sword for Attack and a crosshair for Interact. Cofre keeps both action buttons in the thumb's jump/sneak cluster at bottom right, with the same 52 pt size as before. Dock: Attack left of Sneak, Use under Sneak beside Jump. Classic and Minimal: a row above Sneak or Jump. In-place layout editing (ROADMAP "Later") is how a player gets Bedrock's freedom to move them.

## 6. Game screens: close and keyboard

Owner feedback (2026-11-26, NeoForge 26.2 + JEI): the top-right ⌨ and ✕ covered JEI's page arrows and item list. Bedrock attaches its close button to the panel, not the screen corner. Our research found no Bedrock close gesture, so none was added. A tap outside the panel keeps Java's meaning: it goes to the game.

| Situation | ✕ | ⌨ |
|---|---|---|
| Container (mod state has `p`) | Above the panel, right edge aligned with the panel's. It never sticks out past the panel, so it never sits over a list beside it. | Left of ✕, only while `tf=1`, with `xs=1`, or while the keyboard is up |
| No room above (tall chest) | Left of the panel, at its top | Under ✕ |
| No room anywhere, no panel (chat, menus), or no mod (vanilla) | Screen top-left corner (empty on vanilla screens) | Right of ✕; vanilla always shows it, since Cofre can't tell |

The buttons are 32 pt (× scale) with a 6 pt gap, so their 44 pt hit targets end at the panel edge. Placement is `TouchLayout.screenButtons`, and GUI px → points is `TouchLayout.panelPoints` (GUI px × GUI scale ÷ pixels per point).

## 7. Limits

- Java and Bedrock differ in places. Cofre follows Java's own interaction order, because it never does what Java can't: for example, holding food at a chest opens the chest.
- Item frames and armor stands are entities in Java. Frames act like Bedrock blocks (tap uses, hold knocks out). Armor stands are hit on tap, and Equip is a long press or the chip.
- The hold drop for hotbar stacks (Bedrock's 2 s press) isn't implemented.
- Mods that add items fall back to their use animation (eat, bow…) or `other`.
- A side panel's own search box (JEI, EMI, REI) isn't the screen's focused child, so `tf` can't see it. Instead, `xs=1` keeps ⌨ on container screens when one of those mods is installed. It now sits on the panel, clear of their lists.

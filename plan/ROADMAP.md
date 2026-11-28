# Cofre roadmap

The single list of everything planned, in progress, waiting on a decision, or saved for later. Detailed plans
live next to this file; this one links to them. Update the status here whenever work lands.

✅ done · 🚧 in progress · 🎯 next (approved) · 🤔 needs a maintainer decision · 💤 later · ❌ dropped

## Principles

- **The game's files are the truth** ([architecture](architecture.md)). Cofre adds only what the game can't do
  on a phone: jump straight in (quick play), settings that must be set before launch, file operations
  (backup, import/export, copy, safe delete), and checks before launch.
- **No redundancy.** If the game has it, Cofre says "Change this in game" instead of copying it.
- **Own Air when owning is simpler** ([own-air](own-air.md)). Air stays the engine.
- **Clean objects, no extra layers, ponytail.** One small Swift type per domain, in CofreKit.
- **Minecraft 26.2+ only, on Metal or Vulkan** (Ignacio, 2026-11-26). Older versions need OpenGL translation and
  don't run well, so Cofre doesn't offer, import or launch them; old instances show as Unsupported (export/delete).

## 🎯 Now: approved features (from the design draft)

The screens were drafted by Z in `Screens/Draft/` ([design-draft](design-draft.md)). Each one is built on CofreKit, and the old path it replaces is deleted in the
same step.

| # | Area | What ships | Status |
|---|---|---|---|
| 1 | **Instances** | Duplicate (with or without worlds, APFS clone), export/import `.zip`, delete with undo, groups (★ Favorites first), notes, per-instance Java, RAM (auto/manual), JVM args with safe rollback, loader version. The instance detail gains a "Before you play" tab (engine settings only; presets wait for a decision) | ✅ `a11a782` `5e60ee0` `9fab9ef` `2ed24ee` |
| 2 | **Accounts** | Remove with confirm, "Signed out, sign in again" row state, "Demo / doesn't own Java" warning, banners on Play | ✅ `263ff9b` `1c4e1b3` |
| 3 | **Logs and crash reports** | Live log with search and filter, a redacted share bundle (Settings › Logs › Share report, and the crash screen's Share). This is also step 1–2 of [auto-triage](auto-triage.md) | ✅ `d52e309` `d81b536` `577d44b` |
| 4 | **Worlds** | "Jump back in" on Play (recent worlds, quick play straight in), back up / restore, export / import `.zip`, copy to another instance, delete with undo plus Recently deleted, world cards | ✅ `8615a1e` `7c060fc` |
| 5 | **Content parity** | Resource packs, shaders and data packs get the mods treatment: installed list, on/off, update, delete. "In use" is read-only from the game | 🚧 Built and Mac/simulator-tested (`CofreKit/Content.swift`): Installed has Mods · Shaders · Packs · Data, every kind turns on/off and deletes by its file, updates come from Modrinth for every kind (a data pack goes back into its world; an in-use pack keeps its file name so the game's choice holds). "In use" reads `options.txt` and `config/iris.properties` / `oculus.properties` / `optionsshaders.txt`, never written. One `ContentKind` (`folderName`, `isInstallable`). Device markers `[Cofre] content …` not yet checked |
| 6a | **Over-the-air updates** | Play banner checks GitHub Releases once per launch and installs signed IPA via manifest | ✅ |
| 6 | **Downloads and versions** | A downloads strip on Play, resume/retry, background downloads, disk-space preflight, a version picker (releases/snapshots) and loader version list | 🚧 Built and Mac-tested (`CofreKit/Downloads.swift`, `VersionManifest.swift`): the queue survives relaunch (journal + resume data), big downloads on cellular ask (Download now / Wait) and start on Wi‑Fi, disk check in the version picker and before launch, snapshots switch, loader change from instance detail. Device markers `[Cofre] downloads …` not yet checked |
| 7 | **Modpack import + Files** | Import `.mrpack`/`.zip` from a file or link with staged rollback, "Open in Cofre" from Files and the share sheet | 🚧 Built and Mac-tested (`ModpackImport`: receive, inspect, links, rollback; Air still downloads mods and installs the loader, now off the main thread). Needs a device check: `[Cofre] pack import done` |
| 8 | ~~iOS niceties~~ | ❌ Not in the launcher: no heat/Low Power banner or power-saving switches. Big-download Wi-Fi gating stays in Downloads | — |
| 9a | **Own Modrinth client** | Mod pages show instance-matching versions first, then merge the complete Modrinth catalog in the background; the page path never asks Air for Modrinth versions | ✅ |
| 9 | **Engine seam** | Dissolve `CofreBackendAdapter`, the facade protocols and `MockBackend` into CofreKit + the Air bridge | 🎯 |
| 10 | **Rich mod pages** | Rendered About, Gallery with a full-screen viewer, video cards, links, changelog in Versions; one `ProjectPage` for Modrinth and CurseForge ([rich-mod-pages](rich-mod-pages.md)) | 🚧 Approved 2026-10-30; steps 1–2 in progress |

Z's variations, recommended picks taken (all approved):
- instances in sections with ★ Favorites first;
- packs and shaders "In use" read-only from the game;
- the Performance pack goes into a copy.

## 🚧 In progress

- **Mod compatibility with the renderer (AH):** built and simulator-tested (`ContentCompatibility` in
  `CofreKit/Compatibility.swift`); device markers `[Cofre] compat …` not yet checked.
  - ✅ a "Not on Metal · 26.3" badge on search rows, mod pages and installed rows (mods and shader packs);
  - ✅ a warning before Get (mods, and shader packs on Vulkan or on Metal without Iris);
  - ✅ a Play-time sheet ("Iris doesn't run here", with Turn off and play / Play anyway). It reads the instance's
    folder, so it holds for any instance, and it also covers an active shader pack on Vulkan (Turn off uses
    the shader mod's own switch).
- **Servers on the real engine:** W's UI (`1cb801d`) plus V's engine (`1feffeb`, `84f1e3d`, now in `CofreKit/Servers.swift`). Built and Mac-tested; needs a device check:
  - ping, join, copy, remove and discover are wired (`c1f7e99`); a duplicate is the same host and port (`play.x` = `play.x:25565`);
  - SRV records: ping looks them up; quick play leaves it to the game;
  - `cofre://join` without a card offers Add + Join (device-tested, B-008);
  - a world's Play uses quick play (`--quickPlaySingleplayer`);
  - server-card installs use the Import pack path (rollback, the real instance ID) and save the server to the new instance (bridge review B2).
  - Device markers: `[Cofre] server saved profile=… address=…`, `[Cofre] server quick play instance=… args=…`, `[Cofre] pack import done instance=… server=…`.
- **CofreKit migration:** started in `c379b09`, with servers moved in first.
- **Computed compatibility (BC)** ([compatibility](compatibility.md)): no hand-kept list. A renderer manifest is read from the Metallum jar we ship, mod jars are scanned for declared problems, desktop natives and direct OpenGL/Vulkan use, and shader packs are scanned too. This replaces AH's hand-written table. 💤 Later: dry-run preflight and a crash-learned feed (needs auto-triage).

## 🤔 Waiting on a decision

| Topic | Question |
|---|---|
| **Performance presets** | 💤 Maybe later, not in the launcher for now: the game's own Video Settings own quality and frame rate, and a second set of switches adds room for bugs. Was: Quality / Balanced / Battery tiles, heat-aware lowering, Performance pack ([performance](performance.md), design-draft §6) |
| Design draft open questions (1–8) | Settings › Game and Renderer as "defaults for new instances"? Undo toast instead of confirm for world delete? ~~Shader-crash "Turn shaders off"~~ ✅ yes, built in `5824a14`. Heat-aware on by default? Performance pack on 26.x? Notes and groups in `cofre.json`? Wait for Wi-Fi above 200 MB? `.mcworld` error only? |
| Auto-triage | ⏸ Not yet. Report bundle + Share stay; sending, triage and agent PRs wait |
| ✕ in menus | Change the icon to "← Back"? |
| Companion state mod | An optional tiny Fabric mod that reports exact game state (flying, swimming, which screen is open). Low priority |
| Public release | Our own Azure app for Microsoft sign-in; Metallum license and provenance; GitHub publishing (needs approval) |

## Decided against (for now)

- Performance presets (Quality/Balanced/Battery), heat-aware lowering, the Performance pack, and heat/Low Power banners.
  They duplicate the game's Video Settings and add room for bugs. The existing engine settings (renderer, memory,
  resolution) stay. The ideas remain in [performance](performance.md) and [design-draft](design-draft.md) §6.

## Done since the roadmap was written

- One dark look; the Look section is gone (`05c873c`).
- A shared CofreKit `Zip` built on Apple's Compression framework (`65f2e01`).
- Computed mod compatibility (`24fb0af`): the hand-written table is gone.
- A 15-second whole-app compile check for agents, which catches glue build breaks.
- NeoForge 1.21.1 runs on the iPad (2026-10-30): installs no longer deadlock and turn on JIT first (`bc3fbcc`, `8dba0f9`), the early window is off (`0470adf`), LWJGL is visible to its modules (`fcdef38`), and Auto picks MobileGlues for Forge/NeoForge before 1.21.11 (`fb248bd`).
- Cofre's crash screen shows for every game exit, including before the first frame (`0470adf`, `1ccd23a`).
- One bounds-checked NBT reader for servers.dat and level.dat (`3441443`); a saved world can't crash Cofre at launch.

## Known issues

| Issue | Plan |
|---|---|
| Changing Graphics, mipmaps or resource packs mid-game crashes Metal (Metallum reload; binary only) | The crash screen explains it (`ea3be34`); set them before launch; report upstream |
| On MC 26.3, Metal runs no Iris or Sodium (Metallum supports both only on 26.2); Distant Horizons needs GL | Crash naming (`e2fa287`) + AH's warnings |
| Metallum writes a log line per draw call (7 MB in 3 minutes), which likely costs FPS | Find a log-level switch or filter (performance #4) |
| Touch overlay checks for "menu open" 10 times a second | An Air hook folded into an existing patch |
| The 26.2 Metal kits now ship Cofre's MetalUniversal-Iris builds (Fabric, and native NeoForge without Connector) with Sodium 0.9.1 + Iris 1.11.2 (`scripts/metallum-iris.sh`); no device run yet | Device check per loader: preset → `Using graphics backend Metal`, title + world, then a shader pack ([metal-mods](reviews/metal-mods.md)) |
| Vulkan (Mojang's backend → MoltenVK) is now the only non-Metal renderer: modded instances without the Metal kit, Forge, Quilt and Fabric 26.3 run on it, but it has no device run yet | Device check: `scripts/scenarios/bench-vanilla-26.3-vulkan.json` must log `Using graphics backend Vulkan` |
| Settings changed in game used to be overwritten at launch | ✅ `0e18921`: the game owns VSync, FPS and language |
| Game untouchable for 45 s after launch | ✅ `aace89e` + the launch state machine `ff659d2` |

## Input and controls

- ✅ Done:
  - Dock / Classic / Minimal layouts and the Controls pane;
  - Auto input mode;
  - keyboard only when needed, with ⌨ toggling it;
  - Cofre owns the hotbar;
  - the old controls editor and Air's two-finger keyboard gesture are gone.
- 🧪 Built, the gestures still need a hands-on check: Bedrock touch on Fabric 26.2/26.3 and NeoForge 26.2 (native, no Connector) (`plan/touch-bedrock.md`).
  - Cofre sends raw tap, hold and button gestures; the Cofre Touch mod applies Bedrock's rules: tap hits mobs and uses blocks; hold breaks, eats, draws or interacts; sneak raises a shield; held attack repeats on mobs.
  - The action buttons show live context icons and an interact chip (Trade, Ride, Feed…) over UDP. Vanilla keeps right click / left hold.
  - 💤 Later: Bedrock's 2 s hotbar press to drop a stack.
- 🧪 Built, hands-on check pending: **Edit layout** (Bedrock's Customize controls), from ⋮ › Edit or Settings › Controls. It pauses the game; drag to move (8 pt grid, kept in the safe area), pinch or slide to resize, set per-control opacity, Reset, Done. Overlaps are outlined in red. Saved per size class (phone/pad) in `TouchControlSettings.layouts`.
- 💤 Later:
  - two-finger pick block;
  - Minimal's swipe-up hotbar;
  - flying, swimming and riding icons (Cofre Touch's state channel can now carry them);
  - let the TouchController mod take over;
  - controller navigation in menus.

## Crash and recovery

- ✅ Done:
  - Cofre's crash screen, with Metal-driver and OpenGL-mod diagnoses;
  - "Play again" rejoins the last world or server (`0af4d10`).
- 🎯 Next: share a report from the crash screen (area 3).
- 💤 Later:
  - crash-safe recovery: back up before loader or content changes, last-known-good profile, quarantine a bad mod;
  - auto-triage steps 3–4 (a scheduled triage routine, then draft fix PRs).

## Performance: Minecraft 26.2+ only ([ideal-engine](ideal-engine.md))

🎯 Approved 2026-11-05. Targets: iPhone 17 Pro and the A20 iPad mini. Versions before 26.2 get no performance work.

| Phase | What | Status |
|---|---|---|
| 0 | Bench on the iPhone 17 Pro: vanilla on Metal and on Vulkan, Fabric + Sodium + 30 mods, NeoForge + 100 mods; JFR, code cache, Metal HUD | ✅ `scripts/bench.sh` built · 🎯 next: the device run |
| 1 | JVM/JIT: signed natives overlay, detach the debugger after blessing (default once A/B passes), 192–256 MB code cache, compact object headers, GC and thread-QoS A/B, JDK 25 build we own | 🚧 switches built (`EngineOptions`), outside-bundle libraries logged · A/B on device next |
| 2 | Backends: **Cofre Metallum** fork (cut per-draw logging, memory climb, mid-game reload crash, pipeline cache, pacing, MetalFX) + **Mojang Vulkan → MoltenVK** co-primary + SDL3 for 26.3+ | 🚧 Cofre Metallum builds for 26.2/26.3 (macOS-verified); Vulkan in the picker · iOS runs next; pipeline cache, pacing, MetalFX after numbers |
| 3 | Mods on 26.x: Sodium 0.9 / Distant Horizons 3.1 on both backends, NeoForge on Vulkan without the Connector kit | 🎯 |
| 4 | Picker: Metal · Vulkan only; versions before 26.2 removed (picker, new instance, pack/server-card/instance import, launch); old instances show Unsupported. ANGLE, MobileGlues, Zink, GL4ES, Graft and the 1.21.11/26.1 Metal paths are gone | ✅ `5dd44f5` `1b6fd4d` + this change · 🔜 device check |

Done already: the frame rate is the game's (`0e18921`), and ProMotion's 30–120 Hz range is on.

## Owning Air ([own-air](own-air.md))

- ✅ Owned already:
  - JIT and the tunnel;
  - the launch screen and launch state;
  - the crash screen;
  - preferences;
  - mod resolution and installed state;
  - servers.dat;
  - logs;
  - touch input and the keyboard;
  - the version catalog;
  - icons.
- 🎯 Next, as part of the areas above:
  - profiles JSON;
  - worlds;
  - content;
  - a Modrinth client;
  - `.mrpack` import;
  - the accounts list;
  - the engine seam.
- Still on Air: JVM, renderers, game surface, input transport, Microsoft sign-in and refresh, Forge/NeoForge installers.
- Patch budget: 5 of 5 used. New hooks are folded into existing patches (0004 now carries the launch hooks).

## Audits

- ✅ Applied:
  - input (AA);
  - launch (AB, applied as AG's state machine);
  - settings ownership (AF).
- 🎯 Still to rerun one at a time and apply:
  - bridge, backend and prefs (AC);
  - SwiftUI app, tests and scripts (AD).

## Release and distribution

- 🤔 Public-release blockers:
  - an Azure app plus Mojang API approval;
  - Metallum license and provenance;
  - GPL source publishing with every build.
- 💤 Llave:
  - rebuild with the lake art;
  - notarize;
  - Windows build.
- 💤 Hosting the IPA on GitHub Releases. Link only to the project's GitHub Pages site; point to our Terminal command for pairing.
- 💤 CurseForge key entry in the app. Until then CurseForge search shows "needs a key".

## Later (from [missing-features](missing-features.md))

- **P1:**
  - skins and capes;
  - accessibility (Dynamic Type, VoiceOver, Reduce Motion);
  - Shortcuts / App Intents ("Launch instance", "Back up world", "Enable JIT");
  - iCloud backup of worlds and settings;
  - loader upgrade with rollback;
  - modpack update policy;
  - Java runtimes on demand;
  - Swift 6 language mode.
- **P2:**
  - FPS overlay 💤: the old Air performance HUD toggle didn't work and was removed (2026-10-30). If it comes
    back, put it in Cofre's in-game menu, not Settings;
  - widgets and Live Activity for downloads and launch;
  - Game Center (optional);
  - localization;
  - update notifications;
  - LAN server scan and ping history;
  - world thumbnails and stats.
- ~~**Might do: shaders on MobileGlues**~~ ❌ MobileGlues is gone (26.2+ on Metal or Vulkan only). Shaders wait for
  Iris's successor Aperture ([ideal-engine](ideal-engine.md) Phase 3).
- **P3 (skip):**
  - news, marketplace and Realms promos;
  - creator social feeds;
  - LAN relay hosting and voice;
  - Air's AI Agent and desktop panels.

## How work runs

- Take the `.work/.build-lock` before building (AGENTS.md rule 5). For device builds while others have work in progress, build from a clean worktree (`run.sh` uses `cd -P`).
- Install only through `scripts/run.sh` (device set in the local config).
- A weekly upstream report runs as a scheduled job ([UPSTREAM_STRATEGY](UPSTREAM_STRATEGY.md)).

# Servers

> Spec for the Servers pane. Engine: `CofreKit/Servers.swift`. Screenshots:
> PreviewHost: `-screen servers -servers <state>`. Device checks: issue #11.

## Why
The old Worlds pane listed Modrinth's top 50 public servers under "Servers", as if they were the player's. The
player's real servers (servers.dat) showed nowhere.

## Rules
| Rule | So |
|---|---|
| **The game's files are the only truth** | servers.dat (per instance) is the saved list. Cofre keeps no copy and reads it again on every show. Changes made in game show up in Cofre, and the other way round |
| **Cofre does what's awkward on a phone** | Join straight in (Quick Play), version check before launch, server-card mods (GAP-14), add from outside the game, copy to another instance |
| **No duplicated game UI** | No edit sheet, rename, reorder or resource-pack setting. The game owns those |
| **Recommendations stay apart** | "Recommended" (Modrinth) sits below My servers, is labeled, and is never written anywhere unless the player taps Add |

## Layout (picked: A)
| | A · Worlds \| Servers switch ⭐ | B · One stacked list |
|---|---|---|
| Compact | One picker: Play · Worlds · Servers | Play · Worlds, then sections Worlds → My servers → Recommended |
| Regular | Play beside a 380 pt pane with a Worlds · Servers picker | Same pane, longer scroll |
| Why | Mirrors the game's Singleplayer / Multiplayer. Each list grows without burying the other | Everything at once, but many worlds push servers off screen |

Servers pane, top to bottom:
1. Header "Servers", with **Paste** (adds the copied address to this instance).
2. **My servers · <instance>**: servers.dat in the game's order.
3. **Recommended**: "Popular on Modrinth for <loader version>. Cofre doesn't run or check these servers." 6 rows,
   then "Show N more". Anything already saved is hidden.

### Rules for the engine
- `id` only needs to be unique in one list (e.g. `"\(index):\(ip)"`; `ip` alone repeats). The UI reloads after every write.
- Write servers.dat atomically (temp file + rename) and keep unknown tags and order.
- **Never write while that instance's game runs**: Minecraft rewrites servers.dat when it leaves the Multiplayer
  screen and would drop the change. Throw a short error ("Close the game first") instead.
- Ping: 5 s timeout, at most ~4 at a time. Resolve `_minecraft._tcp` SRV for hosts without a port (NWConnection
  doesn't). Any handshake protocol works for status.
- LAN addresses and `[IPv6]:port` are valid. Duplicate addresses: the UI never adds one twice.

## Edge cases
| Case | Behavior |
|---|---|
| Version unknown (no ping yet, old server) | No badge; Join goes straight in |
| Server accepts many versions (ViaVersion) | Fits when the list contains the instance's version |
| Ping says one version, server accepts more | "Needs X" sheet offers "Try anyway" |
| Modded server without a card | Treated as vanilla. Modrinth may list its modpack: later |
| Same server in two instances | Two separate entries, like Minecraft. Delete removes one |
| Join from another instance on a Recommended row | Plays, doesn't save |
| Game running | Writes refused by the engine; the list still reads |
| servers.dat missing or corrupt | Empty list; never overwrite a file we couldn't parse |

The pane, flow and behavior tests are in `app/UI` (`CofreStore+Servers.swift`
and `ServersTests.swift`). The file codec is in CofreKit.

## Open questions
1. Plain `cofre://join?server=…` links (no card) still open the GAP-14 sheet. Offer "Add to <instance>" when no card
   is found? Needs a "no card" result from `CofreServerJoin`.
2. Same principle for worlds: should a world's Play launch straight into it (`--quickPlaySingleplayer`)?
3. A "Show Recommended" switch (families, privacy), or always on?
4. Paste adds to the instance on screen. Ask which instance instead?

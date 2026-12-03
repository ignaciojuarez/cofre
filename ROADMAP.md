# Cofre roadmap

Direction only. What is being built is in T3 threads and open PRs. Waiting and later work is in GitHub Issues (`waiting`, `later`). Decisions and history are in PR descriptions and commits.

## Why Cofre

A Minecraft: Java Edition launcher for iPhone and iPad that feels native: tap Play, JIT and the VPN turn on by themselves, mods and worlds are easy, and the game runs fast on Metal.

## Principles

- **The game's files are the truth** ([architecture](plan/architecture.md)). Cofre adds only what the game can't do on a phone: quick play, settings that must be set before launch, file operations (backup, import/export, copy, safe delete) and checks before launch. If the game has it, Cofre says "Change this in game".
- **Own Air when owning is simpler.** Air stays the engine: JVM, renderers, game surface, input transport, Microsoft sign-in, loader installers.
- **Clean objects, no extra layers.** One small Swift type per domain, in CofreKit.
- **Minecraft 26.2+ only, on Metal or Vulkan.** Older versions show as Unsupported (export/delete).
- **No performance presets or heat banners.** The game's Video Settings own quality and frame rate.
- **Microsoft sign-in only.** No offline accounts. An account that doesn't own Java shows as demo only, with a warning.
- **Development-signed builds.** JIT needs `get-task-allow`, so each person signs Cofre for their own device.

## Milestones

| Milestone | Outcome | Tracking |
|---|---|---|
| Daily driver | Instances, accounts, logs, worlds, content, downloads, modpacks, servers and compatibility checks all work on device | [#11](https://github.com/ignaciojuarez/cofre/issues/11) |
| Fast on 26.2+ | 60+ FPS with mods on iPhone 17 Pro and the A20 iPad mini; flat memory | [#13](https://github.com/ignaciojuarez/cofre/issues/13) |
| Cofre owns the launcher | Engine seam removed; Air is only the engine | [#12](https://github.com/ignaciojuarez/cofre/issues/12) |
| Richer mod pages | About, Gallery, videos, changelog for Modrinth and CurseForge | [#14](https://github.com/ignaciojuarez/cofre/issues/14) |
| Public release | Own sign-in app, licenses cleared, source published | [#9](https://github.com/ignaciojuarez/cofre/issues/9), [#10](https://github.com/ignaciojuarez/cofre/issues/10) |
| Later | Skins, accessibility, Shortcuts, iCloud, controller menus, crash recovery | [#15](https://github.com/ignaciojuarez/cofre/issues/15) |

Out of scope: news, marketplace, Realms promos, social feeds, LAN relay hosting and voice, Air's AI Agent and desktop panels.

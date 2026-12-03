# Crash reports: send automatically from the device

Decision (owner, 2026-12-02): the device sends crash reports automatically. Triage and draft fix PRs stay manual and are **not planned**; the sections below about the triage routine and PR status block are kept only as a reference for a possible later step.

Goal: when the game crashes, a redacted report goes to the project without the player doing anything. A maintainer reads the reports. No paid services.

## Flow

```
iPhone: the game exits abnormally
  └─ builds report.zip (report.json + trimmed logs, redacted) and sends it in the background
       └─ Settings › Reports has an off switch and a "send again" for failed sends
A maintainer: reads the incoming reports and deduplicates by crash signature
```

## Why this transport

| Option | Cost | Needs | Verdict |
|---|---|---|---|
| Email with attachment → a reports mailbox | Free (existing mailbox) | Mail app on the phone and a tap, so not automatic | Fallback for "Report a problem" |
| Prefilled GitHub issue URL | Free | A GitHub account; URL ≈ 8 KB, so summary only and the zip attached by hand | ✅ Fallback |
| App posts to the GitHub API | Free | A token inside the app | ❌ Never embed secrets |
| Own server or a serverless worker | Free tier or paid | Hosting, plus a public endpoint on the triage Mac | ❌ Not now |

## report.json: the context triage needs

| Group | Fields |
|---|---|
| App | Cofre version and build commit, Air commit, patches hash, install date |
| Device | Model (iPhone18,x), iOS version and build, RAM, free disk, thermal state, Low Power Mode, JIT mode (TXM/attached), VPN up |
| Instance | MC version, loader and version, mods (name, version, Modrinth/CF id, on/off), resource and shader packs, renderer (chosen → resolved), Java runtime, RAM setting → heap, JVM args, FPS cap, resolution scale, language |
| Session | Launch stages with timestamps, first-frame time, input mode, keyboard events, exit code, classified reason and clue, crash signature |
| Breadcrumbs | Cofre actions (`[Cofre] action …`), plus the **options.txt diff between launch and exit** (e.g. `graphicsMode: fast → fancy`) |
| Logs | latestlog.txt with Metallum per-frame spam dropped (it was 7 MB in 3 min); MC latest.log tail; crash-reports/*; hs_err_pid*.log |

**Signature:** a hash of the reason, the top native frame or Java exception with its top frame, the MC version and the renderer. One signature means one issue.

## Privacy, on by default

- Redact before zipping: access tokens, UUIDs, xuid, player name (becomes `player`), IPs and server addresses, emails, and container UUIDs in paths.
- The preview screen shows exactly what's sent. The user can remove logs and still send the summary.
- Crash reports send automatically after redaction. Settings › Reports turns this off, and the crash screen says what was sent. Reports from "Report a problem" still show a preview first.

## Build order

1. **Breadcrumbs.** Add `[Cofre] action` lines, an options.txt diff at exit, and log the Cofre version/build at start. This is small and helps today.
2. **report.zip, redaction tests and automatic sending** on a crash, with the Settings off switch (issue #18). The transport is still to be chosen: the app must never embed a token, so it needs an endpoint or a mail path.
3. Not planned: a triage routine and draft fix PRs.
4. A Metallum log level (see issue #13), so logs stay small and readable.

## Open questions

- Transport and where reports are stored: decided with the owner when this is built. Keep owner questions out of public issues.

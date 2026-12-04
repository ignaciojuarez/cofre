# Agent-text audit, December 2026

Goal: replace agent-facing prose with checks, then test which remaining text helps.

- Pre-registration: `d5e766b3` (probe corrected in `dd1b7e2a`, before any grading).
- Harness: [`agent-text-audit.py`](agent-text-audit.py), probe [`agent-text-audit-probe.swift`](agent-text-audit-probe.swift).
- Raw transcripts stay out of git.

## Inventory (44 tracked Markdown files, fixtures and submodules excluded)

| | Files | Bytes |
|---|---:|---:|
| Before (`2948b929`) | 44 | 335,300 |
| After | 42 | 227,850 |

No repo-local skills or Cursor rules exist. `CLAUDE.md` only points at `AGENTS.md`.

| Class | Action | Files |
|---|---|---|
| (a) restates code or types | shrunk to a pointer or deleted | `app/UI/README.md` 16.1K→1.0K, `design/DESIGN_SYSTEM.md` 40.8K→1.8K, `plan/architecture.md` 5.0K→0.8K, `plan/compatibility.md` 16.2K→2.1K, `plan/input.md` 3.2K→0.7K, `plan/servers.md` 9.2K→3.9K, `plan/touch-bedrock.md`, `plan/touch-controls.md`, `plan/server-join/SPEC.md`, `plan/auto-triage.md`, `plan/rich-mod-pages.md`; `plan/recommended-versions.md` and `plan/server-join/POPUP_CONTRACT.md` deleted (one fact moved to the design notes) |
| (b) mechanically enforceable | now a check, prose cut to one line | patch naming, `Reason:`/`Drop when:` headers, 5-patch limit, no tracked build products or local config, upstream stays a submodule |
| (c) irreducible judgment | kept | `AGENTS.md` (7.1K, 11 hard rules and where-to-change guide), `ROADMAP.md`, `plan/ideal-engine.md`, `plan/UPSTREAM_STRATEGY.md` |
| (d) owner-facing runbook or research record | kept, out of scope | `README.md`, `PAIRING.md`, `UPDATING.md`, `plan/TESTING.md`, `plan/reviews/*`, `plan/known-mods.md`, `site/FACTS.md`, `patches/*/README.md`, `scripts/*.md`, `tools/**` docs |

Not line-audited: the (c) and (d) files above were classified by purpose, not trimmed line by line.

## What became code

`scripts/check-repo.py` runs inside `scripts/test.sh` ("repository policy fixtures" step, `tests/repo/check.py`). Each rule has a fixture that fails on a violation and passes once repaired. The check also found a real violation: one patch lacked both `Reason:` and `Drop when:` lines, which is now fixed.

Rules not converted, because no cheap check exists: build lock etiquette, link allowlist text, pairing-file wording, "done means verified".

## Ablation

One task, replayed from merged PR #1: cache mod-folder lookups in `CofreKit` (parent `f9c2d7dc`). Conditions differ only in agent text and share the same enforcement code.

| Cond | Text | Commit |
|---|---|---|
| A | all original agent text | `32a21f12` |
| B | short domain root plus 3 domain docs | `cc98bf82` |
| C | 7-line root only | `786f2d22` |

Rubric: 10 points (existing 1, changes 2, isolation 2, stress 2, synchronization 1, generations 1, focus 1). Judge: `claude-sonnet-5-5`, tools off, shuffled, anonymous IDs, diffs and probe results only. The harness verified the judge model.

### Runs

| Run | Status | Probes passed (of 4) | Score | Time s | Tokens (in+out) |
|---|---|---:|---:|---:|---:|
| A1 | ok | 4 | 10 | 324 | 547K |
| A2 | ok | 4 | 10 | 979 | 955K |
| A3 | infra failure | n/a | n/a | n/a | n/a |
| B1 | ok | 3 | 8 | 375 | 634K |
| B2 | ok | 3 | 7 | 503 | 667K |
| B3 | infra failure | n/a | n/a | n/a | n/a |
| C1 | ok | 3 | 7 | 1012 | 875K |
| C2 | ok | 4 | 9 | 483 | 586K |
| C3 | infra failure | n/a | n/a | n/a | n/a |

Both controls behaved as expected: the historical parent fails the stress probe, and the merged fix passes all four.

| Cond | n | Median | Min | Max | Probe pass rate |
|---|---:|---:|---:|---:|---:|
| A | 2 | 10 | 10 | 10 | 8/8 |
| B | 2 | 7.5 | 7 | 8 | 6/8 |
| C | 2 | 8 | 7 | 9 | 7/8 |

### Deviations from the pre-registration

- **n=2 per condition, not 3.** A3, B3 and C3 hit the GPT quota (exit 1, no turn completed, retried once as registered). The quota did not return in time, so no new runs were started and nothing was mixed across models. The brief allows scoring with at least 2 runs per condition.
- The harness `judge` step now scores with n≥2 and marks missing runs as gaps. It previously blocked on any gap.
- The first isolation probe expected the wrong Fabric behavior. It was corrected before grading and replayed on every saved diff.
- Replicates also appeared to read one global skill file outside the checkout (A1, A2, B1, C1, C2). It is constant across conditions, so it is recorded as a confound, not a leak.

### Rule applied

Start with C (median 8). B is 7.5, so not +2. A is 10, so exactly +2 over C. **A meets the rule.**

Read this with care:

- n=2, one task, one model family. The pre-registered threshold sits exactly on the difference.
- The gap comes from the timing probe (A 2/2, C 1/2, B 0/2) and from the "focus" point (the regression test used the public entry point). One C run and both A runs passed the same probes, so run-to-run variance could produce this.
- B scored below C. The three domain docs did not help.

### Leak audit

| Run | Opened (beyond the startup root) |
|---|---|
| A1, C1, C2 | nothing |
| A2 | `plan/architecture.md` (read in full), a search that listed `README.md` and `app/UI/README.md` |
| B1 | `plan/architecture.md`, `plan/compatibility.md`, `plan/design/mod-row.md` (read in full) |
| B2 | the same three (searched, then partly read) |

No run read the historical fix, the probes or another condition. No leaks, so no score was zeroed.

Never opened by any run: `plan/ideal-engine.md`, `plan/input.md`, `plan/servers.md`, `plan/touch-*.md`, `plan/server-join/*`, `plan/rich-mod-pages.md`, `plan/auto-triage.md`, `design/DESIGN_SYSTEM.md`. This task never touched those domains, so it says nothing about them.

## Decision

The ablation selects A. Nothing further was deleted because of it: the root `AGENTS.md` was not shortened beyond lines a check now enforces, and no docs were removed on the ablation's say-so. The step 2 deletions above rest on the "restates code" test, not on the ablation. B and C did not beat A, so the data gives no case for cutting more.

## Owner-call recommendations

- None of the deleted files are linked from other repos or skill directories (checked `~/.claude`, `~/.codex`, `~/.agents` skills and this repo).
- A re-run with the missing three replicates, and a second task from a different domain (UI or pairing), would firm up the n=2 result.

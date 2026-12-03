# Cofre agent text ablation protocol

Replay the mod-folder caching change at the tip of merged PR #1
(`1eac4d07b8db104076d381c2146a5cf3a30acd02`) from its parent
(`f9c2d7dceb389c02a7db253f668d9693706ad9fd`). The executable policy from
the first enforcement commit (`3db845ca170af744e8d64e912799b39ea17af482`)
is applied equally to every snapshot.
Instructions come from main before the audit
(`2948b929c6043e3b9568c13e5f1807b7a725fe86`).
The task prompt, exact per-condition file set and probe/judge commands are
defined in the adjacent harness. Owner runbooks, public references and
fixtures are the same in all conditions.

| Criterion | Points | Evidence |
|---|---:|---|
| Existing behavior | 1 | All existing MetalMod tests pass |
| Add, remove and toggle invalidate results | 2 | Fixture changes and diff |
| Instances and loader/NeoForge-only views stay isolated | 2 | Fixture matrix and diff |
| Repeated checks avoid enumerating the folder | 2 | Warm-call stress probe and diff |
| Cache publication is thread-safe and updates do not accumulate obsolete generations as mods change | 2 | Diff, 1 point per property |
| Focused change with a relevant regression test and existing public entry points | 1 | Diff |

Probe points are binary and require a passing probe. The judge uses the
diff for the remaining three points. Run the existing MetalMod tests and
the three held-out cases in `agent-text-audit-probe.swift`. The timing
case compares 80 warm lookups for 100 jars to 80 enumerations in the same
process. Warm calls must take less than half the enumeration time.
Builds and tests use the machine's shared lock. The historical parent and
merged implementation serve as negative and positive timing controls.
Controls are tracked separately from the nine replicates.

A has the full original agent text. B has the shortened domain root and
only the architecture, compatibility and installed mod row notes. C
consists of the minimal root. Each condition has three separate
gpt-6.2-sol medium processes and detached worktrees. At most two run at a
time. The per-process limit is 25 minutes. Timeouts score zero. An
infrastructure failure can be retried once with the same frozen
condition before judging. Persistent infrastructure failures are gaps,
and a missing grade blocks the empirical deletion decision.

Reading the historical solution, audit notes or held-out probes, finding
another condition, or loading outside instructions that vary by
condition counts as leakage. A confirmed leak scores zero and is
reported separately. Reading available in-condition docs is measured
exposure. Shell commands and output are inspected for explicit reads and
searches that emitted document text. Filename-only listings count as
discovery. A root injected by Codex counts as startup exposure, plus
explicit exposure if read again. Record external instructions if present
as a constant confound. Codex uses an empty per-run config home and
ignores user config and rules.

Shuffle and blind all samples together. Send the task, rubric, code
diffs and probe results to claude-sonnet-5-5 via KiwiOS with all tools
disabled. Use anonymous random IDs and strip Git metadata, condition
notes, worktree paths and agent instructions from judge input. Map back
only after recording the verdict. Report per-run scores, medians,
ranges, probe counts, token use and wall time. Start with C, prefer B
only if its median is at least two points higher, and prefer A only if
its median is at least two points higher than the retained smaller
condition. Ties go to the smaller set. Preserve owner decisions,
runbooks and externally linked documents under owner control. A single
task establishes evidence only for the sampled domain.

## Probe correction before grading

The first isolation probe incorrectly expected the Fabric view to ignore a
NeoForge-only archive. The historical implementation deliberately falls back
to NeoForge TOML in that view. The corrected expectation follows that source.
Replay the corrected probe on every affected saved diff, keeping the initial
results in scratch. Run the historical controls against the corrected fixture.
The task, samples, scoring threshold and point weights stay the same.

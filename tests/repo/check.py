#!/usr/bin/env python3
"""Exercise the same repository checks used by the smoke runner."""

import runpy
from pathlib import Path
import subprocess
import tempfile


check = runpy.run_path(str(Path(__file__).resolve().parents[2] / "scripts/check-repo.py"))["violations"]

with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)

    def git(*args):
        subprocess.run(["git", *args], cwd=root, check=True)

    def track(path, content=""):
        file = root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(content)
        git("add", "-f", "--", path)

    git("init", "-q")
    header = "Reason: Needed downstream.\nDrop when: Upstream ships it.\ndiff --git a/file b/file\n"
    for n in range(1, 6):
        track(f"patches/fixture/{n:04}-change.patch", header)
    assert not list(check(root))

    cases = {
        "patches/fixture/0006-extra.patch": (header, "exceeds the limit of 5"),
        "patches/fixture/unnumbered.patch": (header, "NNNN-<description>"),
        "patches/fixture/0001-change.patch": ("diff --git a/file b/file\n+Reason: found in hunk\n", "Reason: line"),
        "patches/fixture/0002-change.patch": ("Reason: needed\nDrop when: \n\ndiff --git a/file b/file\n", "Drop when: line"),
        "upstream/fixture/edited.c": ("source", "belong in a submodule"),
        ".work/stamp": ("", "is tracked"),
        "artifacts/Cofre.ipa": ("", "is tracked"),
        "Cofre.ipa": ("", "is tracked"),
        "app/DerivedData/stamp": ("", "is tracked"),
        ".build-tools/signing/build/stamp": ("", "is tracked"),
        "scripts/run.local.config": ("", "is tracked"),
        "local.mobiledevicepairing": ("", "is tracked"),
    }
    for path, (content, expected) in cases.items():
        previous = (root / path).read_text() if (root / path).exists() else None
        track(path, content)
        errors = list(check(root))
        assert any(expected in error for error in errors), (path, errors)
        print(f"Rejected {path}: {expected}")
        if previous is None:
            git("rm", "-fq", "--", path)
        else:
            track(path, previous)
        assert not list(check(root)), (path, "still fails after repair")
    print("All repository policy fixtures passed after repair")

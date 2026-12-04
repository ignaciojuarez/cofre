#!/usr/bin/env python3
"""Check patch metadata and prevent local build products from entering Git."""

from collections import Counter
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys


def violations(root):
    entries = subprocess.check_output(["git", "ls-files", "--stage", "-z"], cwd=root)
    for entry in entries.decode(errors="surrogateescape").split("\0"):
        if not entry:
            continue
        metadata, path = entry.split("\t", 1)
        parts = PurePosixPath(path).parts
        if (
            set(parts) & {".work", "artifacts", "DerivedData"}
            or path.startswith(".build-tools/signing/build/")
            or path == "scripts/run.local.config"
            or path.endswith((".ipa", ".xcarchive", ".mobiledevicepairing", ".mobileprovision", ".p12"))
        ):
            yield f"{path}: local build product or configuration is tracked"
        if parts[0] == "upstream" and not metadata.startswith("160000 "):
            yield f"{path}: upstream sources belong in a submodule"
    patches = Counter()
    for patch in sorted(root.glob("patches/**/*.patch")):
        path = patch.relative_to(root)
        parts = path.parts
        if len(parts) != 3 or not re.fullmatch(r"[0-9]{4}-.+\.patch", parts[-1]):
            yield f"{path}: use patches/<upstream>/NNNN-<description>.patch"
            continue
        patches[parts[1]] += 1
        header = patch.read_text().partition("diff --git ")[0]
        for field in ("Reason", "Drop when"):
            if not re.search(rf"^{field}:[ \t]+\S", header, re.MULTILINE):
                yield f"{path}: patch header needs a {field}: line"
    for upstream, count in sorted(patches.items()):
        if count > 5:
            yield f"patches/{upstream}: {count} patches exceeds the limit of 5"


if __name__ == "__main__":
    errors = list(violations(Path(__file__).resolve().parents[1]))
    for error in errors:
        print(error, file=sys.stderr)
    sys.exit(bool(errors))

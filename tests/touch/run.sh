#!/usr/bin/env bash
# Runs Cofre Touch's pure decision table (tools/cofre-touch TouchRules) against tests/touch/TouchRulesTest.java.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.."; pwd)
JAVA_HOME=${JAVA_HOME_25:-/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home}
if [[ ! -x "$JAVA_HOME/bin/javac" ]]; then
    echo "skipped: no JDK 25 at $JAVA_HOME (set JAVA_HOME_25)"
    exit 0
fi
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
"$JAVA_HOME/bin/javac" --release 21 -d "$OUT" "$ROOT/tools/cofre-touch/src/cofre/touch/TouchRules.java" \
    "$ROOT/tests/touch/TouchRulesTest.java"
"$JAVA_HOME/bin/java" -ea -cp "$OUT" TouchRulesTest

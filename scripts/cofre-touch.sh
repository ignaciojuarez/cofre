#!/usr/bin/env bash
# Build Cofre Touch (tools/cofre-touch): the client mod that turns a world tap into attack or use by what's under the
# crosshair. 26.x jars are unobfuscated, so plain javac against Mojang's client jar is enough (no Gradle, no mappings).
#   scripts/cofre-touch.sh [OUT.jar]     default .work/cofre-touch/cofre-touch.jar
# Compiles against 26.2 (the shipped classes) and 26.3 (API check only). Downloads are hash-checked and cached in
# .work/cofre-touch; the jar has fixed timestamps, so its hash is reproducible.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.."; pwd)
SRC="$ROOT/tools/cofre-touch"
WORK="$ROOT/.work/cofre-touch"
OUT=${1:-$WORK/cofre-touch.jar}
# Version JSON hashes from Mojang's version_manifest_v2.json.
VERSIONS=("26.2 e1727c77c55b6a2eba6017591e866a02f3f5cb8d" "26.3 8696584e8d2da5726487597e6c5777480387ec22")
MIXIN=https://maven.fabricmc.net/net/fabricmc/sponge-mixin/0.17.5+mixin.0.8.7/sponge-mixin-0.17.5+mixin.0.8.7.jar
MIXIN_SHA256=03f0065023bfc3045d71bfb99872451d9ad5a0800a5a0dac34ab8c7d5c134f5d
# Controlify, for the SDL API types ControlifySdlMixin names (compile-only; its embedded sdl-api jar is read, never bundled).
CONTROLIFY=https://cdn.modrinth.com/data/DOUdJVEm/versions/VDw4mGkG/controlify-3.5.3%2Bmc26.2-universal.jar
CONTROLIFY_SHA256=9715da24f6a13bb34e5d358f72eb6bb1f68c6a9e792b350c294d81a93f819a63
# Libraries javac needs to read the Minecraft signatures the mod touches (compile-time only, never bundled).
LIBS="jspecify fastutil datafixerupper"

is25() { [[ -x "$1/bin/javac" ]] && "$1/bin/java" -version 2>&1 | grep -q 'version "25'; }
for home in "${JAVA_HOME:-/nonexistent}" /opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home \
  "$ROOT/.work/jdk-25/Contents/Home"; do
  if is25 "$home"; then JAVA_HOME=$home; break; fi
done
is25 "${JAVA_HOME:-}" || { echo "Cofre Touch needs JDK 25 (brew install openjdk@25)" >&2; exit 2; }

# fetch URL FILE ALGO HASH: download once, verify every time.
fetch() {
  if [[ ! -f "$2" ]]; then curl -fsSL "$1" -o "$2.part" && mv "$2.part" "$2"; fi
  [[ "$(shasum -a "$3" "$2" | cut -d' ' -f1)" == "$4" ]] || { rm -f "$2"; echo "Hash mismatch: $1" >&2; exit 1; }
}
mkdir -p "$WORK"
SOURCES=()
while IFS= read -r f; do SOURCES+=("$f"); done < <(find "$SRC/src" -name '*.java' | sort)
fetch "$MIXIN" "$WORK/mixin.jar" 256 "$MIXIN_SHA256"
fetch "$CONTROLIFY" "$WORK/controlify.jar" 256 "$CONTROLIFY_SHA256"
unzip -q -o -j "$WORK/controlify.jar" 'META-INF/embeddedJars/sdl-api-*.jar' -d "$WORK"
SDL_API=$(ls "$WORK"/sdl-api-*.jar | head -1)
for entry in "${VERSIONS[@]}"; do
  read -r mc sha <<<"$entry"
  fetch "https://piston-meta.mojang.com/v1/packages/$sha/$mc.json" "$WORK/$mc.json" 1 "$sha"
  read -r url csha < <(python3 -I -c 'import json,sys; c=json.load(open(sys.argv[1]))["downloads"]["client"]; print(c["url"], c["sha1"])' "$WORK/$mc.json")
  fetch "$url" "$WORK/client-$mc.jar" 1 "$csha"
  cp="$WORK/client-$mc.jar:$WORK/mixin.jar:$SDL_API"
  while read -r name lurl lsha; do
    fetch "$lurl" "$WORK/$name" 1 "$lsha"
    cp="$cp:$WORK/$name"
  done < <(python3 -I -c 'import json,sys
for l in json.load(open(sys.argv[1]))["libraries"]:
    a = l.get("downloads", {}).get("artifact")
    if a and l["name"].split(":")[1] in sys.argv[2].split():
        print(a["path"].rsplit("/", 1)[1], a["url"], a["sha1"])' "$WORK/$mc.json" "$LIBS")
  rm -rf "$WORK/classes-$mc"
  "$JAVA_HOME/bin/javac" --release 21 -nowarn -proc:none -encoding UTF-8 -cp "$cp" \
    -d "$WORK/classes-$mc" "${SOURCES[@]}"
done

mkdir -p "$(dirname "$OUT")"
python3 -I - "$OUT" "$WORK/classes-26.2" "$SRC/resources" "$ROOT/LICENSE" <<'PY'
import os, sys, zipfile
out, classes, resources, license = sys.argv[1:]
files = {"LICENSE_cofre_touch": license}
for base in (classes, resources):
    for d, _, names in os.walk(base):
        for n in names:
            if n != ".DS_Store":
                p = os.path.join(d, n)
                files[os.path.relpath(p, base)] = p
with zipfile.ZipFile(out + ".part", "w", zipfile.ZIP_DEFLATED) as z:
    for name in sorted(files):
        info = zipfile.ZipInfo(name, date_time=(1980, 2, 1, 0, 0, 0))
        info.compress_type, info.external_attr = zipfile.ZIP_DEFLATED, 0o644 << 16
        z.writestr(info, open(files[name], "rb").read())
os.replace(out + ".part", out)
PY
echo "Cofre Touch jar: $OUT $(shasum -a 256 "$OUT" | cut -d' ' -f1)"

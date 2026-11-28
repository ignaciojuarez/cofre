#!/usr/bin/env bash
# Build Cofre's Metal kit jars: MetalUniversal-Iris (MIT, PigeonCoders' fork of EternityQwQ/MetalUniversal with Iris
# shader support) for Minecraft 26.2, once for Fabric and once as a native NeoForge mod (no Connector bridge).
#   scripts/metallum-iris.sh [OUT_DIR]     default .work/metallum-iris/out
# Writes metallum-iris-fabric.jar and metallum-iris-neoforge.jar. scripts/run.sh copies them into the app; MetalMod
# installs the one for the instance's loader. Both jars keep mod id `metallum`.
# patches/metallum-iris: 0001 applies to both, *-neoforge-* only to the NeoForge build. The Fabric build compiles the
# natives (swiftc, CMake, iOS SDK); the NeoForge build reuses them. natives/ios/libglslang* and libSPIRV* are left
# out of both jars: on iOS the signed Frameworks/libglslang.dylib is used (extracting the jar's copy SIGBUSes).
# Built jars are cached in .work/metallum-iris until the pin, the patches or this script change.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.."; pwd)
WORK="$ROOT/.work/metallum-iris"
OUT=${1:-$WORK/out}
REPO=https://github.com/PigeonCoders/MetalUniversal-Iris.git
COMMIT=9e2a675896b646a729a76544c8c704a4f568cd9c   # iris-26.2-preview; Sodium 0.9.1 + Iris 1.11.2
VERSION=1.0.2-iris+9e2a675.cofre1                 # Fabric; NeoForge's version is in 0002's gradle.properties
PATCHES=("$ROOT"/patches/metallum-iris/*.patch)

stamp="$COMMIT $VERSION $(cat "${PATCHES[@]}" "$0" | shasum | cut -d' ' -f1)"
if [[ "$(cat "$WORK/built/stamp" 2>/dev/null || true)" != "$stamp" ]]; then
  # JDK 25 (the mod's toolchain): $JAVA_HOME, Homebrew, else the private copy scripts/metallum.sh downloads.
  is25() { [[ -x "$1/bin/java" ]] && "$1/bin/java" -version 2>&1 | grep -q 'version "25'; }
  for home in "${JAVA_HOME:-/nonexistent}" /opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home \
    "$ROOT/.work/jdk-25/Contents/Home"; do
    if is25 "$home"; then JAVA_HOME=$home; break; fi
  done
  is25 "${JAVA_HOME:-}" || { echo "MetalUniversal-Iris needs JDK 25 (brew install openjdk@25)" >&2; exit 2; }
  command -v cmake >/dev/null || { echo "MetalUniversal-Iris needs cmake (brew install cmake)" >&2; exit 2; }
  # SPIRV-Cross stamps its build time into libspvc (and so its LC_UUID); the commit time keeps the jars pinnable.
  export JAVA_HOME PATH="$JAVA_HOME/bin:$PATH" SOURCE_DATE_EPOCH=1792901218

  # checkout DIR [PATCH...]: the pinned commit plus Cofre's patches. Ignored files (natives, build caches) stay.
  checkout() {
    local dir=$1; shift
    git -C "$dir" checkout --quiet --force --detach "$COMMIT"
    git -C "$dir" clean -fdq
    for patch in "$@"; do
      git -C "$dir" apply --whitespace=nowarn "$patch" || { echo "Patch does not apply: $(basename "$patch")" >&2; exit 1; }
    done
  }
  common=() neoforge=()
  for patch in "${PATCHES[@]}"; do
    case "$(basename "$patch")" in *-neoforge-*) neoforge+=("$patch") ;; *) common+=("$patch") ;; esac
  done

  fabric="$WORK/src"
  if [[ ! -d "$fabric/.git" ]]; then
    mkdir -p "$WORK"
    git clone --quiet --filter=blob:none --no-checkout "$REPO" "$fabric"
  fi
  git -C "$fabric" cat-file -e "$COMMIT^{commit}" 2>/dev/null || git -C "$fabric" fetch --quiet origin
  checkout "$fabric" "${common[@]}"
  git -C "$fabric" submodule update --quiet --init --depth 1   # glslang, SPIRV-Headers, SPIRV-Cross for the natives
  # The native tasks skip a dylib that already exists, so rebuild them all from the pinned sources.
  rm -rf "$fabric/src/main/resources/natives" "$fabric"/build/libs/*.jar
  (cd "$fabric" && ./gradlew --no-daemon -q -Pmod_version="$VERSION" jar)

  neo="$WORK/neoforge"
  [[ -e "$neo/.git" ]] || git -C "$fabric" worktree add --quiet --detach "$neo" "$COMMIT"
  checkout "$neo" "${common[@]}" "${neoforge[@]}"
  natives="$neo/src/main/resources/natives"
  rm -rf "$natives" && mkdir -p "$natives"
  cp -R "$fabric/src/main/resources/natives/ios" "$fabric/src/main/resources/natives/macos" "$natives/"
  rm -f "$neo"/build/libs/*.jar
  (cd "$neo" && ./gradlew --no-daemon -q jar)

  rm -rf "$WORK/built" && mkdir -p "$WORK/built"
  cp "$fabric/build/libs/metallum-$VERSION.jar" "$WORK/built/metallum-iris-fabric.jar"
  zip -qd "$WORK/built/metallum-iris-fabric.jar" 'natives/ios/libglslang*' 'natives/ios/libSPIRV*'
  cp "$neo"/build/libs/metallum-iris-neoforge-*.jar "$WORK/built/metallum-iris-neoforge.jar"
  printf '%s\n' "$stamp" > "$WORK/built/stamp"
fi

mkdir -p "$OUT"
for jar in metallum-iris-fabric.jar metallum-iris-neoforge.jar; do
  if unzip -l "$WORK/built/$jar" | grep -Eq 'natives/ios/lib(glslang|SPIRV)'; then
    echo "$jar still bundles glslang" >&2; exit 1
  fi
  cp "$WORK/built/$jar" "$OUT/$jar"
  sha=$(shasum -a 512 "$OUT/$jar" | cut -d' ' -f1)
  echo "MetalUniversal-Iris jar: $OUT/$jar ${sha:0:16}"
  # The app installs a bundled jar only if it matches its pin (MetalMod and presets.json), so fail here instead.
  grep -q "\"file\": \"$jar\", \"sha512\": \"$sha\"" "$ROOT/app/UI/Sources/CofreKit/Resources/presets.json" \
    && grep -q "$sha" "$ROOT/app/UI/Sources/CofreKit/MetalMod.swift" \
    || { echo "$jar doesn't match its pin; update MetalMod.swift and presets.json to $sha" >&2; exit 1; }
done

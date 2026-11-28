# MetalUniversal-Iris patches (Cofre's Metal mod for 26.2)

`scripts/metallum-iris.sh` builds MetalUniversal-Iris (MIT, https://github.com/PigeonCoders/MetalUniversal-Iris, a
fork of EternityQwQ/MetalUniversal with Iris shader support) at `9e2a675` (`iris-26.2-preview`) for Minecraft 26.2,
once for Fabric and once as a native NeoForge mod. Both jars keep mod id `metallum`, so `MetalMod` detection works.
Output: `.work/metallum-iris/out/metallum-iris-{fabric,neoforge}.jar`; `scripts/run.sh` copies them into the app, and
`MetalMod.fabricPin`/`neoForgePin` (and `presets.json`) pin their SHA-512. Change a patch, rebuild, then update both pins.

The Fabric build compiles the natives (Swift bridge, SPIRV-Cross, glslang; needs Xcode, the iOS SDK and cmake). The
NeoForge build reuses them. `natives/ios/libglslang*` and `libSPIRV*` are left out of both jars: on iOS the signed
`Frameworks/libglslang.dylib` is used, and extracting the jar's copy SIGBUSes. `SOURCE_DATE_EPOCH` pins SPIRV-Cross's
build timestamp so the jars are byte-reproducible.

Both target Sodium 0.9.1 and Iris 1.11.2 exactly: their mixins are required, so other versions may fail to load.
Same rules as Air: at most 5 patches, each with `Reason:` and `Drop when:`. Patches named `*-neoforge-*` apply only to
the NeoForge build.

| Patch | Why |
|---|---|
| 0001 | Load Air's signed `Frameworks/libmetallum_iris.dylib` (the bridge with the compute and 3D-texture symbols) first |
| 0002 | NeoForge port: ModDevGradle build, `neoforge.mods.toml`, access transformer, NeoForge loader lookups, NeoForge's two extra backend methods as warn-once no-ops, the weather mixin on NeoForge's overload. `tools/neoforge/MixinTargetCheck.java` checks every mixin target offline |

Not device-verified yet (2026-11-28): see `plan/reviews/metal-mods.md`.

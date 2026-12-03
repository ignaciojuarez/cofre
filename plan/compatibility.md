# Mod and renderer compatibility

**2026-11-26 decision.** Target Minecraft 26.2 and later on Metal or Vulkan.
Earlier OpenGL routes were retired. Use the shipped renderer manifest and
[known mod evidence](known-mods.md) for current support rather than old version
tables.

Compatibility is a graded prediction. An explicit dependency, missing shipped
integration, unsupported native library or failed runtime preflight can block.
Bytecode references, native files with a usable alternate path, mixin targets
and shader requirements are signals for warnings. Mappings, conditional mixins
and GLSL preprocessor branches can make the same archive behave differently on
different renderers. An unknown mod should show that evidence is missing.

Build the renderer manifest from the shipped jar and use the same renderer
policy for launch and display. Compatibility checks should resolve declared
dependencies for the selected game and loader, and keep device evidence tied to
the renderer and build. A disposable JVM resolver and renderer check could catch
more failures before launch. Some mods wait for a world or touch global state,
so a successful probe still needs crash recovery.

If opted-in crash reports become a source, deduplicate redacted signatures,
count independent reports, expire old evidence, and publish only aggregate
results tied to an exact version and renderer. Keep raw reports private and
verify signatures before using a downloaded feed.

Current types and tests are in [CofreKit](../app/UI/Sources/CofreKit/Compatibility.swift)
and [CofreKitTests](../app/UI/Tests/CofreKitTests/ContentCompatibilityTests.swift).

## References

- [Fabric mod metadata](https://fabricmc.net/wiki/documentation:fabric_mod_json_spec)
- [Forge mod metadata](https://docs.minecraftforge.net/en/latest/gettingstarted/modfiles/)
- [JVM class-file format](https://docs.oracle.com/javase/specs/jvms/se21/html/jvms-4.html)
- [OpenGL 4.3 compute and buffer definitions](https://registry.khronos.org/OpenGL-Refpages/gl4/)
- [Iris shader properties](https://github.com/IrisShaders/Iris/tree/1.21.1/docs)

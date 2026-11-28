# Known mod compatibility

This table is generated from [`known-mods.json`](../app/UI/Sources/CofreKit/Resources/known-mods.json).

| Mod | Where it fails | Why | Evidence |
|---|---|---|---|
| Iris | Metal (unless metallum_iris) | Iris needs OpenGL with this Metal mod. Cofre's own 26.2 Metal mod runs shaders. | device ([evidence](../plan/reviews/metal-mods.md)) |
| Distant Horizons | Metal | Distant Horizons draws with OpenGL; turns Metal black. | device ([evidence](../plan/reviews/metal-mods.md)) |
| Oculus | Metal | Oculus uses OpenGL; the Metal renderer has no integration for it. | expected |
| Embeddium | Metal (fabric, forge, quilt, vanilla, unknown) | Embeddium uses OpenGL; the Metal renderer has no integration for it. | expected |
| Embeddium | Metal (neoforge) | This NeoForge renderer uses OpenGL; the 26.2 Metal kit has not validated it. | expected |
| Sodium | Metal (neoforge; with connector or fabric_api or fabric_renderer_indigo) | Sodium for NeoForge turns off Forgified Fabric API's renderer without replacing it; the game crashes when some blocks or mobs draw. | device ([evidence](../plan/reviews/metal-mods.md)) |
| OptiFine / OptiFabric | Metal | OptiFine uses OpenGL; the Metal renderer has no integration for it. | expected |
| ImmediatelyFast | Metal | ImmediatelyFast changes OpenGL render buffers; Metal has no integration for it. | expected |
| Voxy | Metal | Voxy owns an OpenGL renderer; the Metal renderer has no integration for it. | expected |
| Nvidium | Metal | Nvidium requires NVIDIA-specific OpenGL features unavailable on iOS. | expected |
| VulkanMod | Metal | VulkanMod uses a separate Vulkan renderer; Metal has no integration for it. | expected |
| Canvas | Metal | Canvas owns an OpenGL renderer; the Metal renderer has no integration for it. | expected |
| Exordium | Metal | Exordium changes the OpenGL display path; Metal has no integration for it. | expected |
| Iris addon | Metal | Iris addons use the OpenGL shader path; the Metal renderer has no integration for them. | expected |
| Controlify | Any renderer | Crashes on iPhone/iPad: its controller backend needs a Java feature iOS blocks. | device ([evidence](../plan/known-mods.md)) |
| Simple Voice Chat | Any renderer | Voice likely won't work: its audio code is built for PC. The game still runs. | expected |
| Plasmo Voice | Any renderer | Its voice library has no iPhone/iPad build. | expected |
| Physics Mod | Any renderer | Its physics engine ships PC-only native code. | expected |
| Iris | Vulkan | Iris needs OpenGL; it refuses Mojang's Vulkan renderer. | expected |

# Known mod compatibility

This table is generated from [`known-mods.json`](../app/UI/Sources/CofreKit/Resources/known-mods.json).

| Mod | Where it fails | Why | Evidence |
|---|---|---|---|
| Iris | Metal | Iris needs OpenGL; Metal runs without shaders for now. | device ([evidence](../plan/reviews/metal-mods.md)) |
| Distant Horizons | Metal | Distant Horizons draws with OpenGL; turns Metal black. | device ([evidence](../plan/reviews/metal-mods.md)) |
| Oculus | Metal | Oculus uses OpenGL; the Metal renderer has no integration for it. | expected |
| Embeddium | Metal (fabric, forge, quilt, vanilla, unknown) | Embeddium uses OpenGL; the Metal renderer has no integration for it. | expected |
| Embeddium | Metal (neoforge) | This NeoForge renderer uses OpenGL; the 26.2 Metal kit has not validated it. | expected |
| Sodium | Metal (neoforge) | This NeoForge renderer uses OpenGL; the 26.2 Metal kit has not validated it. | expected |
| OptiFine / OptiFabric | Metal | OptiFine uses OpenGL; the Metal renderer has no integration for it. | expected |
| ImmediatelyFast | Metal | ImmediatelyFast changes OpenGL render buffers; Metal has no integration for it. | expected |
| Voxy | Metal | Voxy owns an OpenGL renderer; the Metal renderer has no integration for it. | expected |
| Nvidium | Metal | Nvidium requires NVIDIA-specific OpenGL features unavailable on iOS. | expected |
| VulkanMod | Metal | VulkanMod uses a separate Vulkan renderer; Metal has no integration for it. | expected |
| Canvas | Metal | Canvas owns an OpenGL renderer; the Metal renderer has no integration for it. | expected |
| Exordium | Metal | Exordium changes the OpenGL display path; Metal has no integration for it. | expected |
| Iris addon | Metal | Iris addons use the OpenGL shader path; the Metal renderer has no integration for them. | expected |
| Sound Physics Remastered | Any renderer | PC-only: doesn't run on iPhone/iPad. | expected |
| Controlify | Any renderer | Crashes on iPhone/iPad: its SDL backend creates FFM upcall stubs (SIGBUS in `UpcallStub::create`). | device (iPhone 17 Pro, 2026-11-26) |
| Simple Voice Chat | Any renderer | PC-only: doesn't run on iPhone/iPad. | expected |
| Plasmo Voice | Any renderer | PC-only: doesn't run on iPhone/iPad. | expected |
| ReplayMod | Any renderer | PC-only: doesn't run on iPhone/iPad. | expected |
| Physics Mod | Any renderer | PC-only: doesn't run on iPhone/iPad. | expected |
| Iris | Vulkan | Iris needs OpenGL; it refuses Mojang's Vulkan renderer. | expected |

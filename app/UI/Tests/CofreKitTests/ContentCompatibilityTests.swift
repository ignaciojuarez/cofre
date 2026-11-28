import XCTest

@testable import CofreKit

final class ContentCompatibilityTests: XCTestCase {
    private let manifest = RendererManifest(
        gameVersions: ["26.2", "26.3"],
        integrations: ["iris": ["26.2"], "sodium": ["26.2"], "mixin": ["26.2"]])
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        for dir in ["mods", "shaderpacks", "config"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }
    private func write(_ path: String, _ text: String = "") throws {
        try text.write(to: root.appendingPathComponent(path), atomically: true, encoding: .utf8)
    }
    private func issue(
        _ name: String, _ kind: ContentKind = .mods, _ game: String, _ renderer: String,
        _ loader: Instance.Loader = .unknown, mods: Set<String>? = nil
    )
        -> CompatibilityIssue?
    {
        ContentCompatibility.issue(
            id: name, name: name, kind: kind, gameVersion: game, renderer: renderer, manifest: manifest, loader: loader,
            modIDs: mods)
    }

    func testMetalFlagsModsEvenOnManifestVersions() throws {
        let iris = try XCTUnwrap(issue("iris-fabric-1.8.0+mc26.3", .mods, "26.3", "metallum"))
        XCTAssertEqual(iris.badge, "Not on Metal · 26.3")
        XCTAssertEqual(iris.title, "Iris doesn't run here")
        XCTAssertEqual(iris.reason, "Iris needs OpenGL with this Metal mod. Cofre's own 26.2 Metal mod runs shaders.")
        XCTAssertNotNil(issue("Iris Shaders", .mods, "26.2", "metallum"))
        // MetalUniversal on Fabric 26.2 renders with Sodium (iPad mini, 57 FPS in world).
        XCTAssertNil(issue("sodium-fabric-0.9.0+mc26.2", .mods, "26.2", "libmetallum.dylib"))
        XCTAssertNil(issue("metallum-1.0.4", .mods, "26.2", "libmetallum.dylib"))
        // Metallum's own mixin package isn't a mod; an unknown mod has no evidence either way.
        XCTAssertNil(issue("MixinExtras", .mods, "26.3", "metallum"))
        XCTAssertNil(issue("JEI", .mods, "26.3", "metallum"))
        // Off Metal the manifest says nothing about mods.
        XCTAssertNil(issue("Sodium", .mods, "26.3", "vulkan"))
        // A renderer Cofre no longer offers has no verdict.
        XCTAssertNil(issue("Iris", .mods, "26.3", "mobileglues"))
    }

    func testIrisOnVulkanIsFlagged() throws {
        let vk = try XCTUnwrap(issue("iris-fabric-1.10.0+mc26.2", .mods, "26.2", "libMoltenVK.dylib"))
        XCTAssertEqual(vk.title, "Iris doesn't run here")
        XCTAssertEqual(vk.badge, "Not on Vulkan · 26.2")
        XCTAssertEqual(vk.reason, "Iris needs OpenGL; it refuses Mojang's Vulkan renderer.")
    }

    func testShaderPacksWarnOnVulkanAndOnMetalWithoutIris() throws {
        let vk = try XCTUnwrap(issue("Complementary", .shaders, "26.3", "vulkan"))
        XCTAssertEqual(vk.badge, "Not on Vulkan · 26.3")
        XCTAssertEqual(vk.title, "Shaders don't run here")
        XCTAssertNotNil(issue("BSL", .shaders, "26.3", "metallum"))
        XCTAssertEqual(
            issue("BSL", .shaders, "26.2", "metallum")?.reason, ContentCompatibility.irisOnMetal
        )
        XCTAssertNil(issue("BSL", .shaders, "26.3", "air"))
        XCTAssertNil(issue("Faithful", .resourcePacks, "26.3", "metallum"))
        // Shader packs are not a Metal path even without a manifest.
        XCTAssertNotNil(
            ContentCompatibility.issue(
                id: "BSL", name: "BSL", kind: .shaders, gameVersion: "26.3",
                renderer: "metallum", manifest: RendererManifest()))
    }

    func testPlayCheckCoversEnabledModsAndTheActiveShaderPack() throws {
        try write("mods/oculus-neoforge-1.8.0+mc26.2.jar")
        try write("mods/sodium-old.jar.disabled")
        try write("shaderpacks/ComplementaryReimagined_r5.9.3.zip")
        try write("config/oculus.properties", "enableShaders=true\nshaderPack=ComplementaryReimagined_r5.9.3.zip\n")
        // Vulkan: Oculus itself loads, the pack doesn't.
        let mg = ContentCompatibility.playIssues(
            gameDirectory: root, gameVersion: "26.2", renderer: "vulkan", manifest: manifest)
        XCTAssertEqual(mg.map(\.kind), [.shaders])
        XCTAssertEqual(mg.first?.file, "ComplementaryReimagined_r5.9.3.zip")
        // Turn off and play: the game's own switch goes off, so the next check is clean.
        try ContentCompatibility.turnOff(mg, gameDirectory: root)
        XCTAssertFalse(ShaderSwitch.isOn(in: root))
        XCTAssertTrue(
            ContentCompatibility.playIssues(
                gameDirectory: root, gameVersion: "26.2", renderer: "vulkan", manifest: manifest
            ).isEmpty)
    }

    func testPlayCheckOnMetalTurnsOffTheModAndSkipsItsPack() throws {
        try write("mods/iris-fabric-1.8.0+mc26.3.jar")
        try write("shaderpacks/BSL.zip")
        try write("config/iris.properties", "enableShaders=true\nshaderPack=BSL.zip\n")
        let issues = ContentCompatibility.playIssues(
            gameDirectory: root, gameVersion: "26.3", renderer: "metallum", manifest: manifest)
        XCTAssertEqual(issues.map(\.modName), ["Iris"])
        try ContentCompatibility.turnOff(issues, gameDirectory: root)
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: root.appendingPathComponent("mods/iris-fabric-1.8.0+mc26.3.jar.disabled").path))
        // Without an enabled shader mod, a configured pack doesn't run, so there's nothing to flag.
        XCTAssertTrue(
            ContentCompatibility.playIssues(
                gameDirectory: root, gameVersion: "26.3", renderer: "metallum", manifest: manifest
            ).isEmpty)
    }

    func testPlayCheckOnFabricMetalKeepsSodiumAndFlagsIris() throws {
        try write("mods/metallum-1.0.4.jar")
        try write("mods/sodium-fabric-0.9.0+mc26.2.jar")
        try write("mods/iris-fabric-1.10.0+mc26.2.jar")
        let issues = ContentCompatibility.playIssues(
            gameDirectory: root, gameVersion: "26.2", renderer: "libmetallum.dylib", manifest: manifest)
        XCTAssertEqual(issues.map(\.modName), ["Iris"])
        XCTAssertEqual(issues.first?.file, "iris-fabric-1.10.0+mc26.2.jar")
    }

    func testNeoForgeMetalFlagsOnlyUnvalidatedGLRendererMods() throws {
        XCTAssertNotNil(issue("iris-neoforge-1.8.0", .mods, "26.2", "metallum", .neoforge))
        XCTAssertNotNil(issue("oculus", .mods, "26.2", "libmetallum.dylib", .neoforge))
        XCTAssertNotNil(issue("embeddium", .mods, "26.2", "libmetallum.dylib", .neoforge))
        XCTAssertNotNil(issue("sodium-neoforge-0.9.2+mc26.2", .mods, "26.2", "metallum", .neoforge))
        XCTAssertNil(issue("JEI", .mods, "26.2", "metallum", .neoforge))
        XCTAssertNil(issue("sodium-fabric-0.9.0+mc26.2", .mods, "26.2", "metallum", .fabric))
        XCTAssertEqual(
            issue("embeddium", .mods, "26.2", "metallum", .neoforge)?.reason,
            ContentCompatibility.neoForgeMetalGL)
    }

    func testCofresMetalModRunsIrisAndShaderPacks() throws {
        let kit: Set<String> = ["metallum", MetalMod.shaderModID, "sodium", "iris"]
        for loader in [Instance.Loader.fabric, .neoforge] {
            XCTAssertNil(issue("iris-fabric-1.11.2+mc26.2", .mods, "26.2", "metallum", loader, mods: kit))
            XCTAssertNil(issue("BSL", .shaders, "26.2", "metallum", loader, mods: kit))
            // Stock MetalUniversal (no shader mixins), or nothing known about the folder, still warns.
            XCTAssertNotNil(issue("iris-fabric-1.11.2+mc26.2", .mods, "26.2", "metallum", loader, mods: ["metallum"]))
            XCTAssertNotNil(issue("BSL", .shaders, "26.2", "metallum", loader, mods: ["metallum", "iris"]))
            XCTAssertNotNil(issue("BSL", .shaders, "26.2", "metallum", loader))
        }
        // Iris addons stay flagged; Vulkan still refuses Iris.
        XCTAssertNotNil(issue("iris-flywheel-compat", .mods, "26.2", "metallum", .fabric, mods: kit))
        XCTAssertNotNil(issue("iris-fabric-1.11.2+mc26.2", .mods, "26.2", "vulkan", .fabric, mods: kit))
    }

    func testSodiumOnNeoForgeMetalIsFlaggedOnlyWithTheConnectorBridge() throws {
        let native: Set<String> = ["metallum", MetalMod.shaderModID, "sodium", "iris"]
        XCTAssertNil(issue("sodium-neoforge-0.9.1+mc26.2", .mods, "26.2", "metallum", .neoforge, mods: native))
        for bridge in ["connector", "fabric_api", "fabric_renderer_indigo"] {
            XCTAssertNotNil(
                issue("sodium-neoforge-0.9.1+mc26.2", .mods, "26.2", "metallum", .neoforge, mods: native.union([bridge])),
                bridge)
        }
    }

    func testPlayCheckReadsTheShaderCapableMetalJar() throws {
        func jar(_ path: String, _ entries: [String: String]) throws {
            try Zip.write(
                entries.sorted { $0.key < $1.key }.map { entry in (path: entry.key, data: { Data(entry.value.utf8) }) },
                to: root.appendingPathComponent(path))
        }
        let fabric = #"{"schemaVersion":1,"id":"metallum","version":"1.0.2"}"#
        try jar("mods/metallum-iris-fabric.jar", ["fabric.mod.json": fabric, "com/metallum/mixin/iris/A.class": ""])
        try write("mods/iris-fabric-1.11.2+mc26.2.jar")
        try write("shaderpacks/BSL.zip")
        try write("config/iris.properties", "enableShaders=true\nshaderPack=BSL.zip\n")
        XCTAssertEqual(
            ContentCompatibility.playIssues(
                gameDirectory: root, gameVersion: "26.2", renderer: "metallum", manifest: manifest, loader: .fabric),
            [])
        // The Iris build only loads on 26.2.
        XCTAssertEqual(
            ContentCompatibility.playIssues(
                gameDirectory: root, gameVersion: "26.3", renderer: "metallum", manifest: manifest, loader: .fabric
            ).map(\.modName), ["Iris"])
        // Stock MetalUniversal has no shader mixins.
        try jar("mods/metallum-iris-fabric.jar", ["fabric.mod.json": fabric])
        XCTAssertEqual(
            ContentCompatibility.playIssues(
                gameDirectory: root, gameVersion: "26.2", renderer: "metallum", manifest: manifest, loader: .fabric
            ).map(\.modName), ["Iris"])
    }

    func testDistantHorizonsIsFlaggedOnMetalOnly() throws {
        let dh = try XCTUnwrap(
            issue("DistantHorizons-3.3.3-26.2-fabric-neoforge", .mods, "26.2", "libmetallum.dylib", .neoforge))
        XCTAssertEqual(dh.title, "Distant Horizons doesn't run here")
        XCTAssertEqual(dh.reason, ContentCompatibility.distantHorizonsOnMetal)
        XCTAssertEqual(dh.badge, "Not on Metal · 26.2")
        XCTAssertNotNil(
            ContentCompatibility.issue(
                id: "uCdwusMi", name: "Distant Horizons", kind: .mods, gameVersion: "26.2", renderer: "metallum",
                manifest: manifest, loader: .fabric))
        XCTAssertNil(issue("DistantHorizons-3.3.3-26.2-fabric-neoforge", .mods, "26.2", "mobileglues", .neoforge))
    }

    func testDesktopNativeModsArePCOnlyOnAnyRenderer() throws {
        for (file, name) in [
            ("voicechat-neoforge-26.2-2.6.6", "Simple Voice Chat"),
            ("plasmovoice-neoforge-26.2-2.1.4", "Plasmo Voice"),
        ] {
            for renderer in ["libmetallum.dylib", "mobileglues", "zink", "auto"] {
                let found = try XCTUnwrap(issue(file, .mods, "26.2", renderer, .neoforge), "\(file) on \(renderer)")
                XCTAssertEqual(found.modName, name)
                XCTAssertEqual(found.badge, "PC-only")
            }
        }
        // Device-verified on NeoForge: it uses OpenAL effects, which iOS's OpenAL Soft has.
        XCTAssertNil(issue("sound-physics-remastered-neoforge-1.5.2+26.2", .mods, "26.2", "libmetallum.dylib", .neoforge))
        // Recording works; only video export needs FFmpeg.
        XCTAssertNil(issue("replaymod", .mods, "26.3", "vulkan", .fabric))
        XCTAssertEqual(
            ContentCompatibility.issue(
                id: "9eGKb6K1", name: "Simple Voice Chat", kind: .mods, gameVersion: "1.21.1", renderer: "mobileglues",
                manifest: manifest)?.badge, "PC-only")
        XCTAssertNil(issue("Sound Physics Remastered", .resourcePacks, "26.2", "metallum"))
        XCTAssertNil(issue("chatheads-neoforge", .mods, "26.2", "metallum", .neoforge))
    }

    func testPlayCheckFlagsTheReportedNeoForgeMetalFolder() throws {
        try write("mods/metallum-1.0.4.jar")
        try write("mods/DistantHorizons-3.3.3-26.2-fabric-neoforge.jar")
        try write("mods/sound-physics-remastered-neoforge-1.5.2+26.2.jar")
        try write("mods/waystones-neoforge-26.2.0.12.jar")
        let issues = ContentCompatibility.playIssues(
            gameDirectory: root, gameVersion: "26.2", renderer: "libmetallum.dylib", manifest: manifest,
            loader: .neoforge)
        XCTAssertEqual(issues.map(\.modName), ["Distant Horizons"])
        try ContentCompatibility.turnOff(issues, gameDirectory: root)
        XCTAssertTrue(
            ContentCompatibility.playIssues(
                gameDirectory: root, gameVersion: "26.2", renderer: "libmetallum.dylib", manifest: manifest,
                loader: .neoforge
            ).isEmpty)
    }

    func testKnownModsCatalogLoadsAndEveryEntryHasCopyAndEvidence() throws {
        XCTAssertGreaterThan(KnownModsCatalog.entries.count, 10)
        try KnownModsCatalog.validate(.init(schema: 1, mods: KnownModsCatalog.entries))
        XCTAssertTrue(KnownModsCatalog.entries.allSatisfy { !$0.reason.isEmpty })
        XCTAssertTrue(KnownModsCatalog.entries.allSatisfy { [.device, .expected].contains($0.evidence) })
    }

    func testKnownModsMatchIDsSlugsAndFilePrefixes() throws {
        XCTAssertNil(
            ContentCompatibility.issue(
                id: "sodium", name: "Sodium", kind: .mods, gameVersion: "26.2", renderer: "metallum",
                manifest: manifest, loader: .fabric),
            "validated Fabric 26.2 Sodium stays allowed on Metal")
        let neo = try XCTUnwrap(issue("sodium-neoforge-0.9.2.jar", .mods, "26.2", "metallum", .neoforge))
        XCTAssertEqual(neo.severity, .broken)
        let slug = try XCTUnwrap(
            KnownModsCatalog.match(
                id: "sodium", name: "Sodium", gameVersion: "26.2", renderer: "metallum", loader: .neoforge))
        XCTAssertEqual(slug.name, "Sodium")
        let file = try XCTUnwrap(
            issue("DistantHorizons-3.3.3-26.2-fabric-neoforge.jar", .mods, "26.2", "metallum", .neoforge))
        XCTAssertEqual(file.modName, "Distant Horizons")
        XCTAssertEqual(KnownModsCatalog.name(for: "iris-flywheel-compat-1.0.jar"), "Iris addon")
    }

    func testKnownModRendererAndLoaderConditions() throws {
        let neo = try XCTUnwrap(issue("sodium", .mods, "26.2", "metallum", .neoforge))
        XCTAssertEqual(neo.severity, .broken)
        XCTAssertNotNil(issue("iris", .mods, "26.3", "vulkan", .fabric))
        let pc = try XCTUnwrap(issue("physics-mod-3.0.20", .mods, "26.3", "vulkan", .fabric))
        XCTAssertEqual(pc.badge, "PC-only")
    }
}

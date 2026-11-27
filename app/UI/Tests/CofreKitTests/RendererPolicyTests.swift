import XCTest

@testable import CofreKit

final class RendererPolicyTests: XCTestCase {
    func testOnlyMetalAndVulkanAreChoicesAndOldRenderersReadAsAuto() {
        XCTAssertEqual(
            RendererPolicy.resolve(
                setting: "vulkan", globalSetting: "metallum", gameVersion: "26.3", loader: .vanilla,
                metalVersions: ["26.3"]), "vulkan")
        XCTAssertEqual(
            RendererPolicy.resolve(
                setting: "auto", globalSetting: "vulkan", gameVersion: "26.3", loader: .vanilla,
                metalVersions: ["26.3"]), "vulkan")
        for old in ["mobileglues", "angle", "libtinygl4angle.dylib", "zink", "gl4es", "nggl4es"] {
            XCTAssertEqual(
                RendererPolicy.resolve(
                    setting: RendererID(rawValue: old), gameVersion: "26.3", loader: .vanilla,
                    metalVersions: ["26.3"]), .metallum, old)
            XCTAssertEqual(RendererPolicy.normalized(RendererID(rawValue: old)), .auto, old)
        }
        XCTAssertEqual(
            RendererPolicy.resolve(
                profile: ["lastVersionId": "26.3", "renderer": "metal"], metadata: ["id": "26.3"],
                globalSetting: "mobileglues", metalVersions: ["26.3"]), "libmetallum.dylib")
        XCTAssertEqual(
            RendererPolicy.resolve(
                profile: ["lastVersionId": "26.3"], metadata: ["id": "26.3"], globalSetting: "mobileglues",
                metalVersions: []), "libMoltenVK.dylib")
    }

    func testAutoPickedRendererIsRecomputedForCurrentManifestAndGlobalChoice() {
        let profile: [String: Any] = [
            "lastVersionId": "26.3", "renderer": "libmetallum.dylib", "cofreRendererPicked": true,
        ]
        let metadata: [String: Any] = ["id": "26.3"]
        XCTAssertEqual(
            RendererPolicy.resolve(profile: profile, metadata: metadata, globalSetting: "auto", metalVersions: []),
            "libMoltenVK.dylib")
        XCTAssertEqual(
            RendererPolicy.resolve(
                profile: profile, metadata: metadata, globalSetting: "auto", metalVersions: ["26.3"]),
            "libmetallum.dylib")
        XCTAssertEqual(
            RendererPolicy.resolve(
                profile: profile, metadata: metadata, globalSetting: "vulkan", metalVersions: ["26.3"]),
            "libMoltenVK.dylib")
    }

    func testAutoMetalIsVanillaOnlyAndModdedVersionsUseVulkan() {
        let manifest: Set<String> = ["26.2", "26.3"]
        for loader in [Instance.Loader.fabric, .quilt, .neoforge, .forge] {
            XCTAssertEqual(
                RendererPolicy.resolve(setting: "auto", gameVersion: "26.2", loader: loader, metalVersions: manifest),
                "vulkan", loader.rawValue)
        }
        XCTAssertEqual(
            RendererPolicy.resolve(setting: "auto", gameVersion: "26.2", loader: .vanilla, metalVersions: manifest),
            "metallum")
        XCTAssertEqual(
            RendererPolicy.resolve(setting: "auto", gameVersion: "26.4", loader: .vanilla, metalVersions: manifest),
            "vulkan")
    }

    func testModRecommendationMatchesValidatedMetalRoutes() {
        let manifest: Set<String> = ["26.2", "26.3"]
        XCTAssertTrue(
            RendererPolicy.isRecommendedForMods(gameVersion: "26.3", loader: .vanilla, metalVersions: manifest))
        XCTAssertTrue(RendererPolicy.isRecommendedForMods(gameVersion: "26.2", loader: .fabric, metalVersions: []))
        XCTAssertTrue(RendererPolicy.isRecommendedForMods(gameVersion: "26.2", loader: .neoforge, metalVersions: []))
        XCTAssertFalse(
            RendererPolicy.isRecommendedForMods(gameVersion: "26.3", loader: .fabric, metalVersions: manifest))
        XCTAssertFalse(
            RendererPolicy.isRecommendedForMods(gameVersion: "26.2", loader: .forge, metalVersions: manifest))
        XCTAssertFalse(
            RendererPolicy.isRecommendedForMods(gameVersion: "26.2", loader: .quilt, metalVersions: manifest))
    }

    func testSavedMetalFallsBackToVulkanWithoutARoute() {
        XCTAssertEqual(
            RendererPolicy.resolve(setting: "metallum", gameVersion: "26.2", loader: .fabric, metalVersions: ["26.2"]),
            "vulkan")
        XCTAssertEqual(
            RendererPolicy.resolve(
                setting: "libmetallum.dylib", gameVersion: "26.4", loader: .vanilla,
                metalVersions: ["26.2"]), "vulkan")
        XCTAssertEqual(
            RendererPolicy.resolve(setting: "metallum", gameVersion: "26.2", loader: .vanilla, metalVersions: ["26.2"]),
            "metallum")
    }

    func testDebugScenarioCanKeepExplicitMetallumForFabric() {
        #if DEBUG
            RendererPolicy.allowMetalForModdedScenario = true
            defer { RendererPolicy.allowMetalForModdedScenario = false }
            for loader in [Instance.Loader.fabric, .neoforge] {
                XCTAssertEqual(
                    RendererPolicy.resolve(
                        setting: "metallum", gameVersion: "26.2", loader: loader,
                        metalVersions: ["26.2"]), "metallum")
            }
        #endif
    }

    func testAirIdentifiersUseAirLibraryNames() {
        XCTAssertEqual(RendererPolicy.airIdentifier(.metallum).rawValue, "libmetallum.dylib")
        XCTAssertEqual(RendererPolicy.airIdentifier(.vulkan).rawValue, "libMoltenVK.dylib")
        XCTAssertEqual(RendererPolicy.airIdentifier("libmobileglues.dylib"), "auto")
    }

    func testPickerOffersMetalOnlyWhereItHasARoute() {
        XCTAssertEqual(RendererPolicy.pickerRenderers().map(\.rawValue), ["auto", "metallum", "vulkan"])
        XCTAssertEqual(
            RendererPolicy.pickerRenderers(gameVersion: "26.3", loader: .vanilla, metalVersions: ["26.3"]).map(
                \.rawValue),
            ["auto", "metallum", "vulkan"])
        XCTAssertEqual(
            RendererPolicy.pickerRenderers(gameVersion: "26.3", loader: .fabric, metalVersions: ["26.3"]).map(
                \.rawValue),
            ["auto", "vulkan"])
        // A saved Metal choice stays visible (the screen shows why it's off).
        XCTAssertTrue(
            RendererPolicy.pickerRenderers(gameVersion: "26.3", loader: .fabric, metalVersions: [], current: .metallum)
                .contains(.metallum))
        XCTAssertEqual(RendererPolicy.displayName("libmobileglues.dylib"), "Auto")
    }

    func testRecommendedRendererFollowsAutoForVersionAndLoader() {
        let manifest: Set<String> = ["26.3"]
        XCTAssertEqual(
            RendererPolicy.recommendedRenderer(gameVersion: "26.3", loader: .vanilla, metalVersions: manifest),
            .metallum)
        XCTAssertEqual(
            RendererPolicy.recommendedRenderer(gameVersion: "26.3", loader: .fabric, metalVersions: manifest), .vulkan)
    }

    func testFabricMetalNeedsMetalUniversalOnAValidatedVersion() {
        let manifest: Set<String> = ["26.2", "26.3"]
        // Auto, the global choice and a saved Metal pick all run Metal once the mod is in.
        for (setting, global) in [("auto", "auto"), ("metallum", "auto"), ("auto", "metallum")] {
            XCTAssertEqual(
                RendererPolicy.resolve(
                    setting: setting, globalSetting: global, gameVersion: "26.2", loader: .fabric,
                    metalVersions: manifest, metalMod: true), "metallum")
        }
        // An explicit Vulkan choice still wins.
        XCTAssertEqual(
            RendererPolicy.resolve(
                setting: "vulkan", gameVersion: "26.2", loader: .fabric, metalVersions: manifest,
                metalMod: true), "vulkan")
        // Off its validated versions and loaders, nothing changes.
        XCTAssertEqual(
            RendererPolicy.resolve(
                setting: "auto", gameVersion: "26.3", loader: .fabric, metalVersions: manifest,
                metalMod: true), "vulkan")
        XCTAssertEqual(
            RendererPolicy.resolve(
                setting: "auto", gameVersion: "26.2", loader: .quilt, metalVersions: manifest,
                metalMod: true), "vulkan")
        XCTAssertTrue(
            RendererPolicy.pickerRenderers(gameVersion: "26.2", loader: .fabric, metalMod: true).contains(.metallum))
        XCTAssertEqual(
            RendererPolicy.recommendedRenderer(gameVersion: "26.2", loader: .fabric, metalVersions: [], metalMod: true),
            .metallum)
    }

    func testNeoForgeMetalNeedsTheFourModKit() {
        XCTAssertEqual(
            RendererPolicy.resolve(
                setting: "auto", gameVersion: "26.2", loader: .neoforge, metalVersions: [],
                metalMod: true), .metallum)
        XCTAssertEqual(
            RendererPolicy.resolve(
                setting: "auto", gameVersion: "26.3", loader: .neoforge, metalVersions: [],
                metalMod: true), .vulkan)
        XCTAssertFalse(RendererPolicy.pickerRenderers(gameVersion: "26.2", loader: .neoforge).contains(.metallum))
    }

    func testLaunchHandsAirTheMetalLibraryForAFabricFolderWithMetalUniversal() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let mods = root.appendingPathComponent("mods")
        try FileManager.default.createDirectory(at: mods, withIntermediateDirectories: true)
        let profile: [String: Any] = ["lastVersionId": "fabric-loader-0.19.3-26.2", "cofreRequestedLoader": "fabric"]
        let metadata: [String: Any] = [
            "id": "fabric-loader-0.19.3-26.2", "inheritsFrom": "26.2",
            "libraries": [["name": "net.fabricmc:fabric-loader:0.19.3"]],
        ]
        func pick() -> RendererID {
            RendererPolicy.resolve(
                profile: profile, metadata: metadata, globalSetting: "auto", gameDirectory: root,
                metalVersions: ["26.2"])
        }
        XCTAssertEqual(pick(), "libMoltenVK.dylib")
        // A jar named like Metal isn't enough: the Fabric id decides.
        try MetalModTests.jar(id: "notmetal").write(to: mods.appendingPathComponent("metallum-fake.jar"))
        XCTAssertEqual(pick(), "libMoltenVK.dylib")
        try MetalModTests.jar(id: "metallum").write(to: mods.appendingPathComponent("metaluniversal.jar"))
        XCTAssertEqual(pick(), "libmetallum.dylib")
    }
}

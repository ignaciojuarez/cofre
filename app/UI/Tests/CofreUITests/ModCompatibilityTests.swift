#if canImport(UIKit)
import XCTest
@testable import CofreUI
import CofreKit

final class ModCompatibilityTests: XCTestCase {
    override func setUp() {
        ModCompatibility.manifest = RendererManifest(integrations: ["iris": ["26.2"], "sodium": ["26.2"]])
    }
    override func tearDown() { ModCompatibility.manifest = RendererManifest() }
    func testAutoUsesRendererForInstanceVersionAndLoader() {
        // A loader without the validated Metal kit runs Vulkan, even when the version is in Metallum's manifest.
        ModCompatibility.metalVersions = ["26.2"]
        defer { ModCompatibility.metalVersions = [] }
        XCTAssertEqual(ModCompatibility.renderer(setting: "auto", gameVersion: "26.2", loader: "fabric"), "vulkan")
        XCTAssertEqual(ModCompatibility.renderer(globalSetting: "auto", gameVersion: "26.2", loader: "neoforge"), "vulkan")
        XCTAssertEqual(ModCompatibility.renderer(setting: "auto", gameVersion: "26.2", loader: "vanilla"), "metallum")
    }
    func testModsDoNotOfferMetalEvenOnManifestVersions() {
        XCTAssertEqual(
            ModCompatibility.entry(for: "iris")?.issue(gameVersion: "26.2", renderer: "metallum")?.reason,
            "Iris needs OpenGL; Metal runs without shaders for now.")
        XCTAssertNotNil(ModCompatibility.entry(for: "iris")?.issue(gameVersion: "26.3", renderer: "metallum"))
        XCTAssertEqual(
            ModCompatibility.entry(for: "sodium")?.issue(gameVersion: "26.3", renderer: "metallum")?.reason,
            "Metal runs this mod only in the validated 26.2 kit for now.")
    }

    func testLaunchDecisionWarnsOnlyEnabledIncompatibleMods() {
        let items = [
            InstalledItem(id: "iris.jar", name: "Iris", version: "1", enabled: true, projectID: "iris"),
            InstalledItem(id: "sodium.jar", name: "Sodium", version: "1", enabled: false, projectID: "sodium"),
        ]
        guard case .warn(let issues) = ModCompatibilityChecker.decision(items: items, gameVersion: "26.3", renderer: "metallum") else {
            return XCTFail("expected warning")
        }
        XCTAssertEqual(issues.map(\.modName), ["Iris"])
    }
}
#endif

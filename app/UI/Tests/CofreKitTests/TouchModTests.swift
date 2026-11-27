import XCTest

@testable import CofreKit

final class TouchModTests: XCTestCase {
    private var root: URL!
    private var bundled: URL!
    private var mods: URL { root.appendingPathComponent("mods") }
    private var installed: URL { mods.appendingPathComponent(TouchMod.file) }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        bundled = root.appendingPathComponent("bundled.jar")
        try Data("v1".utf8).write(to: bundled)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    func testFabricGetsTheJarAndAnUpdatedOneReplacesIt() throws {
        XCTAssertTrue(TouchMod.install(bundled, gameDirectory: root, loader: .fabric))
        XCTAssertEqual(try Data(contentsOf: installed), Data("v1".utf8))
        XCTAssertTrue(TouchMod.install(bundled, gameDirectory: root, loader: .fabric), "an up-to-date copy stays")
        try Data("v2".utf8).write(to: bundled)
        XCTAssertTrue(TouchMod.install(bundled, gameDirectory: root, loader: .fabric))
        XCTAssertEqual(try Data(contentsOf: installed), Data("v2".utf8))
    }

    func testVanillaAndOtherLoadersAreNeverTouched() {
        for loader in [Instance.Loader.vanilla, .forge, .quilt, .unknown] {
            XCTAssertFalse(TouchMod.install(bundled, gameDirectory: root, loader: loader))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: mods.path))
    }

    func testNeoForgeNeedsConnector() throws {
        try FileManager.default.createDirectory(at: mods, withIntermediateDirectories: true)
        try Data("stale".utf8).write(to: installed)
        XCTAssertFalse(TouchMod.install(bundled, gameDirectory: root, loader: .neoforge))
        XCTAssertFalse(FileManager.default.fileExists(atPath: installed.path), "NeoForge can't load it alone")
        try MetalModTests.neoForgeJar(id: "connector").write(to: mods.appendingPathComponent("connector.jar"))
        XCTAssertTrue(TouchMod.install(bundled, gameDirectory: root, loader: .neoforge))
        XCTAssertEqual(try Data(contentsOf: installed), Data("v1".utf8))
    }

    func testTurnedOffStaysOffAndNoBundleMeansNoMod() throws {
        XCTAssertFalse(TouchMod.install(nil, gameDirectory: root, loader: .fabric))
        try FileManager.default.createDirectory(at: mods, withIntermediateDirectories: true)
        try Data("v0".utf8).write(to: mods.appendingPathComponent(TouchMod.file + ".disabled"))
        XCTAssertFalse(TouchMod.install(bundled, gameDirectory: root, loader: .fabric))
        XCTAssertFalse(FileManager.default.fileExists(atPath: installed.path))
    }

    func testLaunchMetadataNamesTheLoader() {
        let fabric: [String: Any] = [
            "id": "fabric-loader-0.20.1-26.2", "libraries": [["name": "net.fabricmc:fabric-loader:0.20.1"]],
        ]
        XCTAssertEqual(Instance.Loader.launched(fabric), .fabric)
        XCTAssertEqual(Instance.Loader.launched(["id": "26.3"]), .vanilla)
    }
}

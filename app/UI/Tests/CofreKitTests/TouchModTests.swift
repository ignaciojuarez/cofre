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

final class TouchStateTests: XCTestCase {
    func testDecodesTheModsDatagram() throws {
        let s = try XCTUnwrap(
            TouchState(
                datagram:
                    "v=1 t=entity i=1 m=food o=shield e=1 g=survival a=sword u=trade h=trade s=0"))
        XCTAssertEqual(s.target, .entity)
        XCTAssertTrue(s.interactable)
        XCTAssertEqual(s.mainHand, "food")
        XCTAssertEqual(s.offHand, "shield")
        XCTAssertTrue(s.canEat)
        XCTAssertEqual(s.gameMode, "survival")
        XCTAssertEqual(s.attackIcon, "sword")
        XCTAssertEqual(s.useIcon, "trade")
        XCTAssertEqual(s.hint, "trade")
        XCTAssertFalse(s.screenOpen)
        XCTAssertTrue(s.inGame)
    }

    func testTitleScreenAndDefaults() throws {
        let s = try XCTUnwrap(TouchState(datagram: "v=1 g=none"))
        XCTAssertFalse(s.inGame)
        XCTAssertEqual(s.target, .none)
        XCTAssertNil(s.hint)
        XCTAssertEqual(s.attackIcon, "sword")
        XCTAssertEqual(s.useIcon, "use")
    }

    func testNoHintDashUnknownKeysAndBadTargets() throws {
        let s = try XCTUnwrap(TouchState(datagram: "v=1 t=lava h=- future=7 junk a= u=place"))
        XCTAssertNil(s.hint)
        XCTAssertEqual(s.target, .none, "an unknown target is none")
        XCTAssertEqual(s.attackIcon, "sword", "an empty value keeps the default")
        XCTAssertEqual(s.useIcon, "place")
    }

    func testDecodesTheOpenScreen() throws {
        let s = try XCTUnwrap(TouchState(datagram: "v=1 g=survival s=1 k=container gs=5 p=120,40,176,166 tf=1"))
        XCTAssertEqual(s.screenKind, "container")
        XCTAssertEqual(s.guiScale, 5)
        XCTAssertEqual(s.panel, TouchState.Panel(left: 120, top: 40, width: 176, height: 166))
        XCTAssertTrue(s.typing)
        let bad = try XCTUnwrap(TouchState(datagram: "v=1 k=other gs=0 p=1,2,3"))
        XCTAssertNil(bad.panel, "a short panel is ignored")
        XCTAssertNil(bad.guiScale)
        XCTAssertFalse(bad.typing)
        XCTAssertNil(TouchState(datagram: "v=1 p=1,2,0,5")?.panel, "an empty panel is ignored")
    }

    func testRefusesOtherVersionsAndNoise() {
        XCTAssertNil(TouchState(datagram: "v=2 t=block"))
        XCTAssertNil(TouchState(datagram: "t=block"))
        XCTAssertNil(TouchState(datagram: ""))
        XCTAssertNil(TouchState(datagram: "hello"))
    }
}

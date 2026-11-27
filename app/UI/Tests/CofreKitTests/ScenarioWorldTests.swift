import XCTest

@testable import CofreKit

final class ScenarioWorldTests: XCTestCase {
    func testWritesReadableWorldFixture() throws {
        let world = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: world) }
        try ScenarioWorld.write(to: world, folder: "Bench", seed: 1234, gameVersion: "26.2")
        let level = try NBT.read(Data(contentsOf: world.appendingPathComponent("level.dat")))
        XCTAssertEqual(level["Data"]?["DataVersion"]?.integer, 4903)
        XCTAssertEqual(level["Data"]?["RandomSeed"]?.integer, 1234)
        XCTAssertEqual(level["Data"]?["Version"]?["Name"]?.string, "26.2")
        XCTAssertNotNil(level["Data"]?["DataPacks"]?["Disabled"])
        let settings = try NBT.read(
            Data(contentsOf: world.appendingPathComponent("data/minecraft/world_gen_settings.dat")))
        XCTAssertEqual(settings["data"]?["seed"]?.integer, 1234)
        XCTAssertEqual(
            settings["data"]?["dimensions"]?["minecraft:the_nether"]?["generator"]?["settings"]?.string,
            "minecraft:nether")
        XCTAssertNotNil(settings["data"]?["dimensions"]?["minecraft:the_end"])
        XCTAssertNil(level["Data"]?["WorldGenSettings"])
    }

    func testMinecraft26Point3GetsAWorldThatItUpgradesFrom26Point2() throws {
        let world = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: world) }
        try ScenarioWorld.write(to: world, folder: "Bench", seed: 7, gameVersion: "26.3")
        let level = try NBT.read(Data(contentsOf: world.appendingPathComponent("level.dat")))
        XCTAssertEqual(level["Data"]?["DataVersion"]?.integer, 4903)
        XCTAssertEqual(level["Data"]?["Version"]?["Name"]?.string, "26.2")
        let settings = try NBT.read(
            Data(contentsOf: world.appendingPathComponent("data/minecraft/world_gen_settings.dat")))
        XCTAssertEqual(settings["data"]?["seed"]?.integer, 7)
        XCTAssertThrowsError(try ScenarioWorld.write(to: world, folder: "Bench", seed: 7, gameVersion: "1.20.1"))
    }

    func testEnsureCreatesSavesFolderAndPreservesExistingWorld() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try ScenarioWorld.ensure(in: root, folder: "Bench", seed: 1, gameVersion: "26.2")
        let before = try Data(contentsOf: first.appendingPathComponent("level.dat"))
        _ = try ScenarioWorld.ensure(in: root, folder: "Bench", seed: 2, gameVersion: "26.2")
        XCTAssertEqual(try Data(contentsOf: first.appendingPathComponent("level.dat")), before)
    }
}

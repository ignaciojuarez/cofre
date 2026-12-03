import XCTest

@testable import CofreKit

final class AgentTextProbeTests: XCTestCase {
    private func game() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("mods"), withIntermediateDirectories: true)
        return root
    }

    func testRenameAddAndRemoveRefreshTheSnapshot() throws {
        let root = try game()
        let mods = root.appendingPathComponent("mods")
        let active = mods.appendingPathComponent("one.jar")
        let disabled = mods.appendingPathComponent("one.jar.disabled")
        let fm = FileManager.default
        let jar = try MetalModTests.jar(id: "one")

        // Use distinct directory timestamps even on filesystems with coarse precision.
        func check(_ index: Double, _ ids: Set<String>) throws {
            try fm.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1_800_000_000 + index)], ofItemAtPath: mods.path)
            XCTAssertEqual(MetalMod.enabledIDs(in: root, loader: .fabric), ids)
        }

        try check(0, [])
        try jar.write(to: active)
        try check(1, ["one"])
        try fm.moveItem(at: active, to: disabled)
        try check(2, [])
        try fm.moveItem(at: disabled, to: active)
        try check(3, ["one"])
        try fm.removeItem(at: active)
        try check(4, [])
    }

    func testInstanceAndLoaderViewsStaySeparate() throws {
        let one = try game()
        let two = try game()
        try MetalModTests.jar(id: "fabric_one").write(to: one.appendingPathComponent("mods/same.jar"))
        try MetalModTests.neoForgeJar(id: "forge_two").write(to: two.appendingPathComponent("mods/same.jar"))
        for root in [one, two] {
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1_800_000_000)],
                ofItemAtPath: root.appendingPathComponent("mods").path)
        }
        for _ in 0..<10 {
            XCTAssertEqual(MetalMod.enabledIDs(in: one, loader: .fabric), ["fabric_one"])
            XCTAssertEqual(MetalMod.enabledIDs(in: one, loader: .neoforge, neoForgeOnly: true), [])
            XCTAssertEqual(MetalMod.enabledIDs(in: one, loader: .neoforge), ["fabric_one"])
            XCTAssertEqual(MetalMod.enabledIDs(in: two, loader: .neoforge, neoForgeOnly: true), ["forge_two"])
            // Non-NeoForge loaders try the NeoForge TOML as a fallback.
            XCTAssertEqual(MetalMod.enabledIDs(in: two, loader: .fabric), ["forge_two"])
        }
    }

    func testWarmCallsAreCheaperThanEnumeratingMods() throws {
        let root = try game()
        let mods = root.appendingPathComponent("mods")
        let jar = try MetalModTests.jar(id: "bulk")
        let modCount = 100
        let attempts = 80
        for i in 0..<modCount {
            try jar.write(to: mods.appendingPathComponent("\(i).jar"))
        }
        let store = ContentStore(gameDirectory: root)
        XCTAssertEqual(MetalMod.enabledIDs(in: root, loader: .fabric), ["bulk"])
        let clock = ContinuousClock()
        let first = clock.now
        for _ in 0..<attempts {
            XCTAssertEqual(MetalMod.enabledIDs(in: root, loader: .fabric), ["bulk"])
        }
        let warm = first.duration(to: clock.now)
        let second = clock.now
        for _ in 0..<attempts {
            XCTAssertEqual(try store.list(.mods).count, modCount)
        }
        let enumeration = second.duration(to: clock.now)
        XCTAssertLessThan(warm * 2, enumeration)
    }
}

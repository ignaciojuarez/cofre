import XCTest
@testable import CofreKit

final class CurseForgeTests: XCTestCase {
    func testSearchURLMapsTypeLoaderAndSort() {
        let url = CurseForge.searchURL(
            text: "create", projectType: "modpack", gameVersion: "1.21.1", loader: "neoforge", sort: "downloads",
            offset: 50, limit: 100)
        let c = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        let q = Dictionary(uniqueKeysWithValues: c.queryItems!.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(c.host, "api.curseforge.com")
        XCTAssertEqual(c.path, "/v1/mods/search")
        XCTAssertEqual(q["gameId"], "432")
        XCTAssertEqual(q["classId"], "4471")
        XCTAssertEqual(q["modLoaderType"], "6")
        XCTAssertEqual(q["sortField"], "6")
        XCTAssertEqual(q["index"], "50")
        XCTAssertEqual(q["pageSize"], "50")
        XCTAssertEqual(q["gameVersion"], "1.21.1")
    }

    func testVanillaLoaderAddsNoLoaderFilter() {
        let url = CurseForge.filesURL(modID: "238222", gameVersion: nil, loader: "vanilla", offset: 0)
        XCTAssertEqual(url.absoluteString, "https://api.curseforge.com/v1/mods/238222/files?index=0&pageSize=50")
    }

    func testFileSplitsGameVersionsFromLoadersAndKeepsMissingDownloads() throws {
        let json = """
            {"id": 5, "modId": 9, "displayName": "Mod 1.0", "fileName": "mod-1.0.jar", "releaseType": 2,
             "fileLength": 1234, "downloadUrl": null, "gameVersions": ["1.21.1", "NeoForge", "Client", "Java 21"],
             "dependencies": [{"modId": 3, "relationType": 3}],
             "hashes": [{"value": "md5", "algo": 2}, {"value": "abc", "algo": 1}]}
            """
        let file = try JSONDecoder().decode(CurseForge.File.self, from: Data(json.utf8))
        XCTAssertEqual(file.games, ["1.21.1"])
        XCTAssertEqual(file.loaders, ["neoforge"])
        XCTAssertEqual(file.sha1, "abc")
        XCTAssertEqual(file.channel, "beta")
        XCTAssertNil(file.downloadUrl)
    }

    func testModReadsLoadersAndLinks() throws {
        let json = """
            {"id": 1, "name": "Jade", "summary": "s", "logo": {"url": ""}, "links": {"websiteUrl": "https://www.curseforge.com/minecraft/mc-mods/jade"},
             "downloadCount": 1.5e8, "dateModified": "2026-10-27T17:15:43.9Z",
             "latestFilesIndexes": [{"gameVersion": "1.21.1", "modLoader": 6}, {"gameVersion": "1.20.1", "modLoader": 6}, {"gameVersion": "1.20.1", "modLoader": 4}]}
            """
        let mod = try JSONDecoder().decode(CurseForge.Mod.self, from: Data(json.utf8))
        XCTAssertNil(mod.iconURL)
        XCTAssertEqual(mod.loaders, ["neoforge", "fabric"])
        XCTAssertEqual(mod.gameVersions, ["1.21.1", "1.20.1"])
        XCTAssertNotNil(mod.updated)
    }

    func testNoKeyNeverReachesTheNetwork() async {
        let client = CurseForge(session: .shared) { "  " }
        do {
            _ = try await client.search(text: "x", projectType: "mod")
            XCTFail("expected missingKey")
        } catch { XCTAssertEqual(error as? CurseForge.Failure, .missingKey) }
    }
}

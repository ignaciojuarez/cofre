import Foundation

/// Small client for the official CurseForge API (api.curseforge.com only, never a mirror). Each person brings their
/// own key; it's read per request from `key` and never bundled, logged or sent anywhere else.
public final class CurseForge: @unchecked Sendable {
    public enum Failure: Error, LocalizedError, Equatable {
        case missingKey, rejectedKey
        case http(Int)
        public var errorDescription: String? {
            switch self {
            case .missingKey: "Add your CurseForge key in Settings to browse CurseForge."
            case .rejectedKey: "CurseForge didn't accept your key. Check it in Settings."
            case .http(let code): "CurseForge answered \(code)."
            }
        }
    }

    public struct Mod: Decodable, Sendable {
        public struct Logo: Decodable, Sendable { public let url: String? }
        public struct Links: Decodable, Sendable { public let websiteUrl: String? }
        public struct Author: Decodable, Sendable { public let name: String }
        public struct FileIndex: Decodable, Sendable {
            public let gameVersion: String
            public let modLoader: Int?
        }
        public let id: Int
        public let name: String
        public let summary: String?
        public let logo: Logo?
        public let links: Links?
        public let authors: [Author]?
        public let downloadCount: Double?
        public let dateModified: String?
        public let latestFilesIndexes: [FileIndex]?
        public var iconURL: URL? { logo?.url.flatMap { $0.isEmpty ? nil : URL(string: $0) } }
        public var pageURL: URL? { links?.websiteUrl.flatMap(URL.init(string:)) }
        public var updated: Date? { dateModified.flatMap(Modrinth.date) }
        public var gameVersions: Set<String> { Set((latestFilesIndexes ?? []).map(\.gameVersion)) }
        public var loaders: [String] {
            var seen = Set<String>()
            return (latestFilesIndexes ?? []).compactMap { $0.modLoader.flatMap(CurseForge.loaderName) }
                .filter { seen.insert($0).inserted }
        }
    }

    public struct File: Decodable, Sendable {
        public struct Dependency: Decodable, Sendable {
            public let modId: Int
            public let relationType: Int
        }
        public struct Hash: Decodable, Sendable {
            public let value: String
            public let algo: Int
        }
        public let id: Int
        public let modId: Int
        public let displayName: String
        public let fileName: String
        /// 1 release, 2 beta, 3 alpha.
        public let releaseType: Int
        public let fileLength: Int64?
        /// Nil when the author only allows downloads in CurseForge's app.
        public let downloadUrl: String?
        /// Game versions mixed with loader names and "Client"/"Server"/"Java 17" tags.
        let gameVersions: [String]
        public let dependencies: [Dependency]?
        let hashes: [Hash]?
        public var games: [String] { gameVersions.filter { $0.first?.isNumber == true } }
        public var loaders: [String] {
            gameVersions.map { $0.lowercased() }.filter { ["forge", "neoforge", "fabric", "quilt"].contains($0) }
        }
        public var sha1: String? { hashes?.first { $0.algo == 1 }?.value }
        public var channel: String { [2: "beta", 3: "alpha"][releaseType] ?? "release" }
    }

    /// CurseForge's class IDs for Minecraft, by Modrinth project type.
    public static func classID(_ projectType: String) -> Int {
        ["mod": 6, "modpack": 4471, "resourcepack": 12, "shader": 6552, "datapack": 6945][projectType] ?? 6
    }
    public static func loaderType(_ loader: String) -> Int? {
        ["forge": 1, "fabric": 4, "quilt": 5, "neoforge": 6][loader.lowercased()]
    }
    static func loaderName(_ type: Int) -> String? { [1: "forge", 4: "fabric", 5: "quilt", 6: "neoforge"][type] }
    /// Cofre's sort names to CurseForge's `sortField`.
    public static func sortField(_ sort: String) -> Int {
        ["downloads": 6, "updated": 3, "newest": 11][sort] ?? 2
    }

    public static func searchURL(
        text: String, projectType: String, gameVersion: String?, loader: String?, sort: String, offset: Int, limit: Int
    ) -> URL {
        var q: [URLQueryItem] = [
            .init(name: "gameId", value: "432"), .init(name: "classId", value: "\(classID(projectType))"),
            .init(name: "searchFilter", value: text), .init(name: "sortField", value: "\(sortField(sort))"),
            .init(name: "sortOrder", value: "desc"), .init(name: "index", value: "\(offset)"),
            .init(name: "pageSize", value: "\(min(limit, 50))"),
        ]
        if let gameVersion { q.append(.init(name: "gameVersion", value: gameVersion)) }
        if let type = loader.flatMap(loaderType) { q.append(.init(name: "modLoaderType", value: "\(type)")) }
        return url("mods/search", q)
    }
    public static func filesURL(modID: String, gameVersion: String?, loader: String?, offset: Int) -> URL {
        var q: [URLQueryItem] = [.init(name: "index", value: "\(offset)"), .init(name: "pageSize", value: "50")]
        if let gameVersion { q.append(.init(name: "gameVersion", value: gameVersion)) }
        if let type = loader.flatMap(loaderType) { q.append(.init(name: "modLoaderType", value: "\(type)")) }
        return url("mods/\(modID)/files", q)
    }
    static func url(_ path: String, _ query: [URLQueryItem] = []) -> URL {
        var c = URLComponents(string: "https://api.curseforge.com/v1/\(path)")!
        c.queryItems = query.isEmpty ? nil : query
        return c.url!
    }

    private struct Envelope<T: Decodable>: Decodable { let data: T }
    private let key: @Sendable () -> String?
    private let session: URLSession
    public init(session: URLSession = .shared, key: @escaping @Sendable () -> String?) {
        self.session = session
        self.key = key
    }

    public func search(
        text: String, projectType: String, gameVersion: String? = nil, loader: String? = nil,
        sort: String = "relevance", offset: Int = 0, limit: Int = 50
    ) async throws -> [Mod] {
        try await get(
            Self.searchURL(
                text: text, projectType: projectType, gameVersion: gameVersion, loader: loader, sort: sort,
                offset: offset, limit: limit), as: [Mod].self)
    }
    public func mod(id: String) async throws -> Mod { try await get(Self.url("mods/\(id)"), as: Mod.self) }

    /// A project's files, newest first. Pages through at most `maxPages` × 50 files (some projects have thousands).
    public func files(modID: String, gameVersion: String? = nil, loader: String? = nil, maxPages: Int = 6)
        async throws -> [File]
    {
        struct Page: Decodable {
            let data: [File]
            let pagination: Pagination?
        }
        struct Pagination: Decodable { let totalCount: Int }
        var all: [File] = []
        for page in 0..<maxPages {
            let url = Self.filesURL(modID: modID, gameVersion: gameVersion, loader: loader, offset: page * 50)
            let body: Page = try await fetch(url)
            all += body.data
            if body.data.count < 50 || all.count >= body.pagination?.totalCount ?? 0 { break }
        }
        return all.sorted { $0.id > $1.id }
    }

    private func get<T: Decodable>(_ url: URL, as: T.Type) async throws -> T {
        let envelope: Envelope<T> = try await fetch(url)
        return envelope.data
    }
    private func fetch<T: Decodable>(_ url: URL) async throws -> T {
        guard let key = key()?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else {
            throw Failure.missingKey
        }
        // The key only ever goes to CurseForge's own API host.
        precondition(url.host == "api.curseforge.com" && url.scheme == "https")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { throw Failure.rejectedKey }
        guard (200..<300).contains(status) else { throw Failure.http(status) }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

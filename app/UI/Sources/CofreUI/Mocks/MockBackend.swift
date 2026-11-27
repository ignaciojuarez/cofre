#if canImport(UIKit)
    import UIKit
    import CofreKit

    /// Sample data from the approved mockups. For previews, tests and the preview host only: no Air logic.
    public final class MockBackend: CofreBackend, @unchecked Sendable {
        public var state: SetupState
        public var instanceList: [InstanceSummary]
        public var prefs = GamePreferences()
        public var mods: [InstalledItem]
        public var accountList = [Account(id: "steve", name: "Steve_42", kind: "Microsoft", isActive: true)]
        /// Seconds between simulated launch/test steps. 0 makes streams finish immediately.
        public var stepDelay: Double
        /// GAP-13. `.serverJoin` (GAP-14) and the server flags, so screenshots show what ships plus the Join server
        /// sheet and Servers. Tests turn flags on.
        public var capabilities: BackendCapabilities = [
            .serverJoin, .addServer, .serverFiles, .pingServers, .quickPlay, .discoverServers,
        ]
        /// GAP-14. Where the Join server sheet starts; `nil` reads the card (resolving, then first visit, or ready once installed).
        public var serverJoinScenario: MockServerJoin.Scenario?
        private var joinedServers: Set<String> = []
        /// Makes `search` and `discoverServers` throw, for the offline state.
        public var offline = false
        /// Every server ping fails (no network), for the offline rows.
        public var serversOffline = false
        /// Seconds before `servers` and `discoverServers` answer, and before each ping. 0 answers at once.
        public var serverDelay = 0.0, pingDelay = 0.0
        /// Each instance's servers.dat.
        public var serverLists = MockServers.saved()
        /// The last `joinServer`, for tests.
        public private(set) var lastJoin: (instanceID: String, address: String)?
        /// Makes `versions` throw, for M02's Try again state.
        public var failVersions = false
        /// The project ID whose download fails mid-install, for M05's failed state. Nothing installs.
        public var failDownload: String?
        /// Shaders and resource packs in the target (mods are `mods`).
        public var content: [ContentKind: [InstalledItem]] = [
            .shaders: [
                InstalledItem(id: "bsl", name: "BSL Shaders", version: "8.2.09", enabled: true, kind: .shaders),
                InstalledItem(
                    id: "complementary", name: "Complementary", version: "r5.2", enabled: false, kind: .shaders),
            ],
            .resourcePacks: [
                InstalledItem(id: "faithful", name: "Faithful 32x", version: "1.21", enabled: true, kind: .resourcePacks)
            ],
        ]
        private var worldList: [String: [WorldSummary]] = [:]
        private var cfKey: String? = "cf_live_••••3f9a"
        private let (setupStream, setupContinuation) = AsyncStream<SetupState>.makeStream()

        public init(setupComplete: Bool = true, stepDelay: Double = 0.35) {
            self.stepDelay = stepDelay
            state =
                setupComplete
                ? SetupState(devMode: .ready, trust: .ready, pairing: .ready, vpn: .ready, jit: .ready, account: .ready)
                : SetupState(
                    devMode: .ready, trust: .ready, pairing: .unknown, vpn: .unknown, jit: .unknown, account: .unknown)
            let now = Date()
            // No icons: each gets `InstanceIcon.automatic` (its loader's, or a block for vanilla).
            instanceList = [
                InstanceSummary(
                    id: "survival", name: "Survival+", loader: .fabric, gameVersion: "26.2", loaderVersion: "0.19.5",
                    modCount: 142,
                    sizeBytes: 4_402_000_000, lastPlayed: now.addingTimeInterval(-7200), updatesAvailable: 3,
                    javaVersion: "25"),
                // Older than 26.2: listed as Unsupported, export or delete only.
                InstanceSummary(
                    id: "create", name: "Create: Above & Beyond", loader: .forge, gameVersion: "1.20.1",
                    loaderVersion: "47.3.0", modCount: 189,
                    sizeBytes: 6_228_000_000, lastPlayed: now.addingTimeInterval(-86400), javaVersion: "17"),
                InstanceSummary(
                    id: "cobblemon", name: "Cobblemon", loader: .neoforge, gameVersion: "26.2",
                    loaderVersion: "26.2.0.93", modCount: 64,
                    sizeBytes: 2_362_000_000, lastPlayed: now.addingTimeInterval(-3 * 86400), javaVersion: "25"),
                InstanceSummary(
                    id: "skyblock", name: "Skyblock", loader: .quilt, gameVersion: "26.3", loaderVersion: "0.30.0",
                    modCount: 23,
                    sizeBytes: 966_000_000, lastPlayed: now.addingTimeInterval(-8 * 86400), javaVersion: "25"),
                InstanceSummary(
                    id: "vanilla", name: "Vanilla", loader: .vanilla, gameVersion: "26.3", sizeBytes: 644_000_000,
                    javaVersion: "25"),
            ]
            mods = [
                InstalledItem(
                    id: "sodium", name: "Sodium", version: "0.9.0+mc26.2", enabled: true, projectID: "sodium",
                    versionID: "sodium-090",
                    iconURL: URL(string: "https://cdn.modrinth.com/data/AANobbMI/295862f4724dc3f78df3447ad6072b2dcd3ef0c9_96.webp"),
                    projectSource: .modrinth, loader: "Fabric", modID: "sodium"),
                InstalledItem(id: "iris", name: "Iris Shaders", version: "1.8.8", enabled: true),
                InstalledItem(
                    id: "create", name: "Create", version: "6.0.4", enabled: true, updateTo: "6.0.6", projectID: "create",
                    iconURL: URL(string: "https://cdn.modrinth.com/data/LNytGWDc/61d716699bcf1ec42ed4926a9e1c7311be6087e2_96.webp"),
                    projectSource: .modrinth, loader: "Fabric", modID: "create",
                    dependencies: [
                        ModDependency(id: "terrablender", name: "TerraBlender"),
                        ModDependency(id: "glitchcore", name: "GlitchCore"),
                    ]),
                InstalledItem(
                    id: "terrablender", name: "TerraBlender", version: "4.1.0", enabled: true,
                    projectID: "terrablender", iconURL: URL(string: "https://cdn.modrinth.com/data/kkmrDlKT/icon.png"),
                    projectSource: .modrinth, loader: "Fabric", modID: "terrablender", installedDirectly: false),
                InstalledItem(
                    id: "glitchcore", name: "GlitchCore", version: "2.3.0", enabled: false,
                    projectID: "glitchcore", iconURL: URL(string: "https://cdn.modrinth.com/data/O7RBXm3n/icon.png"),
                    projectSource: .modrinth, loader: "Fabric", modID: "glitchcore", installedDirectly: false),
                InstalledItem(id: "xaero", name: "Xaero's Minimap", version: "25.2.0", enabled: false),
                InstalledItem(id: "jei", name: "JEI", version: "19.21.0", enabled: true, updateTo: "19.21.2"),
                InstalledItem(
                    id: "glass", name: "Better Glass", version: "1.4", enabled: true, issue: "Fabric API missing"),
                {
                    // Its jar asks for a language provider Modrinth didn't list: Installed shows "Needs Kotlin for Forge · Get".
                    var item = InstalledItem(id: "bountiful", name: "Bountiful", version: "8.0.0-beta.2", enabled: true)
                    item.needs = [ProjectDependency(id: "kotlinforforge", name: "Kotlin for Forge", installed: false)]
                    return item
                }(),
                InstalledItem(id: "lithium", name: "Lithium", version: "0.14.3", enabled: true, updateTo: "0.14.4"),
                InstalledItem(id: "modmenu", name: "Mod Menu", version: "11.0.3", enabled: true),
                InstalledItem(id: "cloth-config", name: "Cloth Config", version: "15.0.140", enabled: false),
            ]
            prefs.ramMB = 6144
            prefs.resolution = 0.7
            prefs.renderer = .auto
            prefs.jvmArgs = "-XX:+UseG1GC -Xss2m"
        }

        private func pause(_ f: Double = 1) async {
            if stepDelay > 0 { try? await Task.sleep(for: .seconds(stepDelay * f)) }
        }

        // MARK: SetupService
        public func setupState() async -> SetupState { state }
        public func setupUpdates() -> AsyncStream<SetupState> { setupStream }
        public func recheckSetup() async { setupContinuation.yield(state) }
        @MainActor public func openDeveloperModeSettings() {}
        public func hasPairing() -> Bool { state.pairing.isReady }
        public func importPairing(_ data: Data) throws { state.pairing = .ready }
        public func deletePairing() throws { state.pairing = .unknown }
        public var isVPNRunning: Bool { state.vpn.isReady }
        public func startVPN() async throws {
            await pause()
            state.vpn = .ready
        }
        public var isJITEnabled: Bool { state.jit.isReady }

        // MARK: LibraryService
        public func instances() async throws -> [InstanceSummary] { instanceList }
        public func createInstance(name: String, version: String, loader: Loader) async throws -> InstanceSummary {
            let i = InstanceSummary(
                id: UUID().uuidString, name: name, loader: loader, gameVersion: version, modCount: 0, sizeBytes: 0)
            instanceList.append(i)
            return i
        }
        public func installLoader(instanceID: String, loader: Loader, version: String) async throws {}
        public func worlds(instanceID: String) async throws -> [WorldSummary] {
            if let list = worldList[instanceID] { return list }
            let now = Date()
            let t = PixelArtColors.oreTints
            return [
                WorldSummary(
                    id: "w1", name: "Ironwood", mode: "Survival", playTime: "41 h",
                    lastPlayed: now.addingTimeInterval(-7200)),
                WorldSummary(
                    id: "w2", name: "Skyhaven", mode: "Creative", playTime: "6 h",
                    lastPlayed: now.addingTimeInterval(-86400), icon: .init(glyph: .ore, tintHex: t["diamond"])),
                WorldSummary(
                    id: "w3", name: "River Base", mode: "Survival", playTime: "12 h",
                    lastPlayed: now.addingTimeInterval(-4 * 86400)),
                WorldSummary(
                    id: "w4", name: "Hardcore #3", mode: "Hardcore", playTime: "3 h",
                    lastPlayed: now.addingTimeInterval(-14 * 86400), icon: .init(glyph: .ore, tintHex: t["redstone"])),
            ]
        }
        public func servers(instanceID: String) async throws -> [ServerSummary] {
            if serverDelay > 0 { try? await Task.sleep(for: .seconds(serverDelay)) }
            return serverLists[instanceID] ?? []
        }
        public func preferences(instanceID: String?) async throws -> GamePreferences { prefs }
        public func setPreferences(_ preferences: GamePreferences, instanceID: String?) async throws {
            if instanceID == nil { prefs = preferences }
        }

        // MARK: ContentService
        public func installed(_ kind: ContentKind, instanceID: String) async throws -> [InstalledItem] {
            kind == .mods ? mods : content[kind] ?? []
        }
        public func setEnabled(_ enabled: Bool, item: InstalledItem, instanceID: String) async throws {
            if let i = mods.firstIndex(where: { $0.id == item.id }) { mods[i].enabled = enabled }
            if let i = content[item.kind]?.firstIndex(where: { $0.id == item.id }) {
                content[item.kind]?[i].enabled = enabled
            }
        }
        public func delete(_ item: InstalledItem, instanceID: String) async throws {
            mods.removeAll { $0.id == item.id }
            content[item.kind]?.removeAll { $0.id == item.id }
        }
        public func updateAll(kind: ContentKind, instanceID: String) async throws {
            await pause(2)
            if kind == .mods {
                for i in mods.indices {
                    if let v = mods[i].updateTo {
                        mods[i].version = v
                        mods[i].updateTo = nil
                    }
                }
            } else {
                if var items = content[kind] {
                    for i in items.indices {
                        if let v = items[i].updateTo {
                            items[i].version = v
                            items[i].updateTo = nil
                        }
                    }
                    content[kind] = items
                }
            }
            if let i = instanceList.firstIndex(where: { $0.id == instanceID }) {
                instanceList[i].updatesAvailable = mods.filter { $0.updateTo != nil }.count
                    + content.values.flatMap { $0 }.filter { $0.updateTo != nil }.count
            }
        }

        // MARK: AccountService
        public func accounts() async throws -> [Account] { accountList }
        public func signInMicrosoft() async throws -> Account {
            await pause(2)
            state.account = .ready
            return accountList[0]
        }
        public func removeAccount(id: String) async throws { accountList.removeAll { $0.id == id } }

        // MARK: GAP-01 LaunchControl
        private var launchTask: Task<Void, Never>?
        public static let launchStages = [
            "JIT", "Game files", "Renderer · Metal", "Java 25", "Starting Minecraft", "Loading", "In game",
        ]
        public func launch(instanceID: String, accountID: String?) -> AsyncThrowingStream<LaunchProgress, Error> {
            run(Self.launchStages)
        }
        private func run(_ stages: [String]) -> AsyncThrowingStream<LaunchProgress, Error> {
            AsyncThrowingStream { c in
                launchTask = Task {
                    for (i, title) in stages.enumerated() {
                        if Task.isCancelled {
                            c.finish()
                            return
                        }
                        let detail = title == "Game files" ? "assets 2,431/3,904" : nil
                        c.yield(
                            LaunchProgress(
                                stage: i + 1, of: stages.count, title: title,
                                fraction: Double(i) / Double(stages.count), detail: detail))
                        await pause(title == "Game files" ? 4 : 1.2)
                    }
                    c.yield(
                        LaunchProgress(
                            stage: stages.count, of: stages.count, title: stages.last ?? "", fraction: 1,
                            finished: true))
                    c.finish()
                }
            }
        }
        public func cancelLaunch() async { launchTask?.cancel() }
        /// What Play's preflight finds missing; Get and play installs (clears) it.
        public var missingRequirements: [ModRequirement] = []
        public private(set) var installedRequirements: [ModRequirement] = []
        public func playRequirements(instanceID: String) async -> [ModRequirement] { missingRequirements }
        public func installRequirements(_ requirements: [ModRequirement], instanceID: String) async throws {
            installedRequirements += requirements
            missingRequirements.removeAll { r in requirements.contains { $0.modID == r.modID } }
        }

        // MARK: GAP-02 LogSource
        public static let sampleLog: [LogLine] = [
            LogLine(id: 1, time: "18:02:11", tag: "JIT", text: "region 64 MB ready"),
            LogLine(id: 2, time: "18:02:11", tag: "JIT", text: "detached"),
            LogLine(id: 3, time: "18:02:12", tag: "Java", text: "OpenJDK 21.0.5"),
            LogLine(id: 4, time: "18:02:14", tag: "Assets", text: "2,431/3,904"),
            LogLine(id: 5, time: "18:02:14", tag: "WARN", text: "Shader cache cold", level: .warning),
            LogLine(id: 6, time: "18:02:19", tag: "Fabric", text: "Loading 142 mods", level: .success),
            LogLine(id: 7, time: "18:02:41", tag: "Render", text: "Using graphics backend Metal"),
            LogLine(id: 8, time: "18:03:02", tag: "Client", text: "Joined world", level: .success),
        ]
        public func logLines(_ kind: LogKind) -> AsyncStream<LogLine> {
            AsyncStream { c in
                let lines =
                    kind == .crash
                    ? [LogLine(id: 1, time: "17:40:02", tag: "Crash", text: "No crash reports", level: .success)]
                    : Self.sampleLog
                for l in lines { c.yield(l) }
                c.finish()
            }
        }
        public func exportLog(_ kind: LogKind) async throws -> URL {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("cofre-\(kind.rawValue).log")
            try Self.sampleLog.map { "\($0.time) [\($0.tag)] \($0.text)" }.joined(separator: "\n").write(
                to: url, atomically: true, encoding: .utf8)
            return url
        }
        public func exportReport() async throws -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("report.zip") }
        public func reportPreview() async -> ReportPreviewData { ReportPreviewData(fields: ["App version: <redacted>", "Build: <redacted>", "Device: <redacted>", "iOS: <redacted>", "Exit reason: <redacted>", "Crash signature: <redacted>"], files: ["report.json", "logs.txt"]) }


        // MARK: GAP-03 InstanceActions
        public func duplicate(instanceID: String) async throws -> InstanceSummary {
            guard var i = instanceList.first(where: { $0.id == instanceID }) else { throw MockError.notFound }
            i = InstanceSummary(
                id: UUID().uuidString, name: i.name + " copy", loader: i.loader, gameVersion: i.gameVersion,
                loaderVersion: i.loaderVersion,
                modCount: i.modCount, sizeBytes: i.sizeBytes, icon: i.icon)
            instanceList.append(i)
            return i
        }
        public func delete(instanceID: String) async throws { instanceList.removeAll { $0.id == instanceID } }
        public func export(instanceID: String, format: ExportFormat) async throws -> URL {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(instanceID).\(format.rawValue)")
            try Data().write(to: url)
            return url
        }

        // MARK: GAP-04 VersionCatalog
        public func gameVersions(_ kind: VersionKind) async throws -> [GameVersion] {
            switch kind {
            case .release:
                ["26.3", "26.2"].map { GameVersion(id: $0) }
            case .snapshot: ["26.4-snapshot-2", "26.4-snapshot-1"].map { GameVersion(id: $0, kind: .snapshot) }
            case .old: ["b1.7.3", "a1.2.6"].map { GameVersion(id: $0, kind: .old) }
            }
        }
        public func loaderVersions(loader: Loader, game: String) async throws -> [String] {
            switch loader {
            case .vanilla: []
            case .unknown: []
            case .fabric: ["0.19.5", "0.19.2"]
            case .quilt: ["0.30.0", "0.29.2"]
            case .forge: game == "26.3" ? ["26.3-65.0.2", "26.3-65.0.0"] : ["26.2-64.0.5", "26.2-64.0.1"]
            case .neoforge: game == "26.3" ? ["26.3.0.12", "26.3.0.4"] : ["26.2.0.93", "26.2.0.80"]
            }
        }

        // MARK: GAP-05 ProjectCatalog
        public static let projects: [ProjectSummary] = {
            let t = PixelArtColors.oreTints
            // Real Modrinth icons. Offline (tests, Xcode previews) the tinted ore stands in.
            let cdn = "https://cdn.modrinth.com/data/"
            let icons = [
                "sodium": "AANobbMI/295862f4724dc3f78df3447ad6072b2dcd3ef0c9_96.webp",
                "iris": "YL57xq9U/18d0e7f076d3d6ed5bedd472b853909aac5da202_96.webp",
                "xaero": "1bokaNcj/354080f65407e49f486fcf9c4580e82c45ae63b8_96.webp",
                "lithium": "gvQqBUqZ/bcc8686c13af0143adf4285d741256af824f70b7_96.webp",
                "create": "LNytGWDc/61d716699bcf1ec42ed4926a9e1c7311be6087e2_96.webp",
                "modmenu": "mOgUt4GM/5a20ed1450a0e1e79a1fe04e61bb4e5878bf1d20.png",
                "culling": "NNAgCjsB/7873452d6cede4daed12da3d7d8c193ab88b4fd6_96.webp",
                "fabric-api": "P7dR8mSH/icon.png",
                // Continuity and AppleSkin have none, so the fallback shows too.
            ].compactMapValues { URL(string: cdn + $0) }
            func p(
                _ id: String, _ title: String, _ author: String, _ summary: String, _ tint: String, _ dl: Int,
                installed: Bool = false, fits: Bool = true, loaders: [Loader] = [.fabric, .quilt]
            ) -> ProjectSummary {
                ProjectSummary(
                    id: id, title: title, author: author, summary: summary, iconURL: icons[id],
                    iconTintHex: t[tint], downloads: dl,
                    updated: Date().addingTimeInterval(-3 * 86400), loaders: loaders, clientSide: true,
                    fits: fits, installed: installed)
            }
            return [
                p("sodium", "Sodium", "jellysquid3", "Faster rendering", "diamond", 74_000_000, installed: true),
                p(
                    "iris", "Iris Shaders", "coderbot",
                    "Shaders on modern versions. Works with Sodium and loads OptiFine shader packs.", "amethyst",
                    42_000_000),
                p("xaero", "Xaero's Minimap", "xaero96", "Map in a corner", "emerald", 31_000_000),
                p("lithium", "Lithium", "jellysquid3", "Faster game logic", "gold", 39_000_000, installed: true),
                p("create", "Create", "simibubi", "Gears & machines", "copper", 12_000_000, loaders: [.forge, .neoforge]),
                p("modmenu", "Mod Menu", "Prospector", "Mod list in game", "lapis", 60_000_000, installed: true),
                p("culling", "Entity Culling", "tr7zw", "Skips hidden mobs", "emerald", 28_000_000),
                p("fabric-api", "Fabric API", "modmuss50", "Core library", "gold", 140_000_000, installed: true),
                p("continuity", "Continuity", "PepperCode1", "Connected textures", "diamond", 9_000_000),
                p("appleskin", "AppleSkin", "squeek502", "Food and saturation", "redstone", 33_000_000),
                p("sodium-extra", "Sodium Extra", "FlashyReese", "More video settings", "diamond", 25_000_000),
                p("canvas", "Canvas", "Grondag", "Shader-based renderer", "lapis", 1_900_000),
            ]
        }()
        /// Tests: fixed result pages, so paging is checked without 50 sample projects.
        public var searchPages: [[ProjectSummary]]?
        public func search(_ query: ProjectQuery, offset: Int) async throws -> [ProjectSummary] {
            if offline { throw URLError(.notConnectedToInternet) }
            if let pages = searchPages {
                let page = offset / ProjectQuery.pageSize
                return page < pages.count ? pages[page] : []
            }
            guard offset == 0 else { return [] }
            let q = query.text.lowercased()
            let inst = instanceList.first { $0.id == query.instanceID }
            return Self.projects.filter { q.isEmpty || $0.title.lowercased().contains(q) }.compactMap {
                var p = $0
                p.source = query.source
                // Like Modrinth's loader facet: only mods for the instance's loader, unless the filter allows any.
                if let inst, query.kind == .mods, let loader = query.filters.loader(query.kind, inst.loader) {
                    p.fits = p.loaders.contains(loader)
                    if !p.fits { return nil }
                }
                return p
            }
            .sorted { query.filters.sort == .downloads && $0.downloads > $1.downloads }
        }
        public func versions(projectID: String, instanceID: String) async throws -> [ProjectVersion] {
            if failVersions { throw URLError(.timedOut) }
            // Fits like the adapter: the instance's loader and exact game version.
            let inst = instanceList.first { $0.id == instanceID }
            return Self.candidates(projectID).map { c in
                ProjectVersion(
                    id: c.versionID, name: VersionLabel.clean(c.version),
                    gameVersions: c.gameVersions.joined(separator: ", "), channel: c.channel,
                    fits: inst.map { c.fits(game: $0.gameVersion, loader: $0.loader) } ?? false, number: c.version,
                    games: c.gameVersions, loaders: c.loaders)
            }
        }
        public func dependencies(versionID: String, instanceID: String) async throws -> [ProjectDependency] {
            let projectID = String(versionID[..<(versionID.lastIndex(of: "-") ?? versionID.endIndex)])
            let deps = Self.candidates(projectID).first { $0.versionID == versionID }?.dependencies ?? []
            return deps.compactMap { d in
                guard d.relation != .incompatible else { return nil }
                let have = mods.first { $0.matches(d.projectID) }
                return ProjectDependency(
                    id: d.projectID, name: Self.title(d.projectID), required: d.relation == .required,
                    installed: have?.enabled == true)
            }
        }

        public func installPlan(projectID: String, versionID: String?, kind: ContentKind, instanceID: String)
            async throws -> ModInstallPlan
        {
            if offline { throw URLError(.notConnectedToInternet) }
            guard let inst = instanceList.first(where: { $0.id == instanceID }) else {
                throw URLError(.fileDoesNotExist)
            }
            // The bundled preset pins are offline sample data too; keep them on the same plan/install path.
            if inst.gameVersion == "26.2", inst.loader == .fabric,
               let versionID, PresetCatalog.presets.flatMap({ $0.pinnedMods + $0.optionalMods })
                .contains(where: { $0.project == projectID && $0.version == versionID })
            {
                return ModInstallPlan(
                    target: PlannedMod(id: projectID, name: Self.title(projectID), versionID: versionID, version: versionID),
                    kind: kind)
            }
            let resolver = ModResolver(
                game: inst.gameVersion, loader: inst.loader, kind: kind, installed: try await installed(kind, instanceID: instanceID),
                versions: { Self.candidates($0, kind: kind) })
            return try await resolver.plan(projectID: projectID, versionID: versionID)
        }

        /// Sample dependency graph. On Survival+ (Fabric 26.2): Iris needs Sodium (already on), so Get just
        /// installs; Entity Culling adds Fabric API and turns Cloth Config back on; Sodium Extra offers Reese's
        /// Sodium Options; Continuity needs Indium, which has no 26.2 build; Canvas can't run with Sodium.
        static let graph: [String: [ModCandidate.Dependency]] = [
            "iris": [.init(projectID: "sodium", relation: .required)],
            "culling": [
                .init(projectID: "fabric-api", relation: .required),
                .init(projectID: "cloth-config", relation: .required),
                .init(projectID: "modmenu", relation: .optional),
            ],
            "sodium-extra": [
                .init(projectID: "sodium", relation: .required),
                .init(projectID: "fabric-api", relation: .required),
                .init(projectID: "reeses", relation: .optional),
            ],
            "continuity": [
                .init(projectID: "fabric-api", relation: .required),
                .init(projectID: "indium", relation: .required),
            ],
            "canvas": [.init(projectID: "sodium", relation: .incompatible)],
            "cloth-config": [.init(projectID: "fabric-api", relation: .required)],
            "create": [.init(projectID: "flywheel", relation: .required)],
        ]
        static let extraTitles = [
            "cloth-config": "Cloth Config", "reeses": "Reese's Sodium Options", "indium": "Indium",
            "sodium-extra": "Sodium Extra", "canvas": "Canvas", "flywheel": "Flywheel",
            "kotlinforforge": "Kotlin for Forge",
        ]
        static let sizes: [String: Int64] = [
            "fabric-api": 2_412_000, "cloth-config": 1_051_000, "culling": 386_000, "sodium-extra": 512_000,
            "reeses": 241_000, "iris": 2_830_000, "create": 15_900_000, "flywheel": 1_230_000,
            "kotlinforforge": 12_000_000,
        ]
        static func title(_ id: String) -> String {
            projects.first { $0.id == id }?.title ?? extraTitles[id] ?? id
        }

        /// Versions newest first, with the same IDs as `versions(projectID:instanceID:)`.
        static func candidates(_ id: String, kind: ContentKind = .mods) -> [ModCandidate] {
            let loaders: [Loader] =
                kind != .mods ? [] : projects.first { $0.id == id }?.loaders
                ?? (id == "flywheel" ? [.forge, .neoforge] : [.fabric, .quilt])
            if id == "sodium", kind == .mods { return sodiumBuilds }
            let builds: [(String, String, String)] = [
                ("188", "1.8.8", "26.2"), ("187", "1.8.7", "26.2"), ("181", "1.8.1", "26.1"),
                ("174", "1.7.4", "1.21.11"), ("162", "1.6.2", "1.21.1"),
            ]
            return builds.filter { id != "indium" || !$0.2.hasPrefix("26.") }.map { b in
                ModCandidate(
                    projectID: id, versionID: "\(id)-\(b.0)", title: title(id), version: b.1, gameVersions: [b.2],
                    loaders: loaders, sizeBytes: sizes[id] ?? 1_180_000, dependencies: graph[id] ?? [])
            }
        }

        /// Sodium as Modrinth lists it: raw numbers, both loaders, betas and an alpha, many game versions.
        static let sodiumBuilds: [ModCandidate] = [
            ("093b1", "mc26.3-0.9.3-beta.1-fabric", ["26.3"], ["fabric", "quilt"], "beta"),
            ("093b1n", "mc26.3-0.9.3-beta.1-neoforge", ["26.3"], ["neoforge"], "beta"),
            ("092", "mc26.3-0.9.2-fabric", ["26.3"], ["fabric", "quilt"], "release"),
            ("092n", "mc26.3-0.9.2-neoforge", ["26.3"], ["neoforge"], "release"),
            ("090a3", "mc26.3-0.9.0-alpha.3-fabric", ["26.3"], ["fabric", "quilt"], "alpha"),
            ("090", "mc26.2-0.9.0-fabric", ["26.2"], ["fabric", "quilt"], "release"),
            ("090n", "mc26.2-0.9.0-neoforge", ["26.2"], ["neoforge"], "release"),
            ("0613", "mc1.21.1-0.6.13-fabric", ["1.21.1"], ["fabric", "quilt"], "release"),
            ("060b4", "mc1.21-0.6.0-beta.4-fabric", ["1.21", "1.21.1"], ["fabric", "quilt"], "beta"),
            ("058", "mc1.20.4-0.5.8-fabric", ["1.20.4"], ["fabric", "quilt"], "release"),
            ("0511", "mc1.20.1-0.5.11-fabric", ["1.20.1"], ["fabric", "quilt"], "release"),
        ].map { v, number, games, loaders, channel in
            ModCandidate(
                projectID: "sodium", versionID: "sodium-\(v)", title: "Sodium", version: number, gameVersions: games,
                loaders: loaders, channel: channel, sizeBytes: 1_240_000)
        }

        // MARK: GAP-06 InstallProgressSource
        public func install(projectID: String, versionID: String, instanceID: String) -> AsyncThrowingStream<
            InstallProgress, Error
        > {
            AsyncThrowingStream { c in
                Task {
                    for f in stride(from: 0.0, through: 1.0, by: 0.25) {
                        c.yield(InstallProgress(title: projectID, fraction: f))
                        await pause(0.5)
                    }
                    if let p = Self.projects.first(where: { $0.id == projectID }) {
                        mods.append(InstalledItem(id: p.id, name: p.title, version: "1.8.8", enabled: true))
                    }
                    c.finish()
                }
            }
        }
        public struct DownloadFailed: LocalizedError {
            public let name: String
            public var errorDescription: String? { "\(name) didn't download: the connection dropped." }
        }

        public func install(_ plan: ModInstallPlan, picking optionalIDs: Set<String>, instanceID: String)
            -> AsyncThrowingStream<InstallProgress, Error>
        {
            AsyncThrowingStream { c in
                Task {
                    let files = plan.files(picking: optionalIDs)
                    var stages = files.map { InstallProgress.Stage(title: $0.name, state: .unknown) }
                    func send(_ f: Double) { c.yield(InstallProgress(title: plan.target.name, fraction: f, stages: stages)) }
                    // Download everything first; nothing lands until all of it has.
                    for (i, f) in files.enumerated() {
                        stages[i].state = .checking
                        stages[i].detail = f.turnsOn ? String(localized: "Turning on") : Fmt.fileSize(f.sizeBytes)
                        send(Double(i) / Double(files.count))
                        await pause(0.6)
                        if f.id == failDownload {
                            c.finish(throwing: DownloadFailed(name: f.name))
                            return
                        }
                        stages[i].state = .ready
                    }
                    if plan.makesInstance {
                        instanceList.append(
                            InstanceSummary(
                                id: plan.target.id, name: plan.target.name, loader: .fabric, gameVersion: "26.2",
                                icon: .init(glyph: .chest)))
                    } else {
                        for f in files {
                            var list = plan.kind == .mods ? mods : content[plan.kind] ?? []
                            list.removeAll { $0.matches(f.id) && !f.turnsOn }
                            if let i = list.firstIndex(where: { $0.matches(f.id) }) {
                                list[i].enabled = true
                            } else {
                                list.append(
                                    InstalledItem(
                                        id: f.id, name: f.name, version: f.version, enabled: true, kind: plan.kind,
                                        projectID: f.id, versionID: f.versionID))
                            }
                            if plan.kind == .mods { mods = list } else { content[plan.kind] = list }
                        }
                    }
                    send(1)
                    c.finish()
                }
            }
        }

        public func importPack(_ url: URL, instanceID: String?) -> AsyncThrowingStream<InstallProgress, Error> {
            AsyncThrowingStream { c in
                Task {
                    let name = url.deletingPathExtension().lastPathComponent
                    for step in 0...4 {
                        let f = Double(step) / 4
                        c.yield(
                            InstallProgress(
                                title: name, fraction: f, detail: "Mods \(Int(f * 128))/128 · 41 MB/s",
                                stages: [
                                    .init(title: "Manifest", state: .ready),
                                    .init(title: "Fabric 0.16.14", state: step > 0 ? .ready : .checking),
                                    .init(
                                        title: "Mods", state: step >= 4 ? .ready : step > 0 ? .checking : .unknown,
                                        detail: "\(Int(f * 100))%"),
                                    .init(title: "Overrides · configs", state: step >= 4 ? .ready : .unknown),
                                ]))
                        await pause(1)
                    }
                    c.finish()
                }
            }
        }

        // MARK: GAP-07 JITTester
        public func testJIT() -> AsyncThrowingStream<JITStatusStep, Error> {
            AsyncThrowingStream { c in
                Task {
                        let details: [JITStatusStep.Kind: String] = [
                        .pairing: "Valid", .vpn: "On", .diskImage: "Mounted", .debugger: "Attached", .region: "64 MB",
                        .detach: "Done",
                    ]
                        for k in JITStatusStep.Kind.allCases {
                        c.yield(JITStatusStep(kind: k, state: .checking))
                        await pause(0.8)
                        c.yield(JITStatusStep(kind: k, state: .ready, detail: details[k]))
                    }
                    state.jit = .ready
                    c.finish()
                }
            }
        }
        public func deviceInfo() async -> DeviceInfo? {
            DeviceInfo(model: "iPhone 17 Pro", os: "iOS 26.1", jitMode: "TXM")
        }

        // MARK: GAP-08 SigningInfoSource
        public func signingInfo() async -> SigningInfo? {
            SigningInfo(
                team: "Ignacio J.",
                expires: Calendar.current.date(from: DateComponents(year: 2027, month: 10, day: 28))!,
                deviceRegistered: true)
        }
        public func appInfo() -> AppInfo {
            AppInfo(
                version: "0.1 (92a200d)", airVersion: "6.0.0", sourceURL: CofreLinks.source)
        }

        // MARK: GAP-09 SystemCatalog
        public func renderers() async -> [RendererOption] {
            RendererPolicy.pickerRenderers.map {
                RendererOption(id: $0, name: RendererPolicy.displayName($0), detail: RendererPolicy.detail($0))
            }
        }
        public func javaRuntimes() async -> [JavaRuntime] {
            [JavaRuntime(id: "25", major: 25, installed: true)]
        }
        public func storage() async -> StorageUsage {
            StorageUsage(gameBytes: 4_400_000_000, javaBytes: 900_000_000, cacheBytes: 850_000_000)
        }
        public func clearCache() async throws {}
        public func curseForgeKey() -> String? { cfKey }
        public func setCurseForgeKey(_ key: String?) throws { cfKey = key }

        // MARK: GAP-13 OptionalActions
        public func addServer(instanceID: String, name: String, address: String) async throws -> ServerSummary {
            let s = ServerSummary(
                id: UUID().uuidString, name: name, address: address,
                hasServerCard: address == MockServerJoin.ironwood.address, instanceID: instanceID)
            serverLists[instanceID, default: []].append(s)
            return s
        }
        public func createInstance(name: String, version: String, loader: Loader, ownFolder: Bool, fabricAPI: Bool)
            async throws -> InstanceSummary
        {
            var i = try await createInstance(name: name, version: version, loader: loader)
            i.ownFolder = ownFolder
            if let n = instanceList.firstIndex(where: { $0.id == i.id }) { instanceList[n] = i }
            return i
        }

        // MARK: GAP-14 ServerJoinSource
        @MainActor public func serverJoin(_ request: ServerJoinRequest) -> (any ServerJoinViewModel)? {
            let server =
                request.id == MockServerJoin.ironwood.address
                ? MockServerJoin.ironwood
                : ServerSummary(id: request.id, name: request.server, address: request.server, hasServerCard: true)
            let model = MockServerJoin(
                server: server,
                scenario: serverJoinScenario ?? (joinedServers.contains(request.id) ? .ready : .resolving),
                stepDelay: stepDelay)
            model.onInstalled = { [weak self] in self?.joinedServers.insert(request.id) }
            return model
        }

        // MARK: ServerService
        public func discoverServers(instanceID: String) async throws -> [ServerSummary] {
            if serverDelay > 0 { try? await Task.sleep(for: .seconds(serverDelay)) }
            if offline { throw URLError(.notConnectedToInternet) }
            let version = instanceList.first { $0.id == instanceID }?.gameVersion ?? ""
            return MockServers.recommended.filter { $0.gameVersions.contains(version) }
        }
        public func removeServer(_ server: ServerSummary) async throws {
            guard let inst = server.instanceID else { throw MockError.notFound }
            serverLists[inst]?.removeAll { $0.id == server.id }
        }
        public func copyServer(_ server: ServerSummary, to instanceID: String) async throws -> ServerSummary {
            let copy = ServerSummary(
                id: UUID().uuidString, name: server.name, address: server.address, hasServerCard: server.hasServerCard,
                instanceID: instanceID, iconPNG: server.iconPNG)
            serverLists[instanceID, default: []].append(copy)
            return copy
        }
        public func pingServer(address: String) async throws -> ServerPing {
            if pingDelay > 0 { try? await Task.sleep(for: .seconds(pingDelay)) }
            guard !serversOffline, let ping = MockServers.pings[address] else { throw URLError(.cannotConnectToHost) }
            return ping
        }
        public func joinServer(instanceID: String, address: String, accountID: String?)
            -> AsyncThrowingStream<LaunchProgress, Error>
        {
            lastJoin = (instanceID, address)
            return run(Self.launchStages.dropLast() + ["Joining \(address)"])
        }

        enum MockError: LocalizedError {
            case notFound
            var errorDescription: String? { "Not found" }
        }
    }

#endif

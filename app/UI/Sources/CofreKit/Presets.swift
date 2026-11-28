import Foundation

/// A ready-made instance definition bundled with Cofre.
public struct CofrePreset: Codable, Hashable, Identifiable, Sendable {
    public enum Status: String, Codable, Sendable { case recommended, experimental }

    public enum RAMTier: String, Codable, Hashable, Sendable {
        case fourGB = "4GB"
        case twelveGB = "12GB"
    }

    public struct Mod: Codable, Hashable, Sendable {
        public let project: String
        public let slug: String
        public let version: String
        public let file: String
        public let sha512: String
        public let license: String
        /// A direct download for a file that isn't on Modrinth; `project` and `version` then only label it.
        public let url: String?
        /// A jar Cofre builds and ships in the app (`file` at the bundle root); `project` and `version` only label it.
        public let bundled: Bool?

        public init(
            project: String, slug: String, version: String, file: String, sha512: String, license: String,
            url: String? = nil, bundled: Bool? = nil
        ) {
            self.project = project
            self.slug = slug
            self.version = version
            self.file = file
            self.sha512 = sha512
            self.license = license
            self.url = url
            self.bundled = bundled
        }

        /// Not on Modrinth: a pinned download or a jar from the app bundle.
        public var isPinnedFile: Bool { url != nil || bundled == true }
    }

    public struct FirstCreateOptions: Codable, Hashable, Sendable {
        public let renderDistance: Int
        public let simulationDistance: Int
        public let entityDistanceScaling: Double
        public let mipmapLevels: Int
        public let menuBackgroundBlurriness: Int
        public let touchscreen: Bool
        public let maxFps: Int
        public let enableVsync: Bool

        public init(
            renderDistance: Int, simulationDistance: Int, entityDistanceScaling: Double, mipmapLevels: Int,
            menuBackgroundBlurriness: Int, touchscreen: Bool, maxFps: Int, enableVsync: Bool = true
        ) {
            self.renderDistance = renderDistance
            self.simulationDistance = simulationDistance
            self.entityDistanceScaling = entityDistanceScaling
            self.mipmapLevels = mipmapLevels
            self.menuBackgroundBlurriness = menuBackgroundBlurriness
            self.touchscreen = touchscreen
            self.maxFps = maxFps
            self.enableVsync = enableVsync
        }
    }

    public let id: String
    public let name: String
    public let pitch: String
    /// A few sentences for the preset's preview; `pitch` when missing.
    public let about: String?
    public let gameVersion: String
    public let loader: Instance.Loader
    public let loaderVersion: String?
    public let renderer: String
    public let status: Status
    public let pinnedMods: [Mod]
    public let optionalMods: [Mod]
    public let firstCreateOptions: [RAMTier: FirstCreateOptions]
    public let sourceDate: String?

    /// Compatibility alias for the `mods` name used by the plan's draft manifest.
    public var mods: [Mod] { pinnedMods }

    public init(
        id: String, name: String, pitch: String, gameVersion: String, loader: Instance.Loader,
        loaderVersion: String?, renderer: String, status: Status, pinnedMods: [Mod], optionalMods: [Mod] = [],
        firstCreateOptions: [RAMTier: FirstCreateOptions],
        sourceDate: String? = nil, about: String? = nil
    ) {
        self.id = id
        self.name = name
        self.pitch = pitch
        self.about = about
        self.gameVersion = gameVersion
        self.loader = loader
        self.loaderVersion = loaderVersion
        self.renderer = renderer
        self.status = status
        self.pinnedMods = pinnedMods
        self.optionalMods = optionalMods
        self.firstCreateOptions = firstCreateOptions
        self.sourceDate = sourceDate
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, pitch, about, gameVersion, loader, loaderVersion, renderer, status, pinnedMods, mods, optionalMods
        case firstCreateOptions, sourceDate
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        pitch = try c.decode(String.self, forKey: .pitch)
        about = try c.decodeIfPresent(String.self, forKey: .about)
        gameVersion = try c.decode(String.self, forKey: .gameVersion)
        loader = try c.decode(Instance.Loader.self, forKey: .loader)
        loaderVersion = try c.decodeIfPresent(String.self, forKey: .loaderVersion)
        renderer = try c.decode(String.self, forKey: .renderer)
        status = try c.decode(Status.self, forKey: .status)
        pinnedMods =
            try c.decodeIfPresent([Mod].self, forKey: .pinnedMods)
            ?? c.decode([Mod].self, forKey: .mods)
        optionalMods = try c.decodeIfPresent([Mod].self, forKey: .optionalMods) ?? []
        let raw = try c.decode([String: FirstCreateOptions].self, forKey: .firstCreateOptions)
        firstCreateOptions = Dictionary(
            uniqueKeysWithValues: raw.compactMap { key, value in
                CofrePreset.RAMTier(rawValue: key).map { ($0, value) }
            })
        sourceDate = try c.decodeIfPresent(String.self, forKey: .sourceDate)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(pitch, forKey: .pitch)
        try c.encodeIfPresent(about, forKey: .about)
        try c.encode(gameVersion, forKey: .gameVersion)
        try c.encode(loader, forKey: .loader)
        try c.encodeIfPresent(loaderVersion, forKey: .loaderVersion)
        try c.encode(renderer, forKey: .renderer)
        try c.encode(status, forKey: .status)
        try c.encode(pinnedMods, forKey: .pinnedMods)
        try c.encode(optionalMods, forKey: .optionalMods)
        let raw = Dictionary(uniqueKeysWithValues: firstCreateOptions.map { ($0.key.rawValue, $0.value) })
        try c.encode(raw, forKey: .firstCreateOptions)
        try c.encodeIfPresent(sourceDate, forKey: .sourceDate)
    }

    /// The low-memory tier is used below the same 6 GB cutoff as GameOptions.distances.
    public func options(forPhysicalMemoryMB physicalMemoryMB: Int) -> FirstCreateOptions {
        firstCreateOptions[physicalMemoryMB >= 6000 ? .twelveGB : .fourGB]!
    }

    public func validate() throws {
        guard !id.isEmpty, !name.isEmpty, !gameVersion.isEmpty, !pitch.isEmpty else {
            throw PresetValidationError.missingIdentity(id)
        }
        guard firstCreateOptions[.fourGB] != nil, firstCreateOptions[.twelveGB] != nil else {
            throw PresetValidationError.missingRAMTier(id)
        }
        let allMods = pinnedMods + optionalMods
        var projects = Set<String>()
        for mod in allMods {
            guard !mod.project.isEmpty, !mod.version.isEmpty, !mod.file.isEmpty,
                mod.sha512.range(of: "^[0-9a-fA-F]{128}$", options: .regularExpression) != nil,
                mod.url.map({ $0.hasPrefix("https://") && URL(string: $0) != nil }) ?? true
            else { throw PresetValidationError.invalidMod(id, mod.slug) }
            guard projects.insert(mod.project).inserted else {
                throw PresetValidationError.duplicateMod(id, mod.project)
            }
        }
    }

    /// What the preset can do, for the New instance chooser. Each is stated both ways ("Smart touch" or "Basic touch
    /// only"), so a card also says what it can't do.
    public struct Capabilities: Equatable, Sendable {
        /// Cofre Touch loads (`TouchMod.supports`): tap a mob to hit, tap a block to use, context buttons. Without it a
        /// tap is a right click and a hold a left click, at the crosshair.
        public let smartTouch: Bool
        /// Air maps any game controller to keys and mouse for every instance (`ControllerInput`), no mod needed.
        public let controller: Bool
        /// Iris is pinned, so shader packs load (on Metal through Cofre's Metal mod).
        public let shaders: Bool
        public let modCount: Int
        public let renderer: String
    }

    public var capabilities: Capabilities {
        Capabilities(
            smartTouch: TouchMod.supports(loader), controller: true,
            shaders: pinnedMods.contains { $0.slug == "iris" }, modCount: pinnedMods.count, renderer: renderer)
    }

    public enum PresetValidationError: Error, Equatable, Sendable {
        case missingIdentity(String)
        case missingRAMTier(String)
        case invalidMod(String, String)
        case duplicateMod(String, String)
    }
}

public enum PresetCatalog {
    /// How the chooser names and explains a pinned mod, keyed by slug (shared by every preset that pins it).
    public struct ModInfo: Codable, Hashable, Sendable {
        public let name: String
        /// One line: what it does for the player.
        public let summary: String
        /// Its Modrinth icon; `nil` (Cofre's own jars) shows a placeholder.
        public let icon: URL?

        public init(name: String, summary: String, icon: URL? = nil) {
            self.name = name
            self.summary = summary
            self.icon = icon
        }
    }

    public struct Manifest: Codable, Sendable {
        public let schema: Int
        public let mods: [String: ModInfo]
        public let presets: [CofrePreset]

        public init(schema: Int, mods: [String: ModInfo] = [:], presets: [CofrePreset]) {
            self.schema = schema
            self.mods = mods
            self.presets = presets
        }
    }

    private static let manifest = load()
    public static let presets: [CofrePreset] = manifest.presets
    public static let modInfo: [String: ModInfo] = manifest.mods

    public static func decode(_ data: Data) throws -> Manifest {
        try JSONDecoder().decode(Manifest.self, from: data)
    }

    public static func validate(_ manifest: Manifest) throws {
        guard manifest.schema == 1 else { throw CatalogValidationError.unsupportedSchema(manifest.schema) }
        var ids = Set<String>()
        for preset in manifest.presets {
            guard ids.insert(preset.id).inserted else { throw CatalogValidationError.duplicatePreset(preset.id) }
            try preset.validate()
            for mod in preset.pinnedMods + preset.optionalMods {
                guard let info = manifest.mods[mod.slug],
                    !info.name.isEmpty, !info.summary.isEmpty, info.icon.map({ $0.scheme == "https" }) ?? true
                else { throw CatalogValidationError.missingModInfo(preset.id, mod.slug) }
            }
        }
    }

    private static func load() -> Manifest {
        guard let url = Bundle.module.url(forResource: "presets", withExtension: "json"),
            let data = try? Data(contentsOf: url)
        else { return Manifest(schema: 1, presets: []) }
        guard let manifest = try? decode(data), (try? validate(manifest)) != nil else {
            return Manifest(schema: 1, presets: [])
        }
        return manifest
    }

    public enum CatalogValidationError: Error, Equatable, Sendable {
        case unsupportedSchema(Int)
        case duplicatePreset(String)
        /// A pinned or optional mod with no name or one-line summary in the manifest's `mods`.
        case missingModInfo(String, String)
    }
}

import Foundation

public struct RendererManifest: Codable, Sendable, Hashable {
    public var renderer: String
    public var engineRevision: String
    public var artifactSHA256: String
    public var gameVersions: Set<String>
    public var integrations: [String: Set<String>]
    public var features: Set<String>
    public var limits: [String: Int]
    public init(renderer: String = "Metal", engineRevision: String = "", artifactSHA256: String = "", gameVersions: Set<String> = [], integrations: [String: Set<String>] = [:], features: Set<String> = [], limits: [String: Int] = [:]) { self.renderer = renderer; self.engineRevision = engineRevision; self.artifactSHA256 = artifactSHA256; self.gameVersions = gameVersions; self.integrations = integrations; self.features = features; self.limits = limits }
    public static func load(from url: URL) throws -> RendererManifest { try JSONDecoder().decode(Self.self, from: Data(contentsOf: url)) }
}
/// One decision for engine launch, compatibility checks, and renderer display. Cofre runs Minecraft 26.2+ on two
/// renderers: Metal (the default) and Mojang's Vulkan backend through MoltenVK. Any other saved renderer (Air's
/// OpenGL paths) counts as Auto.
public enum RendererPolicy {
#if DEBUG
    /// Device scenarios may exercise Metal on a loader instance without changing normal policy.
    public static var allowMetalForModdedScenario = false
#endif

    public static let pickerRenderers: [RendererID] = [.auto, .metallum, .vulkan]

    /// `gameDirectory` lets a validated Fabric or NeoForge kit run Metal.
    public static func resolve(profile: [String: Any], metadata: [String: Any], globalSetting: String,
                               fallbackLoader: Instance.Loader? = nil, gameDirectory: URL? = nil,
                               metalVersions: Set<String>) -> RendererID {
        let versionID = profile["lastVersionId"] as? String ?? metadata["id"] as? String ?? ""
        let libraries = (metadata["libraries"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        let loader = Instance.Loader.resolve(requested: profile[Instance.Loader.requestedProfileKey] as? String,
            legacy: profile["loader"] as? String ?? metadata["loader"] as? String,
            versionID: versionID, libraries: libraries, fallback: fallbackLoader)
        let game = metadata["inheritsFrom"] as? String ?? profile["cofreGameVersion"] as? String ?? metadata["id"] as? String ?? ""
        let picked = profile["cofreRendererPicked"] as? Bool ?? false
        let metalMod = MetalMod.supports(gameVersion: game, loader: loader)
            && gameDirectory.map { MetalMod.isEnabled(in: $0, loader: loader) } == true
        return airIdentifier(resolve(setting: picked ? .auto : RendererID(rawValue: profile["renderer"] as? String ?? "auto"),
            globalSetting: RendererID(rawValue: globalSetting), gameVersion: game, loader: loader,
            metalVersions: metalVersions, metalMod: metalMod))
    }

    /// Metal where it has a route, otherwise Vulkan. `metalMod`: the instance has MetalUniversal enabled in its mods
    /// folder.
    public static func resolve(setting: RendererID, globalSetting: RendererID = .auto, gameVersion: String,
                               loader: Instance.Loader, metalVersions: Set<String>, metalMod: Bool = false) -> RendererID {
        let metal = metalAvailable(gameVersion: gameVersion, loader: loader, metalVersions: metalVersions,
                                   metalMod: metalMod)
        let choice = [normalized(setting), normalized(globalSetting)].first { $0 != .auto } ?? .auto
#if DEBUG
        if allowMetalForModdedScenario && choice == .metallum { return .metallum }
#endif
        return choice == .vulkan || !metal ? .vulkan : .metallum
    }

    /// `.metallum`, `.vulkan`, or `.auto` for anything else (an old OpenGL renderer, Air's library names).
    public static func normalized(_ renderer: RendererID) -> RendererID {
        isMetal(renderer) ? .metallum : sameRenderer(renderer, .vulkan) ? .vulkan : .auto
    }

    /// Renderer ids from old profiles may be Air library names rather than
    /// the typed `metallum` value.
    public static func isMetal(_ renderer: RendererID) -> Bool {
        switch renderer {
        case .metallum: true
        case .custom(let value): value.lowercased().contains("metallum") || value.lowercased() == "metal"
        default: false
        }
    }

    /// Vanilla: Metallum on manifest versions. A loader: its validated Metal kit.
    public static func metalAvailable(gameVersion: String, loader: Instance.Loader,
                                      metalVersions: Set<String>, metalMod: Bool = false) -> Bool {
        loader == .vanilla ? metalVersions.contains(gameVersion)
            : metalMod && MetalMod.supports(gameVersion: gameVersion, loader: loader)
    }

    /// IDs to render in Settings for this instance: Metal only where it has a route (or is the saved choice, shown
    /// disabled with the reason).
    public static func pickerRenderers(gameVersion: String? = nil, loader: Instance.Loader? = nil,
                                       metalVersions: Set<String> = [], metalMod: Bool = false,
                                       current: RendererID? = nil) -> [RendererID] {
        guard let gameVersion, let loader,
            !metalAvailable(gameVersion: gameVersion, loader: loader, metalVersions: metalVersions, metalMod: metalMod),
            current.map(isMetal) != true
        else { return pickerRenderers }
        return [.auto, .vulkan]
    }

    public static func recommendedRenderer(gameVersion: String, loader: Instance.Loader,
                                           metalVersions: Set<String>, metalMod: Bool = false) -> RendererID {
        resolve(setting: .auto, gameVersion: gameVersion, loader: loader, metalVersions: metalVersions,
                metalMod: metalMod)
    }

    /// Compare canonical IDs so old profiles containing dylib names still
    /// match the typed picker IDs.
    public static func sameRenderer(_ lhs: RendererID, _ rhs: RendererID) -> Bool {
        key(lhs) == key(rhs)
    }

    public static func displayName(_ renderer: RendererID) -> String {
        switch normalized(renderer) {
        case .metallum: "Metal"
        case .vulkan: "Vulkan"
        default: "Auto"
        }
    }

    public static func detail(_ renderer: RendererID) -> String {
        switch normalized(renderer) {
        case .metallum: "Native Metal; fastest. Vanilla, or the validated 26.2 Metal kit."
        case .vulkan: "Mojang's Vulkan renderer through MoltenVK, as on a Mac. Experimental."
        default: "Metal where this version and loader support it, otherwise Vulkan."
        }
    }

    /// Whether a version and loader have a validated Metal route for modded play.
    /// Vanilla routes come from the shipped manifest; the modded routes are the
    /// Cofre-supported kits documented in `plan/recommended-versions.md`.
    public static func isRecommendedForMods(gameVersion: String, loader: Instance.Loader,
                                            metalVersions: Set<String>) -> Bool {
        switch loader {
        case .vanilla: metalVersions.contains(gameVersion)
        case .fabric, .neoforge: MetalMod.supports(gameVersion: gameVersion, loader: loader)
        case .forge, .quilt, .unknown: false
        }
    }

    private static func key(_ renderer: RendererID) -> String {
        let raw = renderer.rawValue.lowercased()
        switch raw {
        case "", "auto": return "auto"
        case "metal", "metallum", "libmetallum.dylib": return "metallum"
        case "vulkan", "moltenvk", "libmoltenvk.dylib": return "vulkan"
        default: return raw
        }
    }

    public static func resolve(setting: String, globalSetting: String = "auto", gameVersion: String,
                               loader: Instance.Loader, metalVersions: Set<String>, metalMod: Bool = false) -> String {
        resolve(setting: RendererID(rawValue: setting), globalSetting: RendererID(rawValue: globalSetting),
                 gameVersion: gameVersion, loader: loader, metalVersions: metalVersions, metalMod: metalMod).rawValue
    }

    /// The library Air loads for a resolved renderer.
    public static func airIdentifier(_ renderer: RendererID) -> RendererID {
        switch normalized(renderer) {
        case .metallum: .custom("libmetallum.dylib")
        case .vulkan: .custom("libMoltenVK.dylib")
        default: .auto
        }
    }

    public static func airIdentifier(_ renderer: String) -> String {
        airIdentifier(RendererID(rawValue: renderer)).rawValue
    }
}

/// A mod or shader pack that won't run with the renderer an instance uses.
public struct CompatibilityIssue: Hashable, Sendable {
    public let severity: KnownMod.Severity
    public let modID: String, modName: String, gameVersion: String, reason: String
    public var kind: ContentKind
    /// The renderer as people know it: "Metal" or "Vulkan".
    public var renderer: String
    /// The file to turn off, when the issue came from the instance's folder.
    public var file: String?
    public init(modID: String, modName: String, gameVersion: String, reason: String, kind: ContentKind = .mods,
                renderer: String = "Metal", file: String? = nil, severity: KnownMod.Severity = .broken) {
        self.modID = modID; self.modName = modName; self.gameVersion = gameVersion; self.reason = reason; self.severity = severity
        self.kind = kind; self.renderer = renderer; self.file = file
    }
    public var title: String { kind == .shaders ? "Shaders don't run here" : "\(modName) doesn't run here" }
    public var badge: String {
        renderer == ContentCompatibility.pcOnlyRenderer ? "PC-only" : "Not on \(renderer) · \(gameVersion)"
    }
}

/// Which mods and shader packs can't run with an instance's renderer. Metal
/// runs mods only through the 26.2 MetalUniversal kits. Shader packs need Iris:
/// on Metal only Cofre's MetalUniversal-Iris build runs it; Vulkan never does.
public enum ContentCompatibility {
    public static func rendererName(_ renderer: String) -> String? {
        switch RendererPolicy.normalized(RendererID(rawValue: renderer)) {
        case .metallum: "Metal"
        case .vulkan: "Vulkan"
        default: nil
        }
    }

    /// The Metallum integration a mod needs (`iris`, `sodium`) and the versions it ships for. `mixin` is
    /// Metallum's own package, not a mod.
    public static func integration(for name: String, _ manifest: RendererManifest) -> (name: String, versions: Set<String>)? {
        let key = KnownMod.normalized(name)
        guard !key.isEmpty else { return nil }
        return manifest.integrations.filter { $0.key != "mixin" }.sorted { $0.key < $1.key }
            .first { key.contains(KnownMod.normalized($0.key)) }.map { ($0.key, $0.value) }
    }

    /// `modIDs`: what the instance loads (`MetalMod.loadedIDs`), for rules that depend on other mods; nil when
    /// unknown, which keeps those rules warning.
    public static func issue(id: String, name: String, kind: ContentKind, gameVersion: String, renderer: String,
                             manifest: RendererManifest, loader: Instance.Loader = .unknown,
                             modIDs: Set<String>? = nil) -> CompatibilityIssue? {
        let label = name.isEmpty ? id : name
        if kind == .mods, let known = KnownModsCatalog.match(
            id: id, name: name, fileName: name, gameVersion: gameVersion, renderer: renderer, loader: loader,
            modIDs: modIDs) {
            let shown = known.scope == .anyRenderer ? pcOnlyRenderer : (rendererName(renderer) ?? renderer)
            return CompatibilityIssue(
                modID: id, modName: known.name, gameVersion: gameVersion,
                reason: known.renderedReason(renderer: shown, gameVersion: gameVersion), kind: kind,
                renderer: shown, severity: known.severity)
        }
        guard let shown = rendererName(renderer) else { return nil }
        func make(_ reason: String, as name: String = label) -> CompatibilityIssue {
            CompatibilityIssue(modID: id, modName: name, gameVersion: gameVersion, reason: reason, kind: kind, renderer: shown)
        }
        switch (kind, shown) {
        case (.shaders, "Metal"):
            // A pack runs wherever Iris does.
            guard KnownModsCatalog.match(id: "iris", name: "Iris", gameVersion: gameVersion, renderer: renderer,
                                         loader: loader, modIDs: modIDs) != nil else { return nil }
            return make(irisOnMetal)
        case (.shaders, "Vulkan"):
            return make(reason(for: "Iris", scope: .vulkan))
        default: return nil
        }
    }

    /// The Play-time check: enabled mods, and the shader pack the game has on.
    public static func playIssues(gameDirectory: URL, gameVersion: String, renderer: String,
                                  manifest: RendererManifest, loader: Instance.Loader = .unknown) -> [CompatibilityIssue] {
        let store = ContentStore(gameDirectory: gameDirectory)
        let mods = ((try? store.list(.mods)) ?? []).filter(\.enabled)
        let ids = MetalMod.loadedIDs(in: gameDirectory, loader: loader, gameVersion: gameVersion)
        var out = mods.compactMap { m in
            issue(id: m.id, name: m.name, kind: .mods, gameVersion: gameVersion, renderer: renderer, manifest: manifest,
                  loader: loader, modIDs: ids)
                .map { var i = $0; i.file = m.id; return i }
        }
        // A pack only runs with a shader mod on; if that mod is already flagged, turning it off covers the pack.
        let shaderMods = (ShaderSwitch.files.map { ($0 as NSString).deletingPathExtension } + ["optifine"])
        let shaderMod = mods.first { m in shaderMods.contains { KnownMod.normalized(m.name).hasPrefix(KnownMod.normalized($0)) } }
        if let shaderMod, !out.contains(where: { $0.file == shaderMod.id }),
            let pack = ((try? store.list(.shaders)) ?? []).first(where: \.inUse),
            var i = issue(id: pack.id, name: pack.name, kind: .shaders, gameVersion: gameVersion, renderer: renderer,
                          manifest: manifest, loader: loader, modIDs: ids) {
            i.file = pack.id
            out.append(i)
        }
        return out
    }

    /// "Turn off and play": flagged mods get `.disabled`, flagged shaders go off in the shader mod's own switch.
    public static func turnOff(_ issues: [CompatibilityIssue], gameDirectory: URL) throws {
        let store = ContentStore(gameDirectory: gameDirectory)
        let mods = try store.list(.mods)
        for issue in issues {
            if issue.kind == .shaders { try ShaderSwitch.turnOff(in: gameDirectory); continue }
            if let item = mods.first(where: { $0.enabled && $0.id == issue.file }) { try store.setEnabled(false, item) }
        }
    }

    /// Iris fails on stock MetalUniversal with "No GLCapabilities instance set".
    public static var irisOnMetal: String { reason(for: "Iris", scope: .metal) }
    public static var neoForgeMetalGL: String { reason(for: "Embeddium", scope: .metal, loader: .neoforge) }
    public static var distantHorizonsOnMetal: String { reason(for: "Distant Horizons", scope: .metal) }
    /// `CompatibilityIssue.renderer` for a mod that runs on no renderer here; its badge reads "PC-only".
    public static let pcOnlyRenderer = "PC"

    private static func reason(for name: String, scope: KnownMod.Scope, loader: Instance.Loader? = nil) -> String {
        KnownModsCatalog.entries.first {
            $0.name == name && $0.scope == scope && (loader == nil || $0.loaders?.contains(loader!) == true)
        }?.reason ?? ""
    }
}

import Foundation

/// MetalUniversal: the mod that runs validated 26.2 Fabric and NeoForge instances on Metal. Its jars' mod id is
/// `metallum`, and they load Air's signed Metal bridge from `Frameworks/`, so the launch hands Air the Metal renderer.
/// Cofre ships its own builds of MetalUniversal-Iris (`scripts/metallum-iris.sh`): one per loader, with Iris shader
/// support for Sodium 0.9.1 and Iris 1.11.2. Instances set up with the older stock 1.0.4 jar (and, on NeoForge, its
/// Connector bridge) keep working.
public enum MetalMod {
    public static let modID = "metallum"
    /// Not a real mod id: what a `metallum` jar with MetalUniversal-Iris's shader mixins reports, so compatibility
    /// rules can tell it from stock MetalUniversal.
    public static let shaderModID = "metallum_iris"
    /// The Connector bridge older NeoForge instances use to load the Fabric jar.
    public static let legacyNeoForgeBridgeIDs: Set<String> = ["connector", "fabric_api", "launchpad"]
    /// Versions where the MetalUniversal kit rendered on an iPad (plan/reviews/renderer-benchmarks.md).
    public static let gameVersions: Set<String> = ["26.2"]

    /// Cofre's Fabric build, bundled in the app. Shared by the one-tap install and the Fabric Metal preset.
    public static let fabricPin = CofrePreset.Mod(
        project: "PigeonCoders/MetalUniversal-Iris", slug: "metaluniversal-iris", version: "1.0.2-iris+9e2a675.cofre1",
        file: "metallum-iris-fabric.jar",
        sha512:
            "89aa4489f107a38bf6af80765fc105c41495ed8fbf99c917739e8ad0f8b8b9bdec5b89dd6c3238634382a456fd9d6712f2bcbb96bdf355e7ce6790857e7f9a33",
        license: "MIT", bundled: true)
    /// Cofre's native NeoForge port of the same mod (no Connector), bundled in the app.
    public static let neoForgePin = CofrePreset.Mod(
        project: "PigeonCoders/MetalUniversal-Iris", slug: "metaluniversal-iris", version: "1.0.2+neoforge.cofre1",
        file: "metallum-iris-neoforge.jar",
        sha512:
            "7d7bdf1e10024e613601ed06e3f6e8d91dfa1b3e0e338df026634f81c4e8c60ebdae735af6edfaf6e79c30f4ddba9f976bf5cb2a9eb185fc1387ca8e2a5a73d8",
        license: "MIT", bundled: true)

    /// Air's Metal agent injects its own Metallum on Fabric 26.3 because MetalUniversal stops at 26.2. With Cofre
    /// Metallum (`scripts/metallum.sh`, same mod id) in the mods folder, its route-family property makes the agent
    /// stand aside as it does on 26.2 ("Fabric Loader detected - skipping injection").
    public static func agentJVMFlags(gameVersion: String, loader: Instance.Loader, gameDirectory: URL?) -> [String] {
        guard loader == .fabric, gameVersion == "26.3", let gameDirectory,
            enabledIDs(in: gameDirectory, loader: .fabric).contains(modID)
        else { return [] }
        return ["-Dmetallum.route.family=262"]
    }

    /// The same, from the launch's version metadata (a loader version inherits from the game version).
    public static func agentJVMFlags(metadata: [String: Any], gameDirectory: URL?) -> [String] {
        let gameVersion = metadata["inheritsFrom"] as? String ?? metadata["id"] as? String ?? ""
        return agentJVMFlags(gameVersion: gameVersion, loader: .launched(metadata), gameDirectory: gameDirectory)
    }

    public static func pin(for loader: Instance.Loader) -> CofrePreset.Mod {
        loader == .neoforge ? neoForgePin : fabricPin
    }

    /// Whether this instance can run Metal once the mod is in its mods folder.
    public static func supports(gameVersion: String, loader: Instance.Loader) -> Bool {
        (loader == .fabric || loader == .neoforge) && gameVersions.contains(gameVersion)
    }

    /// An enabled MetalUniversal jar in `mods/`.
    public static func isEnabled(in gameDirectory: URL) -> Bool {
        enabledIDs(in: gameDirectory, loader: .fabric).contains(modID)
    }

    /// Fabric needs MetalUniversal. NeoForge needs either a native NeoForge build of it, or (older instances) the
    /// Fabric build plus its Connector/Forgified Fabric API/Launchpad bridge.
    public static func isEnabled(in gameDirectory: URL, loader: Instance.Loader) -> Bool {
        let ids = enabledIDs(in: gameDirectory, loader: loader)
        guard loader == .neoforge else { return ids.contains(modID) }
        return enabledIDs(in: gameDirectory, loader: loader, neoForgeOnly: true).contains(modID)
            || legacyNeoForgeBridgeIDs.union([modID]).isSubset(of: ids)
    }

    /// The mod ids the game loads from `mods/`, for compatibility rules: NeoForge reads only NeoForge metadata, and
    /// the Iris build (`shaderModID`) loads only on the versions it was built for.
    public static func loadedIDs(in gameDirectory: URL, loader: Instance.Loader, gameVersion: String) -> Set<String> {
        var ids = enabledIDs(in: gameDirectory, loader: loader, neoForgeOnly: loader == .neoforge)
        if !gameVersions.contains(gameVersion) { ids.remove(shaderModID) }
        return ids
    }

    /// `neoForgeOnly`: only ids a jar declares in its NeoForge metadata, not its `fabric.mod.json`. Includes
    /// `shaderModID` for a MetalUniversal-Iris jar.
    public static func enabledIDs(in gameDirectory: URL, loader: Instance.Loader, neoForgeOnly: Bool = false) -> Set<String> {
        // Mod rows ask several times each per redraw; one stat of `mods/` instead of listing and checking every jar.
        // Adding, removing or turning a mod on/off renames a file there, which changes the folder's date.
        let mods = gameDirectory.appendingPathComponent("mods")
        let date = (try? mods.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        let key = "\(loader.rawValue)|\(neoForgeOnly)|\(mods.path)|\(date?.timeIntervalSince1970 ?? -1)"
        if let known = lock.withLock({ enabled[key] }) { return known }
        let store = ContentStore(gameDirectory: gameDirectory)
        let ids = Set(
            ((try? store.list(.mods)) ?? []).filter(\.enabled).flatMap { m -> Set<String> in
                let found = modIDs(in: store.url(of: m), loader: loader)
                return neoForgeOnly ? found.toml : found.toml.union(found.fabric)
            })
        lock.withLock { enabled[key] = ids }
        return ids
    }
    nonisolated(unsafe) private static var enabled: [String: Set<String>] = [:]

    /// Jars are read once per path, size and date: Settings asks on every redraw.
    nonisolated(unsafe) private static var seen: [String: (toml: Set<String>, fabric: Set<String>)] = [:]
    private static let lock = NSLock()

    private static func modIDs(in jar: URL, loader: Instance.Loader) -> (toml: Set<String>, fabric: Set<String>) {
        guard jar.pathExtension.lowercased() == "jar",
            let values = try? jar.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        else { return ([], []) }
        let key =
            "\(loader.rawValue)|\(jar.path)|\(values.fileSize ?? 0)|\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        if let known = lock.withLock({ seen[key] }) { return known }
        let found =
            (try? Data(contentsOf: jar, options: .alwaysMapped)).map { data -> (toml: Set<String>, fabric: Set<String>) in
                var toml = Set(ModsToml.read(data, neoForge: loader == .neoforge, nested: true)?.modIDs ?? [])
                var ids = Set<String>()
                let entries = (try? Zip.entries(in: data)) ?? []
                if let entry = entries.first(where: { $0.path == "fabric.mod.json" }),
                    let json = try? Zip.data(of: entry, in: data),
                    let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
                    let id = object["id"] as? String
                {
                    ids.insert(id)
                }
                if entries.contains(where: { $0.path.hasPrefix("com/metallum/mixin/iris/") }) {
                    if toml.contains(modID) { toml.insert(shaderModID) }
                    if ids.contains(modID) { ids.insert(shaderModID) }
                }
                return (toml, ids)
            } ?? ([], [])
        lock.withLock { seen[key] = found }
        return found
    }
}

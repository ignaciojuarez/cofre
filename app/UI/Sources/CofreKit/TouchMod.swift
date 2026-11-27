import Foundation

/// Cofre Touch (`tools/cofre-touch`, built by `scripts/cofre-touch.sh`): a client mod that turns the overlay's world
/// tap into attack or use by what's under the crosshair, which only the game knows. The app bundles the jar;
/// each launch copies it into a Fabric instance's mods folder, or a NeoForge one that runs Fabric mods through
/// Connector. Vanilla and other loaders are never touched; there the overlay keeps sending a right click.
public enum TouchMod {
    public static let file = "cofre-touch.jar"
    public static let modID = "cofre_touch"

    /// Installs or refreshes the bundled jar. Returns whether the game will load it, so the overlay can send
    /// the tap key. A copy the player turned off in Mods stays off.
    @discardableResult
    public static func install(_ bundled: URL?, gameDirectory: URL, loader: Instance.Loader) -> Bool {
        let mods = gameDirectory.appendingPathComponent("mods")
        let target = mods.appendingPathComponent(file)
        switch loader {
        case .fabric: break
        case .neoforge:
            // Without Connector NeoForge can't load a Fabric jar: take ours back out.
            guard MetalMod.enabledIDs(in: gameDirectory, loader: .neoforge).contains("connector") else {
                try? FileManager.default.removeItem(at: target)
                return false
            }
        default: return false
        }
        guard let bundled, let data = try? Data(contentsOf: bundled),
            !FileManager.default.fileExists(atPath: target.path + ".disabled")
        else { return false }
        if (try? Data(contentsOf: target)) == data { return true }
        do {
            try FileManager.default.createDirectory(at: mods, withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

import Foundation

/// Cofre Touch (`tools/cofre-touch`, built by `scripts/cofre-touch.sh`): a client mod that turns the overlay's raw
/// gestures into attack, use, break, eat or interact by Bedrock's rules, which only the game can apply. The app
/// bundles the jar; each launch copies it into a Fabric instance's mods folder, or a NeoForge one that runs Fabric
/// mods through Connector. Vanilla and other loaders are never touched; there a tap stays a right click and a hold a
/// left one.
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

/// What Cofre Touch reports about the player, one UDP datagram per change (and a heartbeat each second) to
/// 127.0.0.1:`port` (plan/touch-bedrock.md, "State channel"). The overlay uses it for the action-button icons and the
/// interact chip; without it (vanilla, or the mod gone quiet) the buttons stay generic.
public struct TouchState: Equatable, Sendable {
    public static let port: UInt16 = 47821
    /// Cofre treats the state as gone after this long without a datagram.
    public static let staleAfter: TimeInterval = 3

    public enum Target: String, Sendable { case none, block, entity }

    public var target = Target.none
    /// Using the target does something (open a chest, trade, ride…).
    public var interactable = false
    /// Item kinds: empty, food, drink, bow, sword, pickaxe, block… (`CofreTouch.kind`).
    public var mainHand = "empty", offHand = "empty"
    /// Hungry enough to eat ordinary food.
    public var canEat = false
    /// survival, creative, adventure, spectator, or none (no world yet).
    public var gameMode = "none"
    /// Suggested icons for the Attack and Use buttons.
    public var attackIcon = "sword", useIcon = "use"
    /// The entity's extra action for Bedrock's interact chip (trade, ride, feed…), if any.
    public var hint: String?
    /// A game screen is open.
    public var screenOpen = false

    public init() {}

    /// Parses `v=1 t=block i=1 m=food …`. Unknown keys are ignored; a missing or newer version is refused.
    public init?(datagram: String) {
        var fields: [Substring: Substring] = [:]
        for pair in datagram.split(separator: " ") {
            guard let eq = pair.firstIndex(of: "=") else { continue }
            fields[pair[..<eq]] = pair[pair.index(after: eq)...]
        }
        guard fields["v"] == "1" else { return nil }
        self.init()
        func text(_ key: Substring) -> String? { fields[key].map(String.init).flatMap { $0.isEmpty ? nil : $0 } }
        target = text("t").flatMap(Target.init(rawValue:)) ?? .none
        interactable = fields["i"] == "1"
        mainHand = text("m") ?? mainHand
        offHand = text("o") ?? offHand
        canEat = fields["e"] == "1"
        gameMode = text("g") ?? gameMode
        attackIcon = text("a") ?? attackIcon
        useIcon = text("u") ?? useIcon
        hint = text("h").flatMap { $0 == "-" ? nil : $0 }
        screenOpen = fields["s"] == "1"
    }

    /// In a world (the mod has a player).
    public var inGame: Bool { gameMode != "none" }
}

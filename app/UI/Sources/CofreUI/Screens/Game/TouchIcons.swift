import CofreKit
import Foundation

// Context icons for the action buttons and the interact chip (plan/touch-bedrock.md). Cofre Touch names one per
// button; these are Cofre's own 9×9 one-ink drawings in the overlay's pixel style, not game textures.

public enum TouchIcon: String, CaseIterable, Sendable {
    case sword, pickaxe, axe, shovel, hoe, shears
    case hand, open, place, sleep
    case eat, drink, bow, crossbow, trident, shield, spyglass, horn, brush, spear
    case bucket, bonemeal, fire, egg, `throw`, fish, lead, tag
    case trade, ride, feed

    /// The Attack button's icon for this state. Without one (vanilla), or for a name this build doesn't know, it's
    /// Bedrock's generic Attack: a sword.
    public static func attack(_ state: TouchState?) -> TouchIcon {
        state.flatMap { TouchIcon(rawValue: $0.attackIcon) } ?? .sword
    }

    /// The Use button's icon; the generic one is a hand (interact).
    public static func use(_ state: TouchState?) -> TouchIcon {
        state.flatMap { TouchIcon(rawValue: $0.useIcon) } ?? .hand
    }

    /// The mod named an icon for this button (so the label says what it does, not just Attack or Use).
    public static func isContext(_ name: String?) -> Bool { name.flatMap(TouchIcon.init(rawValue:)) != nil }

    /// Spoken with the button (VoiceOver value).
    public var title: String {
        switch self {
        case .sword: String(localized: "Attack")
        case .pickaxe, .axe, .shovel, .hoe, .shears: String(localized: "Break")
        case .hand: String(localized: "Interact")
        case .open: String(localized: "Open")
        case .place: String(localized: "Place")
        case .sleep: String(localized: "Sleep")
        case .eat: String(localized: "Eat")
        case .drink: String(localized: "Drink")
        case .bow, .crossbow, .trident: String(localized: "Shoot")
        case .shield: String(localized: "Block")
        case .spyglass: String(localized: "Zoom")
        case .horn: String(localized: "Play horn")
        case .brush: String(localized: "Brush")
        case .spear: String(localized: "Charge")
        case .bucket: String(localized: "Bucket")
        case .bonemeal: String(localized: "Grow")
        case .fire: String(localized: "Ignite")
        case .egg: String(localized: "Spawn")
        case .throw: String(localized: "Throw")
        case .fish: String(localized: "Fish")
        case .lead: String(localized: "Leash")
        case .tag: String(localized: "Name")
        case .trade: String(localized: "Trade")
        case .ride: String(localized: "Ride")
        case .feed: String(localized: "Feed")
        }
    }

    var rows: [String] {
        switch self {
        case .sword:
            [
                ".......WW", "......WWW", ".....WWW.", "....WWW..", ".W.WWW...", "..WWW....", "..WW.....", ".W..W....",
                "W........",
            ]
        case .pickaxe:
            [
                "..WWWWW..", ".WWWWWWW.", "WW..W..WW", "W...W...W", "....W....", "....W....", "....W....", "....W....",
                "....W....",
            ]
        case .axe:
            [
                "..WW.W...", ".WWWWW...", "WWWWWW...", "WWWWWW...", ".WWWWW...", "..WW.W...", ".....W...", ".....W...",
                ".....W...",
            ]
        case .shovel:
            [
                "...WWW...", "..WWWWW..", "..WWWWW..", "..WWWWW..", "...WWW...", "....W....", "....W....", "...WWW...",
                "...W.W...",
            ]
        case .hoe:
            [
                ".WWWWWW..", ".WWW..W..", ".WW...W..", "......W..", "......W..", "......W..", "......W..", "......W..",
                "......W..",
            ]
        case .shears:
            [
                "W.......W", ".W.....W.", "..W...W..", "...W.W...", "....W....", "...W.W...", ".WWW.WWW.", "W..W.W..W",
                ".WW...WW.",
            ]
        case .hand:
            [
                "...W.....", ".W.W.W...", ".W.W.W.W.", ".W.W.W.W.", ".WWWWWWW.", "WWWWWWWW.", ".WWWWWWW.", "..WWWWW..",
                "...WWW...",
            ]
        case .open:
            [
                ".........", "WWWWWWWWW", "W.......W", "WWWWWWWWW", "W...W...W", "W..WWW..W", "W.......W", "WWWWWWWWW",
                ".........",
            ]
        case .place:
            [
                "..WWWWWWW", ".W.....WW", "WWWWWWW.W", "W.....W.W", "W.....W.W", "W.....W.W", "W.....WW.", "WWWWWWW..",
                ".........",
            ]
        case .sleep:
            [
                ".........", ".........", "W........", "W..WWWWW.", "WWWWWWWWW", "WWWWWWWWW", "W.......W", "W.......W",
                ".........",
            ]
        case .eat:
            [
                "....WWW..", "...WWWWW.", "..WWWWWWW", "..WWWWWWW", "...WWWWW.", "..W.WWW..", ".W.......", "W.W......",
                ".W.......",
            ]
        case .drink:
            [
                "...WWW...", "....W....", "....W....", "...W.W...", "..W...W..", ".W.....W.", ".WWWWWWW.", ".WWWWWWW.",
                "..WWWWW..",
            ]
        case .bow:
            [
                "...WWWWWW", "..W....W.", ".W....W..", ".W...W...", "W...W....", "W..W.....", "W.W......", "WW.......",
                "W........",
            ]
        case .crossbow:
            [
                "WW.....WW", ".WW...WW.", "..WWWWW..", "...WWW...", "....W....", "...WWW...", "....W....", "....W....",
                "...WWW...",
            ]
        case .trident:
            [
                "W...W...W", "W...W...W", "W...W...W", "WWWWWWWWW", "....W....", "....W....", "....W....", "....W....",
                "....W....",
            ]
        case .shield:
            [
                "WWWWWWWWW", "W...W...W", "W...W...W", "WWWWWWWWW", "W...W...W", ".W..W..W.", "..W.W.W..", "...WWW...",
                "....W....",
            ]
        case .spyglass:
            [
                ".........", ".........", "......WWW", "WWWWWWW.W", "W.....W.W", "WWWWWWW.W", "......WWW", ".........",
                ".........",
            ]
        case .horn:
            [
                ".W.......", "W........", "W........", "W......WW", ".W....WWW", "..WWWWWWW", "...WWWWWW", ".......WW",
                ".........",
            ]
        case .brush:
            [
                ".......WW", "......WW.", ".....WW..", "....WW...", "..WWW....", ".WWWW....", "W.W.W....", "W.W.W....",
                ".........",
            ]
        case .spear:
            [
                "......WWW", ".....WWWW", "......WWW", ".....W.W.", "....W....", "...W.....", "..W......", ".W.......",
                "W........",
            ]
        case .bucket:
            [
                "..WWWWW..", ".W.....W.", "WWWWWWWWW", "W.......W", ".W.....W.", ".W.....W.", ".W.....W.", "..WWWWW..",
                ".........",
            ]
        case .bonemeal:
            [
                ".........", "....W....", "..W.W.W..", "...WWW...", "WWWW.WWWW", "...WWW...", "..W.W.W..", "....W....",
                ".........",
            ]
        case .fire:
            [
                "....W....", "...WW....", "...WWW.W.", "..WWWWWW.", ".WWW.WWW.", ".WW...WW.", ".WW...WW.", "..WW.WW..",
                "...WWW...",
            ]
        case .egg:
            [
                "...WWW...", "..W...W..", ".W.W...W.", ".W.....W.", "W....W..W", "W.......W", "W..W....W", ".W.....W.",
                "..WWWWW..",
            ]
        case .throw:
            [
                ".........", ".........", ".....WWW.", "WW..WWWWW", "...WWWWWW", "WWW.WWWWW", ".....WWW.", "W.W......",
                ".........",
            ]
        case .fish:
            [
                ".....WWW.", "....WW..W", "...WW...W", "..WW....W", ".WW.....W", "WW....W.W", "W......W.", ".........",
                ".........",
            ]
        case .lead:
            [
                "..WWWW...", ".W....W..", ".W....W..", "..WWWW...", "....W....", ".....W...", "......W..", ".......WW",
                ".........",
            ]
        case .tag:
            [
                ".........", "...WWWWWW", "..W.....W", ".W..W...W", "W.......W", ".W......W", "..W.....W", "...WWWWWW",
                ".........",
            ]
        case .trade:
            [
                "....W....", "...WWW...", "..WW.WW..", ".WW...WW.", "WW..W..WW", ".WW...WW.", "..WW.WW..", "...WWW...",
                "....W....",
            ]
        case .ride:
            [
                ".........", "W.......W", "WW.....WW", ".WWWWWWW.", "..WWWWW..", "..W...W..", "..W...W..", ".WW...WW.",
                ".........",
            ]
        case .feed:
            [
                "...W.W...", "..W.W.W..", "...W.W...", "..W.W.W..", "...WWW...", "....W....", "....W....", "....W....",
                "....W....",
            ]
        }
    }
}

/// Bedrock's interact chip above the hotbar: the entity's extra action as a word.
public enum TouchHint {
    public static func label(_ action: String) -> String {
        switch action {
        case "trade": String(localized: "Trade")
        case "barter": String(localized: "Barter")
        case "ride": String(localized: "Ride")
        case "board": String(localized: "Board")
        case "saddle": String(localized: "Saddle")
        case "feed": String(localized: "Feed")
        case "leash": String(localized: "Leash")
        case "unleash": String(localized: "Unleash")
        case "name": String(localized: "Name")
        case "shear": String(localized: "Shear")
        case "milk": String(localized: "Milk")
        case "ignite": String(localized: "Ignite")
        case "brush": String(localized: "Brush")
        case "sit": String(localized: "Sit")
        case "equip": String(localized: "Equip")
        default: String(localized: "Interact")
        }
    }
}

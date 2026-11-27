import cofre.touch.TouchRules;
import cofre.touch.TouchRules.Act;
import cofre.touch.TouchRules.Facts;
import cofre.touch.TouchRules.Target;

/// Bedrock's touch decision table (plan/touch-bedrock.md), without Minecraft. Run by tests/touch/run.sh.
public final class TouchRulesTest {
    static int checks;

    static void eq(Object want, Object got, String what) {
        checks++;
        if (!java.util.Objects.equals(want, got)) throw new AssertionError(what + ": want " + want + ", got " + got);
    }

    /// target, main kind, main usable now; nothing else in hand or under the crosshair.
    static Facts f(Target t, String main, boolean usable) {
        return new Facts(t, t == Target.ENTITY, null, null, main, "empty", usable, false, false);
    }

    static Facts with(Facts f, String action, String blockUse, String off, boolean offUsable, boolean spectator,
                      boolean living) {
        return new Facts(f.target(), living, action, blockUse, f.main(), off, f.mainUsable(), offUsable, spectator);
    }

    public static void main(String[] args) {
        // Tap: a mob is hit; a block is used (place, open, press); air is used (throw).
        eq(Act.ATTACK, TouchRules.tap(f(Target.ENTITY, "sword", false)), "tap mob");
        eq(Act.ATTACK, TouchRules.tap(with(f(Target.ENTITY, "empty", false), "trade", null, "empty", false, false, true)),
            "tap villager still hits (Bedrock: trade is long-press or the interact button)");
        eq(Act.USE, TouchRules.tap(f(Target.FRAME, "block", false)), "tap item frame uses it (a block in Bedrock)");
        eq(Act.USE, TouchRules.tap(f(Target.BLOCK, "block", false)), "tap block places");
        eq(Act.USE, TouchRules.tap(f(Target.BLOCK, "pickaxe", false)), "tap block with a tool still uses, never breaks");
        eq(Act.USE, TouchRules.tap(f(Target.NONE, "throw", false)), "tap air throws");
        eq(Act.USE, TouchRules.tap(f(Target.NONE, "empty", false)), "tap air empty-handed is a harmless use");

        // Hold: interact on a mob with an action, use a usable item, else break or hit.
        eq(Act.USE, TouchRules.hold(with(f(Target.ENTITY, "empty", false), "ride", null, "empty", false, false, true)),
            "long-press horse rides");
        eq(Act.USE, TouchRules.hold(with(f(Target.ENTITY, "food", true), "feed", null, "empty", false, false, true)),
            "long-press cow with wheat feeds before eating");
        eq(Act.USE_HOLD, TouchRules.hold(f(Target.BLOCK, "food", true)), "hold with food when hungry eats");
        eq(Act.ATTACK_HOLD, TouchRules.hold(f(Target.BLOCK, "food", false)), "hold with food when full breaks");
        eq(Act.USE_HOLD, TouchRules.hold(f(Target.ENTITY, "bow", true)), "hold bow at a mob draws");
        eq(Act.ATTACK_HOLD, TouchRules.hold(f(Target.ENTITY, "bow", false)), "bow without arrows hits");
        eq(Act.ATTACK_HOLD, TouchRules.hold(f(Target.ENTITY, "sword", false)), "hold mob hits");
        eq(Act.ATTACK_HOLD, TouchRules.hold(f(Target.BLOCK, "block", false)), "hold block with a block item breaks");
        eq(Act.ATTACK_HOLD, TouchRules.hold(f(Target.FRAME, "empty", false)), "hold item frame knocks it out");
        eq(Act.USE_HOLD, TouchRules.hold(f(Target.NONE, "shield", true)), "hold main-hand shield blocks");
        eq(Act.USE_HOLD, TouchRules.hold(f(Target.NONE, "spyglass", true)), "hold spyglass looks");
        eq(Act.USE_HOLD, TouchRules.hold(with(f(Target.NONE, "sword", false), null, null, "food", true, false, false)),
            "hold air eats off-hand food");
        eq(Act.ATTACK_HOLD, TouchRules.hold(with(f(Target.BLOCK, "sword", false), null, null, "food", true, false, false)),
            "hold block breaks before off-hand food");
        eq(Act.ATTACK_HOLD, TouchRules.hold(f(Target.NONE, "empty", false)), "hold air swings");

        // Spectator: only an entity tap (spectate) does anything.
        Facts spec = with(f(Target.ENTITY, "empty", false), null, null, "empty", false, true, true);
        eq(Act.ATTACK, TouchRules.tap(spec), "spectator tap entity");
        eq(Act.NONE, TouchRules.tap(with(f(Target.BLOCK, "empty", false), null, null, "empty", false, true, false)),
            "spectator tap block");
        eq(Act.NONE, TouchRules.hold(spec), "spectator hold");
        eq("none", TouchRules.useIcon(spec), "spectator icon");

        // Repeat attack on living mobs only, once the cooldown is full.
        eq(true, TouchRules.repeatAttack(Target.ENTITY, true, 1f), "repeat at full cooldown");
        eq(false, TouchRules.repeatAttack(Target.ENTITY, true, 0.6f), "wait for the cooldown");
        eq(false, TouchRules.repeatAttack(Target.ENTITY, false, 1f), "never repeat on boats");
        eq(false, TouchRules.repeatAttack(Target.BLOCK, false, 1f), "blocks keep breaking instead");

        // Sneak raises a shield (Bedrock), only when touch is in use and use wouldn't do something else.
        eq(true, TouchRules.raiseShield(true, true, false, false, "sword", "shield"), "sword + off-hand shield");
        eq(true, TouchRules.raiseShield(true, true, false, false, "shield", "empty"), "main-hand shield");
        eq(false, TouchRules.raiseShield(true, true, false, false, "axe", "shield"), "axe would strip a log");
        eq(false, TouchRules.raiseShield(true, true, false, false, "block", "shield"), "block would be placed");
        eq(false, TouchRules.raiseShield(false, true, false, false, "sword", "shield"), "keyboard players unaffected");
        eq(false, TouchRules.raiseShield(true, true, true, false, "sword", "shield"), "riding: sneak dismounts");
        eq(false, TouchRules.raiseShield(true, false, false, false, "sword", "shield"), "not sneaking");
        eq(false, TouchRules.raiseShield(true, true, false, true, "sword", "shield"), "another press is held");

        // Attack button icon.
        eq("sword", TouchRules.attackIcon(f(Target.ENTITY, "pickaxe", false)), "mob: sword");
        eq("pickaxe", TouchRules.attackIcon(f(Target.BLOCK, "block", false)), "block: pickaxe");
        eq("axe", TouchRules.attackIcon(f(Target.BLOCK, "axe", false)), "block with an axe: axe");
        eq("shovel", TouchRules.attackIcon(f(Target.BLOCK, "shovel", false)), "block with a shovel");
        eq("sword", TouchRules.attackIcon(f(Target.NONE, "empty", false)), "air: sword");

        // Use button icon, in priority order.
        eq("trade", TouchRules.useIcon(with(f(Target.ENTITY, "food", true), "trade", null, "empty", false, false, true)),
            "villager: trade beats eating");
        eq("ride", TouchRules.useIcon(with(f(Target.ENTITY, "empty", false), "board", null, "empty", false, false, false)),
            "boat: ride");
        eq("lead", TouchRules.useIcon(with(f(Target.ENTITY, "lead", false), "leash", null, "empty", false, false, true)),
            "lead on a mob");
        eq("bucket", TouchRules.useIcon(with(f(Target.ENTITY, "bucket", false), "milk", null, "empty", false, false, true)),
            "milk a cow");
        eq("hand", TouchRules.useIcon(f(Target.FRAME, "block", false)), "item frame");
        eq("open", TouchRules.useIcon(with(f(Target.BLOCK, "block", false), null, "open", "empty", false, false, false)),
            "chest beats placing");
        eq("sleep", TouchRules.useIcon(with(f(Target.BLOCK, "empty", false), null, "sleep", "empty", false, false, false)),
            "bed");
        eq("place", TouchRules.useIcon(f(Target.BLOCK, "block", false)), "block item on a block: place");
        eq("bonemeal", TouchRules.useIcon(f(Target.BLOCK, "bonemeal", false)), "bone meal");
        eq("fire", TouchRules.useIcon(f(Target.BLOCK, "fire", false)), "flint and steel");
        eq("egg", TouchRules.useIcon(f(Target.BLOCK, "egg", false)), "spawn egg");
        eq("eat", TouchRules.useIcon(f(Target.NONE, "food", true)), "hungry: eat");
        eq("use", TouchRules.useIcon(f(Target.NONE, "food", false)), "full: nothing to do");
        eq("drink", TouchRules.useIcon(f(Target.NONE, "drink", true)), "potion");
        eq("bow", TouchRules.useIcon(f(Target.NONE, "bow", true)), "bow");
        eq("crossbow", TouchRules.useIcon(f(Target.NONE, "crossbow", true)), "crossbow");
        eq("trident", TouchRules.useIcon(f(Target.NONE, "trident", true)), "trident");
        eq("spyglass", TouchRules.useIcon(f(Target.NONE, "spyglass", true)), "spyglass");
        eq("horn", TouchRules.useIcon(f(Target.NONE, "horn", true)), "horn");
        eq("throw", TouchRules.useIcon(f(Target.NONE, "throw", false)), "snowball");
        eq("fish", TouchRules.useIcon(f(Target.NONE, "fish", false)), "fishing rod");
        eq("eat", TouchRules.useIcon(with(f(Target.NONE, "sword", false), null, null, "food", true, false, false)),
            "off-hand food shows eat");
        eq("use", TouchRules.useIcon(with(f(Target.NONE, "sword", false), null, null, "shield", false, false, false)),
            "off-hand shield rises with sneak, not use");
        eq("place", TouchRules.useIcon(with(f(Target.BLOCK, "sword", false), null, null, "block", false, false, false)),
            "off-hand torch on a block: place");
        eq("use", TouchRules.useIcon(f(Target.NONE, "empty", false)), "empty hand, air");

        // Interact chip: the entity's extra action only.
        eq("trade", TouchRules.hint(with(f(Target.ENTITY, "empty", false), "trade", null, "empty", false, false, true)),
            "villager chip");
        eq(null, TouchRules.hint(f(Target.ENTITY, "sword", false)), "zombie: no chip");
        eq(null, TouchRules.hint(with(f(Target.BLOCK, "empty", false), null, "open", "empty", false, false, false)),
            "blocks are tapped, no chip");

        System.out.println("touch rules: " + checks + " checks passed");
    }
}

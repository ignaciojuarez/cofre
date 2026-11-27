package cofre.touch;

import cofre.touch.mixin.KeyMappingAccess;
import com.mojang.blaze3d.platform.InputConstants;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.Minecraft;
import net.minecraft.world.phys.HitResult;

/// Cofre's world tap (plan/touch-controls.md): the touch overlay presses this key, and the game, which knows what's
/// under the crosshair, turns it into an attack (a mob or other entity) or a use (a block, or the item in hand).
public final class CofreTap {
    /// Pause/Break: vanilla leaves it unbound and iPad keyboards don't have it. Not F13+: Air sends those to SDL
    /// (Minecraft 26.3) as the wrong keys. Read at run time because the code differs by version (GLFW 284, SDL 72),
    /// and javac would inline the constant from the version it compiled against.
    public static final KeyMapping TAP = new KeyMapping("key.cofre_touch.tap", pauseKey(), KeyMapping.Category.GAMEPLAY);

    private CofreTap() {}

    private static int pauseKey() {
        try {
            return InputConstants.class.getField("KEY_PAUSE").getInt(null);
        } catch (ReflectiveOperationException e) {
            throw new IllegalStateException("Cofre Touch: no KEY_PAUSE in this Minecraft", e);
        }
    }

    /// Runs on the client thread, at the start of the keybind pass, so the click it adds is handled in the same tick.
    public static void handle(Minecraft mc) {
        while (TAP.consumeClick()) {
            HitResult hit = mc.hitResult;
            KeyMapping target = hit != null && hit.getType() == HitResult.Type.ENTITY ? mc.options.keyAttack : mc.options.keyUse;
            KeyMapping.click(((KeyMappingAccess) target).cofre$key());
        }
    }
}

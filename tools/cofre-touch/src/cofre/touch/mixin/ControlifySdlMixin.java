package cofre.touch.mixin;

import dev.isxander.sdl.SdlCallbacks;
import dev.isxander.sdl.SdlEvents;
import dev.isxander.sdl.SdlPointer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Pseudo;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Redirect;

/// Controlify on iOS. Its SDL3 event filter is a Java upcall, and creating an FFM upcall stub crashes the iOS JVM
/// (SIGBUS in UpcallStub::create). The filter only keeps joystick added/removed events, and Controlify's tick already
/// polls and switches on every event, so skipping it changes nothing. Controlify now reads the pad, so Cofre's own
/// button-to-key mapping steps aside.
@Pseudo
@Mixin(targets = "dev.isxander.controlify.controllermanager.SDLControllerManager", remap = false)
public abstract class ControlifySdlMixin {
    @Redirect(method = "<init>", require = 0, at = @At(value = "INVOKE",
        target = "Ldev/isxander/sdl/SdlEvents;SDL_SetEventFilter(Ldev/isxander/sdl/SdlCallbacks$EventFilter;Ldev/isxander/sdl/SdlPointer;)V"))
    private void cofre$skipEventFilter(SdlEvents events, SdlCallbacks.EventFilter filter, SdlPointer userdata) {
        System.out.println("[CofreTouch] Controlify SDL event filter skipped");
        try {
            Class.forName("org.lwjgl.glfw.CallbackBridge").getMethod("nativeClaimGamepad").invoke(null);
        } catch (ReflectiveOperationException | LinkageError e) {
            // Not running in Cofre: nothing to hand over.
        }
    }
}

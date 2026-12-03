# Cofre game input

Minecraft 26.3's `TextInputManager` starts desktop-style text input even when
it has no focused text area. The Air SDL hook calls Cofre's policy before
showing UIKit. A legitimate screen that starts input without setting an area
can hit that guard. Check for `SDL_StartTextInput suppressed (no text area)`
in the game log before adding a per-screen exception.

Air still delivers camera motion and fallback touches. The overlay must let
unclaimed touches reach Air. Keep input policy in
[`CofreGameInput`](../app/Glue/AirBridge/CofreGameInput.swift) and use the
[Air input patch](../patches/air/0005-cofre-input-policy.patch) for the hooks.

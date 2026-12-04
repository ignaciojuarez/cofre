# Cofre design system

Use the same panes on iPhone and iPad. Adapt the container to the window's
measured size, so resizing keeps the player's current selection. Cofre supports
one window because it runs one JVM per process. The shell rotates freely and Air
keeps the game in landscape.

Use the shared tokens in SwiftUI and scoped UIKit appearance for Air's remaining
screens. Keep alerts, context menus, share sheets, document pickers and the
keyboard native. Keep application chrome square with an outline, upper bevel
and lower lip. Use semantic colors, with contrast for disabled and inactive
states, and keep touch targets at least 44 points.

Cofre uses SwiftUI with custom navigation chrome because iPadOS 26's system
tab and sidebar treatments cannot draw the square blocks. Keep native
navigation stacks for back-swipe and keyboard behavior. Use system lists for
large changing collections to preserve laziness and swipe actions. Air's
installer and controls editor share the palette and type where the host allows
it. They can keep the native cell shapes.

Server Join uses a native sheet in compact width and a centered card in
regular width, where the card can resize as the join state changes.

The approved compact design shares the settings index with iPad and pushes
instance details from the list. The changes to that design included larger mono
labels, a more visible off switch and the chest app icon. See the
[iPhone](mockups/iphone.html), [iPad](mockups/ipad.html) and
[Server Join](mockups/server-join.html) mockups.

The current tokens, resizing rules and components live under
[`Sources/CofreUI`](../app/UI/Sources/CofreUI). Font files and their notices
ship with [the font resources](../app/UI/Sources/CofreUI/Resources/Fonts).

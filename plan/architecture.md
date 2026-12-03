# Cofre architecture

The game's files are authoritative. Write changes there and keep Cofre-only
instance metadata in `cofre.json` so it travels with the instance. Game-owned
settings stay in the game.

Keep one small CofreKit type per domain, tested against real fixture directories.
Use an actor where file or network state needs isolation. Prefer direct calls
over forwarding adapters and single-implementation protocols. Keep UI code in
CofreUI and Air integration in `app/Glue`.

Air remains the engine for the JVM, rendering, game surface, input transport and
Microsoft sign-in. When Cofre can own a launcher behavior with less code, replace
it and remove the bridge or patch it supersedes in the same change. The
[roadmap](../ROADMAP.md) records the direction.

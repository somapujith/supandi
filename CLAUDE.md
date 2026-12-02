# Sorry Boss — Project Instructions for Claude Code

A comedy roguelike deckbuilder (Slay-the-Spire-style) built in **Godot 4.x with GDScript**. Co-op for 1 to 4 players.

## Read this first
The full design and implementation spec is in **`SORRY_BOSS_GAME_DESIGN.md`**. It is the source of truth. Read it before making changes. If code and the spec disagree, ask the user, then update the spec.

## Hard rules
1. **Data-driven content.** Cards, enemies, relics, potions and events live in `data/` (JSON or Resources). Never hardcode content numbers in scripts.
2. **Logic and UI are separate.** Everything in `src/core/` must run headless with no scene-tree access. The UI sends commands and animates from events.
3. **Seeded RNG only.** Never call `randi()` or `randf()` in game logic. Use the RNG service streams (spec section 16.4).
4. **Typed GDScript.** Use type hints. `snake_case` functions and variables, `PascalCase` classes, `UPPER_CASE` constants, signals in past tense.
5. **Test every rule.** Write unit tests for new rules and run them headless before reporting a milestone done.
6. **Build order.** Follow the milestones in spec section 18. Do not start co-op (M6) until the solo loop (M1 to M5) works.
7. **IP rule.** Do not use any name, art or text from the Tinkle comics (Suppandi, Shikari Shambu, Tantri the Mantri, Raja Hooja, Kalia, Kapish and others). Heroes are original archetypes: The Helper, The Hunter, The Minister, The Crow.
8. **Ask first** before adding dependencies or addons, or when a rule is unclear. Log choices in `docs/DECISIONS.md`.

## Quick glossary
Job = fight. Hard Job = elite. Progress = damage to enemies. Job Security = player HP. Cool Head = block. Demand = enemy intent. Mishap = clutter card. Sorry Meter fills from Mishaps; full meter lets you cancel a Demand and clear Mishaps from hand. Literal = card numbers doubled, then it adds Mishaps.

## Commands
Godot 4.7.2 is in `%LOCALAPPDATA%\Programs\Godot\`. For command-line runs use `Godot_v4.7.2-stable_win64_console.exe` (called `godot` below).
- Run the game: `godot --path .`
- Re-import after adding or renaming files (also needed after a fresh clone): `godot --headless --path . --import`
- Run tests headless (GUT 9.7.1): `godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json`. Exit code 0 means every test passed.
- Run one test file: `godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gselect=test_x.gd -gexit`. Don't use `-gtest` here: `.gutconfig.json` is always read, so `-gtest` also runs every other test file. In PowerShell, quote the argument: `'-gselect=test_x.gd'`.
- Simulate fights with a bot (every hero against every encounter): `godot --headless --path . -s res://tests/simulate_runs.gd -- --runs=20 --bot=greedy`. It exits with code 1 if any invariant breaks.
- Simulate full Act 1 runs (map, rooms, rewards, save/load at every room): `godot --headless --path . -s res://tests/simulate_full_runs.gd -- --runs=20`. It exits with code 1 on any invariant break.
- Tests must read tuning numbers from `ContentDb`, never hard-code them, so balance changes don't break tests.
- Test helpers: `tests/helpers/combat_fixture.gd`. Test-only content (dummy enemies) lives in `tests/fixtures/data/`; never put test content in `data/`.

## Who does what (set by the user)
- **Claude Code** does all logic and backend: `src/core/`, `data/`, `tests/` and the spec.
- **Codex** does all UI and frontend: `src/ui/`, `scenes/` and `assets/` (art included).
- Never use Codex for logic, backend, data, tests or code review, and never write UI code yourself. Send UI work to Codex with a clear brief, then review what comes back: check it follows rule 2, contains no content numbers, and that the tests still pass. `AGENTS.md` holds Codex's rules and the engine interface it uses. Call it through the local wrapper `%USERPROFILE%\.claude\scripts\codex-ask.ps1`. Run it with `-Status` to see Codex's usage limits. It refuses a new call once a limit reaches 80%.

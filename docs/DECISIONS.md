# Decisions

Newest first. Each entry says what was decided, why, and who decided.

## 2026-12-03: Codex makes the art and reviews each milestone
- Decided by: the user.
- Claude Code writes the game code. OpenAI Codex makes the visual assets (characters, enemies, backgrounds, card art, icons, UI art) with its image generator, and reviews the code at the end of each milestone. Codex's rules are in `AGENTS.md`.
- Codex runs on the user's ChatGPT Plus plan, which has a 5-hour usage limit and a weekly one. Claude checks both before every Codex call, reports them, and stops calling Codex when either reaches 80%.

## 2026-12-03: Test framework is GUT 9.7.1
- Decided by: the user (chose GUT over gdUnit4 and over a custom runner).
- 9.7.1 is the GUT release for Godot 4.7.x. It is kept in `addons/gut/` (MIT licence) and set up by `.gutconfig.json`. Tests live in `tests/`, and each file name starts with `test_`.

## 2026-12-03: Engine is Godot 4.7.2 stable
- Decided by: the user (installed it); Claude placed it.
- The editor and the console build are in `%LOCALAPPDATA%\Programs\Godot\`. Command-line and headless runs use the console build.

## 2026-12-03: Untyped declarations are errors
- Decided by: Claude, to enforce hard rule 4 (typed GDScript).
- `project.godot` sets `debug/gdscript/warnings/untyped_declaration` to Error. Godot already skips warnings for scripts in `addons/`, so GUT is not affected.

## 2026-12-03: Renderer is Forward Plus (provisional)
- Decided by: Claude. Forward Plus is Godot's default for new projects.
- Revisit when the spec arrives. If the game must run on the web or low-end hardware, switch to Compatibility.

## 2026-12-03: Repository
- Decided by: the user. The remote is `https://github.com/somapujith/supandi` (public).

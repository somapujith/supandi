# Sorry Boss: instructions for Codex

Read `CLAUDE.md` first. Its hard rules apply to you too, above all the IP rule and the rule that logic and UI are separate. The spec `SORRY_BOSS_GAME_DESIGN.md` is the source of truth for the game and its art direction.

## Who does what
- **Codex (you): all UI and frontend.** That means scenes, UI scripts, layout, animation, input, menus, the visual assets (characters, enemies, backgrounds, card art, icons, UI art), and audio hookup when it comes.
- **Claude Code: all logic and backend.** That means the rules engine (`src/core/`), content data (`data/`), tests (`tests/`), and the design spec.

## Your files
- Write only in `src/ui/`, `scenes/`, `assets/` and `project.godot`. Change `project.godot` only for the main scene, input map, window and display settings, and autoloads that live in `src/ui/`.
- Never edit `src/core/`, `data/`, `tests/`, `addons/`, `SORRY_BOSS_GAME_DESIGN.md`, `CLAUDE.md` or this file.
- If the UI needs something the engine does not offer, such as a new query or event field, do not work around it. Say exactly what you need in your reply, and Claude will add it to the engine.

## How the UI talks to the engine (spec 16.2)
- **Load:** `ContentDb.load_default()` for content and `RngService.new(seed)` for randomness. Start a Job with `CombatEngine.new(db, rng).start(loadouts, enemy_ids)`. `HeroLoadout.starter(db, hero_id)` gives a starting deck.
- **Commands:** `play_card(hero, card_uid, target)`, `say_sorry(hero, enemy)` and `end_turn(hero)`. Each returns `CombatEngine.OK` (an empty StringName) or an `ERR_*` code. Show the error and change nothing.
- **Events:** after every command, read `take_events()` and animate them in order. Don't read state and guess what changed.
- **Queries:**
  - `can_play` and `playable_cards` for which cards can be played now;
  - `demand_preview(enemy)` for the Demand to show on each enemy. Call it again after each command, and on `demand_updated` events.
  - `heroes`, `enemies` and `phase` for read-only state.
- **Rules:**
  - Never change engine state directly, and never put a game rule or content number in UI code.
  - Text comes from `CardDef.text` and `StatusDef.text`. Names come from the defs.
  - Randomness in the UI is cosmetic only, such as particles. Game randomness always comes from the engine.

## Code style
Typed GDScript. Untyped declarations are compile errors in this project. Use `snake_case` for functions and variables, `PascalCase` for classes, `UPPER_CASE` for constants, and past tense for signals.

## Art rules
- Every design must be original. Never draw, name or copy the look of anything from the Tinkle comics (Suppandi, Shikari Shambu, Tantri the Mantri, Raja Hooja, Kalia, Kapish or others). The heroes are original archetypes: The Helper, The Hunter, The Minister, The Crow. No hero has a moustache or beard.
- Follow the art direction in spec section 19, and keep one style across every asset. Match the existing images in `assets/art/`.
- Put no text, numbers, logos or watermarks inside images unless asked.
- Record every image prompt in `assets/art/PROMPTS.md`.

## Do not
- Add dependencies or addons without the user's approval.
- Commit or push. Claude reviews your changes, runs the tests, and commits.

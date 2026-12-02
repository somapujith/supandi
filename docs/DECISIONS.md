# Decisions

Newest first. Each entry says what was decided, why, and who decided.

## 2026-12-03: Save format and full-run balance pass
- Decided by: Claude.
- **Save format (version 1):**
  - every run field is stored as plain JSON;
  - the seed and all RNG stream states are decimal strings, because JSON numbers lose 64-bit precision;
  - the phase is stored by name;
  - `visited_nodes` records the path taken, for the map screen.
- **Loading:** every value is checked, and bad data returns null with `RunSave.last_error` set, so a bad save never crashes the game.
- **Fights:** a fight is not saved mid-turn. A save made mid-fight holds the RNG state from the start of the fight, and `RunEngine.restart_combat()` replays it identically.
- **Balance:** a full-run bot (`tests/simulate_full_runs.gd`, 100 runs per hero) first won Hunter 62%, Helper 35%, Minister 20%, Crow 0%. The changes:
  - Crow: Job Security 72, Magpie gives 3 Shiny, Flutter gives 6 Cool Head, Dive Bomb makes 18 Progress;
  - Minister: Job Security 72, Cunning Plan makes 16 Progress;
  - The Inspector: Trouble 200;
  - Supply Room weight raised to 8, because Pay was going unspent.
- **Result after the changes:** Hunter 67%, Helper 50%, Minister 40%, Crow 20%; the boss wins about 49% of its fights. The bot drafts naively, so these are lower bounds and mainly show the ranking. The Crow is still the weakest: revisit it in M5.
- **Tests:** tests now read card numbers from data instead of hard-coding them, so tuning no longer breaks them.

## 2026-12-03: Run engine rules the spec left open
- Decided by: Claude, from the run-engine agent's report.
- **Event effects:** they apply to every living hero. Raising max Job Security also raises current Job Security, and an event can knock a hero out.
- **Heroes who are out:** they stay out for the rest of the run and are skipped in fights, rewards and rooms.
- **The shop:** it rolls 5 cards for each living hero, and only that hero can buy them. Perks for sale are never already owned.
- **Snacks:** drops are picked evenly, because Snack rarity has no weights yet.
- **Events running out:** Act 1 now has 10 events, and once all have been seen they may repeat, so a Gossip room is never empty.

## 2026-12-03: M3 run structure, with the combat UI built in parallel
- Decided by: the user approved building M3 (map, rewards, Tea Break, Supply Room, events, saving) while Codex builds a playable combat screen. That moves part of M4 ahead of the spec's order, so single fights can be played sooner. Claude chose the details below.
- **Act 1 only for now.** Beating The Inspector wins the run. Acts 2 and 3 come in M5.
- **Names** (Pay, Tea Break, Supply Room, Office Gossip, Bonus, Perks, Snacks) live in data and spec 13, so they are easy to change.
- **Perks reuse status triggers.** Most Perks are statuses given at the start of each Job. Three things were added to make that work:
  - `energy_per_turn_bonus` on statuses;
  - run hooks for healing after a fight and for a Pay bonus;
  - Cool Head is no longer reset at the start of turn 1, so "start each Job with Cool Head" Perks work.
- **Snacks** are used with a new `use_snack` combat command that costs no Energy.
- **Saves** store RNG state as strings, because JSON numbers would lose 64-bit precision. A test agent flagged this.

## 2026-12-03: Claude does logic and backend; Codex does UI and frontend
- Decided by: the user. This replaces the earlier entry where Codex also reviewed milestones.
- Claude Code does all logic, backend, data, tests and reviews (`src/core/`, `data/`, `tests/`).
- Codex does all UI and frontend, art included (`src/ui/`, `scenes/`, `assets/`). It talks to the engine only through the commands, events and queries listed in `AGENTS.md`.
- The one Codex code review already done (M1 + M2) raised 8 findings. Claude checked each one and fixed 7. The eighth was intended behaviour, so only the spec wording changed.

## 2026-12-03: Timed debuffs tick at round end; normal Jobs made harder
- Decided by: Claude, after two test agents found the problem independently.
- **The problem:** under the first rule, timed statuses ticked at the end of their owner's turn. A 1-stack Rattled from an enemy (Rival Clerk's Gossip) was gone before any enemy could hit the hero, yet the Demand preview still showed ×1.5.
- **The new rule:** timed statuses (`round_end`) lose a stack when the round ends, after the enemy turn. Stacks gained during the enemy turn skip that tick, as Slay the Spire does. Enemy-side timing is unchanged. Player-side debuffs now cover the enemy turn that follows, and the preview tells the truth.
- **The tuning:** the bot simulator showed every hero winning every normal Job with about 95% of their Job Security left, so a run would have no attrition. Goat, Customer, Leaky Tap and Rival Clerk got more Trouble and Pressure. Normal Jobs now cost 3 to 10 Job Security with a starter deck.
- **Still to check:** the boss (The Inspector) can't be beaten with a starter deck. That is expected, because the boss comes after rewards. Re-check it with simulated reward decks in M3.

## 2026-12-03: Hunter and Minister art redesigned for the IP rule
- Decided by: Claude, applying hard rule 7.
- Codex's first Hunter (lanky, pith helmet, curled moustache, rifle) and first Minister (curled moustache, long traditional vest) were too close to existing Tinkle characters, so both were rejected.
- The heroes were redesigned as a short, stocky Hunter in a bucket hat and a Minister in a modern suit with a bow tie. A new rule says no hero has a moustache or beard (spec section 19). The rejected images were never added to the repo.

## 2026-12-03: Combat engine design
- Decided by: Claude.
- **Effects are data.** Card, Demand and trigger effects are lists of ops in JSON (spec 16.3), run by `EffectRunner`. New cards need only data unless they need a new op.
- **Statuses carry everything that persists.** Traits, Powers, enemy passives, Traps and Shiny are statuses with stacks and triggers. Perks (M3) will use the same mechanism.
- **The team is a list from day one.** The engine takes a list of heroes and runs all of them in one hero phase, so co-op (M6) needs no change to the turn structure.
- **The Sorry Meter is per hero.** Whether co-op shares one meter is still open for M6.
- **Cool Head modifiers apply to every gain.** Steady and Fumbling apply to Cool Head from cards, Demands and triggers alike, which keeps one rule.
- **Test-only content** (dummy enemies) lives in `tests/fixtures/data/`, loaded as a second content root, so `data/` holds only real game content.

## 2026-12-03: Claude wrote the design spec
- Decided by: the user. They asked Claude to design and implement the characters, their actions and the rules.
- `SORRY_BOSS_GAME_DESIGN.md` v0.1 was written from `CLAUDE.md`'s glossary and rules. Other names introduced there:
  - Trouble for enemy hit points;
  - Pressure for enemy damage;
  - Energy;
  - Scheme, Trap, Bravado and Shiny.
- The run structure terms (Pay, Tea Break, Supply Room, Perks, Snacks) are proposals to confirm in M3.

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

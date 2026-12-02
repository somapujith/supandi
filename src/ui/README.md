# Single-Job UI

Open `project.godot` in Godot 4.7.2 and press **F5**. Choose an employee, a Job and an integer seed, then Start Job. The same choices and seed reproduce the starting setup.

Click a card to play it. Targeted cards and Say Sorry ask for an enemy click. Right-click or Esc cancels targeting. Draw, Discard and Exhaust open read-only card lists; Esc closes them. End Turn advances the Job. Play again returns to the menu after either outcome.

`JobCombat` is the sole command dispatcher. `CardView` and `CombatantView` display data and emit input signals. Ordered `CombatEvent`s drive feedback; read-only queries refresh action eligibility, Demands, Schemes and pile snapshots. No UI script changes engine state or applies game rules.

The UI intentionally ends at one Job: no map, rewards, inventory or audio in this slice.

Optional verification scripts (never the main scene):

- `--headless --path . -s res://src/ui/debug/smoke_job.gd`: fixed-seed pairings of all heroes/encounters, two turns each plus complete normal/hard/boss Jobs; errors, pile views, targeting, apologies and outcomes.
- `--headless --path . -s res://src/ui/debug/mouse_smoke.gd`: viewport mouse/key events for the menu, targeted cards, cancelling, piles, End Turn and menu return.
- `--path . -s res://src/ui/debug/capture_ui.gd`: rendered 1440×900 captures of menu, three-enemy combat, targeting and draw pile in `src/ui/debug/captures/`.

The generated office background and its prompt are in `assets/art/backgrounds/office.png` and `assets/art/PROMPTS.md`.

# Sorry Boss UI

Open `project.godot` in Godot 4.7.2 and press **F5**. Choose an employee and integer seed, then **New Run**. Climb the map by selecting an available room. Collect rewards, rest or upgrade at Tea Breaks, buy supplies and make Gossip choices. Defeat the Boss Job and leave its rewards to win Act 1. **Practice Fight** retains the standalone encounter picker.

Click a card to play it. Targeted cards and Say Sorry ask for an enemy click. Right-click or Esc cancels targeting. Draw, Discard and Exhaust open read-only card lists; Esc closes them. End Turn advances the Job. Play again returns to the menu after either outcome.

`JobCombat` is the sole command dispatcher. `CardView` and `CombatantView` display data and emit input signals. Ordered `CombatEvent`s drive feedback; read-only queries refresh action eligibility, Demands, Schemes and pile snapshots. No UI script changes engine state or applies game rules.

The run HUD shows each employee, Job Security, Pay, Perks, Snacks, deck and act/floor. Hover inventory chips for descriptions; Deck opens all entries including upgraded cards. Snacks have Use buttons in combat; targeted Snacks ask for an enemy click. Continue on the Job outcome syncs the fight back to the run.

`RunScreen.command()` is the run command boundary. It reads RunEvents in order, saves every accepted room choice and rebuilds the room. Combat uses `run.combat` directly, and never saves a turn. **Save & Menu** returns to the menu; **Continue Run** restores the room or restarts a Job from its entry snapshot. A bad save is deleted with a toast. Terminal runs delete their save.

Known engine API gap: the map exposes its current node, but no persisted visited-node list. Current room and available outgoing routes are marked; a complete visited path needs a saved `visited_node_ids` query from Claude. No route history is guessed by the UI. The run uses compact combat portraits and persistent Snack Use buttons; content scrolls when the window or inventory needs more room.

Optional verification scripts (never the main scene):

- `--headless --path . -s res://src/ui/debug/smoke_job.gd`: fixed-seed pairings of all heroes/encounters, two turns each plus complete normal/hard/boss Jobs; errors, pile views, targeting, apologies and outcomes.
- `--headless --path . -s res://src/ui/debug/smoke_run.gd`: eight seeded, generated-map Act 1 runs using the screens' public command functions, all encountered rooms, isolated save checks and bounded commands. In a restricted filesystem use `-- --save-path=res://src/ui/debug/smoke_run_save.json`; the runner deletes this file after finishing. Add `--captures` without headless for rendered room evidence.
- `--headless --path . -s res://src/ui/debug/mouse_smoke.gd`: viewport mouse/key events for the menu, targeted cards, cancelling, piles, End Turn and menu return.
- `--path . -s res://src/ui/debug/capture_ui.gd`: rendered 1440×900 captures of menu, three-enemy combat, targeting and draw pile in `src/ui/debug/captures/`.

The generated office background and its prompt are in `assets/art/backgrounds/office.png` and `assets/art/PROMPTS.md`.

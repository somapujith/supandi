# Act 1 run UI

Class: frontend. Goal: play a complete solo Act 1 through the existing RunEngine.
Surfaces: menu, persistent HUD, route map, combat, rewards, tea, shop, gossip, outcome.
Constraints: typed GDScript; UI-only ownership; no state mutation or content tuning.
Design: extend UiStyle's cream paper, teal ink, coral danger and marigold actions.
Signature: a branching office route sheet rising from floor one to the boss.
Priority: Job Security, Pay, current room and next available action; secondary inventory in chips/tooltips.
States: disabled choices with reasons, full Snack inventory, sold stock, invalid save, terminal outcome.
Acceptance: import, main scene, capped UI-driven run smoke, full GUT suite, rendered inspection.

## Ownership
- Root: main_menu.gd, run_screen.gd, run_hud.gd, run_map.gd, scenes/run.tscn, README integration.
- Combat worker: combat.gd and components/combatant_view.gd: existing engine configuration, compact run presentation, Snacks, public commands and Continue signal.
- Rooms worker: run_rooms.gd only: rewards, tea, shop and gossip presentation.
- Smoke worker: src/ui/debug/smoke_run.gd only.

## Shared contracts
- `RunScreen extends Control`: db, run, combat_screen: JobCombat; configure(db, run), start_new_run(db, seed, hero_id), command(name: StringName, args: Array = []) -> StringName. Every run action uses command; it drains events, saves and renders. Terminal saves are deleted.
- `RunRooms extends VBoxContainer`: configure(db, run, action: Callable). All choices invoke action.call(command_name, argument_array). Parent owns scrolling and refresh.
- `RunHud extends VBoxContainer`: configure(db, run), show_deck(hero_index), refresh(); snack_selected connects to combat targeting.
- `JobCombat`: configure_engine(db, combat, seed), signals continued/refreshed; public play_card(uid, target=-1), end_turn(), say_sorry(target), begin_snack(slot), use_snack(slot,target=-1), continue_run(), all typed and through existing event processing. Emit continued only after combat.is_over().
- Map path: engine exposes only current node, no visited history. Do not invent predecessor history. Highlight only provable visited nodes and report API gap if needed.
- No saving inside combat commands. Root saves after successful run commands including finish_combat.

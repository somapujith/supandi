extends SceneTree
## Optional UI-only integration runner. Never installed as the main scene.
## godot --headless --path . -s res://src/ui/debug/smoke_job.gd

var _failures: PackedStringArray = []
var _commands: int = 0
var _jobs: int = 0
var _sorry_commands: int = 0
var _wins: int = 0
var _losses: int = 0


func _initialize() -> void:
	Engine.time_scale = 64.0
	_run.call_deferred()


func _run() -> void:
	var db: ContentDb = ContentDb.load_default()
	var packed: PackedScene = load("res://scenes/combat.tscn") as PackedScene
	var menu_packed: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	var menu: Control = menu_packed.instantiate() as Control
	root.add_child(menu)
	await process_frame
	_check(menu.get("_hero_buttons").size() == db.heroes.size(), "Menu hero coverage")
	_check(menu.get("_encounter_buttons").size() == db.encounters.size(), "Menu encounter coverage")
	menu.queue_free()
	await process_frame
	for hero_id: StringName in db.heroes:
		for encounter_id: StringName in db.encounters:
			var screen: JobCombat = packed.instantiate() as JobCombat
			screen.configure(db, hero_id, encounter_id, 424242)
			root.add_child(screen)
			current_scene = screen
			await _idle(screen)
			_check(screen._hand.get_child_count() == screen.engine.heroes[0].hand.size(), "Opening hand")
			for pile: StringName in [&"draw", &"discard", &"exhaust"]:
				screen._show_pile(pile)
				await process_frame
				_check(is_instance_valid(screen._modal), "Pile opens")
				screen._close_modal()
				await process_frame
			var before_energy: int = screen.engine.heroes[0].energy
			screen._after_command(screen.engine.play_card(0, -999))
			_check(screen.last_result == CombatEngine.ERR_NOT_IN_HAND, "Error shown")
			_check(screen.engine.heroes[0].energy == before_energy, "Error preserves state")
			# Every pairing gets two turns; representative normal/hard/boss Jobs finish.
			var round_limit: int = db.config_int("turn_cap") if encounter_id in [&"goat", &"auditor", &"inspector"] else 2
			while not screen.engine.is_over() and screen.engine.turn_number <= round_limit:
				if screen.engine.heroes[0].sorry >= db.config_int("sorry_meter_max"):
					for enemy: EnemyState in screen.engine.living_enemies():
						if not bool(screen.engine.demand_preview(enemy.index).get("cancelled", false)):
							screen._begin_sorry()
							screen._enemy_clicked(enemy.index)
							await _idle(screen)
							_sorry_commands += 1
							break
				if screen.engine.is_over():
					break
				var playable: Array[CardInstance] = screen.engine.playable_cards(0)
				if playable.is_empty():
					screen._end_turn()
				else:
					var card: CardInstance = playable[0]
					screen._card_clicked(card.uid)
					if card.def.needs_target:
						_check(screen._selected_uid == card.uid, "Card targets")
						screen._cancel_targeting()
						_check(screen._selected_uid == -1, "Target cancels")
						screen._card_clicked(card.uid)
						screen._enemy_clicked(screen.engine.living_enemies()[0].index)
				_commands += 1
				await _idle(screen)
				_check(screen.last_result == CombatEngine.OK, "Command accepted")
				_check(screen._display_piles[&"hand"].size() == screen.engine.heroes[0].hand.size(), "Hand stays in sync")
				_check(screen._display_piles[&"discard"].size() == screen.engine.heroes[0].discard_pile.size(), "Discard stays in sync")
				_check(screen._display_piles[&"exhaust"].size() == screen.engine.heroes[0].exhaust_pile.size(), "Exhaust stays in sync")
			if screen.engine.is_over():
				_check(screen._outcome_shown and is_instance_valid(screen._modal), "Outcome overlay")
				if screen.engine.phase == CombatEngine.Phase.WON:
					_wins += 1
				else:
					_losses += 1
			_jobs += 1
			screen.queue_free()
			await process_frame
	_check(_sorry_commands > 0, "Apology exercised")
	_check(_wins > 0 and _losses > 0, "Both outcomes exercised")
	print("UI SMOKE: %d pairings, %d commands, %d apologies, %d wins, %d losses, %d failures" % [_jobs, _commands, _sorry_commands, _wins, _losses, _failures.size()])
	for failure: String in _failures:
		push_error(failure)
	quit(0 if _failures.is_empty() else 1)


func _idle(screen: JobCombat) -> void:
	await process_frame
	while screen.busy:
		await process_frame
	await process_frame


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures.append(message)

extends SceneTree
## Optional icon/feedback integration check; --capture also saves a rendered frame.

const Icons = preload("res://src/ui/components/fx/combat_icons.gd")
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1440, 900)
	var db: ContentDb = ContentDb.load_default()
	for definition: StatusDef in db.statuses.values():
		_check(Icons.status(definition) != null, "Missing status icon: " + String(definition.id))
	var screen: JobCombat = (load("res://scenes/combat.tscn") as PackedScene).instantiate() as JobCombat
	screen.configure(db, &"helper", &"pigeons", 424242)
	root.add_child(screen)
	current_scene = screen
	await process_frame
	await process_frame
	var enemy: CombatantView = screen._enemy_views[0]
	enemy.set_demand({"name": "Preview", "intent": "attack_debuff", "per_hit": 7, "hits": 2})
	_check(enemy._intent_icons.get_child_count() == 2, "Combined Demand icons")
	_check("7" in enemy._demand.text and "2" in enemy._demand.text, "Demand hit values")
	screen._refresh_demands()
	screen._set_sorry(db.config_int("sorry_meter_max"))
	_check(screen._sorry_pulse != null and screen._sorry_pulse.is_valid(), "Full Sorry pulse starts")
	screen._set_sorry(screen.engine.heroes[0].sorry)
	for definition: StatusDef in db.statuses.values():
		enemy.set_status(definition.id, 1)
		_check(enemy._status_chips[definition.id].tooltip_text == "%s\n%s" % [definition.name, definition.text], "Status tooltip")
		enemy.set_status(definition.id, 0)
	var playable: Array[CardInstance] = screen.engine.playable_cards(0)
	if not playable.is_empty():
		var card: CardInstance = playable[0]
		var result: StringName = screen.play_card(card.uid, screen._first_target() if card.def.needs_target else -1)
		_check(result == CombatEngine.OK and not screen.busy, "Feedback leaves input available")
		_check(screen._display_piles[&"hand"].size() == screen.engine.heroes[0].hand.size(), "Hand snapshot")
		_check(screen.end_turn() == CombatEngine.OK, "Next command accepted during fly-out")
	await process_frame
	await process_frame
	_check(screen._end_button.get_global_rect().end.y <= root.size.y, "End Turn stays in viewport")
	if "--capture" in OS.get_cmdline_user_args():
		await create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://src/ui/components/fx/combat_preview.png")
	print("FX SMOKE: ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)

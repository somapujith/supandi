extends SceneTree
## Sends real viewport mouse/key events through the UI, without changing engine state.

var _failures: PackedStringArray = []


func _initialize() -> void:
	Engine.time_scale = 32.0
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1440, 900)
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	current_scene = menu
	await process_frame
	await process_frame
	var heroes: Dictionary = menu.get("_hero_buttons")
	await _click(heroes[&"crow"])
	_check(menu.get("selected_hero") == &"crow", "Mouse hero selection")
	await _click(heroes[&"helper"])
	var encounters: Dictionary = menu.get("_encounter_buttons")
	await _click(encounters[&"pigeons"])
	_check(menu.get("selected_encounter") == &"pigeons", "Mouse encounter selection")
	var seed_field: LineEdit = menu.get("_seed_field")
	seed_field.text = "invalid"
	await _click(menu.get("_start_button"))
	_check(current_scene == menu, "Invalid seed stays on menu")
	seed_field.text = "424242"
	await _click(menu.get("_start_button"))
	_check(current_scene is JobCombat, "Mouse starts combat")
	if not current_scene is JobCombat:
		quit(1)
		return
	var screen: JobCombat = current_scene as JobCombat
	await _idle(screen)
	var chosen_uid: int = -1
	for card: CardInstance in screen.engine.playable_cards(0):
		if card.def.needs_target:
			chosen_uid = card.uid
			break
	var chosen: CardView = _find_card(screen, chosen_uid)
	await _click(chosen)
	_check(screen._selected_uid == chosen_uid, "Mouse selects targeted card")
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	await process_frame
	_check(screen._selected_uid == -1, "Escape cancels targeting")
	await _click(chosen)
	await _click(screen._hero_view, MOUSE_BUTTON_RIGHT)
	_check(screen._selected_uid == -1, "Right-click cancels targeting")
	await _click(chosen)
	await _click(screen._enemy_views[0])
	await _idle(screen)
	_check(screen.engine.heroes[0].find_in_hand(chosen_uid) == null, "Enemy click plays selected card")
	await _click(screen._pile_buttons[&"draw"])
	_check(is_instance_valid(screen._modal), "Mouse opens draw pile")
	root.push_input(escape)
	await process_frame
	_check(not is_instance_valid(screen._modal), "Escape closes pile")
	var before_turn: int = screen.engine.turn_number
	await _click(screen._end_button)
	await _idle(screen)
	_check(screen.engine.turn_number > before_turn, "Mouse ends turn")
	_check(screen._display_piles[&"hand"].size() == screen.engine.heroes[0].hand.size(), "Mouse-driven hand sync")
	screen._return_to_menu()
	await process_frame
	await process_frame
	_check(not current_scene is JobCombat, "Return to menu")
	print("MOUSE SMOKE: ", _failures.size(), " failures")
	for failure: String in _failures:
		push_error(failure)
	quit(0 if _failures.is_empty() else 1)


func _find_card(screen: JobCombat, uid: int) -> CardView:
	for child: Node in screen._hand.get_children():
		if child is CardView and (child as CardView).card_uid == uid:
			return child as CardView
	return null


func _click(control: Control, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var point: Vector2 = control.get_global_rect().get_center()
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion)
	await process_frame
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)
		await process_frame
	await process_frame


func _idle(screen: JobCombat) -> void:
	await process_frame
	while screen.busy:
		await process_frame
	await process_frame


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures.append(message)

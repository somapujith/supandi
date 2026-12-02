class_name JobCombat
extends Control
## Scene orchestration and presentation. Only the three public commands change a Job.

var db: ContentDb
var engine: CombatEngine
var hero_id: StringName
var encounter_id: StringName
var run_seed: int = 0
var busy: bool = false
var last_result: StringName = CombatEngine.OK

var _hero_view: CombatantView
var _enemy_views: Array[CombatantView] = []
var _hand: HBoxContainer
var _energy: Label
var _sorry: ProgressBar
var _sorry_text: Label
var _schemes: Label
var _turn: Label
var _hint: Label
var _log: RichTextLabel
var _end_button: Button
var _sorry_button: Button
var _pile_buttons: Dictionary[StringName, Button] = {}
var _display_piles: Dictionary[StringName, Array] = {}
var _cards: Dictionary[int, CardInstance] = {}
var _selected_uid: int = -1
var _sorry_targeting: bool = false
var _modal: Control
var _toast_label: Label
var _toast_tween: Tween
var _outcome_shown: bool = false


func configure(content: ContentDb, chosen_hero: StringName, chosen_encounter: StringName, seed_value: int) -> void:
	db = content
	hero_id = chosen_hero
	encounter_id = chosen_encounter
	run_seed = seed_value


func _ready() -> void:
	if db == null:
		db = ContentDb.load_default()
		hero_id = db.heroes.keys()[0]
		encounter_id = db.encounters.keys()[0]
	theme = UiStyle.make_theme()
	engine = CombatEngine.new(db, RngService.new(run_seed))
	var loadouts: Array[HeroLoadout] = [HeroLoadout.starter(db, hero_id)]
	engine.start(loadouts, db.encounters[encounter_id].enemies)
	_build_layout()
	_snapshot_piles()
	_refresh_hand()
	_refresh_queries()
	_play_events(engine.take_events())


func _build_layout() -> void:
	var background: TextureRect = TextureRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/art/backgrounds/office.png"):
		background.texture = load("res://assets/art/backgrounds/office.png") as Texture2D
	add_child(background)
	var wash: ColorRect = ColorRect.new()
	wash.color = Color(1.0, 0.95, 0.86, 0.46)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wash)
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var header: HBoxContainer = HBoxContainer.new()
	column.add_child(header)
	header.add_child(UiStyle.label("Sorry Boss", 32))
	_turn = UiStyle.label("", 22, UiStyle.TEAL)
	_turn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(_turn)
	var seed_label: Label = UiStyle.label("Seed %d  ·  %s" % [run_seed, UiStyle.tier_name(db.encounters[encounter_id].tier)], 16)
	header.add_child(seed_label)
	header.add_child(UiStyle.button("Menu", _return_to_menu))
	var field: HBoxContainer = HBoxContainer.new()
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.add_theme_constant_override("separation", 16)
	column.add_child(field)
	_hero_view = CombatantView.new()
	_hero_view.custom_minimum_size.x = 260
	field.add_child(_hero_view)
	_hero_view.configure(engine.heroes[0], db, "res://assets/art/heroes/%s.png" % hero_id)
	var middle: VBoxContainer = VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	field.add_child(middle)
	var job_tag: Label = UiStyle.label("ON THE CLOCK", 18, UiStyle.TEAL)
	job_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(job_tag)
	var versus: Label = UiStyle.label("VS", 38)
	versus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(versus)
	var enemies_row: HBoxContainer = HBoxContainer.new()
	enemies_row.add_theme_constant_override("separation", 12)
	field.add_child(enemies_row)
	for enemy: EnemyState in engine.enemies:
		var view: CombatantView = CombatantView.new()
		view.custom_minimum_size.x = 242
		enemies_row.add_child(view)
		view.configure(enemy, db, "res://assets/art/enemies/%s.png" % enemy.def.id, enemy.def.id in [&"rival_clerk", &"the_inspector"])
		view.targeted.connect(_enemy_clicked)
		_enemy_views.append(view)
	var dashboard: PanelContainer = PanelContainer.new()
	column.add_child(dashboard)
	var dashboard_row: HBoxContainer = HBoxContainer.new()
	dashboard_row.add_theme_constant_override("separation", 20)
	dashboard.add_child(dashboard_row)
	_energy = UiStyle.label("", 24, UiStyle.TEAL)
	dashboard_row.add_child(_energy)
	var sorry_column: VBoxContainer = VBoxContainer.new()
	sorry_column.custom_minimum_size.x = 190
	dashboard_row.add_child(sorry_column)
	_sorry_text = UiStyle.label("", 18)
	sorry_column.add_child(_sorry_text)
	_sorry = ProgressBar.new()
	_sorry.custom_minimum_size.y = 12
	_sorry.show_percentage = false
	_sorry.max_value = db.config_int("sorry_meter_max")
	_sorry.add_theme_stylebox_override("background", UiStyle.box(UiStyle.CREAM, UiStyle.INK, 5))
	_sorry.add_theme_stylebox_override("fill", UiStyle.box(UiStyle.GOLD, UiStyle.INK, 5))
	sorry_column.add_child(_sorry)
	_schemes = UiStyle.label("", 16)
	_schemes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_schemes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dashboard_row.add_child(_schemes)
	for pile: StringName in [&"draw", &"discard", &"exhaust"]:
		var button: Button = UiStyle.button("", _show_pile.bind(pile))
		dashboard_row.add_child(button)
		_pile_buttons[pile] = button
	var lower: HBoxContainer = HBoxContainer.new()
	lower.custom_minimum_size.y = 254
	lower.add_theme_constant_override("separation", 12)
	column.add_child(lower)
	var hand_scroll: ScrollContainer = ScrollContainer.new()
	hand_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lower.add_child(hand_scroll)
	_hand = HBoxContainer.new()
	_hand.add_theme_constant_override("separation", 10)
	hand_scroll.add_child(_hand)
	var log_panel: PanelContainer = PanelContainer.new()
	log_panel.custom_minimum_size.x = 242
	lower.add_child(log_panel)
	var log_column: VBoxContainer = VBoxContainer.new()
	log_panel.add_child(log_column)
	log_column.add_child(UiStyle.label("JOB JOURNAL", 17, UiStyle.TEAL))
	_log = RichTextLabel.new()
	_log.custom_minimum_size = Vector2(210, 195)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.add_theme_font_size_override("normal_font_size", 15)
	log_column.add_child(_log)
	var footer: HBoxContainer = HBoxContainer.new()
	column.add_child(footer)
	_hint = UiStyle.label("Choose a card. Make some Progress.", 18)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_hint)
	_sorry_button = UiStyle.button("Say Sorry", _begin_sorry)
	footer.add_child(_sorry_button)
	_end_button = UiStyle.button("End Turn", _end_turn)
	_end_button.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.TEAL))
	_end_button.add_theme_color_override("font_color", UiStyle.PAPER)
	footer.add_child(_end_button)
	_toast_label = UiStyle.label("", 22, UiStyle.PAPER)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast_label.position = Vector2(-350, 70)
	_toast_label.size = Vector2(700, 50)
	_toast_label.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.INK, UiStyle.CORAL))
	_toast_label.visible = false
	add_child(_toast_label)


func _input(event: InputEvent) -> void:
	var cancelled: bool = event is InputEventKey and event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE
	cancelled = cancelled or (event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT)
	if cancelled:
		if is_instance_valid(_modal):
			_close_modal()
		else:
			_cancel_targeting()
		get_viewport().set_input_as_handled()


func _card_clicked(uid: int) -> void:
	if busy or is_instance_valid(_modal):
		return
	var card: CardInstance = engine.heroes[0].find_in_hand(uid)
	if card == null:
		return
	var target: int = _first_target()
	var error: StringName = engine.can_play(0, card, target)
	if error != CombatEngine.OK:
		_toast(error)
		return
	if card.def.needs_target:
		_selected_uid = uid
		_sorry_targeting = false
		_hint.text = "%s → choose an enemy. Right-click / Esc cancels." % card.def.name
		_update_targeting()
	else:
		_after_command(engine.play_card(0, uid))


func _enemy_clicked(index: int) -> void:
	if busy or is_instance_valid(_modal):
		return
	if _sorry_targeting:
		_after_command(engine.say_sorry(0, index))
	elif _selected_uid >= 0:
		_after_command(engine.play_card(0, _selected_uid, index))


func _begin_sorry() -> void:
	if busy:
		return
	_selected_uid = -1
	_sorry_targeting = true
	_hint.text = "Say Sorry → choose a Demand to cancel. Right-click / Esc cancels."
	_update_targeting()


func _end_turn() -> void:
	if not busy:
		_after_command(engine.end_turn(0))


func _after_command(error: StringName) -> void:
	last_result = error
	if error != CombatEngine.OK:
		_toast(error)
		return
	_cancel_targeting()
	# Drain events exactly once per accepted command; preserve their engine order.
	_play_events(engine.take_events())


func _play_events(events: Array[CombatEvent]) -> void:
	busy = true
	_refresh_actions()
	var step: float = clampf(0.85 / float(maxi(events.size(), 1)), 0.012, 0.07)
	for event: CombatEvent in events:
		_animate_event(event)
		await get_tree().create_timer(step).timeout
	_refresh_queries()
	_snapshot_piles()
	_refresh_hand()
	busy = false
	_refresh_actions()
	if engine.is_over():
		_show_outcome()


func _animate_event(event: CombatEvent) -> void:
	var data: Dictionary = event.data
	var text: String = ""
	match event.type:
		&"combat_started":
			text = "A new Job begins."
		&"hero_turn_started":
			_turn.text = "Turn %d · Your move" % int(data["turn"])
			text = "Turn %d — back to work." % int(data["turn"])
		&"enemy_turn_started":
			_turn.text = "Turn %d · Demands" % int(data["turn"])
			text = "The office pushes back."
		&"hit":
			var view: CombatantView = _view_for(data["target"])
			view.set_health(int(data["hp"]), _maximum_for(data["target"]))
			view.set_cool_head(int(data["cool_head"]))
			var hit_text: String = "−%d" % int(data["lost"])
			if int(data["blocked"]) > 0:
				hit_text += " · %d blocked" % int(data["blocked"])
			view.pop(hit_text, UiStyle.CORAL if int(data["lost"]) > 0 else UiStyle.TEAL)
			text = "%s: %d hit, %d blocked." % [_name_for(data["target"]), int(data["amount"]), int(data["blocked"])]
		&"cool_head_changed":
			_view_for(data["who"]).set_cool_head(int(data["cool_head"]))
			text = "%s: Cool Head %d." % [_name_for(data["who"]), int(data["cool_head"])]
		&"status_changed":
			var status: StatusDef = db.statuses[StringName(data["status"])]
			_view_for(data["who"]).set_status(status.id, int(data["stacks"]))
			_view_for(data["who"]).pop("%s %d" % [status.name, int(data["stacks"])], UiStyle.TEAL)
			text = "%s: %s %d." % [_name_for(data["who"]), status.name, int(data["stacks"])]
		&"energy_changed":
			_set_energy(int(data["energy"]))
		&"sorry_changed":
			_set_sorry(int(data["sorry"]))
			_hero_view.pop("Sorry %d" % int(data["sorry"]), UiStyle.TEAL)
			text = "Sorry Meter: %d / %d." % [int(data["sorry"]), db.config_int("sorry_meter_max")]
		&"card_played":
			_set_energy(int(data["energy"]))
			_move_visual_card(int(data["uid"]), &"played")
			text = "Played %s." % db.card_def(StringName(data["card"])).name
			_refresh_hand()
		&"card_drawn", &"card_created", &"card_discarded", &"card_exhausted", &"card_settled":
			var uid: int = int(data["uid"])
			if data.has("card") and not _cards.has(uid):
				_cards[uid] = CardInstance.new(uid, db.card_def(StringName(data["card"])))
			var destination: StringName = &"hand"
			var verb: String = "Drew"
			match event.type:
				&"card_created":
					destination = StringName(data["pile"])
					verb = "Created"
				&"card_discarded":
					destination = &"discard"
					verb = "Discarded"
				&"card_exhausted":
					destination = &"exhaust"
					verb = "Exhausted"
				&"card_settled":
					destination = StringName(data["pile"])
					verb = "Filed"
			_move_visual_card(uid, destination)
			_refresh_hand()
			if _cards.has(uid):
				text = "%s %s → %s." % [verb, _cards[uid].def.name, destination]
				if event.type == &"card_created":
					_hero_view.pop(_cards[uid].def.name + " → " + String(destination), UiStyle.CORAL)
			if destination == &"hand":
				for child: Node in _hand.get_children():
					if child is CardView and child.get_meta("uid", -1) == uid:
						var card_control: Control = child as Control
						card_control.modulate.a = 0.35
						create_tween().tween_property(card_control, "modulate:a", 1.0, 0.16)
			elif _pile_buttons.has(destination):
				_pulse(_pile_buttons[destination])
		&"discard_reshuffled":
			_display_piles[&"draw"].append_array(_display_piles[&"discard"])
			_display_piles[&"discard"].clear()
			_update_pile_counts()
			text = "Reshuffled %d cards." % int(data["count"])
		&"demand_set", &"demand_updated":
			_enemy_views[int(data["enemy"])].set_demand(data)
			if event.type == &"demand_updated":
				_enemy_views[int(data["enemy"])].set_demand(engine.demand_preview(int(data["enemy"])))
		&"demand_cancelled":
			var cancelled_preview: Dictionary = {"name": _move_name(data), "cancelled": true}
			_enemy_views[int(data["enemy"])].set_demand(cancelled_preview)
			_enemy_views[int(data["enemy"])].pop("Cancelled", UiStyle.TEAL)
			text = "%s: Demand cancelled." % engine.enemies[int(data["enemy"])].display_name
		&"demand_resolved":
			_enemy_views[int(data["enemy"])].pop(_move_name(data), UiStyle.CORAL)
			text = "%s: %s." % [engine.enemies[int(data["enemy"])].display_name, _move_name(data)]
		&"scheme_created":
			text = "Scheme: %s · %d turns." % [str(data["name"]), int(data["turns"])]
			_schemes.text = text
			_pulse(_schemes)
		&"scheme_resolved":
			text = "Scheme resolved: %s." % str(data["name"])
			_hero_view.pop(str(data["name"]), UiStyle.TEAL)
		&"said_sorry":
			text = "%s said Sorry." % engine.heroes[0].display_name
		&"status_triggered":
			text = "%s: %s triggered." % [_name_for(data["who"]), db.statuses[StringName(data["status"])].name]
		&"defeated":
			_view_for(data["who"]).mark_defeated()
			text = "%s: %s." % [_name_for(data["who"]), "out of the Job" if str(data["who"]["side"]) == "hero" else "sorted"]
		&"combat_won":
			text = "Job done!"
		&"combat_lost":
			text = "Job Security ran out."
	if not text.is_empty():
		_log.add_text(text + "\n")


func _snapshot_piles() -> void:
	var hero: HeroState = engine.heroes[0]
	_display_piles = {&"hand": hero.hand.duplicate(), &"draw": hero.draw_pile.duplicate(), &"discard": hero.discard_pile.duplicate(), &"exhaust": hero.exhaust_pile.duplicate(), &"power": hero.powers_played.duplicate(), &"played": []}
	for pile: Array in _display_piles.values():
		for card: CardInstance in pile:
			_cards[card.uid] = card
	_update_pile_counts()


func _move_visual_card(uid: int, destination: StringName) -> void:
	for pile: Array in _display_piles.values():
		for index: int in range(pile.size() - 1, -1, -1):
			var card: CardInstance = pile[index]
			if card.uid == uid:
				pile.remove_at(index)
	if _cards.has(uid) and _display_piles.has(destination):
		_display_piles[destination].append(_cards[uid])
	_update_pile_counts()


func _update_pile_counts() -> void:
	for pile: StringName in _pile_buttons:
		_pile_buttons[pile].text = "%s %d" % [String(pile).capitalize(), _display_piles.get(pile, []).size()]


func _refresh_hand() -> void:
	UiStyle.clear(_hand)
	for card: CardInstance in _display_piles.get(&"hand", []):
		var view: CardView = CardView.new()
		_hand.add_child(view)
		var error: StringName = engine.can_play(0, card, _first_target())
		view.configure(card, error == CombatEngine.OK, _error_text(error))
		view.set_meta("uid", card.uid)
		view.selected.connect(_card_clicked)
		view.set_selected(card.uid == _selected_uid)
	if _hand.get_child_count() == 0:
		_hand.add_child(UiStyle.label("No cards in hand. End your turn when ready.", 21, UiStyle.MUTED))


func _refresh_queries() -> void:
	var hero: HeroState = engine.heroes[0]
	_set_energy(hero.energy)
	_set_sorry(hero.sorry)
	_refresh_demands()
	var schemes: PackedStringArray = []
	for scheme: Scheme in hero.schemes:
		schemes.append("%s · %d turns left" % [scheme.source_name, scheme.turns_left])
	_schemes.text = "Schemes: none" if schemes.is_empty() else "Schemes: " + "; ".join(schemes)
	_schemes.tooltip_text = _schemes.text
	_turn.text = "Turn %d · %s" % [engine.turn_number, "Job complete" if engine.is_over() else "Your move"]


func _refresh_demands() -> void:
	for index: int in engine.enemies.size():
		_enemy_views[index].set_demand(engine.demand_preview(index))


func _refresh_actions() -> void:
	var can_act: bool = not busy and engine.phase == CombatEngine.Phase.HERO_TURN and not engine.heroes[0].ended_turn
	_end_button.disabled = not can_act
	_sorry_button.disabled = not can_act or engine.heroes[0].sorry < db.config_int("sorry_meter_max")
	_sorry_button.tooltip_text = "Choose an enemy Demand to cancel." if not _sorry_button.disabled else "Sorry Meter must be full."
	for button: Button in _pile_buttons.values():
		button.disabled = busy
	_update_targeting()


func _set_energy(amount: int) -> void:
	_energy.text = "Energy  %d / %d" % [amount, db.config_int("energy_per_turn")]


func _set_sorry(amount: int) -> void:
	_sorry.value = amount
	_sorry_text.text = "Sorry Meter  %d / %d" % [amount, db.config_int("sorry_meter_max")]


func _first_target() -> int:
	var living: Array[EnemyState] = engine.living_enemies()
	return living[0].index if not living.is_empty() else -1


func _update_targeting() -> void:
	for index: int in _enemy_views.size():
		_enemy_views[index].set_targetable(not busy and (_selected_uid >= 0 or _sorry_targeting) and engine.enemies[index].is_alive())
	for child: Node in _hand.get_children():
		if child is CardView:
			(child as CardView).set_selected(int(child.get_meta("uid", -1)) == _selected_uid)


func _cancel_targeting() -> void:
	_selected_uid = -1
	_sorry_targeting = false
	_hint.text = "Choose a card. Make some Progress."
	_update_targeting()


func _view_for(reference: Dictionary) -> CombatantView:
	return _hero_view if str(reference["side"]) == "hero" else _enemy_views[int(reference["index"])]


func _maximum_for(reference: Dictionary) -> int:
	return engine.heroes[int(reference["index"])].max_hp if str(reference["side"]) == "hero" else engine.enemies[int(reference["index"])].max_hp


func _name_for(reference: Dictionary) -> String:
	return engine.heroes[int(reference["index"])].display_name if str(reference["side"]) == "hero" else engine.enemies[int(reference["index"])].display_name


func _move_name(data: Dictionary) -> String:
	var enemy: EnemyState = engine.enemies[int(data["enemy"])]
	return enemy.def.moves[StringName(data["move"])].name


func _pulse(control: Control) -> void:
	control.modulate = Color(1.0, 0.72, 0.35)
	create_tween().tween_property(control, "modulate", Color.WHITE, 0.22)


func _error_text(error: StringName) -> String:
	match error:
		CombatEngine.OK: return ""
		CombatEngine.ERR_NO_ENERGY: return "Not enough Energy."
		CombatEngine.ERR_UNPLAYABLE: return "This card cannot be played."
		CombatEngine.ERR_BAD_TARGET: return "Choose a living enemy."
		CombatEngine.ERR_METER_NOT_FULL: return "The Sorry Meter is not full yet."
		CombatEngine.ERR_NO_DEMAND: return "That Demand is already cancelled."
		CombatEngine.ERR_TURN_ENDED: return "Your turn has ended."
		CombatEngine.ERR_WRONG_PHASE: return "Wait for your turn."
		CombatEngine.ERR_NOT_IN_HAND: return "That card is no longer in your hand."
		CombatEngine.ERR_BAD_HERO: return "This hero cannot act."
	return String(error).replace("_", " ").capitalize()


func _toast(error: StringName) -> void:
	last_result = error
	_toast_label.text = "%s  (%s)" % [_error_text(error), error]
	_toast_label.visible = true
	_toast_label.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.7)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.2)


func _make_modal() -> VBoxContainer:
	_modal = Control.new()
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_modal)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.12, 0.11, 0.10, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	return column


func _show_pile(pile: StringName) -> void:
	if busy or is_instance_valid(_modal):
		return
	_cancel_targeting()
	var column: VBoxContainer = _make_modal()
	column.custom_minimum_size = Vector2(1000, 590)
	var header: HBoxContainer = HBoxContainer.new()
	column.add_child(header)
	var title: Label = UiStyle.label("%s pile · %d cards" % [String(pile).capitalize(), _display_piles[pile].size()], 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_button: Button = UiStyle.button("Close · Esc", _close_modal)
	header.add_child(close_button)
	close_button.grab_focus()
	column.add_child(UiStyle.label("Sorted by name", 16, UiStyle.MUTED))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1000, 490)
	column.add_child(scroll)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)
	var cards: Array = _display_piles[pile].duplicate()
	cards.sort_custom(func(a: CardInstance, b: CardInstance) -> bool: return a.def.name.naturalnocasecmp_to(b.def.name) < 0)
	for card: CardInstance in cards:
		var view: CardView = CardView.new()
		grid.add_child(view)
		view.configure(card, true)
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.focus_mode = Control.FOCUS_NONE
	if cards.is_empty():
		grid.add_child(UiStyle.label("This pile is empty.", 24, UiStyle.MUTED))


func _close_modal() -> void:
	if _outcome_shown:
		return
	if is_instance_valid(_modal):
		remove_child(_modal)
		_modal.queue_free()
		_modal = null


func _show_outcome() -> void:
	if _outcome_shown:
		return
	_outcome_shown = true
	var column: VBoxContainer = _make_modal()
	column.custom_minimum_size = Vector2(540, 260)
	var won: bool = engine.phase == CombatEngine.Phase.WON
	column.add_child(UiStyle.label("Job done!" if won else "Sorry, Boss…", 46, UiStyle.TEAL if won else UiStyle.CORAL))
	column.add_child(UiStyle.label("Every problem sorted." if won else "Your Job Security ran out.", 22))
	column.add_child(UiStyle.label("%s · Turn %d · Seed %d" % [engine.heroes[0].display_name, engine.turn_number, run_seed], 17, UiStyle.MUTED))
	var replay: Button = UiStyle.button("Play again", _return_to_menu)
	column.add_child(replay)
	replay.grab_focus()


func _return_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

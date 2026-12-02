class_name JobCombat
extends Control
## Scene orchestration and presentation. Commands change a Job; events animate it.

signal continued
signal refreshed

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
var _run_mode: bool = false
var _snack_slot: int = -1
var _snack_row: HFlowContainer
var _sorry_pulse: Tween
var _layout: MarginContainer


func configure(content: ContentDb, chosen_hero: StringName, chosen_encounter: StringName, seed_value: int) -> void:
	db = content
	hero_id = chosen_hero
	encounter_id = chosen_encounter
	run_seed = seed_value


func configure_engine(content: ContentDb, existing: CombatEngine, seed_value: int) -> void:
	db = content
	engine = existing
	hero_id = existing.heroes[0].def.id
	run_seed = seed_value
	_run_mode = true


func play_card(uid: int, target: int = -1) -> StringName:
	return _command(engine.play_card.bind(0, uid, target))


func end_turn() -> StringName:
	return _command(engine.end_turn.bind(0))


func say_sorry(target: int) -> StringName:
	return _command(engine.say_sorry.bind(0, target))


func use_snack(slot: int, target: int = -1) -> StringName:
	return _command(engine.use_snack.bind(0, slot, target))


func begin_snack(slot: int) -> void:
	_begin_snack(slot)


func continue_run() -> void:
	if _run_mode and not busy and engine.is_over():
		continued.emit()


func _command(action: Callable) -> StringName:
	if busy or is_instance_valid(_modal):
		_toast(CombatEngine.ERR_WRONG_PHASE)
		return last_result
	var error: StringName = action.call()
	_after_command(error)
	return error


func _ready() -> void:
	if db == null:
		db = ContentDb.load_default()
		hero_id = db.heroes.keys()[0]
		encounter_id = db.encounters.keys()[0]
	theme = UiStyle.make_theme()
	if engine == null:
		engine = CombatEngine.new(db, RngService.new(run_seed))
		var loadouts: Array[HeroLoadout] = [HeroLoadout.starter(db, hero_id)]
		engine.start(loadouts, db.encounters[encounter_id].enemies)
	_build_layout()
	_snapshot_piles()
	_refresh_hand()
	_refresh_queries()
	_play_events(engine.take_events())


func _get_minimum_size() -> Vector2:
	if _run_mode and is_instance_valid(_layout):
		return _layout.get_combined_minimum_size()
	return Vector2.ZERO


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
	_layout = margin
	_layout.minimum_size_changed.connect(update_minimum_size)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12 if _run_mode else 16)
	add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8 if _run_mode else 10)
	margin.add_child(column)
	var header: HBoxContainer = HBoxContainer.new()
	column.add_child(header)
	header.add_child(UiStyle.label("Sorry Boss", 32))
	_turn = UiStyle.label("", 22, UiStyle.TEAL)
	_turn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(_turn)
	var job_name: String = "Run Job" if _run_mode else UiStyle.tier_name(db.encounters[encounter_id].tier)
	var seed_label: Label = UiStyle.label("Seed %d  ·  %s" % [run_seed, job_name], 16)
	header.add_child(seed_label)
	if not _run_mode:
		header.add_child(UiStyle.button("Menu", _return_to_menu))
	header.visible = not _run_mode
	var field: HBoxContainer = HBoxContainer.new()
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.add_theme_constant_override("separation", 16)
	column.add_child(field)
	_hero_view = CombatantView.new()
	_hero_view.custom_minimum_size.x = 260
	field.add_child(_hero_view)
	_hero_view.configure(engine.heroes[0], db, "res://assets/art/heroes/%s.png" % hero_id)
	if _run_mode:
		_hero_view.set_compact()
	var middle: VBoxContainer = VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	field.add_child(middle)
	middle.visible = not _run_mode
	var job_tag: Label = UiStyle.label("ON THE CLOCK", 18, UiStyle.TEAL)
	job_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(job_tag)
	var versus: Label = UiStyle.label("VS", 38)
	versus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(versus)
	var enemies_row: HBoxContainer = HBoxContainer.new()
	enemies_row.add_theme_constant_override("separation", 12)
	enemies_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_child(enemies_row)
	for enemy: EnemyState in engine.enemies:
		var view: CombatantView = CombatantView.new()
		view.custom_minimum_size.x = 242
		enemies_row.add_child(view)
		view.configure(enemy, db, "res://assets/art/enemies/%s.png" % enemy.def.id, enemy.def.id in [&"rival_clerk", &"the_inspector"])
		if _run_mode:
			view.set_compact()
		view.targeted.connect(_enemy_clicked)
		_enemy_views.append(view)
	var dashboard: PanelContainer = PanelContainer.new()
	column.add_child(dashboard)
	var dashboard_row: HBoxContainer = HBoxContainer.new()
	dashboard_row.add_theme_constant_override("separation", 20)
	dashboard.add_child(dashboard_row)
	if _run_mode:
		header.remove_child(_turn)
		dashboard_row.add_child(_turn)
		_turn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_turn.add_theme_font_size_override("font_size", 18)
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
	_snack_row = HFlowContainer.new()
	_snack_row.add_theme_constant_override("h_separation", 10)
	column.add_child(_snack_row)
	_snack_row.visible = not _run_mode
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
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
		_snack_slot = -1
		_hint.text = "%s → choose an enemy. Right-click / Esc cancels." % card.def.name
		_update_targeting()
	else:
		play_card(uid)


func _enemy_clicked(index: int) -> void:
	if busy or is_instance_valid(_modal):
		return
	if _sorry_targeting:
		say_sorry(index)
	elif _snack_slot >= 0:
		use_snack(_snack_slot, index)
	elif _selected_uid >= 0:
		play_card(_selected_uid, index)


func _begin_sorry() -> void:
	if busy:
		return
	_selected_uid = -1
	_snack_slot = -1
	_sorry_targeting = true
	_hint.text = "Say Sorry → choose a Demand to cancel. Right-click / Esc cancels."
	_update_targeting()


func _end_turn() -> void:
	if not busy:
		end_turn()


func _begin_snack(slot: int) -> void:
	if busy or is_instance_valid(_modal):
		return
	var snacks: Array[StringName] = engine.heroes[0].snacks
	if slot < 0 or slot >= snacks.size():
		return
	var snack: SnackDef = db.snacks[snacks[slot]]
	if snack.needs_target:
		_selected_uid = -1
		_sorry_targeting = false
		_snack_slot = slot
		_hint.text = "%s → choose an enemy. Right-click / Esc cancels." % snack.name
		_update_targeting()
	else:
		use_snack(slot)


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
	# Dispatch ordered event snapshots synchronously. Cosmetic tweens never lock input.
	for event: CombatEvent in events:
		_animate_event(event)
	_refresh_queries()
	_snapshot_piles()
	_refresh_hand()
	busy = false
	_refresh_actions()
	refreshed.emit()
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
			var lost: int = int(data["lost"])
			var blocked: int = int(data["blocked"])
			if lost > 0:
				var pressure: bool = str(data["target"]["side"]) == "hero"
				view.pop("-%d %s" % [lost, "Pressure" if pressure else "Progress"], Color("d77828") if pressure else Color("cf4242"))
			if blocked > 0:
				view.pop("%d blocked" % blocked, Color("777f88"))
			view.hit_feedback(lost > 0)
			text = "%s: %d hit, %d blocked." % [_name_for(data["target"]), int(data["amount"]), int(data["blocked"])]
		&"cool_head_changed":
			_view_for(data["who"]).set_cool_head(int(data["cool_head"]))
			var gained: int = int(data.get("gained", 0))
			if gained != 0 and str(data.get("reason", "")) != "reset":
				_view_for(data["who"]).pop("%+d Cool Head" % gained, Color("347ca6"))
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
			_fly_played_card(int(data["uid"]))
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
			_enemy_views[int(data["enemy"])].demand_feedback()
			text = "%s: %s." % [engine.enemies[int(data["enemy"])].display_name, _move_name(data)]
		&"scheme_created":
			text = "Scheme: %s · %d turns." % [str(data["name"]), int(data["turns"])]
			_schemes.text = text
			_pulse(_schemes)
			_hero_view.pop("Scheme: " + str(data["name"]), UiStyle.TEAL)
		&"scheme_resolved":
			text = "Scheme resolved: %s." % str(data["name"])
			_hero_view.pop(str(data["name"]), UiStyle.TEAL)
		&"said_sorry":
			text = "%s said Sorry." % engine.heroes[0].display_name
		&"snack_used":
			var snack: SnackDef = db.snacks[StringName(data["snack"])]
			text = "Used %s. %s" % [snack.name, snack.text]
			_refresh_snacks()
		&"status_triggered":
			var triggered: StatusDef = db.statuses[StringName(data["status"])]
			_view_for(data["who"]).pop(triggered.name + "!", UiStyle.GOLD)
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


func _fly_played_card(uid: int) -> void:
	for child: Node in _hand.get_children():
		if not child is CardView or int(child.get_meta("uid", -1)) != uid:
			continue
		var card: CardView = child as CardView
		var origin: Vector2 = card.global_position
		var card_size: Vector2 = card.size
		# Reparent the actual card before hand refresh frees its siblings.
		card.reparent(self)
		card.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		card.global_position = origin
		card.size = card_size
		card.pivot_offset = card_size * 0.5
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.disabled = true
		card.z_index = 30
		var flight: Tween = card.create_tween().set_parallel(true)
		flight.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		flight.tween_property(card, "position", card.position + Vector2(30, -100), 0.28)
		flight.tween_property(card, "rotation", 0.12, 0.28)
		flight.tween_property(card, "scale", Vector2.ONE * 0.92, 0.28)
		flight.tween_property(card, "modulate:a", 0.0, 0.18).set_delay(0.10)
		flight.chain().tween_callback(card.queue_free)
		return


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
	_refresh_snacks()
	_update_targeting()


func _refresh_snacks() -> void:
	UiStyle.clear(_snack_row)
	_snack_row.add_child(UiStyle.label("SNACKS", 15, UiStyle.TEAL))
	var hero: HeroState = engine.heroes[0]
	var capacity: int = int(db.run_config.get("snack_slots", 0))
	var can_act: bool = not busy and engine.phase == CombatEngine.Phase.HERO_TURN and not hero.ended_turn
	for slot: int in maxi(capacity, hero.snacks.size()):
		if slot >= hero.snacks.size():
			var empty: Button = Button.new()
			empty.text = "Slot %d · Empty" % (slot + 1)
			empty.disabled = true
			_snack_row.add_child(empty)
			continue
		var snack: SnackDef = db.snacks[hero.snacks[slot]]
		var button: Button = UiStyle.button("%s · Use" % snack.name, _begin_snack.bind(slot))
		button.tooltip_text = "%s\n%s" % [snack.name, snack.text]
		button.disabled = not can_act
		_snack_row.add_child(button)


func _set_energy(amount: int) -> void:
	_energy.text = "Energy  %d / %d" % [amount, db.config_int("energy_per_turn")]


func _set_sorry(amount: int) -> void:
	_sorry.value = amount
	var full: bool = amount >= db.config_int("sorry_meter_max")
	if full and (_sorry_pulse == null or not _sorry_pulse.is_valid()):
		_sorry_pulse = create_tween().set_loops()
		_sorry_pulse.tween_property(_sorry, "modulate", Color(1.0, 0.83, 0.52), 0.35).set_trans(Tween.TRANS_SINE)
		_sorry_pulse.tween_property(_sorry, "modulate", Color.WHITE, 0.35).set_trans(Tween.TRANS_SINE)
	elif not full:
		if _sorry_pulse != null and _sorry_pulse.is_valid():
			_sorry_pulse.kill()
		_sorry.modulate = Color.WHITE
	_sorry_text.text = "Sorry Meter  %d / %d" % [amount, db.config_int("sorry_meter_max")]


func _first_target() -> int:
	var living: Array[EnemyState] = engine.living_enemies()
	return living[0].index if not living.is_empty() else -1


func _update_targeting() -> void:
	for index: int in _enemy_views.size():
		_enemy_views[index].set_targetable(not busy and (_selected_uid >= 0 or _sorry_targeting or _snack_slot >= 0) and engine.enemies[index].is_alive())
	for child: Node in _hand.get_children():
		if child is CardView:
			(child as CardView).set_selected(int(child.get_meta("uid", -1)) == _selected_uid)


func _cancel_targeting() -> void:
	_selected_uid = -1
	_sorry_targeting = false
	_snack_slot = -1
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
		CombatEngine.ERR_NO_SNACK: return "That Snack slot is empty."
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
	var replay: Button = UiStyle.button("Continue" if _run_mode else "Play again", continue_run if _run_mode else _return_to_menu)
	column.add_child(replay)
	replay.grab_focus()


func _return_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

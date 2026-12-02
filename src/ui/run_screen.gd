class_name RunScreen
extends Control
## Run commands have one boundary: accepted command -> ordered events -> save -> screen.

const COMMANDS: Array[StringName] = [
	&"choose_node", &"finish_combat", &"claim_pay", &"claim_snack", &"claim_perk",
	&"pick_card", &"skip_card", &"leave_rewards", &"rest", &"upgrade_card",
	&"buy_card", &"buy_perk", &"buy_snack", &"remove_card", &"leave_shop", &"choose_option",
]
var db: ContentDb
var run: RunEngine
var combat_screen: JobCombat
var save_path: String = RunSave.DEFAULT_PATH
var last_result: StringName = RunEngine.OK
var _hud: RunHud
var _body: VBoxContainer
var _journal: RichTextLabel
var _notice: Label
var _notice_tween: Tween
var _menu_button: Button
var _backdrop: TextureRect
var _lines: PackedStringArray = []


func configure(content: ContentDb, active_run: RunEngine) -> void:
	db = content
	run = active_run
	if is_node_ready():
		_hud.configure(db, run)
		_drain_events()
		_render()


func start_new_run(content: ContentDb, seed_value: int, hero_id: StringName) -> void:
	configure(content, RunEngine.new(content, seed_value, [hero_id]))
	_save()


func _ready() -> void:
	theme = UiStyle.make_theme()
	if run == null:
		db = ContentDb.load_default()
		run = RunEngine.new(db, int(Time.get_unix_time_from_system()), [StringName(db.heroes.keys()[0])])
		_save()
	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = UiStyle.CREAM
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	_backdrop = TextureRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.modulate = Color(1, 1, 1, 0.20)
	add_child(_backdrop)
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	margin.add_child(page)
	var title_row: HBoxContainer = HBoxContainer.new()
	page.add_child(title_row)
	var title: Label = UiStyle.label("Sorry Boss · On the ladder", 29)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	title_row.add_child(UiStyle.label("Seed %d" % run.seed_value, 16, UiStyle.MUTED))
	_menu_button = UiStyle.button("Save & Menu", return_to_menu)
	_menu_button.tooltip_text = "Your run is saved after each room choice. Continuing a Job restarts that Job."
	title_row.add_child(_menu_button)
	_hud = RunHud.new()
	page.add_child(_hud)
	_hud.snack_selected.connect(_begin_snack)
	_hud.configure(db, run)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)
	_journal = RichTextLabel.new()
	_journal.custom_minimum_size.y = 36
	_journal.scroll_following = true
	_journal.add_theme_font_size_override("normal_font_size", 14)
	page.add_child(_journal)
	_notice = UiStyle.label("", 18, UiStyle.PAPER)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.INK, UiStyle.CORAL))
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_notice.position = Vector2(-340, 56)
	_notice.size = Vector2(680, 64)
	_notice.visible = false
	add_child(_notice)
	_drain_events()
	_render()


func command(command_name: StringName, arguments: Array = []) -> StringName:
	if not COMMANDS.has(command_name):
		last_result = RunEngine.ERR_REQUIREMENT
		show_toast("That run action is unavailable.")
		return last_result
	last_result = StringName(run.callv(command_name, arguments))
	if last_result != RunEngine.OK:
		show_toast(error_text(last_result))
		return last_result
	_drain_events()
	_save()
	if is_node_ready():
		_render()
	return last_result


func _save() -> void:
	var result: Error = RunSave.save_run(run, save_path)
	if result != OK:
		var message: String = "Could not save this run: " + error_string(result)
		_lines.append(message)
		show_toast(message)
	if run.is_over():
		RunSave.delete_save(save_path)


func _drain_events() -> void:
	for event: RunEvent in run.take_events():
		var line: String = _event_text(event)
		_lines.append(line)
	if is_instance_valid(_journal):
		_journal.text = "\n".join(_lines)
		_journal.scroll_to_line(maxi(_journal.get_line_count() - 1, 0))


func _event_text(event: RunEvent) -> String:
	var data: Dictionary = event.data
	var hero_name: String = "Employee"
	if data.has("hero") and int(data["hero"]) >= 0 and int(data["hero"]) < run.heroes.size():
		hero_name = db.heroes[run.heroes[int(data["hero"])].hero_id].name
	match event.type:
		&"run_started": return "Clocked in · Act %s · Seed %s" % [data.get("act", ""), data.get("seed", "")]
		&"node_entered": return "Floor %s · %s" % [data.get("floor", ""), RunMap.room_name(StringName(data.get("type", "")))]
		&"pay_changed": return "Pay %s · now %s" % ["%+d" % int(data.get("delta", 0)), data.get("pay", "")]
		&"job_security_changed": return "%s · Job Security %s / %s" % [hero_name, data.get("job_security", ""), data.get("max_job_security", "")]
		&"hero_out": return hero_name + " is out of the run."
		&"snacks_changed": return hero_name + " · Snack slots updated."
		&"combat_started": return UiStyle.tier_name(StringName(data.get("tier", ""))) + " started."
		&"combat_finished": return "Job complete." if bool(data.get("won", false)) else "The Job was lost."
		&"reward_claimed": return String(data.get("kind", "Reward")).capitalize() + " collected."
		&"card_skipped": return hero_name + " skipped the card offer."
		&"rested": return "%s rested · heal up to %s Job Security." % [hero_name, data.get("amount", "")]
		&"item_bought": return "%s bought · %s Pay." % [String(data.get("kind", "Item")).capitalize(), data.get("price", "")]
		&"rewards_rolled": return "Rewards ready to collect."
		&"shop_rolled": return "The Supply Room is open."
		&"rewards_left", &"shop_left": return "Back to the office route."
		&"event_started": return db.events[StringName(data["event"])].name
		&"option_chosen":
			var story: EventDef = db.events[StringName(data["event"])]
			return story.options[int(data["option"])].text
		&"event_skipped": return "The office is quiet. Back to the route."
		&"phase_changed": return String(data.get("name", "")).replace("_", " ").capitalize()
		&"run_won": return "Act complete. A good day's work!"
		&"run_lost": return "Job Security ran out. The run has ended."
		&"card_added", &"card_upgraded", &"card_removed":
			var entry: StringName = StringName(data.get("card", ""))
			var definition: CardDef = db.card_def(entry) if entry != &"" else null
			return "%s · %s" % [String(event.type).replace("_", " ").capitalize(), definition.name if definition != null else String(entry)]
		&"perk_gained":
			var perk: PerkDef = db.perks.get(StringName(data.get("perk", "")))
			return "Perk · " + (perk.name if perk != null else "Received")
		&"snack_gained":
			var snack: SnackDef = db.snacks.get(StringName(data.get("snack", "")))
			return "Snack · " + (snack.name if snack != null else "Received")
	return String(event.type).replace("_", " ").capitalize()


func _render() -> void:
	UiStyle.clear(_body)
	combat_screen = null
	_menu_button.visible = not run.is_over()
	_hud.refresh()
	_backdrop.texture = load(RunRooms.background_path(run.phase)) as Texture2D
	_backdrop.visible = run.phase != RunEngine.Phase.COMBAT
	match run.phase:
		RunEngine.Phase.MAP:
			_build_map()
		RunEngine.Phase.COMBAT:
			combat_screen = (load("res://scenes/combat.tscn") as PackedScene).instantiate() as JobCombat
			combat_screen.configure_engine(db, run.combat, run.seed_value)
			combat_screen.encounter_id = run.current_encounter
			combat_screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
			combat_screen.continued.connect(_combat_continued)
			combat_screen.refreshed.connect(_hud.refresh)
			_body.add_child(combat_screen)
		RunEngine.Phase.WON, RunEngine.Phase.LOST:
			RunSave.delete_save(save_path)
			_build_outcome()
		_:
			var rooms: RunRooms = RunRooms.new()
			_body.add_child(rooms)
			rooms.configure(db, run, command)


func _build_map() -> void:
	_body.add_child(UiStyle.label("The office route", 32, UiStyle.TEAL))
	_body.add_child(UiStyle.label("Climb from the bottom. Choose a teal room to clock in.", 18))
	var legend: HFlowContainer = HFlowContainer.new()
	_body.add_child(legend)
	for kind: StringName in MapNode.TYPES:
		var panel: PanelContainer = PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PAPER, Color("c9bda8")))
		legend.add_child(panel)
		var row: HBoxContainer = HBoxContainer.new()
		panel.add_child(row)
		var icon: TextureRect = TextureRect.new()
		icon.texture = RunMap.room_icon(kind)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(28, 28)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		row.add_child(UiStyle.label(RunMap.room_name(kind), 15, UiStyle.TEAL))
	var map_scroll: ScrollContainer = ScrollContainer.new()
	map_scroll.custom_minimum_size.y = 420
	map_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(map_scroll)
	var map_view: RunMap = RunMap.new()
	map_view.configure(run, command)
	map_scroll.add_child(map_view)
	_scroll_map.call_deferred(map_scroll, map_view)


func _scroll_map(scroll: ScrollContainer, map_view: RunMap) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(scroll) or not is_instance_valid(map_view):
		return
	var available: Array[MapNode] = run.available_nodes()
	if not available.is_empty():
		var center: Vector2 = map_view.center_for_node(available[0].id)
		scroll.scroll_vertical = int(center.y + RunMap.ROOM_SIZE.y / 2 + 24 - scroll.size.y)


func _build_outcome() -> void:
	var won: bool = run.phase == RunEngine.Phase.WON
	var art: TextureRect = TextureRect.new()
	art.texture = load(RunRooms.background_path(run.phase)) as Texture2D
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size.y = 260
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(art)
	_body.add_child(UiStyle.label("Act complete!" if won else "Sorry, Boss…", 48, UiStyle.TEAL if won else UiStyle.CORAL))
	var floor_number: int = 0
	if run.act_map.node(run.current_node) != null:
		floor_number = run.act_map.node(run.current_node).floor_number
	_body.add_child(UiStyle.label("Floor reached: %d · Pay: %d · Seed: %d" % [floor_number, run.pay, run.seed_value], 24))
	for hero: RunHero in run.heroes:
		_body.add_child(UiStyle.label("%s · %d cards" % [db.heroes[hero.hero_id].name, hero.deck.size()], 22))
	var perk_names: PackedStringArray = []
	for perk_id: StringName in run.perks:
		perk_names.append(db.perks[perk_id].name)
	var perks_label: Label = UiStyle.label("Perks: " + (", ".join(perk_names) if not perk_names.is_empty() else "None"), 20)
	perks_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(perks_label)
	_body.add_child(UiStyle.button("Back to Menu", return_to_menu))


func _combat_continued() -> void:
	command(&"finish_combat")


func _begin_snack(slot: int) -> void:
	if is_instance_valid(combat_screen):
		combat_screen.begin_snack(slot)


func return_to_menu() -> void:
	# A fight's entry snapshot is already saved. Never serialize a fight turn.
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func show_toast(message: String) -> void:
	if not is_instance_valid(_notice):
		return
	_notice.text = message
	_notice.visible = true
	_notice.modulate.a = 1.0
	if _notice_tween != null and _notice_tween.is_valid():
		_notice_tween.kill()
	_notice_tween = create_tween()
	_notice_tween.tween_interval(3.0)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.2)


static func error_text(error: StringName) -> String:
	match error:
		RunEngine.ERR_NO_SLOT: return "No free Snack slot. Use a Snack in a Job first."
		RunEngine.ERR_NOT_ENOUGH_PAY: return "The team does not have enough Pay."
		RunEngine.ERR_ALREADY_DONE: return "That choice has already been made."
		RunEngine.ERR_BAD_NODE: return "Choose one of the available rooms."
		RunEngine.ERR_COMBAT_NOT_OVER: return "Finish the Job before continuing."
		RunEngine.ERR_REQUIREMENT: return "This choice's requirements are not met."
	return String(error).replace("_", " ").capitalize() + "."

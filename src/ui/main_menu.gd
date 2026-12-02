extends Control
## Run and Practice setup. All character and encounter information comes from ContentDb.

var db: ContentDb
var selected_hero: StringName = &""
var selected_encounter: StringName = &""
var _hero_buttons: Dictionary[StringName, Button] = {}
var _encounter_buttons: Dictionary[StringName, Button] = {}
var _seed_field: LineEdit
var _error_label: Label
var _start_button: Button
var _new_run_button: Button
var _continue_button: Button


func _ready() -> void:
	theme = UiStyle.make_theme()
	db = ContentDb.load_default()
	_build()
	var errors: PackedStringArray = db.validate()
	if not errors.is_empty():
		_error_label.text = "Content could not be loaded. " + errors[0]
		_start_button.disabled = true
		_new_run_button.disabled = true
		_continue_button.disabled = true
		return
	if not db.heroes.is_empty():
		_select_hero(db.heroes.keys()[0])
	if not db.encounters.is_empty():
		_select_encounter(db.encounters.keys()[0])


func _build() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = UiStyle.CREAM
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var scenery: TextureRect = TextureRect.new()
	scenery.texture = load("res://assets/art/ui/main_menu.png") as Texture2D
	scenery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scenery.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scenery.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scenery.modulate = Color(1, 1, 1, 0.16)
	scenery.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scenery)
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 18)
	margin.add_child(page)
	var masthead: HBoxContainer = HBoxContainer.new()
	page.add_child(masthead)
	var title: Label = UiStyle.label("Sorry Boss", 56)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	masthead.add_child(title)
	_continue_button = UiStyle.button("Continue Run", _continue_run)
	_continue_button.disabled = not RunSave.has_save()
	_continue_button.visible = RunSave.has_save()
	_continue_button.tooltip_text = "Resume your saved room. A Job restarts from its beginning." if not _continue_button.disabled else "Start a New Run to create a save."
	masthead.add_child(_continue_button)
	var stamp: Label = UiStyle.label("TOWN OFFICE\nACT ONE", 20, UiStyle.TEAL)
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stamp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	masthead.add_child(stamp)
	var ensemble: TextureRect = TextureRect.new()
	ensemble.texture = scenery.texture
	ensemble.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ensemble.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ensemble.custom_minimum_size = Vector2(320, 180)
	ensemble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	masthead.add_child(ensemble)
	page.add_child(UiStyle.label("Clock in. Make Progress. Try to keep your Job Security.", 21, UiStyle.MUTED))
	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	page.add_child(body)
	var hero_column: VBoxContainer = VBoxContainer.new()
	hero_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_column.size_flags_stretch_ratio = 2.0
	hero_column.add_theme_constant_override("separation", 12)
	body.add_child(hero_column)
	hero_column.add_child(UiStyle.label("01   CHOOSE YOUR EMPLOYEE", 22, UiStyle.TEAL))
	var hero_grid: GridContainer = GridContainer.new()
	hero_grid.columns = 2
	hero_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero_grid.add_theme_constant_override("h_separation", 14)
	hero_grid.add_theme_constant_override("v_separation", 14)
	hero_column.add_child(hero_grid)
	for hero: HeroDef in db.heroes.values():
		_add_hero(hero_grid, hero)
	var jobs_panel: PanelContainer = PanelContainer.new()
	jobs_panel.custom_minimum_size.x = 420
	jobs_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(jobs_panel)
	var jobs_column: VBoxContainer = VBoxContainer.new()
	jobs_column.add_theme_constant_override("separation", 12)
	jobs_panel.add_child(jobs_column)
	jobs_column.add_child(UiStyle.label("PRACTICE FIGHT", 22, UiStyle.TEAL))
	jobs_column.add_child(UiStyle.label("Optional: pick a Job to practise. New Run starts on the map.", 16, UiStyle.MUTED))
	var jobs_scroll: ScrollContainer = ScrollContainer.new()
	jobs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	jobs_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	jobs_column.add_child(jobs_scroll)
	var jobs: VBoxContainer = VBoxContainer.new()
	jobs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jobs.add_theme_constant_override("separation", 8)
	jobs_scroll.add_child(jobs)
	for encounter: EncounterDef in db.encounters.values():
		var names: PackedStringArray = []
		for enemy_id: StringName in encounter.enemies:
			var enemy: EnemyDef = db.enemies.get(enemy_id)
			if enemy != null:
				names.append(enemy.name)
		var job_button: Button = UiStyle.button("%s\n%s" % [UiStyle.tier_name(encounter.tier), ", ".join(names)], _select_encounter.bind(encounter.id))
		job_button.toggle_mode = true
		job_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		job_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		job_button.custom_minimum_size = Vector2(0, 62)
		job_button.add_theme_font_size_override("font_size", 17)
		jobs.add_child(job_button)
		_encounter_buttons[encounter.id] = job_button
	var footer: PanelContainer = PanelContainer.new()
	footer.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PAPER, UiStyle.TEAL))
	page.add_child(footer)
	var footer_row: HBoxContainer = HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 16)
	footer.add_child(footer_row)
	footer_row.add_child(UiStyle.label("RUN SEED", 19, UiStyle.TEAL))
	_seed_field = LineEdit.new()
	_seed_field.custom_minimum_size.x = 180
	_seed_field.text = str(int(Time.get_unix_time_from_system()))
	_seed_field.placeholder_text = "Whole-number seed"
	_seed_field.tooltip_text = "Use the same hero, Job and seed to replay the same starting setup."
	_seed_field.text_submitted.connect(_seed_submitted)
	footer_row.add_child(_seed_field)
	_error_label = UiStyle.label("Mouse to play. Esc or right-click cancels targeting.", 16, UiStyle.MUTED)
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.add_child(_error_label)
	_start_button = UiStyle.button("Practice Fight", _start_job)
	_start_button.custom_minimum_size = Vector2(155, 54)
	footer_row.add_child(_start_button)
	_new_run_button = UiStyle.button("New Run  >", _start_run)
	_new_run_button.custom_minimum_size = Vector2(175, 54)
	_new_run_button.add_theme_font_size_override("font_size", 24)
	_new_run_button.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.GOLD))
	footer_row.add_child(_new_run_button)


func _add_hero(grid: GridContainer, hero: HeroDef) -> void:
	var button: Button = UiStyle.button("", _select_hero.bind(hero.id))
	button.toggle_mode = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(300, 230)
	grid.add_child(button)
	_hero_buttons[hero.id] = button
	var inset: MarginContainer = MarginContainer.new()
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 14)
	button.add_child(inset)
	var content: VBoxContainer = VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 6)
	inset.add_child(content)
	content.add_child(UiStyle.label(hero.name, 25))
	var middle: HBoxContainer = HBoxContainer.new()
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 12)
	content.add_child(middle)
	var portrait: TextureRect = TextureRect.new()
	portrait.texture = load("res://assets/art/heroes/%s.png" % hero.id) as Texture2D
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(125, 130)
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(portrait)
	var details: VBoxContainer = VBoxContainer.new()
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	details.add_theme_constant_override("separation", 10)
	middle.add_child(details)
	var security: Label = UiStyle.label("%d\nJob Security" % hero.job_security, 21, UiStyle.TEAL)
	details.add_child(security)
	var trait_def: StatusDef = db.statuses.get(hero.hero_trait)
	if trait_def != null:
		var trait_name: Label = UiStyle.label(trait_def.name, 19)
		trait_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_child(trait_name)
		var trait_text: Label = UiStyle.label(trait_def.text, 17, UiStyle.MUTED)
		trait_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_child(trait_text)
		button.tooltip_text = trait_def.name + ": " + trait_def.text


func _select_hero(hero_id: StringName) -> void:
	selected_hero = hero_id
	for key: StringName in _hero_buttons:
		_hero_buttons[key].set_pressed_no_signal(key == hero_id)


func _select_encounter(encounter_id: StringName) -> void:
	selected_encounter = encounter_id
	for key: StringName in _encounter_buttons:
		_encounter_buttons[key].set_pressed_no_signal(key == encounter_id)


func _seed_submitted(_text: String) -> void:
	_start_run()


func _start_run() -> void:
	if _new_run_button.disabled:
		return
	var seed_text: String = _seed_field.text.strip_edges()
	if not seed_text.is_valid_int():
		_error_label.text = "Please enter a whole-number seed."
		_seed_field.grab_focus()
		return
	if not db.heroes.has(selected_hero):
		_error_label.text = "Choose an employee first."
		return
	var screen: RunScreen = (load("res://scenes/run.tscn") as PackedScene).instantiate() as RunScreen
	screen.start_new_run(db, seed_text.to_int(), selected_hero)
	_open_run(screen)


func _continue_run() -> void:
	var saved_run: RunEngine = RunSave.load_run(db)
	if saved_run == null:
		RunSave.delete_save()
		_continue_button.disabled = true
		_continue_button.visible = false
		_error_label.text = "That save could not be loaded and was removed. Start a New Run."
		var toast: Label = UiStyle.label(_error_label.text, 20, UiStyle.PAPER)
		toast.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.INK, UiStyle.CORAL))
		toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		toast.position = Vector2(28, 108)
		toast.size = Vector2(800, 56)
		add_child(toast)
		var fade: Tween = create_tween()
		fade.tween_interval(4.0)
		fade.tween_callback(toast.queue_free)
		return
	var screen: RunScreen = (load("res://scenes/run.tscn") as PackedScene).instantiate() as RunScreen
	screen.configure(db, saved_run)
	_open_run(screen)


func _open_run(screen: RunScreen) -> void:
	get_tree().root.add_child(screen)
	get_tree().current_scene = screen
	queue_free()


func _start_job() -> void:
	if _start_button.disabled:
		return
	var seed_text: String = _seed_field.text.strip_edges()
	if not seed_text.is_valid_int():
		_error_label.text = "Please enter a whole-number seed."
		_seed_field.grab_focus()
		return
	if not db.heroes.has(selected_hero) or not db.encounters.has(selected_encounter):
		_error_label.text = "Choose an employee and a Job first."
		return
	var packed: PackedScene = load("res://scenes/combat.tscn") as PackedScene
	if packed == null:
		_error_label.text = "The combat scene could not be loaded."
		return
	var combat: Control = packed.instantiate() as Control
	combat.call("configure", db, selected_hero, selected_encounter, seed_text.to_int())
	get_tree().root.add_child(combat)
	get_tree().current_scene = combat
	queue_free()

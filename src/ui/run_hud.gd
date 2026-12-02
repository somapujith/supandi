class_name RunHud
extends VBoxContainer
## Inventory queries only. Combat values come from the active Job after its events finish.

signal snack_selected(slot: int)

var db: ContentDb
var run: RunEngine
var _deck_popup: PopupPanel
var _pay_label: Label
var _pay_tween: Tween
var _displayed_pay: float = -1.0


func configure(content: ContentDb, active_run: RunEngine) -> void:
	if run != active_run:
		_displayed_pay = -1.0
	db = content
	run = active_run
	refresh()


func refresh() -> void:
	if _pay_tween != null and _pay_tween.is_valid():
		_pay_tween.kill()
	UiStyle.clear(self)
	add_theme_constant_override("separation", 8)
	var floor_number: int = 0
	if run.act_map.node(run.current_node) != null:
		floor_number = run.act_map.node(run.current_node).floor_number
	var team: HFlowContainer = HFlowContainer.new()
	team.add_theme_constant_override("h_separation", 10)
	team.add_theme_constant_override("v_separation", 8)
	team.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(team)
	for hero_index: int in run.heroes.size():
		var hero: RunHero = run.heroes[hero_index]
		var security: int = hero.job_security
		var maximum: int = hero.max_job_security
		var snacks: Array[StringName] = hero.snacks
		if run.combat != null and run.combat_heroes.has(hero_index):
			var state: HeroState = run.combat.heroes[run.combat_heroes.find(hero_index)]
			security = state.hp
			maximum = state.max_hp
			snacks = state.snacks
		var panel: PanelContainer = PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PAPER, UiStyle.TEAL))
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		team.add_child(panel)
		var employee: VBoxContainer = VBoxContainer.new()
		employee.add_theme_constant_override("separation", 8)
		panel.add_child(employee)
		var row: HFlowContainer = HFlowContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.add_theme_constant_override("h_separation", 12)
		employee.add_child(row)
		var portrait: TextureRect = TextureRect.new()
		portrait.texture = load("res://assets/art/heroes/%s.png" % hero.hero_id) as Texture2D
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.custom_minimum_size = Vector2(44, 54)
		row.add_child(portrait)
		var details: VBoxContainer = VBoxContainer.new()
		details.custom_minimum_size.x = 200
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		details.add_child(UiStyle.label(db.heroes[hero.hero_id].name, 19))
		details.add_child(UiStyle.label("Job Security  %d / %d" % [security, maximum], 14, UiStyle.TEAL if security > 0 else UiStyle.CORAL))
		var security_bar: ProgressBar = ProgressBar.new()
		security_bar.custom_minimum_size = Vector2(180, 10)
		security_bar.max_value = maximum
		security_bar.value = security
		security_bar.show_percentage = false
		security_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		security_bar.add_theme_stylebox_override("background", UiStyle.box(UiStyle.CREAM, UiStyle.INK, 5))
		security_bar.add_theme_stylebox_override("fill", UiStyle.box(UiStyle.TEAL if security > 0 else UiStyle.CORAL, UiStyle.TEAL if security > 0 else UiStyle.CORAL, 5))
		details.add_child(security_bar)
		row.add_child(UiStyle.button("Deck · %d" % hero.deck.size(), show_deck.bind(hero_index)))
		var slots: VBoxContainer = VBoxContainer.new()
		employee.add_child(slots)
		slots.add_child(UiStyle.label("SNACKS", 12, UiStyle.MUTED))
		var chips: HFlowContainer = HFlowContainer.new()
		chips.add_theme_constant_override("h_separation", 6)
		chips.add_theme_constant_override("v_separation", 6)
		slots.add_child(chips)
		for slot: int in int(db.run_config.get("snack_slots", 0)):
			var snack_id: StringName = snacks[slot] if slot < snacks.size() else &""
			var snack: SnackDef = db.snacks.get(snack_id)
			var chip: Button = Button.new()
			chip.text = "%d · %s" % [slot + 1, snack.name if snack != null else "Empty"]
			chip.tooltip_text = "%s\n%s" % [snack.name, snack.text] if snack != null else "Free Snack slot"
			_style_chip(chip, &"snack", snack_id)
			if snack == null:
				chip.add_theme_color_override("font_color", UiStyle.MUTED)
			chip.mouse_default_cursor_shape = Control.CURSOR_HELP
			if run.phase == RunEngine.Phase.COMBAT and not run.combat_heroes.is_empty() and hero_index == run.combat_heroes[0] and snack != null:
				chip.text += " · Use"
				chip.pressed.connect(_select_snack.bind(slot))
				chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			chips.add_child(chip)
	var progress_panel: PanelContainer = PanelContainer.new()
	progress_panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.GOLD, UiStyle.INK))
	team.add_child(progress_panel)
	var progress: VBoxContainer = VBoxContainer.new()
	progress_panel.add_child(progress)
	progress.add_child(UiStyle.label("ACT %d / FLOOR %d" % [run.act, floor_number], 17, UiStyle.TEAL))
	_pay_label = UiStyle.label("", 25)
	_pay_label.custom_minimum_size.x = 160
	progress.add_child(_pay_label)
	if _displayed_pay < 0.0:
		_displayed_pay = float(run.pay)
	_update_pay(_displayed_pay)
	if not is_equal_approx(_displayed_pay, float(run.pay)):
		_pay_tween = create_tween()
		_pay_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_pay_tween.tween_method(_update_pay, _displayed_pay, float(run.pay), 0.25)
	var perks_row: HFlowContainer = HFlowContainer.new()
	perks_row.add_theme_constant_override("h_separation", 8)
	perks_row.add_theme_constant_override("v_separation", 6)
	add_child(perks_row)
	perks_row.add_child(UiStyle.label("PERKS", 14, UiStyle.TEAL))
	if run.perks.is_empty():
		perks_row.add_child(UiStyle.label("None yet", 14, UiStyle.MUTED))
	for perk_id: StringName in run.perks:
		var perk: PerkDef = db.perks[perk_id]
		var chip: Button = Button.new()
		chip.text = perk.name
		chip.add_theme_font_size_override("font_size", 14)
		chip.tooltip_text = perk.name + "\n" + perk.text
		_style_chip(chip, &"perk", perk_id)
		chip.mouse_default_cursor_shape = Control.CURSOR_HELP
		perks_row.add_child(chip)


func _update_pay(value: float) -> void:
	_displayed_pay = value
	if is_instance_valid(_pay_label):
		_pay_label.text = "Pay  %d" % roundi(value)


func _style_chip(chip: Button, kind: StringName, item_id: StringName) -> void:
	chip.add_theme_font_size_override("font_size", 14)
	chip.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.CREAM, UiStyle.TEAL, 7))
	chip.custom_minimum_size.y = 34
	chip.icon = _item_icon(kind, item_id)
	chip.expand_icon = true
	chip.add_theme_constant_override("icon_max_width", 24)
	chip.add_theme_constant_override("h_separation", 6)


func _item_icon(kind: StringName, item_id: StringName) -> Texture2D:
	if item_id == &"":
		return null
	var paths: PackedStringArray = PackedStringArray([
		"res://assets/art/%ss/%s.png" % [kind, item_id],
		"res://assets/art/icons/%s.png" % item_id,
		"res://assets/art/ui/%s_%s.png" % [kind, item_id],
		"res://assets/art/icons/%s.png" % kind,
		"res://assets/art/icons/kind_%s.png" % kind,
	])
	for path: String in paths:
		if ResourceLoader.exists(path):
			return load(path) as Texture2D
	return null


func _select_snack(slot: int) -> void:
	snack_selected.emit(slot)


func show_deck(hero_index: int) -> void:
	if is_instance_valid(_deck_popup):
		_deck_popup.queue_free()
	_deck_popup = PopupPanel.new()
	_deck_popup.theme = UiStyle.make_theme()
	_deck_popup.theme.set_stylebox("panel", "PopupPanel", UiStyle.box(UiStyle.PAPER, UiStyle.TEAL))
	add_child(_deck_popup)
	var column: VBoxContainer = VBoxContainer.new()
	_deck_popup.add_child(column)
	var header: HBoxContainer = HBoxContainer.new()
	column.add_child(header)
	var hero: RunHero = run.heroes[hero_index]
	var title: Label = UiStyle.label("%s · Deck (%d)" % [db.heroes[hero.hero_id].name, hero.deck.size()], 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(UiStyle.button("Close · Esc", _deck_popup.hide))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(860, 460)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for index: int in hero.deck.size():
		var entry: StringName = hero.deck[index]
		var view: CardView = CardView.new()
		grid.add_child(view)
		view.configure(CardInstance.new(index, db.card_def(entry)), true)
		view.tooltip_text += "\nDeck entry: " + String(entry)
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.focus_mode = Control.FOCUS_NONE
	_deck_popup.popup_centered_clamped(Vector2i(930, 570), 0.92)

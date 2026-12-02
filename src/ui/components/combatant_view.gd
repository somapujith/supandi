class_name CombatantView
extends PanelContainer
## A display snapshot updated by ordered combat events; never owns engine state.

signal targeted(index: int)

var _index: int = -1
var _is_hero: bool = false
var _targetable: bool = false
var _defeated: bool = false
var _db: ContentDb
var _column: VBoxContainer
var _demand: Label
var _portrait: TextureRect
var _health: ProgressBar
var _health_text: Label
var _cool_head: Label
var _status_rows: VBoxContainer
var _status_labels: Dictionary[StringName, Label] = {}
var _health_tween: Tween


func configure(combatant: Combatant, db: ContentDb, portrait_path: String, mirrored: bool = false) -> void:
	_index = combatant.index
	_is_hero = combatant.is_hero()
	_db = db
	custom_minimum_size = Vector2(230, 350)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not gui_input.is_connected(_on_gui_input):
		gui_input.connect(_on_gui_input)
	if _column != null:
		UiStyle.clear(self)
	_status_labels.clear()
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 5)
	_column.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_column)
	_demand = UiStyle.label("", 16, UiStyle.CORAL)
	_demand.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_demand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_demand.custom_minimum_size.y = 58
	_demand.visible = not _is_hero
	_column.add_child(_demand)
	var title: Label = UiStyle.label(combatant.display_name, 21)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_column.add_child(title)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(0, 150)
	_portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.flip_h = mirrored
	if ResourceLoader.exists(portrait_path):
		_portrait.texture = load(portrait_path) as Texture2D
	_column.add_child(_portrait)
	_health_text = UiStyle.label("", 15)
	_health_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(_health_text)
	_health = ProgressBar.new()
	_health.custom_minimum_size.y = 14
	_health.show_percentage = false
	_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.add_theme_stylebox_override("background", UiStyle.box(Color("dcd2bf"), UiStyle.INK, 5))
	_health.add_theme_stylebox_override("fill", UiStyle.box(UiStyle.TEAL if _is_hero else UiStyle.CORAL, UiStyle.INK, 5))
	_column.add_child(_health)
	_cool_head = UiStyle.label("", 15, UiStyle.TEAL)
	_cool_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(_cool_head)
	var status_scroll: ScrollContainer = ScrollContainer.new()
	status_scroll.custom_minimum_size.y = 46
	status_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	status_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_column.add_child(status_scroll)
	_status_rows = VBoxContainer.new()
	_status_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_rows.mouse_filter = Control.MOUSE_FILTER_PASS
	status_scroll.add_child(_status_rows)
	set_health(combatant.hp, combatant.max_hp, false)
	set_cool_head(combatant.cool_head)
	for status_id: StringName in combatant.statuses:
		set_status(status_id, combatant.statuses[status_id])
	_defeated = not combatant.is_alive()
	_update_target_style()


func set_health(hp: int, maximum: int, animated: bool = true) -> void:
	_health.max_value = maximum
	_health_text.text = "%s  %d / %d" % ["Job Security" if _is_hero else "Trouble", hp, maximum]
	if _health_tween != null and _health_tween.is_valid():
		_health_tween.kill()
	if animated and is_inside_tree():
		_health_tween = create_tween()
		_health_tween.tween_property(_health, "value", float(hp), 0.18)
	else:
		_health.value = hp


func set_cool_head(amount: int) -> void:
	_cool_head.text = "Cool Head  %d" % amount
	_cool_head.visible = amount > 0


func set_status(status_id: StringName, stacks: int) -> void:
	if stacks <= 0:
		if _status_labels.has(status_id):
			var removed: Label = _status_labels[status_id]
			_status_rows.remove_child(removed)
			removed.queue_free()
			_status_labels.erase(status_id)
		return
	var definition: StatusDef = _db.statuses.get(status_id)
	if definition == null:
		return
	var row: Label = _status_labels.get(status_id)
	if row == null:
		row = UiStyle.label("", 13, UiStyle.CORAL if definition.kind == &"debuff" else UiStyle.TEAL)
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		_status_rows.add_child(row)
		_status_labels[status_id] = row
	row.text = "%s ×%d" % [definition.name, stacks]
	row.tooltip_text = definition.text


func set_demand(preview: Dictionary) -> void:
	if _is_hero:
		return
	if preview.is_empty():
		_demand.text = "Sorted" if _defeated else ""
		return
	var intent: String = str(preview.get("intent", "")).replace("_", "+").replace("-", "+").replace("+", " + ").capitalize()
	var detail: String = intent
	if int(preview.get("per_hit", -1)) >= 0:
		detail += " · %d (×%d)" % [int(preview["per_hit"]), int(preview.get("hits", 0))]
	if bool(preview.get("cancelled", false)):
		detail = "Cancelled"
		_demand.add_theme_color_override("font_color", UiStyle.TEAL)
	else:
		_demand.add_theme_color_override("font_color", UiStyle.CORAL)
	_demand.text = "%s\n%s" % [str(preview.get("name", "")), detail]
	_demand.tooltip_text = _demand.text


func set_targetable(enabled: bool) -> void:
	_targetable = enabled and not _defeated
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _targetable else Control.CURSOR_ARROW
	focus_mode = Control.FOCUS_ALL if _targetable else Control.FOCUS_NONE
	_update_target_style()


func pop(text: String, color: Color) -> void:
	if not is_inside_tree():
		return
	var floating: Label = UiStyle.label(text, 23, color)
	floating.add_theme_color_override("font_outline_color", UiStyle.PAPER)
	floating.add_theme_constant_override("outline_size", 6)
	floating.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	floating.z_index = 20
	_portrait.add_child(floating)
	floating.position = Vector2(0, _portrait.size.y * 0.35)
	floating.size.x = _portrait.size.x
	var motion: Tween = create_tween().set_parallel(true)
	motion.tween_property(floating, "position:y", floating.position.y - 35, 0.35)
	motion.tween_property(floating, "modulate:a", 0.0, 0.15).set_delay(0.2)
	motion.chain().tween_callback(floating.queue_free)


func mark_defeated() -> void:
	_defeated = true
	_targetable = false
	_demand.text = "Out of the Job" if _is_hero else "Sorted!"
	_update_target_style()
	if is_inside_tree():
		var fade: Tween = create_tween().set_parallel(true)
		fade.tween_property(_portrait, "modulate", Color("8e8981"), 0.24)
		fade.tween_property(self, "modulate:a", 0.65, 0.24)
	else:
		_portrait.modulate = Color("8e8981")
		modulate.a = 0.65


func _update_target_style() -> void:
	add_theme_stylebox_override("panel", UiStyle.box(UiStyle.CREAM if _targetable else UiStyle.PAPER, UiStyle.CORAL if _targetable else UiStyle.INK))


func _on_gui_input(event: InputEvent) -> void:
	if not _targetable:
		return
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			accept_event()
			targeted.emit(_index)
	elif event.is_action_pressed("ui_accept"):
		accept_event()
		targeted.emit(_index)

class_name CombatantView
extends PanelContainer
## A display snapshot updated by ordered combat events; never owns engine state.

signal targeted(index: int)

const Icons = preload("res://src/ui/components/fx/combat_icons.gd")
const COOL_BLUE: Color = Color("347ca6")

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
var _status_chips: Dictionary[StringName, PanelContainer] = {}
var _intent_icons: HBoxContainer
var _shield_badge: PanelContainer
var _hit_tween: Tween
var _lunge_tween: Tween
var _flash_tween: Tween
var _hit_offset: Vector2 = Vector2.ZERO
var _lunge_offset: Vector2 = Vector2.ZERO
var _last_offset: Vector2 = Vector2.ZERO
var _idle_time: float = 0.0
var _pop_serial: int = 0
var _fx_layer: Node2D
var _health_tween: Tween
var _compact: bool = false


func configure(combatant: Combatant, db: ContentDb, portrait_path: String, mirrored: bool = false) -> void:
	_compact = false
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
	_status_chips.clear()
	_column = VBoxContainer.new()
	_fx_layer = Node2D.new()
	add_child(_fx_layer)
	_column.add_theme_constant_override("separation", 5)
	_column.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_column)
	_intent_icons = HBoxContainer.new()
	_intent_icons.alignment = BoxContainer.ALIGNMENT_CENTER
	_intent_icons.mouse_filter = Control.MOUSE_FILTER_PASS
	_intent_icons.visible = not _is_hero
	var demand_row: HBoxContainer = HBoxContainer.new()
	demand_row.visible = not _is_hero
	demand_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_column.add_child(demand_row)
	demand_row.add_child(_intent_icons)
	_demand = UiStyle.label("", 16, UiStyle.CORAL)
	_demand.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_demand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_demand.custom_minimum_size.y = 44
	_demand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_demand.visible = not _is_hero
	demand_row.add_child(_demand)
	var title: Label = UiStyle.label(combatant.display_name, 21)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_column.add_child(title)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(0, 110)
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
	_shield_badge = PanelContainer.new()
	var shield_style: StyleBoxFlat = UiStyle.box(Color("e0eff6"), COOL_BLUE, 8)
	shield_style.content_margin_top = 2
	shield_style.content_margin_bottom = 2
	_shield_badge.add_theme_stylebox_override("panel", shield_style)
	_shield_badge.mouse_filter = Control.MOUSE_FILTER_PASS
	_column.add_child(_shield_badge)
	var shield_row: HBoxContainer = HBoxContainer.new()
	shield_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_shield_badge.add_child(shield_row)
	shield_row.add_child(Icons.view(Icons.texture("intent_defend")))
	shield_row.add_child(_cool_head)
	_cool_head.add_theme_color_override("font_color", COOL_BLUE)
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


func set_compact() -> void:
	if _compact:
		return
	_compact = true
	custom_minimum_size = Vector2(260, 220)
	# Keep the Demand and live stats together; the portrait becomes a side illustration.
	_column.remove_child(_portrait)
	remove_child(_column)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(row)
	_portrait.custom_minimum_size = Vector2(86, 100)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_portrait)
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override("separation", 4)
	row.add_child(_column)
	_demand.custom_minimum_size.y = 46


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
	_shield_badge.visible = amount > 0
	_shield_badge.tooltip_text = "Cool Head: %d" % amount


func set_status(status_id: StringName, stacks: int) -> void:
	if stacks <= 0:
		if _status_chips.has(status_id):
			var removed: PanelContainer = _status_chips[status_id]
			_status_rows.remove_child(removed)
			removed.queue_free()
			_status_chips.erase(status_id)
			_status_labels.erase(status_id)
		return
	var definition: StatusDef = _db.statuses.get(status_id)
	if definition == null:
		return
	var row: Label = _status_labels.get(status_id)
	if row == null:
		var chip: PanelContainer = PanelContainer.new()
		var border: Color = UiStyle.CORAL if definition.kind == &"debuff" else UiStyle.TEAL
		var style: StyleBoxFlat = UiStyle.box(UiStyle.CREAM, border, 6)
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		style.content_margin_left = 5
		style.content_margin_right = 5
		chip.add_theme_stylebox_override("panel", style)
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.tooltip_text = "%s\n%s" % [definition.name, definition.text]
		_status_rows.add_child(chip)
		var content: HBoxContainer = HBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.add_child(content)
		content.add_child(Icons.view(Icons.status(definition), 22.0))
		row = UiStyle.label("", 13, border)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(row)
		_status_labels[status_id] = row
		_status_chips[status_id] = chip
	row.text = "%s x%d" % [definition.name, stacks]
	row.tooltip_text = definition.text


func set_demand(preview: Dictionary) -> void:
	if _is_hero:
		return
	UiStyle.clear(_intent_icons)
	if preview.is_empty():
		_demand.text = "Sorted" if _defeated else ""
		return
	if not bool(preview.get("cancelled", false)):
		var parts: PackedStringArray = str(preview.get("intent", "")).replace("-", "_").replace("+", "_").split("_", false)
		for part: String in parts:
			var icon: Texture2D = Icons.texture("intent_" + part)
			if icon != null:
				_intent_icons.add_child(Icons.view(icon, 28.0))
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
	var floating: Label = UiStyle.label(text, 18, color)
	floating.add_theme_color_override("font_outline_color", UiStyle.PAPER)
	floating.add_theme_constant_override("outline_size", 6)
	floating.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	floating.z_index = 20
	floating.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.add_child(floating)
	_pop_serial += 1
	floating.position = Vector2(0, size.y * 0.3 + float(_pop_serial % 4) * 25.0)
	floating.size.x = size.x
	var motion: Tween = create_tween().set_parallel(true)
	motion.tween_property(floating, "position:y", floating.position.y - 35, 0.35)
	motion.tween_property(floating, "modulate:a", 0.0, 0.15).set_delay(0.2)
	motion.chain().tween_callback(floating.queue_free)


func mark_defeated() -> void:
	if _defeated:
		return
	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.kill()
	_defeated = true
	UiStyle.clear(_intent_icons)
	_targetable = false
	_demand.text = "Out of the Job" if _is_hero else "Sorted!"
	_update_target_style()
	if is_inside_tree():
		var fade: Tween = create_tween().set_parallel(true)
		fade.tween_property(_portrait, "modulate:a", 0.0 if not _is_hero else 0.4, 0.28)
		fade.tween_property(self, "_lunge_offset", Vector2(28, 12), 0.28)
		fade.tween_property(self, "modulate:a", 0.65, 0.24)
	else:
		_portrait.modulate = Color("8e8981")
		modulate.a = 0.65


func _process(delta: float) -> void:
	if not is_instance_valid(_portrait):
		return
	_idle_time += delta
	var bob: float = sin(_idle_time * 2.5 + float(_index) * 1.8) * 2.0 if not _is_hero and not _defeated else 0.0
	var offset: Vector2 = _hit_offset + _lunge_offset + Vector2(0, bob)
	_portrait.position += offset - _last_offset
	_last_offset = offset


func hit_feedback(hurt: bool) -> void:
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_hit_offset = Vector2(6, 0)
	_hit_tween = create_tween()
	_hit_tween.tween_property(self, "_hit_offset", Vector2(-4, 0), 0.06)
	_hit_tween.tween_property(self, "_hit_offset", Vector2(2, 0), 0.06)
	_hit_tween.tween_property(self, "_hit_offset", Vector2.ZERO, 0.08)
	_portrait.self_modulate = Color(1.5, 0.65, 0.5) if hurt else Color(0.7, 1.1, 1.5)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_portrait, "self_modulate", Color.WHITE, 0.22)


func demand_feedback() -> void:
	if _defeated:
		return
	pop("Demand!", UiStyle.CORAL)
	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.kill()
	_lunge_tween = create_tween()
	_lunge_tween.tween_property(self, "_lunge_offset", Vector2(-14, -3), 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_lunge_tween.tween_property(self, "_lunge_offset", Vector2.ZERO, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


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

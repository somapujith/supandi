class_name CardView
extends Button
## A physical card's presentation. Commands belong to the combat screen.

signal selected(uid: int)

var card_uid: int = -1
var _content: VBoxContainer
var _accent: Color = UiStyle.TEAL
var _playable: bool = false
var _selected: bool = false


func configure(card: CardInstance, playable: bool, reason: String = "") -> void:
	card_uid = card.uid
	_playable = playable
	custom_minimum_size = Vector2(192, 230)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true
	if not pressed.is_connected(_on_pressed):
		pressed.connect(_on_pressed)
	if _content == null:
		var margin: MarginContainer = MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 12)
		margin.add_theme_constant_override("margin_right", 12)
		margin.add_theme_constant_override("margin_top", 10)
		margin.add_theme_constant_override("margin_bottom", 10)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(margin)
		_content = VBoxContainer.new()
		_content.add_theme_constant_override("separation", 6)
		_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(_content)
	UiStyle.clear(_content)
	match card.def.type:
		&"attack": _accent = UiStyle.CORAL
		&"skill": _accent = UiStyle.TEAL
		&"power": _accent = Color("83613f")
		&"mishap": _accent = UiStyle.MUTED
	var top: HBoxContainer = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(top)
	var kind: Label = UiStyle.label(String(card.def.type).to_upper(), 13, _accent)
	kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(kind)
	var cost: Label = UiStyle.label(str(card.def.cost) if card.def.cost >= 0 else "—", 23, _accent)
	top.add_child(cost)
	var title: Label = UiStyle.label(card.def.name, 19)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.y = 46
	_content.add_child(title)
	var line: HSeparator = HSeparator.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(line)
	var description: Label = UiStyle.label(card.def.text, 15)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(description)
	var badges: PackedStringArray = []
	if card.def.literal > 0:
		badges.append("LITERAL (%d)" % card.def.literal)
	for keyword: StringName in card.def.keywords:
		badges.append(String(keyword).capitalize())
	if not badges.is_empty():
		var badge: Label = UiStyle.label(" · ".join(badges), 12, _accent)
		badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_content.add_child(badge)
	tooltip_text = "%s\n%s · Energy %s\n%s" % [card.def.name, String(card.def.type).capitalize(), cost.text, card.def.text]
	if not reason.is_empty():
		tooltip_text += "\n" + reason
	_update_style()


func set_selected(enabled: bool) -> void:
	_selected = enabled
	_update_style()


func _update_style() -> void:
	var fill: Color = UiStyle.PAPER if _playable else Color("ded9d0")
	var edge: Color = _accent if _playable else UiStyle.MUTED
	if _selected:
		fill = UiStyle.GOLD
		edge = UiStyle.INK
	add_theme_stylebox_override("normal", UiStyle.box(fill, edge))
	add_theme_stylebox_override("hover", UiStyle.box(UiStyle.CREAM if _playable else fill, _accent))
	add_theme_stylebox_override("pressed", UiStyle.box(UiStyle.GOLD, _accent))
	add_theme_stylebox_override("focus", UiStyle.box(Color(0, 0, 0, 0), UiStyle.TEAL))
	_content.modulate = Color.WHITE if _playable else Color("8d8882")


func _on_pressed() -> void:
	selected.emit(card_uid)

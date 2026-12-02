class_name CardView
extends Button
## Read-only card face. Input remains on the Button; only the face animates.

signal selected(uid: int)

const FRAME_PATH: String = "res://assets/art/cards/frame_%s.png"
const BACK_PATH: String = "res://assets/art/cards/card_back.png"
const FACE_SHADER: String = """
shader_type canvas_item;
uniform float saturation = 1.0;
void fragment() {
    vec4 c = COLOR;
    float grey = dot(c.rgb, vec3(0.299, 0.587, 0.114));
    COLOR = vec4(mix(vec3(grey), c.rgb, saturation), c.a);
}
"""
const PORTRAIT_SHADER: String = """
shader_type canvas_item;
uniform float saturation = 1.0;
void fragment() {
    vec4 c = COLOR;
    float grey = dot(c.rgb, vec3(0.299, 0.587, 0.114));
    float mask = 1.0 - smoothstep(0.47, 0.50, distance(UV, vec2(0.5)));
    COLOR = vec4(mix(vec3(grey), c.rgb, saturation), c.a * mask);
}
"""

var card_uid: int = -1
static var _shared_face_shader: Shader
static var _shared_portrait_shader: Shader
static var _portrait_cache: Dictionary[StringName, Texture2D] = {}
var _face: Control
var _shadow: Panel
var _frame: TextureRect
var _edge: Panel
var _portrait: TextureRect
var _cost: Label
var _title: Label
var _kind: Label
var _rarity: Label
var _description: Label
var _literal: Label
var _tags: Label
var _accent: Color = UiStyle.TEAL
var _playable: bool = false
var _selected: bool = false
var _hovered: bool = false
var _upgraded: bool = false
var _motion: Tween
var _ink_material: ShaderMaterial
var _portrait_material: ShaderMaterial


func configure(card: CardInstance, playable: bool, reason: String = "") -> void:
	card_uid = card.uid
	_playable = playable
	_upgraded = card.def.is_upgraded
	_accent = UiStyle.hero_accent(card.def.hero)
	custom_minimum_size = Vector2(192, 230)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = false
	if _face == null:
		_build_face()
	var frame_file: String = FRAME_PATH % String(card.def.type)
	_frame.texture = load(frame_file) as Texture2D if ResourceLoader.exists(frame_file) else load(BACK_PATH) as Texture2D
	_cost.text = str(card.def.cost) if card.def.cost >= 0 else "â€”"
	_title.text = card.def.name
	_kind.text = String(card.def.type).capitalize()
	_rarity.text = "â—†"
	_rarity.add_theme_color_override("font_color", UiStyle.rarity_color(card.def.rarity))
	_description.text = card.def.text
	_literal.text = "Literal (%d)" % card.def.literal if card.def.literal > 0 else ""
	_literal.visible = not _literal.text.is_empty()
	var keywords: PackedStringArray = []
	for keyword: StringName in card.def.keywords:
		keywords.append(String(keyword).capitalize())
	_tags.text = " Â· ".join(keywords)
	_tags.visible = not keywords.is_empty()
	_set_portrait(card.def.hero)
	tooltip_text = "%s\n%s Â· %s Â· Energy %s\n%s" % [card.def.name, _kind.text, String(card.def.rarity).capitalize(), _cost.text, card.def.text]
	if not _literal.text.is_empty():
		tooltip_text += "\n" + _literal.text
	if not keywords.is_empty():
		tooltip_text += "\n" + _tags.text
	if not reason.is_empty():
		tooltip_text += "\n" + reason
	_layout_face()
	_layout_face.call_deferred()
	_update_style()


func _build_face() -> void:
	if _shared_face_shader == null:
		_shared_face_shader = Shader.new()
		_shared_face_shader.code = FACE_SHADER
		_shared_portrait_shader = Shader.new()
		_shared_portrait_shader.code = PORTRAIT_SHADER
	_ink_material = ShaderMaterial.new()
	_ink_material.shader = _shared_face_shader
	_portrait_material = ShaderMaterial.new()
	_portrait_material.shader = _shared_portrait_shader
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_face = Control.new()
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_face)
	_shadow = Panel.new()
	_add_visual(_shadow)
	_frame = TextureRect.new()
	_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_frame.stretch_mode = TextureRect.STRETCH_SCALE
	_add_visual(_frame)
	_edge = Panel.new()
	_add_visual(_edge)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_add_visual(_portrait)
	_portrait.material = _portrait_material
	_cost = _make_label("", 21, UiStyle.PAPER)
	_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title = _make_label("", 15)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_kind = _make_label("", 12)
	_rarity = _make_label("", 20)
	_rarity.add_theme_color_override("font_outline_color", UiStyle.INK)
	_rarity.add_theme_constant_override("outline_size", 3)
	_description = _make_label("", 13)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_literal = _make_label("", 11, UiStyle.PAPER)
	_literal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_literal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tags = _make_label("", 11)
	_tags.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tags.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tags.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pressed.connect(_on_pressed)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_update_style)
	focus_exited.connect(_update_style)
	resized.connect(_layout_face)


func _add_visual(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.material = _ink_material
	_face.add_child(control)


func _make_label(value: String, font_size: int, color: Color = UiStyle.INK) -> Label:
	var label: Label = UiStyle.label(value, font_size, color)
	label.add_theme_constant_override("line_spacing", 0)
	_add_visual(label)
	return label


func _set_portrait(hero: StringName) -> void:
	var path: String = "res://assets/art/heroes/%s.png" % String(hero)
	if not UiStyle.HERO_ACCENTS.has(hero) or hero == &"neutral" or not ResourceLoader.exists(path):
		_portrait.texture = load(BACK_PATH) as Texture2D
		return
	if not _portrait_cache.has(hero):
		var texture: Texture2D = load(path) as Texture2D
		var source: Image = texture.get_image()
		if source.is_compressed():
			source.decompress()
		# Cache a face crop with mipmaps: the full-body source aliases at hand size.
		var side: int = int(float(source.get_width()) * 0.65)
		var crop: Image = source.get_region(Rect2i(int(float(source.get_width()) * 0.175), 0, side, side))
		crop.resize(128, 128, Image.INTERPOLATE_LANCZOS)
		crop.generate_mipmaps()
		_portrait_cache[hero] = ImageTexture.create_from_image(crop)
	_portrait.texture = _portrait_cache[hero]


func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size
	# A wrapped Label may still carry its minimum height from its previous width.
	control.get_minimum_size()
	control.size = rect.size


func _layout_face() -> void:
	if _face == null:
		return
	_face.size = size.max(custom_minimum_size) - Vector2(8, 14)
	_face.pivot_offset = Vector2(_face.size.x * 0.5, _face.size.y)
	if _motion == null or not _motion.is_running():
		_face.position = Vector2(4, 4 if _hovered else 12)
	var w: float = _face.size.x
	var h: float = _face.size.y
	_place(_frame, Rect2(Vector2.ZERO, _face.size))
	_place(_shadow, Rect2(Vector2.ZERO, _face.size))
	_place(_edge, Rect2(Vector2.ZERO, _face.size))
	_place(_cost, Rect2(6, 8, 32, 32))
	_place(_title, Rect2(39, h * 0.055, w - 58, h * 0.15))
	_place(_portrait, Rect2(w * 0.13, h * 0.225, h * 0.235, h * 0.235))
	_place(_kind, Rect2(w * 0.47, h * 0.245, w * 0.34, 20))
	_place(_rarity, Rect2(w * 0.80, h * 0.245 - 3, 23, 25))
	_place(_literal, Rect2(w * 0.46, h * 0.36, w * 0.44, 19))
	var text_bottom: float = h * (0.80 if _tags.visible else 0.84)
	_place(_description, Rect2(w * 0.085, h * 0.52, w * 0.83, text_bottom - h * 0.52))
	_place(_tags, Rect2(w * 0.10, h * 0.84, w * 0.80, h * 0.065))
	_fit_text(_title, 15, 11, Vector2(w - 58, h * 0.15))
	_fit_text(_description, 13, 11, Vector2(w * 0.83, text_bottom - h * 0.52))
	_place(_title, Rect2(39, h * 0.055, w - 58, h * 0.15))
	_place(_description, Rect2(w * 0.085, h * 0.52, w * 0.83, text_bottom - h * 0.52))


func _fit_text(label: Label, preferred: int, smallest: int, available: Vector2) -> void:
	var font: Font = label.get_theme_font("font")
	for font_size: int in range(preferred, smallest - 1, -1):
		label.add_theme_font_size_override("font_size", font_size)
		var measured: Vector2 = font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, available.x, font_size)
		if measured.y <= available.y:
			break


func set_selected(enabled: bool) -> void:
	_selected = enabled
	_update_style()


func _update_style() -> void:
	if _face == null:
		return
	var saturation: float = 1.0 if _playable else 0.08
	_ink_material.set_shader_parameter("saturation", saturation)
	_portrait_material.set_shader_parameter("saturation", saturation)
	var border: Color = UiStyle.GOLD if _upgraded else _accent
	if _selected:
		border = UiStyle.TEAL
	var style: StyleBoxFlat = UiStyle.box(Color.TRANSPARENT, border, 12)
	style.set_border_width_all(3 if _upgraded or _selected else 2)
	style.shadow_color = Color(border, 0.8) if _selected else Color(0.12, 0.09, 0.07, 0.32)
	style.shadow_size = 9 if _selected else 3
	style.shadow_offset = Vector2.ZERO if _selected else Vector2(0, 2)
	# The shadow sits behind the artwork; a transparent overlay would muddy it.
	var shadow_style: StyleBoxFlat = style.duplicate() as StyleBoxFlat
	shadow_style.set_border_width_all(0)
	_shadow.add_theme_stylebox_override("panel", shadow_style)
	style.shadow_size = 0
	_edge.add_theme_stylebox_override("panel", style)
	_cost.add_theme_stylebox_override("normal", UiStyle.box(_accent, UiStyle.INK, 16))
	_literal.add_theme_stylebox_override("normal", UiStyle.box(_accent, _accent, 5))
	# Small badge padding must not increase minimum sizes inside this compact face.
	for badge: Label in [_cost, _literal]:
		var badge_style: StyleBoxFlat = badge.get_theme_stylebox("normal") as StyleBoxFlat
		badge_style.set_content_margin_all(0)
	_title.add_theme_color_override("font_color", _accent if _upgraded else UiStyle.INK)
	_kind.add_theme_color_override("font_color", _accent.darkened(0.25))
	_tags.add_theme_color_override("font_color", _accent)
	if has_focus():
		style.border_color = UiStyle.TEAL
		style.set_border_width_all(3)
	z_index = 30 if _hovered else (20 if _selected else 0)


func _on_mouse_entered() -> void:
	_hovered = true
	_animate_hover()


func _on_mouse_exited() -> void:
	_hovered = false
	_animate_hover()


func _animate_hover() -> void:
	if _face == null or not is_inside_tree():
		return
	if _motion != null:
		_motion.kill()
	_motion = create_tween().set_parallel(true)
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_face, "position", Vector2(4, 4 if _hovered else 12), 0.14)
	_motion.tween_property(_face, "scale", Vector2.ONE * (1.035 if _hovered else 1.0), 0.14)
	_update_style()


func _on_pressed() -> void:
	selected.emit(card_uid)

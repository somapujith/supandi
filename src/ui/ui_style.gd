class_name UiStyle
extends RefCounted
## Shared presentation only. All gameplay values come from the engine.

const CREAM: Color = Color("fff3dc")
const PAPER: Color = Color("fffaf0")
const INK: Color = Color("302b29")
const TEAL: Color = Color("177c79")
const CORAL: Color = Color("d95c48")
const GOLD: Color = Color("efb744")
const MUTED: Color = Color("776e65")

# Presentation palettes, independent of card type and gameplay eligibility.
const HERO_ACCENTS: Dictionary[StringName, Color] = {
	&"helper": Color("cf583e"),
	&"hunter": Color("39784d"),
	&"minister": Color("956319"),
	&"crow": Color("65528e"),
	&"neutral": Color("177c79"),
}
const RARITY_COLORS: Dictionary[StringName, Color] = {
	&"starter": Color("a49a88"),
	&"common": Color("f4ebd4"),
	&"uncommon": Color("48af9a"),
	&"rare": Color("edb13b"),
	&"special": Color("b57ad1"),
}


static func hero_accent(hero: StringName) -> Color:
	return HERO_ACCENTS.get(hero, HERO_ACCENTS[&"neutral"])


static func rarity_color(rarity: StringName) -> Color:
	return RARITY_COLORS.get(rarity, RARITY_COLORS[&"special"])


static func box(fill: Color = PAPER, border: Color = INK, radius: int = 10) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style

static func make_theme() -> Theme:
	var result: Theme = Theme.new()
	result.default_font_size = 18
	result.set_color("font_color", "Label", INK)
	result.set_color("default_color", "RichTextLabel", INK)
	for kind: String in ["Button", "OptionButton"]:
		result.set_stylebox("normal", kind, box())
		result.set_stylebox("hover", kind, box(CREAM, TEAL))
		result.set_stylebox("pressed", kind, box(GOLD))
		result.set_stylebox("disabled", kind, box(Color("ddd5c8"), MUTED))
		result.set_stylebox("focus", kind, box(Color(0, 0, 0, 0), TEAL))
		result.set_color("font_color", kind, INK)
		result.set_color("font_hover_color", kind, INK)
		result.set_color("font_pressed_color", kind, INK)
		result.set_color("font_focus_color", kind, INK)
		result.set_color("font_disabled_color", kind, MUTED)
	result.set_stylebox("panel", "PanelContainer", box())
	result.set_stylebox("normal", "LineEdit", box(PAPER))
	result.set_color("font_color", "LineEdit", INK)
	result.set_color("caret_color", "LineEdit", TEAL)
	result.set_stylebox("panel", "PopupMenu", box())
	result.set_color("font_color", "PopupMenu", INK)
	result.set_color("font_hover_color", "PopupMenu", INK)
	result.set_stylebox("hover", "PopupMenu", box(GOLD))
	result.set_stylebox("panel", "TooltipPanel", box(INK, TEAL))
	result.set_color("font_color", "TooltipLabel", PAPER)
	result.set_font_size("font_size", "TooltipLabel", 16)
	return result

static func label(text: String, font_size: int = 18, color: Color = INK) -> Label:
	var result: Label = Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

static func button(text: String, action: Callable) -> Button:
	var result: Button = Button.new()
	result.text = text
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	result.pressed.connect(action)
	return result

static func clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()

static func tier_name(tier: StringName) -> String:
	match tier:
		&"hard": return "Hard Job"
		&"boss": return "Boss Job"
	return "Job"

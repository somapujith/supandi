extends RefCounted
## Presentation-only asset lookup; status definitions remain the source of text.

const STATUS_IDS: Array[StringName] = [&"focus", &"steady", &"distracted", &"rattled", &"fumbling", &"bravado", &"trapped", &"shiny", &"take_it_literally"]


static func texture(id: String) -> Texture2D:
	var path: String = "res://assets/art/icons/%s.png" % id
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


static func status(definition: StatusDef) -> Texture2D:
	if definition.id in STATUS_IDS:
		var specific: Texture2D = texture("status_" + String(definition.id))
		if specific != null:
			return specific
	var fallback: Texture2D = texture("kind_" + String(definition.kind))
	return fallback if fallback != null else texture("kind_passive")


static func view(icon: Texture2D, edge: float = 24.0) -> TextureRect:
	var result: TextureRect = TextureRect.new()
	result.texture = icon
	result.custom_minimum_size = Vector2.ONE * edge
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

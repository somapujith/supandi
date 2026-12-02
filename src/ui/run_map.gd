class_name RunMap
extends Control
## The layout is cosmetic; node eligibility always comes from RunEngine.

const STEP: Vector2 = Vector2(190, 116)
const ROOM_SIZE: Vector2 = Vector2(170, 76)
var run: RunEngine
var _positions: Dictionary[int, Vector2] = {}
var _max_floor: int = 0


func configure(active_run: RunEngine, action: Callable) -> void:
	UiStyle.clear(self)
	_positions.clear()
	_max_floor = 0
	run = active_run
	var max_column: int = 0
	for room: MapNode in run.act_map.nodes.values():
		_max_floor = maxi(_max_floor, room.floor_number)
		max_column = maxi(max_column, room.column)
	custom_minimum_size = Vector2((max_column + 1) * STEP.x + 100, (_max_floor + 1) * STEP.y)
	var available_ids: Array[int] = []
	for room: MapNode in run.available_nodes():
		available_ids.append(room.id)
	for room: MapNode in run.act_map.nodes.values():
		var at: Vector2 = Vector2(90 + room.column * STEP.x, 30 + (_max_floor - room.floor_number) * STEP.y)
		_positions[room.id] = at + ROOM_SIZE / 2
		var button: Button = UiStyle.button(room_name(room.type), action.bind(&"choose_node", [room.id]))
		button.position = at
		button.size = ROOM_SIZE
		button.add_theme_font_size_override("font_size", 16)
		button.icon = room_icon(room.type)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 36)
		button.add_theme_constant_override("h_separation", 8)
		button.disabled = not available_ids.has(room.id)
		button.tooltip_text = "Floor %d · %s" % [room.floor_number, room_name(room.type)]
		if room.id == run.current_node:
			button.text = "HERE\n" + room_name(room.type)
			button.add_theme_stylebox_override("disabled", UiStyle.box(UiStyle.GOLD, UiStyle.INK))
			button.add_theme_color_override("font_disabled_color", UiStyle.INK)
		elif available_ids.has(room.id):
			button.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.CREAM, UiStyle.TEAL))
			button.text = "CHOOSE\n" + room_name(room.type)
			button.tooltip_text += "\nChoose this room"
		elif run.visited_nodes.has(room.id):
			button.text = "VISITED\n" + room_name(room.type)
			button.add_theme_stylebox_override("disabled", UiStyle.box(UiStyle.CREAM, UiStyle.TEAL))
			button.add_theme_color_override("font_disabled_color", UiStyle.TEAL)
		add_child(button)
	for floor_number: int in range(1, _max_floor + 1):
		var label: Label = UiStyle.label(str(floor_number).pad_zeros(2), 22, UiStyle.MUTED)
		label.position = Vector2(22, 48 + (_max_floor - floor_number) * STEP.y)
		add_child(label)
	queue_redraw()


func _draw() -> void:
	if run == null:
		return
	for room: MapNode in run.act_map.nodes.values():
		for next_id: int in room.next:
			if _positions.has(next_id):
				var active: bool = room.id == run.current_node
				draw_line(_positions[room.id], _positions[next_id], UiStyle.TEAL if active else Color("a99b84"), 4.0 if active else 2.0, true)
	for index: int in range(1, run.visited_nodes.size()):
		var from_id: int = run.visited_nodes[index - 1]
		var to_id: int = run.visited_nodes[index]
		if _positions.has(from_id) and _positions.has(to_id):
			draw_line(_positions[from_id], _positions[to_id], UiStyle.TEAL, 4.0, true)


func center_for_node(node_id: int) -> Vector2:
	return _positions.get(node_id, Vector2.ZERO)


static func room_icon(kind: StringName) -> Texture2D:
	var path: String = "res://assets/art/ui/room_%s.png" % kind
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


static func room_name(kind: StringName) -> String:
	match kind:
		&"job": return "Job"
		&"hard_job": return "Hard Job"
		&"boss": return "Boss Job"
		&"tea_break": return "Tea Break"
		&"supply_room": return "Supply Room"
		&"gossip": return "Office Gossip"
		&"bonus": return "Bonus"
	return String(kind).capitalize()

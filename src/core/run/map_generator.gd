class_name MapGenerator
extends RefCounted
## Builds the branching map of one act (spec 13.2). Every number comes from the "map" block of
## data/config/run.json, and all randomness comes from the RNG stream "map".

const STREAM: StringName = &"map"
const BOSS_TYPE: StringName = &"boss"
const FALLBACK_TYPE: StringName = &"job"


static func generate(db: ContentDb, rng: RngService, act: int) -> ActMap:
	var act_map := ActMap.new()
	act_map.act = act
	var raw_config: Variant = db.run_config.get("map", {})
	if not raw_config is Dictionary:
		push_error("MapGenerator: run config has no 'map' block")
		return act_map
	var config: Dictionary = raw_config
	var floor_count: int = int(config.get("floors", 0))
	var columns: int = int(config.get("columns", 0))
	var path_count: int = int(config.get("paths", 0))
	var boss_floor: int = int(config.get("boss_floor", floor_count + 1))
	if floor_count <= 0 or columns <= 0 or path_count <= 0:
		push_error("MapGenerator: map needs floors, columns and paths above 0")
		return act_map

	# 1. Walk the paths. Cells are Vector2i(column, floor number); links hold each cell's next cells.
	var links: Dictionary[Vector2i, Array] = {}
	var first_column: int = -1
	for path_index: int in path_count:
		var start_column: int = 0
		if path_index == 1 and columns > 1:
			# The second path starts in another column, so floor 1 always offers a choice.
			start_column = rng.range_int(STREAM, 0, columns - 2)
			if start_column >= first_column:
				start_column += 1
		else:
			start_column = rng.range_int(STREAM, 0, columns - 1)
		if path_index == 0:
			first_column = start_column
		var cell := Vector2i(start_column, 1)
		_touch(links, cell)
		for floor_number: int in range(2, floor_count + 1):
			var options := _step_options(links, cell, columns)
			var next_cell := Vector2i(options[rng.pick_index(STREAM, options.size())], floor_number)
			_touch(links, next_cell)
			if not links[cell].has(next_cell):
				links[cell].append(next_cell)
			cell = next_cell

	# 2. Create the nodes, ids in floor then column order.
	var cells: Array[Vector2i] = []
	for cell: Vector2i in links:
		cells.append(cell)
	cells.sort_custom(_cell_before)
	var ids: Dictionary[Vector2i, int] = {}
	for cell: Vector2i in cells:
		var map_node := MapNode.new()
		map_node.id = act_map.nodes.size()
		map_node.floor_number = cell.y
		map_node.column = cell.x
		act_map.nodes[map_node.id] = map_node
		ids[cell] = map_node.id

	var boss := MapNode.new()
	boss.id = act_map.nodes.size()
	boss.floor_number = boss_floor
	@warning_ignore("integer_division")
	boss.column = columns / 2
	boss.type = BOSS_TYPE
	act_map.nodes[boss.id] = boss
	act_map.boss_node_id = boss.id

	# 3. Edges, plus each node's parents for the no-repeat rule.
	var parents: Dictionary[int, Array] = {}
	for cell: Vector2i in cells:
		var map_node: MapNode = act_map.nodes[ids[cell]]
		var next_cells: Array = links[cell]
		next_cells.sort_custom(_cell_before)
		for next_cell: Vector2i in next_cells:
			_link(map_node, act_map.nodes[ids[next_cell]], parents)
		if cell.y == floor_count:
			_link(map_node, boss, parents)

	# 4. Room types, floor by floor so every parent is typed before its children.
	var fixed_floors: Dictionary = _dict(config.get("fixed_floors", {}))
	var weights: Dictionary = _dict(config.get("weights", {}))
	var min_floor: Dictionary = _dict(config.get("min_floor", {}))
	var no_repeat: Array[StringName] = []
	var raw_no_repeat: Variant = config.get("no_repeat_types", [])
	if raw_no_repeat is Array:
		for type_name: Variant in raw_no_repeat:
			no_repeat.append(StringName(str(type_name)))

	for cell: Vector2i in cells:
		var map_node: MapNode = act_map.nodes[ids[cell]]
		var fixed_key := str(map_node.floor_number)
		if fixed_floors.has(fixed_key):
			map_node.type = StringName(str(fixed_floors[fixed_key]))
			continue
		var banned: Array[StringName] = []
		for parent_id: int in parents.get(map_node.id, []):
			var parent_type: StringName = act_map.nodes[parent_id].type
			if no_repeat.has(parent_type):
				banned.append(parent_type)
		# A fixed next floor can't be re-rolled, so a no-repeat type it holds is banned here instead.
		var child_key := str(map_node.floor_number + 1)
		if fixed_floors.has(child_key):
			var child_type := StringName(str(fixed_floors[child_key]))
			if no_repeat.has(child_type):
				banned.append(child_type)
		map_node.type = _pick_type(rng, weights, min_floor, banned, map_node.floor_number)
	return act_map


## Weighted pick among the types allowed on this floor; Job when none is allowed.
static func _pick_type(rng: RngService, weights: Dictionary, min_floor: Dictionary,
		banned: Array[StringName], floor_number: int) -> StringName:
	var options: Array[StringName] = []
	var option_weights: Array[int] = []
	for key: Variant in weights:
		var type_name := StringName(str(key))
		if banned.has(type_name):
			continue
		if int(min_floor.get(str(key), 0)) > floor_number:
			continue
		var weight: int = int(weights[key])
		if weight <= 0:
			continue
		options.append(type_name)
		option_weights.append(weight)
	var index: int = rng.weighted_index(STREAM, option_weights)
	if index < 0:
		return FALLBACK_TYPE
	return options[index]


## Columns a path at cell may climb to: the same column or a neighbour inside the grid, minus any
## diagonal that would cross an edge already climbing the other way between the same two columns.
static func _step_options(links: Dictionary[Vector2i, Array], cell: Vector2i, columns: int) -> Array[int]:
	var options: Array[int] = []
	for next_column: int in range(maxi(0, cell.x - 1), mini(columns - 1, cell.x + 1) + 1):
		if next_column != cell.x:
			var other := Vector2i(next_column, cell.y)
			if links.has(other) and links[other].has(Vector2i(cell.x, cell.y + 1)):
				continue
		options.append(next_column)
	return options


static func _touch(links: Dictionary[Vector2i, Array], cell: Vector2i) -> void:
	if not links.has(cell):
		links[cell] = []


static func _link(from_node: MapNode, to_node: MapNode, parents: Dictionary[int, Array]) -> void:
	if from_node.next.has(to_node.id):
		return
	from_node.next.append(to_node.id)
	if not parents.has(to_node.id):
		parents[to_node.id] = []
	parents[to_node.id].append(from_node.id)


static func _cell_before(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


static func _dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value
	return {}

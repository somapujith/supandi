extends GutTest
## Act map generation follows the map rules (spec 13.2) and reads every number from run.json.

const MANY_SEEDS := 120

var _db: ContentDb
var _map_config: Dictionary
var _maps: Array[ActMap] = []


func before_all() -> void:
	_db = ContentDb.load_default()
	_map_config = _db.run_config["map"]
	for seed_value: int in MANY_SEEDS:
		_maps.append(MapGenerator.generate(_db, RngService.new(seed_value), 1))


func _floors() -> int:
	return int(_map_config["floors"])


func _boss_floor() -> int:
	return int(_map_config["boss_floor"])


func _fixed_type(floor_number: int) -> StringName:
	return StringName(str(_map_config["fixed_floors"].get(str(floor_number), "")))


func _no_repeat() -> Array[StringName]:
	var out: Array[StringName] = []
	for type_name: Variant in _map_config["no_repeat_types"]:
		out.append(StringName(str(type_name)))
	return out


## Map of node id -> ids of the nodes that lead into it.
func _parents(act_map: ActMap) -> Dictionary[int, Array]:
	var out: Dictionary[int, Array] = {}
	for map_node: MapNode in act_map.nodes.values():
		for next_id: int in map_node.next:
			if not out.has(next_id):
				out[next_id] = []
			out[next_id].append(map_node.id)
	return out


func _test_db(map_config: Dictionary) -> ContentDb:
	var db := ContentDb.new()
	db.run_config = {"map": map_config}
	return db


# ---------------------------------------------------------------- determinism

func test_same_seed_gives_same_map() -> void:
	var first := MapGenerator.generate(_db, RngService.new(4242), 1)
	var second := MapGenerator.generate(_db, RngService.new(4242), 1)
	assert_eq(JSON.stringify(first.to_dict()), JSON.stringify(second.to_dict()))
	assert_eq_deep(first.to_dict(), second.to_dict())


func test_different_seeds_usually_differ() -> void:
	var seen: Dictionary[String, bool] = {}
	for act_map: ActMap in _maps.slice(0, 20):
		seen[JSON.stringify(act_map.to_dict())] = true
	assert_gt(seen.size(), 18, "20 seeds give at least 19 different maps")


func test_uses_only_the_map_stream() -> void:
	var rng := RngService.new(77)
	var before: Dictionary = rng.get_state()["streams"]
	MapGenerator.generate(_db, rng, 1)
	var after: Dictionary = rng.get_state()["streams"]
	for stream_name: String in before:
		if stream_name == "map":
			assert_ne(after[stream_name], before[stream_name], "map stream is drawn from")
		else:
			assert_eq(after[stream_name], before[stream_name], "stream %s untouched" % stream_name)


func test_act_is_stored() -> void:
	var act_map := MapGenerator.generate(_db, RngService.new(3), 2)
	assert_eq(act_map.act, 2)


# ---------------------------------------------------------------- shape

func test_ids_follow_floor_then_column_order() -> void:
	for act_map: ActMap in _maps.slice(0, 20):
		var count := act_map.nodes.size()
		for node_id: int in count:
			assert_true(act_map.nodes.has(node_id), "ids run from 0 without gaps")
		var cells: Dictionary[Vector2i, bool] = {}
		for node_id: int in range(1, count):
			var a := act_map.node(node_id - 1)
			var b := act_map.node(node_id)
			var ordered := a.floor_number < b.floor_number or (a.floor_number == b.floor_number and a.column < b.column)
			assert_true(ordered, "node %d comes before node %d" % [node_id - 1, node_id])
		for map_node: MapNode in act_map.nodes.values():
			var cell := Vector2i(map_node.column, map_node.floor_number)
			assert_false(cells.has(cell), "one node per grid cell")
			cells[cell] = true


func test_every_node_is_on_the_grid() -> void:
	var columns := int(_map_config["columns"])
	for act_map: ActMap in _maps:
		for map_node: MapNode in act_map.nodes.values():
			assert_between(map_node.column, 0, columns - 1)
			if map_node.id == act_map.boss_node_id:
				continue
			assert_between(map_node.floor_number, 1, _floors())


func test_edges_climb_one_floor_to_a_neighbouring_column() -> void:
	for act_map: ActMap in _maps:
		for map_node: MapNode in act_map.nodes.values():
			var seen: Dictionary[int, bool] = {}
			for next_id: int in map_node.next:
				assert_false(seen.has(next_id), "no duplicate edge from %d to %d" % [map_node.id, next_id])
				seen[next_id] = true
				var child := act_map.node(next_id)
				assert_not_null(child, "edge leads to a real node")
				if child == null:
					continue
				if next_id == act_map.boss_node_id:
					assert_eq(map_node.floor_number, _floors(), "only the last floor links to the boss")
					continue
				assert_eq(child.floor_number, map_node.floor_number + 1)
				assert_lt(absi(child.column - map_node.column), 2, "edge goes to the same or a neighbouring column")


func test_every_node_is_reachable_and_reaches_the_boss() -> void:
	for act_map: ActMap in _maps:
		var reached: Dictionary[int, bool] = {}
		var queue: Array[MapNode] = act_map.next_nodes(-1)
		while not queue.is_empty():
			var current: MapNode = queue.pop_back()
			if reached.has(current.id):
				continue
			reached[current.id] = true
			queue.append_array(act_map.next_nodes(current.id))
		assert_eq(reached.size(), act_map.nodes.size(), "every node is reachable from floor 1")

		var parents := _parents(act_map)
		var reaches_boss: Dictionary[int, bool] = {}
		var back: Array[int] = [act_map.boss_node_id]
		while not back.is_empty():
			var node_id: int = back.pop_back()
			if reaches_boss.has(node_id):
				continue
			reaches_boss[node_id] = true
			for parent_id: int in parents.get(node_id, []):
				back.append(parent_id)
		assert_eq(reaches_boss.size(), act_map.nodes.size(), "every node can reach the boss")


func test_only_the_boss_is_a_dead_end() -> void:
	for act_map: ActMap in _maps:
		for map_node: MapNode in act_map.nodes.values():
			if map_node.id == act_map.boss_node_id:
				assert_true(map_node.next.is_empty(), "boss leads nowhere")
			else:
				assert_false(map_node.next.is_empty(), "node %d leads on" % map_node.id)


func test_node_counts_are_sensible() -> void:
	var paths := int(_map_config["paths"])
	for act_map: ActMap in _maps:
		for floor_number: int in range(1, _floors() + 1):
			var count := act_map.nodes_on_floor(floor_number).size()
			assert_between(count, 1, paths, "floor %d node count" % floor_number)
		assert_between(act_map.nodes.size(), _floors() + 1, paths * _floors() + 1)


func test_floor_one_always_offers_a_choice() -> void:
	for act_map: ActMap in _maps:
		assert_gt(act_map.start_nodes().size(), 1, "the first two paths start in different columns")
	# With only two paths, floor 1 has exactly two nodes every time.
	var db := _test_db({
		"floors": 4, "columns": 3, "paths": 2, "boss_floor": 5,
		"fixed_floors": {}, "weights": {"job": 1}, "min_floor": {}, "no_repeat_types": [],
	})
	for seed_value: int in 200:
		var act_map := MapGenerator.generate(db, RngService.new(seed_value), 1)
		assert_eq(act_map.start_nodes().size(), 2, "seed %d" % seed_value)


func test_edges_never_cross() -> void:
	var diagonals := 0
	for act_map: ActMap in _maps:
		var edges_by_floor: Dictionary[int, Array] = {}
		for map_node: MapNode in act_map.nodes.values():
			for next_id: int in map_node.next:
				if next_id == act_map.boss_node_id:
					continue
				if not edges_by_floor.has(map_node.floor_number):
					edges_by_floor[map_node.floor_number] = []
				var edge := Vector2i(map_node.column, act_map.node(next_id).column)
				edges_by_floor[map_node.floor_number].append(edge)
				if edge.x != edge.y:
					diagonals += 1
		for floor_number: int in edges_by_floor:
			var edges: Array = edges_by_floor[floor_number]
			for i: int in edges.size():
				for j: int in range(i + 1, edges.size()):
					var a: Vector2i = edges[i]
					var b: Vector2i = edges[j]
					var crossed := (a.x < b.x and a.y > b.y) or (a.x > b.x and a.y < b.y)
					assert_false(crossed, "floor %d edges %s and %s cross" % [floor_number, a, b])
	# About two sideways steps for every three floors of each map (scaled by the floor count in run.json).
	assert_gt(diagonals, floori(MANY_SEEDS * _floors() * 2 / 3.0), "paths still move sideways")


# ---------------------------------------------------------------- room types

func test_fixed_floors_and_boss() -> void:
	for act_map: ActMap in _maps:
		for floor_key: Variant in _map_config["fixed_floors"]:
			var floor_number := int(str(floor_key))
			var expected := _fixed_type(floor_number)
			for map_node: MapNode in act_map.nodes_on_floor(floor_number):
				assert_eq(map_node.type, expected, "floor %d is %s" % [floor_number, expected])
		var bosses := act_map.nodes_on_floor(_boss_floor())
		assert_eq(bosses.size(), 1, "one boss node")
		assert_eq(bosses[0].id, act_map.boss_node_id)
		assert_eq(bosses[0].type, &"boss")
		@warning_ignore("integer_division")
		assert_eq(bosses[0].column, int(_map_config["columns"]) / 2)
		for map_node: MapNode in act_map.nodes_on_floor(_floors()):
			assert_eq(map_node.next.size(), 1, "last floor links only to the boss")
			assert_true(map_node.next.has(act_map.boss_node_id), "last floor links to the boss")
		var boss_count := 0
		for map_node: MapNode in act_map.nodes.values():
			if map_node.type == &"boss":
				boss_count += 1
		assert_eq(boss_count, 1, "boss type appears once")


func test_spec_fixed_floor_structure() -> void:
	# The spec's shape for the fixed floors, guarding run.json against drifting from it without pinning
	# the floor numbers: a Job first, a Bonus somewhere between, a Tea Break last, then the Boss.
	assert_eq(_fixed_type(1), &"job")
	var bonus_floors: Array[int] = []
	for floor_number: int in range(2, _floors()):
		if _fixed_type(floor_number) == &"bonus":
			bonus_floors.append(floor_number)
	assert_eq(bonus_floors.size(), 1, "one Bonus floor between the first and last floors")
	assert_eq(_fixed_type(_floors()), &"tea_break")
	assert_eq(_boss_floor(), _floors() + 1)


func test_types_respect_min_floor() -> void:
	var min_floor: Dictionary = _map_config["min_floor"]
	assert_true(min_floor.has("hard_job") and min_floor.has("tea_break"), "run.json sets min floors")
	for act_map: ActMap in _maps:
		for map_node: MapNode in act_map.nodes.values():
			var type_key := String(map_node.type)
			if not min_floor.has(type_key) or _fixed_type(map_node.floor_number) != &"":
				continue
			assert_true(map_node.floor_number >= int(min_floor[type_key]),
					"%s on floor %d is below its min floor" % [type_key, map_node.floor_number])


func test_no_repeat_types_never_follow_themselves() -> void:
	var no_repeat := _no_repeat()
	assert_false(no_repeat.is_empty())
	for act_map: ActMap in _maps:
		for map_node: MapNode in act_map.nodes.values():
			if not no_repeat.has(map_node.type):
				continue
			for next_id: int in map_node.next:
				assert_ne(act_map.node(next_id).type, map_node.type,
						"%s follows %s (node %d)" % [map_node.type, map_node.type, map_node.id])


func test_only_known_types_appear() -> void:
	for act_map: ActMap in _maps:
		for map_node: MapNode in act_map.nodes.values():
			assert_has(MapNode.TYPES, map_node.type)


func test_type_distribution_roughly_follows_weights() -> void:
	# Floors where every weighted type is allowed and neither a fixed floor nor the floor before one.
	var weights: Dictionary = _map_config["weights"]
	var min_floor: Dictionary = _map_config["min_floor"]
	var lowest := 1
	for key: Variant in min_floor:
		lowest = maxi(lowest, int(min_floor[key]))
	var counts: Dictionary[StringName, int] = {}
	var total := 0
	for act_map: ActMap in _maps:
		for map_node: MapNode in act_map.nodes.values():
			var floor_number := map_node.floor_number
			if floor_number < lowest or floor_number > _floors():
				continue
			if _fixed_type(floor_number) != &"" or _fixed_type(floor_number + 1) != &"":
				continue
			counts[map_node.type] = counts.get(map_node.type, 0) + 1
			total += 1
	var weight_total := 0
	for key: Variant in weights:
		weight_total += int(weights[key])
	assert_gt(total, 500, "enough samples")
	for key: Variant in weights:
		var type_name := StringName(str(key))
		var expected := float(weights[key]) / float(weight_total)
		var actual := float(counts.get(type_name, 0)) / float(total)
		# No-repeat bans move a little weight to the other types, so the bounds are loose.
		assert_between(actual, expected * 0.6, expected * 1.4 + 0.02,
				"%s share %.3f vs weight share %.3f" % [type_name, actual, expected])


# ---------------------------------------------------------------- ActMap API

func test_to_dict_round_trips() -> void:
	for act_map: ActMap in _maps.slice(0, 10):
		var data := act_map.to_dict()
		var copy := ActMap.from_dict(data)
		assert_eq(JSON.stringify(copy.to_dict()), JSON.stringify(data))
		assert_eq_deep(copy.to_dict(), data)
		assert_eq(copy.boss_node_id, act_map.boss_node_id)
		# Through JSON text too, as a save game would do (numbers come back as floats).
		var parsed: Variant = JSON.parse_string(JSON.stringify(data))
		var from_text := ActMap.from_dict(parsed)
		assert_eq(JSON.stringify(from_text.to_dict()), JSON.stringify(data))


func test_next_nodes_before_first_move_are_floor_one() -> void:
	for act_map: ActMap in _maps.slice(0, 10):
		var starts := act_map.next_nodes(-1)
		assert_eq(starts.size(), act_map.nodes_on_floor(1).size())
		for map_node: MapNode in starts:
			assert_eq(map_node.floor_number, 1)


# ---------------------------------------------------------------- data-driven

func test_reads_its_numbers_from_config() -> void:
	var db := _test_db({
		"floors": 5, "columns": 4, "paths": 3, "boss_floor": 6,
		"fixed_floors": {"1": "bonus"}, "weights": {"gossip": 1},
		"min_floor": {}, "no_repeat_types": [],
	})
	var act_map := MapGenerator.generate(db, RngService.new(11), 1)
	var boss := act_map.node(act_map.boss_node_id)
	assert_eq(boss.floor_number, 6)
	assert_eq(boss.column, 2)
	for map_node: MapNode in act_map.nodes.values():
		if map_node.id == act_map.boss_node_id:
			continue
		assert_between(map_node.column, 0, 3)
		assert_between(map_node.floor_number, 1, 5)
		var expected: StringName = &"bonus" if map_node.floor_number == 1 else &"gossip"
		assert_eq(map_node.type, expected)
	assert_between(act_map.nodes_on_floor(1).size(), 1, 3)


func test_banned_pick_falls_back_to_job() -> void:
	var db := _test_db({
		"floors": 6, "columns": 3, "paths": 2, "boss_floor": 7,
		"fixed_floors": {"1": "job"}, "weights": {"supply_room": 1},
		"min_floor": {}, "no_repeat_types": ["supply_room"],
	})
	var act_map := MapGenerator.generate(db, RngService.new(5), 1)
	# Floor 2 follows Jobs, so it is a Supply Room; floor 3 can't repeat it and falls back to Job.
	for floor_number: int in range(1, 7):
		var expected: StringName = &"supply_room" if floor_number % 2 == 0 else &"job"
		for map_node: MapNode in act_map.nodes_on_floor(floor_number):
			assert_eq(map_node.type, expected, "floor %d" % floor_number)


func test_min_floor_from_config_is_respected() -> void:
	var db := _test_db({
		"floors": 8, "columns": 5, "paths": 4, "boss_floor": 9,
		"fixed_floors": {}, "weights": {"hard_job": 1, "gossip": 1},
		"min_floor": {"hard_job": 5}, "no_repeat_types": [],
	})
	for seed_value: int in 10:
		var act_map := MapGenerator.generate(db, RngService.new(seed_value), 1)
		for map_node: MapNode in act_map.nodes.values():
			if map_node.type == &"hard_job":
				assert_true(map_node.floor_number >= 5, "hard_job on floor %d" % map_node.floor_number)

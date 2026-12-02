class_name EnemyDef
extends RefCounted
## An enemy, loaded from data/enemies.json (spec 11).

const AI_TYPES: Array[StringName] = [&"weighted", &"sequence"]

var id: StringName
var name: String = ""
var trouble_min: int = 1
var trouble_max: int = 1
## Passive statuses at spawn: status id to stacks.
var statuses: Dictionary[StringName, int] = {}
var moves: Dictionary[StringName, EnemyMove] = {}
## Move ids in data order, so weighted picks iterate deterministically.
var move_order: Array[StringName] = []
var ai_type: StringName = &"weighted"
## Weighted AI: the most times one move may repeat in a row. 0 means no limit.
var max_repeat: int = 0
## Move always used on the first turn, if set.
var first_move: StringName = &""
## Sequence AI: the cycle of move ids.
var order: Array[StringName] = []


static func from_dict(data: Dictionary) -> EnemyDef:
	var enemy := EnemyDef.new()
	enemy.id = StringName(str(data.get("id", "")))
	enemy.name = str(data.get("name", ""))
	var trouble: Variant = data.get("trouble", [1, 1])
	if trouble is Array and (trouble as Array).size() == 2:
		enemy.trouble_min = int(trouble[0])
		enemy.trouble_max = int(trouble[1])
	var raw_statuses: Variant = data.get("statuses", {})
	if raw_statuses is Dictionary:
		for status_id: Variant in raw_statuses:
			enemy.statuses[StringName(str(status_id))] = int(raw_statuses[status_id])
	var raw_moves: Variant = data.get("moves", [])
	if raw_moves is Array:
		for raw: Variant in raw_moves:
			if raw is Dictionary:
				var move := EnemyMove.from_dict(raw)
				enemy.moves[move.id] = move
				enemy.move_order.append(move.id)
	var ai: Variant = data.get("ai", {})
	if ai is Dictionary:
		enemy.ai_type = StringName(str(ai.get("type", "weighted")))
		enemy.max_repeat = int(ai.get("max_repeat", 0))
		enemy.first_move = StringName(str(ai.get("first", "")))
		var raw_order: Variant = ai.get("order", [])
		if raw_order is Array:
			for move_id: Variant in raw_order:
				enemy.order.append(StringName(str(move_id)))
	return enemy

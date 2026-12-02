class_name MapNode
extends RefCounted
## One room on an act map (spec 13.2).

const TYPES: Array[StringName] = [&"job", &"hard_job", &"boss", &"tea_break", &"supply_room", &"gossip", &"bonus"]

var id: int = 0
## 1 is the first floor. The Boss Job sits on boss_floor.
var floor_number: int = 1
var column: int = 0
var type: StringName = &"job"
## Ids of the nodes on the next floor that this node leads to.
var next: Array[int] = []


func to_dict() -> Dictionary:
	return {"id": id, "floor": floor_number, "column": column, "type": String(type), "next": next.duplicate()}


static func from_dict(data: Dictionary) -> MapNode:
	var node := MapNode.new()
	node.id = int(data.get("id", 0))
	node.floor_number = int(data.get("floor", 1))
	node.column = int(data.get("column", 0))
	node.type = StringName(str(data.get("type", "job")))
	var raw_next: Variant = data.get("next", [])
	if raw_next is Array:
		for next_id: Variant in raw_next:
			node.next.append(int(next_id))
	return node

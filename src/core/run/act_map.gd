class_name ActMap
extends RefCounted
## The branching map of one act (spec 13.2). Built by MapGenerator; read by RunEngine and the UI.

var act: int = 1
var nodes: Dictionary[int, MapNode] = {}
var boss_node_id: int = -1


func node(node_id: int) -> MapNode:
	return nodes.get(node_id)


## Nodes on floor 1, where the team may start.
func start_nodes() -> Array[MapNode]:
	var out: Array[MapNode] = []
	for map_node: MapNode in nodes.values():
		if map_node.floor_number == 1:
			out.append(map_node)
	out.sort_custom(func(a: MapNode, b: MapNode) -> bool: return a.column < b.column)
	return out


## Nodes reachable in one step from node_id; floor-1 nodes when node_id is -1 (before the first move).
func next_nodes(node_id: int) -> Array[MapNode]:
	if node_id < 0:
		return start_nodes()
	var out: Array[MapNode] = []
	var current := node(node_id)
	if current == null:
		return out
	for next_id: int in current.next:
		if nodes.has(next_id):
			out.append(nodes[next_id])
	return out


func nodes_on_floor(floor_number: int) -> Array[MapNode]:
	var out: Array[MapNode] = []
	for map_node: MapNode in nodes.values():
		if map_node.floor_number == floor_number:
			out.append(map_node)
	out.sort_custom(func(a: MapNode, b: MapNode) -> bool: return a.column < b.column)
	return out


func to_dict() -> Dictionary:
	var list: Array[Dictionary] = []
	var ids: Array[int] = []
	for node_id: int in nodes:
		ids.append(node_id)
	ids.sort()
	for node_id: int in ids:
		list.append(nodes[node_id].to_dict())
	return {"act": act, "boss_node_id": boss_node_id, "nodes": list}


static func from_dict(data: Dictionary) -> ActMap:
	var act_map := ActMap.new()
	act_map.act = int(data.get("act", 1))
	act_map.boss_node_id = int(data.get("boss_node_id", -1))
	var raw_nodes: Variant = data.get("nodes", [])
	if raw_nodes is Array:
		for raw: Variant in raw_nodes:
			if raw is Dictionary:
				var map_node := MapNode.from_dict(raw)
				act_map.nodes[map_node.id] = map_node
	return act_map

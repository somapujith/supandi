class_name Combatant
extends RefCounted
## Shared state of heroes and enemies. hp is Job Security for heroes and Trouble for enemies.

var index: int = 0
var display_name: String = ""
var hp: int = 0
var max_hp: int = 0
## Block. Absorbs Progress or Pressure first (spec 5.4).
var cool_head: int = 0
## Status id to stacks. A status with 0 stacks is removed.
var statuses: Dictionary[StringName, int] = {}
## Statuses gained during the current enemy turn. They skip this round's round_end tick (spec 9).
var fresh_statuses: Dictionary[StringName, bool] = {}


func is_alive() -> bool:
	return hp > 0


func stacks(status_id: StringName) -> int:
	return int(statuses.get(status_id, 0))


func is_hero() -> bool:
	return false


## Reference used in events: {"side": "hero" or "enemy", "index": n}.
func ref() -> Dictionary:
	return {"side": "hero" if is_hero() else "enemy", "index": index}

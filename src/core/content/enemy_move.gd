class_name EnemyMove
extends RefCounted
## One Demand an enemy can make (spec 11).

var id: StringName
var name: String = ""
## Shown to players: attack, defend, buff, debuff, mishap, or combinations joined by "_".
var intent: StringName
var weight: int = 1
var effects: Array[Dictionary] = []


static func from_dict(data: Dictionary) -> EnemyMove:
	var move := EnemyMove.new()
	move.id = StringName(str(data.get("id", "")))
	move.name = str(data.get("name", ""))
	move.intent = StringName(str(data.get("intent", "")))
	move.weight = int(data.get("weight", 1))
	move.effects = EffectData.to_effects(data.get("effects", []))
	return move

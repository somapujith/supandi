class_name EncounterDef
extends RefCounted
## A group of enemies for one Job, loaded from data/encounters.json (spec 12).

const TIERS: Array[StringName] = [&"normal", &"hard", &"boss"]

var id: StringName
var act: int = 1
var tier: StringName = &"normal"
var enemies: Array[StringName] = []


static func from_dict(data: Dictionary) -> EncounterDef:
	var encounter := EncounterDef.new()
	encounter.id = StringName(str(data.get("id", "")))
	encounter.act = int(data.get("act", 1))
	encounter.tier = StringName(str(data.get("tier", "normal")))
	var raw_enemies: Variant = data.get("enemies", [])
	if raw_enemies is Array:
		for enemy_id: Variant in raw_enemies:
			encounter.enemies.append(StringName(str(enemy_id)))
	return encounter

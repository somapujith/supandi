class_name SnackDef
extends RefCounted
## A single-use item, loaded from data/snacks.json (spec 14). Used in combat with no Energy cost.

var id: StringName
var name: String = ""
var rarity: StringName
var price: int = 0
var text: String = ""
var effects: Array[Dictionary] = []
var needs_target: bool = false


static func from_dict(data: Dictionary) -> SnackDef:
	var snack := SnackDef.new()
	snack.id = StringName(str(data.get("id", "")))
	snack.name = str(data.get("name", ""))
	snack.rarity = StringName(str(data.get("rarity", "")))
	snack.price = int(data.get("price", 0))
	snack.text = str(data.get("text", ""))
	snack.effects = EffectData.to_effects(data.get("effects", []))
	snack.needs_target = EffectData.needs_chosen_enemy(snack.effects)
	return snack

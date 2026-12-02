class_name PerkDef
extends RefCounted
## An always-on team bonus, loaded from data/perks.json (spec 14).

var id: StringName
var name: String = ""
var rarity: StringName
var price: int = 0
var text: String = ""
## Status given to every hero at the start of each Job, or empty.
var status: StringName = &""
## Job Security each living hero recovers after a won fight.
var heal_after_job: int = 0
## Extra Pay from fight rewards, in percent.
var pay_bonus_percent: int = 0


static func from_dict(data: Dictionary) -> PerkDef:
	var perk := PerkDef.new()
	perk.id = StringName(str(data.get("id", "")))
	perk.name = str(data.get("name", ""))
	perk.rarity = StringName(str(data.get("rarity", "")))
	perk.price = int(data.get("price", 0))
	perk.text = str(data.get("text", ""))
	perk.status = StringName(str(data.get("status", "")))
	perk.heal_after_job = int(data.get("heal_after_job", 0))
	perk.pay_bonus_percent = int(data.get("pay_bonus_percent", 0))
	return perk

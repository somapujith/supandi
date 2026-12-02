class_name HeroDef
extends RefCounted
## A hero archetype, loaded from data/heroes.json (spec 10).

var id: StringName
var name: String = ""
var job_security: int = 0
## Status id given at the start of every Job.
var hero_trait: StringName = &""
## Starting deck as card ids. A "+" suffix means upgraded.
var deck: Array[StringName] = []


static func from_dict(data: Dictionary) -> HeroDef:
	var hero := HeroDef.new()
	hero.id = StringName(str(data.get("id", "")))
	hero.name = str(data.get("name", ""))
	hero.job_security = int(data.get("job_security", 0))
	hero.hero_trait = StringName(str(data.get("trait", "")))
	var raw_deck: Variant = data.get("deck", [])
	if raw_deck is Array:
		for card_id: Variant in raw_deck:
			hero.deck.append(StringName(str(card_id)))
	return hero

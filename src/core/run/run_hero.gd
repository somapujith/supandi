class_name RunHero
extends RefCounted
## One hero between Jobs (spec 13.1): deck, Job Security and Snack slots, carried from node to node.

var hero_id: StringName
## Card ids. A "+" suffix means upgraded.
var deck: Array[StringName] = []
## 0 means the hero is out.
var job_security: int = 0
var max_job_security: int = 0
## Snack ids in the hero's slots.
var snacks: Array[StringName] = []


## A fresh hero: starter deck and full Job Security.
static func create(db: ContentDb, id: StringName) -> RunHero:
	var hero_def: HeroDef = db.heroes[id]
	var hero := RunHero.new()
	hero.hero_id = id
	hero.deck = hero_def.deck.duplicate()
	hero.max_job_security = hero_def.job_security
	hero.job_security = hero_def.job_security
	return hero


func is_out() -> bool:
	return job_security <= 0


## What the hero brings into a Job. perk_statuses maps status id to stacks (from the team's Perks).
func to_loadout(perk_statuses: Dictionary[StringName, int]) -> HeroLoadout:
	var loadout := HeroLoadout.new()
	loadout.hero_id = hero_id
	loadout.deck = deck.duplicate()
	loadout.job_security = job_security
	loadout.max_job_security = max_job_security
	loadout.statuses = perk_statuses.duplicate()
	loadout.snacks = snacks.duplicate()
	return loadout


func to_dict() -> Dictionary:
	return {
		"hero_id": String(hero_id),
		"deck": _names_to_strings(deck),
		"job_security": job_security,
		"max_job_security": max_job_security,
		"snacks": _names_to_strings(snacks),
	}


static func from_dict(data: Dictionary) -> RunHero:
	var hero := RunHero.new()
	hero.hero_id = StringName(str(data.get("hero_id", "")))
	hero.deck = _strings_to_names(data.get("deck", []))
	hero.job_security = int(data.get("job_security", 0))
	hero.max_job_security = int(data.get("max_job_security", 0))
	hero.snacks = _strings_to_names(data.get("snacks", []))
	return hero


static func _names_to_strings(names: Array[StringName]) -> Array[String]:
	var out: Array[String] = []
	for item: StringName in names:
		out.append(String(item))
	return out


static func _strings_to_names(raw: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if raw is Array:
		for item: Variant in raw:
			out.append(StringName(str(item)))
	return out

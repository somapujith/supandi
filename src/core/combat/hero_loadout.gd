class_name HeroLoadout
extends RefCounted
## What a hero brings into a Job: which hero, their deck and their current Job Security.

var hero_id: StringName
## Card ids. A "+" suffix means upgraded.
var deck: Array[StringName] = []
## -1 means full Job Security.
var job_security: int = -1


static func starter(db: ContentDb, id: StringName) -> HeroLoadout:
	var loadout := HeroLoadout.new()
	loadout.hero_id = id
	loadout.deck = db.heroes[id].deck.duplicate()
	return loadout

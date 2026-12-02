class_name HeroLoadout
extends RefCounted
## What a hero brings into a Job: which hero, their deck and their current Job Security.

var hero_id: StringName
## Card ids. A "+" suffix means upgraded.
var deck: Array[StringName] = []
## -1 means full Job Security.
var job_security: int = -1
## Max Job Security; -1 means the hero's base value. Events can raise it.
var max_job_security: int = -1
## Extra statuses at the start of the Job (Perks), status id to stacks.
var statuses: Dictionary[StringName, int] = {}
## Snack ids in the hero's slots.
var snacks: Array[StringName] = []


static func starter(db: ContentDb, id: StringName) -> HeroLoadout:
	var loadout := HeroLoadout.new()
	loadout.hero_id = id
	loadout.deck = db.heroes[id].deck.duplicate()
	return loadout

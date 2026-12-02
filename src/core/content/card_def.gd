class_name CardDef
extends RefCounted
## One card's rules, loaded from data/cards/*.json (spec 6). Treat as read-only after loading.

var id: StringName
var name: String = ""
var hero: StringName
var type: StringName
var rarity: StringName
## -1 means unplayable.
var cost: int = 0
## Literal (N): N > 0 means numbers are doubled and N Mishaps are added (spec 8).
var literal: int = 0
var keywords: Array[StringName] = []
var text: String = ""
var effects: Array[Dictionary] = []
var needs_target: bool = false
var is_upgraded: bool = false
## The raw JSON, kept so the upgraded form can be built from it.
var source: Dictionary = {}


static func from_dict(data: Dictionary) -> CardDef:
	var card := CardDef.new()
	card.source = data.duplicate(true)
	card.id = StringName(str(data.get("id", "")))
	card.name = str(data.get("name", ""))
	card.hero = StringName(str(data.get("hero", "")))
	card.type = StringName(str(data.get("type", "")))
	card.rarity = StringName(str(data.get("rarity", "")))
	card.cost = int(data.get("cost", 0))
	card.literal = int(data.get("literal", 0))
	card.text = str(data.get("text", ""))
	var raw_keywords: Variant = data.get("keywords", [])
	if raw_keywords is Array:
		for keyword: Variant in raw_keywords:
			card.keywords.append(StringName(str(keyword)))
	card.effects = EffectData.to_effects(data.get("effects", []))
	card.needs_target = EffectData.needs_chosen_enemy(card.effects)
	return card


func can_upgrade() -> bool:
	return not is_upgraded and source.get("upgrade", {}) is Dictionary and not (source.get("upgrade", {}) as Dictionary).is_empty()


## The upgraded form: the "upgrade" overrides merged over the base data.
func upgraded() -> CardDef:
	if not can_upgrade():
		return self
	var merged: Dictionary = source.duplicate(true)
	var overrides: Dictionary = source["upgrade"]
	for key: Variant in overrides:
		merged[key] = overrides[key]
	merged.erase("upgrade")
	var card := CardDef.from_dict(merged)
	card.is_upgraded = true
	card.name = name + "+"
	return card


func has_keyword(keyword: StringName) -> bool:
	return keywords.has(keyword)


func is_playable() -> bool:
	return cost >= 0

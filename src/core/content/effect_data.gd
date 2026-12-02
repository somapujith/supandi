class_name EffectData
extends RefCounted
## Helpers for effect lists: the data-driven ops on cards, Demands and status triggers (spec 16.3).

const KNOWN_OPS: Array[StringName] = [
	&"progress", &"pressure", &"cool_head", &"strip_cool_head", &"draw", &"gain_energy",
	&"apply_status", &"remove_status", &"halve_status", &"spend_status", &"add_mishap",
	&"gain_sorry", &"fill_sorry", &"clean_up", &"scheme", &"advance_schemes", &"cancel_demand",
]
const TARGETS: Array[StringName] = [
	&"self", &"enemy", &"hero", &"all_enemies", &"all_heroes", &"random_enemy", &"random_hero",
]
const PILES: Array[StringName] = [&"hand", &"draw", &"discard"]
const AMOUNT_TOKENS: Array[String] = ["$stacks", "$spent"]
const BONUS_SOURCES: Array[String] = ["mishaps_in_hand", "mishaps_in_piles", "spent"]
## Keys whose value is a nested effect list.
const NESTED_KEYS: Array[String] = ["effects", "then", "else", "per_card", "on_defeat"]


## Converts raw JSON (an Array of Dictionaries) into a typed effect list. Anything else is dropped.
static func to_effects(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw is Array:
		for item: Variant in raw:
			if item is Dictionary:
				out.append(item)
	return out


static func op_of(effect: Dictionary) -> StringName:
	return StringName(str(effect.get("op", "")))


## True when any effect, nested or not, aims at the chosen enemy, so the card needs a target.
static func needs_chosen_enemy(effects: Array[Dictionary]) -> bool:
	for effect: Dictionary in effects:
		if str(effect.get("target", "")) == "enemy":
			return true
		for key: String in NESTED_KEYS:
			if effect.has(key) and needs_chosen_enemy(to_effects(effect[key])):
				return true
	return false


## Deep copy with the numbers of the listed ops multiplied (Literal, spec 8).
## Token amounts such as "$stacks" get an "amount_mult" instead.
static func literalize(effects: Array[Dictionary], multiplier: int, ops: Array[StringName]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for effect: Dictionary in effects:
		var copy: Dictionary = effect.duplicate(true)
		if ops.has(op_of(copy)):
			if copy.has("amount"):
				if copy["amount"] is String:
					copy["amount_mult"] = int(copy.get("amount_mult", 1)) * multiplier
				else:
					copy["amount"] = int(copy["amount"]) * multiplier
			if copy.has("bonus_per"):
				copy["bonus_per"] = int(copy["bonus_per"]) * multiplier
		for key: String in NESTED_KEYS:
			if copy.has(key):
				copy[key] = literalize(to_effects(copy[key]), multiplier, ops)
		out.append(copy)
	return out


## Deep copy with amount tokens replaced by fixed numbers. Used when an effect list is stored
## for later (a Scheme), so the numbers are fixed at the moment it was created.
static func bake(effects: Array[Dictionary], tokens: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for effect: Dictionary in effects:
		var copy: Dictionary = effect.duplicate(true)
		for key: String in ["amount", "bonus_per"]:
			if copy.has(key) and copy[key] is String and tokens.has(copy[key]):
				# A token amount may carry a Literal multiplier; fold it in, since numbers ignore it.
				var multiplier: int = int(copy.get("amount_mult", 1)) if key == "amount" else 1
				copy[key] = int(tokens[copy[key]]) * multiplier
				if key == "amount":
					copy.erase("amount_mult")
		for key: String in NESTED_KEYS:
			if copy.has(key):
				copy[key] = bake(to_effects(copy[key]), tokens)
		out.append(copy)
	return out

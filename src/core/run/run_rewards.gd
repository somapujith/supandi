class_name RunRewards
extends RefCounted
## The rewards of one won fight (spec 13.4). Claimed in any order; anything unclaimed is lost on leaving.
## Per-hero lists are indexed by the hero's index in RunEngine.heroes; heroes who are out get nothing.

## Encounter tier: "normal", "hard" or "boss".
var tier: StringName = &"normal"
var pay: int = 0
var pay_claimed: bool = false
## Per hero: the card ids offered (Array[StringName]); empty for a hero who is out.
var card_offers: Array[Array] = []
## Per hero: true once the hero took a card or skipped.
var card_done: Array[bool] = []
## Per hero: the dropped Snack id, or &"" when none dropped.
var snacks: Array[StringName] = []
var snack_claimed: Array[bool] = []
## The Perk from a Hard Job, or &"" when there is none.
var perk: StringName = &""
var perk_claimed: bool = false


## The cards offered to a hero (a typed copy).
func offers(hero_index: int) -> Array[StringName]:
	var out: Array[StringName] = []
	if hero_index >= 0 and hero_index < card_offers.size():
		for card_id: Variant in card_offers[hero_index]:
			out.append(StringName(str(card_id)))
	return out


func to_dict() -> Dictionary:
	var offers_out: Array = []
	for list: Array in card_offers:
		var names: Array[String] = []
		for card_id: Variant in list:
			names.append(str(card_id))
		offers_out.append(names)
	var snacks_out: Array[String] = []
	for snack_id: StringName in snacks:
		snacks_out.append(String(snack_id))
	return {
		"tier": String(tier),
		"pay": pay,
		"pay_claimed": pay_claimed,
		"card_offers": offers_out,
		"card_done": card_done.duplicate(),
		"snacks": snacks_out,
		"snack_claimed": snack_claimed.duplicate(),
		"perk": String(perk),
		"perk_claimed": perk_claimed,
	}


static func from_dict(data: Dictionary) -> RunRewards:
	var rewards := RunRewards.new()
	rewards.tier = StringName(str(data.get("tier", "normal")))
	rewards.pay = int(data.get("pay", 0))
	rewards.pay_claimed = bool(data.get("pay_claimed", false))
	var raw_offers: Variant = data.get("card_offers", [])
	if raw_offers is Array:
		for raw_list: Variant in raw_offers:
			var names: Array[StringName] = []
			if raw_list is Array:
				for card_id: Variant in raw_list:
					names.append(StringName(str(card_id)))
			rewards.card_offers.append(names)
	rewards.card_done = _bools(data.get("card_done", []))
	var raw_snacks: Variant = data.get("snacks", [])
	if raw_snacks is Array:
		for snack_id: Variant in raw_snacks:
			rewards.snacks.append(StringName(str(snack_id)))
	rewards.snack_claimed = _bools(data.get("snack_claimed", []))
	rewards.perk = StringName(str(data.get("perk", "")))
	rewards.perk_claimed = bool(data.get("perk_claimed", false))
	return rewards


static func _bools(raw: Variant) -> Array[bool]:
	var out: Array[bool] = []
	if raw is Array:
		for value: Variant in raw:
			out.append(bool(value))
	return out

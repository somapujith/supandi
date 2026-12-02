class_name RunEffects
extends RefCounted
## Runs the run-level ops of Office Gossip options (spec 13.6, EventDef.RUN_OPS) on a RunEngine.
## Ops that touch heroes apply to every hero still in the run. Random picks use the "loot" stream.
## Every change goes through RunEngine's rule functions, so each one emits a RunEvent.

const STREAM := &"loot"


static func apply(run: RunEngine, effects: Array[Dictionary]) -> void:
	for effect: Dictionary in effects:
		apply_one(run, effect)


static func apply_one(run: RunEngine, effect: Dictionary) -> void:
	var amount := int(effect.get("amount", 0))
	match EffectData.op_of(effect):
		&"gain_pay":
			run.change_pay(amount, &"event")
		&"lose_pay":
			run.change_pay(-amount, &"event")
		&"heal":
			for i: int in run.living_hero_indices():
				var hero := run.heroes[i]
				var heal := amount if effect.has("amount") else RunEngine.percent_of(hero.max_job_security, int(effect.get("percent", 0)))
				run.heal_hero(i, heal, &"event")
		&"lose_job_security":
			for i: int in run.living_hero_indices():
				run.set_job_security(i, run.heroes[i].job_security - amount, &"event")
		&"gain_max_job_security":
			for i: int in run.living_hero_indices():
				run.raise_max_job_security(i, amount, &"event")
		&"add_card":
			for i: int in run.living_hero_indices():
				var card_id := StringName(str(effect["card"])) if effect.has("card") \
						else run.random_card_of_rarity(i, StringName(str(effect.get("rarity", ""))), STREAM)
				if card_id != &"":
					run.add_card(i, card_id, &"event")
		&"upgrade_random":
			for i: int in run.living_hero_indices():
				var candidates := run.upgradable_indices(i)
				for _n: int in amount:
					var picked := run.rng.pick_index(STREAM, candidates.size())
					if picked < 0:
						break
					run.upgrade_deck_card(i, candidates[picked], &"event")
					candidates.remove_at(picked)
		&"remove_mishaps":
			for i: int in run.living_hero_indices():
				var deck := run.heroes[i].deck
				for deck_index: int in range(deck.size() - 1, -1, -1):
					var card := run.db.card_def(deck[deck_index])
					if card != null and card.type == &"mishap":
						run.remove_deck_card(i, deck_index, &"event")
		&"add_deck_mishap":
			var mishap_id := StringName(str(effect.get("card", run.db.config_name("mishap_card"))))
			for i: int in run.living_hero_indices():
				for _n: int in int(effect.get("amount", 1)):
					run.add_card(i, mishap_id, &"event")
		&"gain_perk":
			var perk_id := StringName(str(effect["perk"])) if effect.has("perk") else run.random_unowned_perk(STREAM)
			if perk_id != &"":
				run.gain_perk(perk_id, &"event")
		&"gain_snack":
			for i: int in run.living_hero_indices():
				for _n: int in int(effect.get("amount", 1)):
					if not run.has_free_slot(i):
						break
					var snack_id := StringName(str(effect["snack"])) if effect.has("snack") else run.random_snack(STREAM)
					run.give_snack(i, snack_id, &"event")
		_:
			push_error("RunEffects: unknown run op '%s'" % EffectData.op_of(effect))

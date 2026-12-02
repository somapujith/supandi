extends GutTest
## The Crow's mechanics (spec 10.4): Magpie, Shiny spending, Cool Head stealing, multi-hits and Powers.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
const DUMMY_TROUBLE := 999
const POKE := 5


## A card's rules as loaded ("+" gives the upgraded form). Tuning numbers are read from here,
## so rebalancing the data does not break the tests.
func _def(card_id: String) -> CardDef:
	return Fixture.db().card_def(StringName(card_id))


## The amount of one of a card's effects.
func _amount(card_id: String, effect_index: int = 0) -> int:
	return int(_def(card_id).effects[effect_index]["amount"])


## The amount of the first effect in one of a card's "then" lists (what spending Shiny buys).
func _then_amount(card_id: String, effect_index: int) -> int:
	var then_effects: Array = _def(card_id).effects[effect_index]["then"]
	var first: Dictionary = then_effects[0]
	return int(first["amount"])


## How many hits one of a card's effects makes.
func _hits(card_id: String, effect_index: int = 0) -> int:
	return int(_def(card_id).effects[effect_index].get("hits", 1))


## Treasure Trove's Progress for this much Shiny spent: its base plus its bonus per Shiny.
func _trove_progress(card_id: String, spent: int) -> int:
	var then_effects: Array = _def(card_id).effects[0]["then"]
	var progress: Dictionary = then_effects[0]
	return int(progress["amount"]) + int(progress["bonus_per"]) * spent


## Shiny the Magpie trait gives at the start of each Job.
func _magpie_shiny() -> int:
	var magpie: StatusDef = Fixture.db().statuses[&"magpie"]
	for trigger: StatusTrigger in magpie.triggers:
		for effect: Dictionary in trigger.effects:
			if EffectData.op_of(effect) == &"apply_status" and str(effect.get("status", "")) == "shiny":
				return int(effect["amount"])
	return 0


func _crow_job_security() -> int:
	var crow: HeroDef = Fixture.db().heroes[&"crow"]
	return crow.job_security


func _energy_per_turn() -> int:
	return Fixture.db().config_int("energy_per_turn")


## A Crow Job with an empty hand, so each test controls exactly what is played.
func _crow_job(enemy_ids: Array, seed_value: int) -> CombatEngine:
	var combat := Fixture.engine(["crow"], enemy_ids, seed_value)
	Fixture.clear_hand(combat)
	return combat


## Gives the Crow a fresh copy of a card and plays it.
func _play(combat: CombatEngine, card_id: String, target_index: int = -1) -> StringName:
	var card := Fixture.give(combat, card_id)
	return combat.play_card(0, card.uid, target_index)


## Hit events that landed on an enemy.
func _enemy_hits(events: Array[CombatEvent]) -> Array[CombatEvent]:
	var out: Array[CombatEvent] = []
	for event: CombatEvent in Fixture.of_type(events, "hit"):
		var target: Dictionary = event.data["target"]
		if str(target["side"]) == "enemy":
			out.append(event)
	return out


# ================================================================ Magpie

func test_magpie_gives_its_shiny_at_job_start() -> void:
	var magpie := _magpie_shiny()
	assert_gt(magpie, 0, "Magpie gives some Shiny")
	var combat := Fixture.engine(["crow"], ["dummy"], 201)
	var hero := combat.heroes[0]
	assert_eq(hero.stacks(&"magpie"), 1, "trait status given")
	assert_eq(hero.stacks(&"shiny"), magpie, "Magpie: start the Job with its Shiny")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), magpie, "Magpie fires once per Job, not every turn")


# ================================================================ stealing Cool Head

func test_snatch_strips_cool_head_before_its_progress_then_gains_shiny() -> void:
	var strip := _amount("crow_snatch", 0)
	var progress := _amount("crow_snatch", 1)
	var combat := _crow_job(["dummy"], 202)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	enemy.cool_head = strip + 3
	assert_eq(_play(combat, "crow_snatch", 0), CombatEngine.OK)
	# Strip down to 3, then the Progress: 3 blocked, the rest lost. Stripping after the hit would leave 999.
	assert_eq(enemy.cool_head, 0)
	assert_eq(enemy.hp, DUMMY_TROUBLE - (progress - 3))
	assert_eq(hero.stacks(&"shiny"), _magpie_shiny() + _amount("crow_snatch", 2), "gains its Shiny")
	assert_eq(hero.energy, _energy_per_turn() - _def("crow_snatch").cost, "Snatch costs its Energy")


func test_snatch_strips_only_what_the_enemy_has() -> void:
	var strip := _amount("crow_snatch", 0)
	var cool_head := maxi(1, strip - 2)
	var combat := _crow_job(["dummy"], 203)
	var enemy := combat.enemies[0]
	enemy.cool_head = cool_head
	assert_eq(_play(combat, "crow_snatch", 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 0, "up to %d: only %d to take" % [strip, cool_head])
	assert_eq(enemy.hp, DUMMY_TROUBLE - _amount("crow_snatch", 1), "the full Progress lands")


func test_upgraded_snatch_strips_and_makes_its_upgraded_amounts() -> void:
	var strip := _amount("crow_snatch+", 0)
	var progress := _amount("crow_snatch+", 1)
	var combat := _crow_job(["dummy"], 204)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	enemy.cool_head = strip + 3
	assert_eq(_play(combat, "crow_snatch+", 0), CombatEngine.OK)
	# Strip down to 3, then the Progress: 3 blocked, the rest lost.
	assert_eq(enemy.cool_head, 0)
	assert_eq(enemy.hp, DUMMY_TROUBLE - (progress - 3))
	assert_eq(hero.stacks(&"shiny"), _magpie_shiny() + _amount("crow_snatch+", 2))


func test_pilfer_strips_up_to_its_cap_and_gains_shiny() -> void:
	var cap := _amount("crow_pilfer", 0)
	var gain := _amount("crow_pilfer", 1)
	var magpie := _magpie_shiny()
	var combat := _crow_job(["dummy"], 205)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	enemy.cool_head = cap + 3
	assert_eq(_play(combat, "crow_pilfer", 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 3, "%d of %d removed" % [cap, cap + 3])
	assert_eq(enemy.hp, DUMMY_TROUBLE, "Pilfer makes no Progress")
	assert_eq(hero.stacks(&"shiny"), magpie + gain)
	enemy.cool_head = cap - 1
	assert_eq(_play(combat, "crow_pilfer", 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 0, "up to %d: only %d to take" % [cap, cap - 1])
	assert_eq(hero.stacks(&"shiny"), magpie + gain + gain)


func test_upgraded_pilfer_strips_up_to_its_upgraded_cap() -> void:
	var cap := _amount("crow_pilfer+", 0)
	var combat := _crow_job(["dummy"], 206)
	var enemy := combat.enemies[0]
	enemy.cool_head = cap + 4
	assert_eq(_play(combat, "crow_pilfer+", 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 4)
	assert_eq(combat.heroes[0].stacks(&"shiny"), _magpie_shiny() + _amount("crow_pilfer+", 1))


# ================================================================ spending Shiny

func test_show_off_spends_its_shiny_for_the_bonus_only_with_enough() -> void:
	var base := _amount("crow_show_off", 0)
	var spend := _amount("crow_show_off", 1)
	var bonus := _then_amount("crow_show_off", 1)
	# [Shiny before, total Progress, Shiny after, hits]
	var rows: Array = [
		[spend, base + bonus, 0, 2],
		[spend + 1, base + bonus, 1, 2],
		[spend - 1, base, spend - 1, 1],
		[0, base, 0, 1],
	]
	for row: Array in rows:
		var shiny_before: int = int(row[0])
		var combat := _crow_job(["dummy"], 207)
		var hero := combat.heroes[0]
		combat.set_status(hero, &"shiny", shiny_before)
		combat.take_events()
		assert_eq(_play(combat, "crow_show_off", 0), CombatEngine.OK)
		var where := "with %d Shiny" % shiny_before
		assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - int(row[1]), "Progress %s" % where)
		assert_eq(hero.stacks(&"shiny"), int(row[2]), "Shiny left %s" % where)
		assert_eq(_enemy_hits(combat.take_events()).size(), int(row[3]), "hits %s" % where)


func test_upgraded_show_off_makes_its_progress_plus_the_bonus() -> void:
	var combat := _crow_job(["dummy"], 208)
	assert_eq(_play(combat, "crow_show_off+", 0), CombatEngine.OK)
	var total := _amount("crow_show_off+", 0) + _then_amount("crow_show_off+", 1)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - total, "spent Shiny from Magpie for the bonus")
	assert_eq(combat.heroes[0].stacks(&"shiny"), _magpie_shiny() - _amount("crow_show_off+", 1))


func test_trinket_toss_does_nothing_without_shiny() -> void:
	var combat := _crow_job(["dummy"], 209)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 0)
	combat.take_events()
	var card := Fixture.give(combat, "crow_trinket_toss")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK, "still playable with 0 Shiny")
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE, "no Progress")
	assert_eq(_enemy_hits(combat.take_events()).size(), 0, "no hit at all")
	assert_eq(hero.energy, _energy_per_turn() - _def("crow_trinket_toss").cost, "costs its Energy")
	assert_true(hero.discard_pile.has(card))


func test_trinket_toss_spends_shiny_for_its_progress() -> void:
	var progress := _then_amount("crow_trinket_toss", 0)
	var upgraded_progress := _then_amount("crow_trinket_toss+", 0)
	var shiny := _magpie_shiny()
	var combat := _crow_job(["dummy"], 210)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_trinket_toss", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - progress)
	shiny -= _amount("crow_trinket_toss", 0)
	assert_eq(hero.stacks(&"shiny"), shiny)
	assert_eq(_play(combat, "crow_trinket_toss+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - progress - upgraded_progress, "upgraded Progress")
	shiny -= _amount("crow_trinket_toss+", 0)
	assert_eq(hero.stacks(&"shiny"), shiny)


func test_glint_draws_its_cards_plus_the_bonus_when_it_spends_shiny() -> void:
	var spend := _amount("crow_glint", 1)
	var combat := _crow_job(["dummy"], 211)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", spend + 1)
	assert_eq(_play(combat, "crow_glint"), CombatEngine.OK)
	assert_eq(hero.hand.size(), _amount("crow_glint", 0) + _then_amount("crow_glint", 1))
	assert_eq(hero.stacks(&"shiny"), 1, "spent exactly its Shiny")
	assert_eq(hero.energy, _energy_per_turn() - _def("crow_glint").cost, "costs its Energy")


func test_glint_without_shiny_draws_only_its_base_cards() -> void:
	var combat := _crow_job(["dummy"], 212)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 0)
	assert_eq(_play(combat, "crow_glint"), CombatEngine.OK)
	assert_eq(hero.hand.size(), _amount("crow_glint", 0))
	assert_eq(hero.stacks(&"shiny"), 0)


func test_upgraded_glint_draws_its_cards_plus_the_bonus() -> void:
	var combat := _crow_job(["dummy"], 213)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_glint+"), CombatEngine.OK)
	assert_eq(hero.hand.size(), _amount("crow_glint+", 0) + _then_amount("crow_glint+", 1))
	assert_eq(hero.stacks(&"shiny"), _magpie_shiny() - _amount("crow_glint+", 1))


func test_treasure_trove_spends_all_shiny_for_its_progress_each() -> void:
	var combat := _crow_job(["dummy"], 214)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 4)
	combat.take_events()
	assert_eq(_play(combat, "crow_treasure_trove", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _trove_progress("crow_treasure_trove", 4))
	assert_eq(hero.stacks(&"shiny"), 0, "every Shiny spent")
	assert_eq(_enemy_hits(combat.take_events()).size(), 1, "one big hit")


func test_treasure_trove_with_no_shiny_makes_no_progress() -> void:
	var combat := _crow_job(["dummy"], 215)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 0)
	combat.take_events()
	assert_eq(_play(combat, "crow_treasure_trove", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE)
	assert_eq(_enemy_hits(combat.take_events()).size(), 0, "no hit at all")
	assert_eq(hero.energy, _energy_per_turn() - _def("crow_treasure_trove").cost, "the card still costs its Energy")


func test_upgraded_treasure_trove_makes_its_upgraded_progress_per_shiny() -> void:
	var combat := _crow_job(["dummy"], 216)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 3)
	assert_eq(_play(combat, "crow_treasure_trove+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _trove_progress("crow_treasure_trove+", 3))
	assert_eq(hero.stacks(&"shiny"), 0)


# ================================================================ other skills

func test_caw_distracts_all_enemies_and_gains_shiny() -> void:
	var distracted := _amount("crow_caw", 0)
	var distracted_mult: float = Fixture.db().statuses[&"distracted"].outgoing_mult
	# Each Poke is multiplied by Distracted, then rounded down (5 x0.75 = 3.75 -> 3).
	var distracted_poke := floori(POKE * distracted_mult)
	var combat := _crow_job(["poke_dummy", "poke_dummy"], 217)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "crow_caw")
	assert_false(card.def.needs_target, "Caw! needs no chosen enemy")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.stacks(&"distracted"), distracted, "enemy %d is Distracted" % enemy.index)
	assert_eq(hero.stacks(&"shiny"), _magpie_shiny() + _amount("crow_caw", 1))
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, _crow_job_security() - 2 * distracted_poke, "each Poke is Distracted, rounded down")
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.stacks(&"distracted"), distracted - 1, "Distracted ticks down at the enemy's turn end")


func test_upgraded_caw_applies_its_distracted_and_gains_shiny() -> void:
	var combat := _crow_job(["dummy", "dummy", "dummy"], 218)
	assert_eq(_play(combat, "crow_caw+"), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.stacks(&"distracted"), _amount("crow_caw+", 0))
	assert_eq(combat.heroes[0].stacks(&"shiny"), _magpie_shiny() + _amount("crow_caw+", 1))


func test_hoard_gains_cool_head_and_shiny() -> void:
	var cool_head := _amount("crow_hoard", 0)
	var shiny := _magpie_shiny() + _amount("crow_hoard", 1)
	var combat := _crow_job(["dummy"], 219)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_hoard"), CombatEngine.OK)
	assert_eq(hero.cool_head, cool_head)
	assert_eq(hero.stacks(&"shiny"), shiny)
	assert_eq(_play(combat, "crow_hoard+"), CombatEngine.OK)
	assert_eq(hero.cool_head, cool_head + _amount("crow_hoard+", 0), "upgraded Cool Head")
	assert_eq(hero.stacks(&"shiny"), shiny + _amount("crow_hoard+", 1), "upgraded Shiny")


func test_flutter_gains_cool_head() -> void:
	var combat := _crow_job(["dummy"], 220)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_flutter"), CombatEngine.OK)
	assert_eq(hero.cool_head, _amount("crow_flutter"))
	assert_eq(_play(combat, "crow_flutter+"), CombatEngine.OK)
	assert_eq(hero.cool_head, _amount("crow_flutter") + _amount("crow_flutter+"))


# ================================================================ Powers

func test_gleaming_nest_gains_shiny_at_each_turn_start() -> void:
	var magpie := _magpie_shiny()
	var per_turn := _amount("crow_gleaming_nest")
	var combat := _crow_job(["dummy"], 221)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "crow_gleaming_nest")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - _def("crow_gleaming_nest").cost, "Gleaming Nest costs its Energy")
	assert_true(hero.powers_played.has(card), "a Power leaves the deck for the Job")
	assert_eq(hero.stacks(&"shiny"), magpie, "no Shiny until the next turn starts")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), magpie + per_turn)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), magpie + 2 * per_turn)


func test_upgraded_gleaming_nest_costs_its_upgraded_cost() -> void:
	var combat := _crow_job(["dummy"], 222)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_gleaming_nest+"), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - _def("crow_gleaming_nest+").cost)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), _magpie_shiny() + _amount("crow_gleaming_nest+"))


func test_murder_of_crows_hits_all_enemies_at_each_turn_start() -> void:
	var per_turn := _amount("crow_murder_of_crows")
	var combat := _crow_job(["dummy", "dummy"], 223)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "crow_murder_of_crows")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - _def("crow_murder_of_crows").cost, "Murder of Crows costs its Energy")
	assert_true(hero.powers_played.has(card))
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.hp, DUMMY_TROUBLE, "nothing happens until the next turn starts")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.hp, DUMMY_TROUBLE - per_turn, "turn 2 start: enemy %d hit" % enemy.index)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.hp, DUMMY_TROUBLE - 2 * per_turn, "turn 3 start: enemy %d hit again" % enemy.index)


func test_upgraded_murder_of_crows_makes_its_upgraded_progress() -> void:
	var combat := _crow_job(["dummy", "dummy"], 224)
	assert_eq(_play(combat, "crow_murder_of_crows+"), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.hp, DUMMY_TROUBLE - _amount("crow_murder_of_crows+"))


# ================================================================ multi-hits

func test_peck_makes_its_hits() -> void:
	var per_hit := _amount("crow_peck")
	var hit_count := _hits("crow_peck")
	var combat := _crow_job(["dummy"], 225)
	combat.take_events()
	assert_eq(_play(combat, "crow_peck", 0), CombatEngine.OK)
	var hits := _enemy_hits(combat.take_events())
	assert_eq(hits.size(), hit_count)
	for hit: CombatEvent in hits:
		assert_eq(int(hit.data["amount"]), per_hit)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - hit_count * per_hit)
	assert_eq(_play(combat, "crow_peck+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - hit_count * per_hit - _hits("crow_peck+") * _amount("crow_peck+"),
		"upgraded hits")


func test_peck_peck_peck_makes_its_hits() -> void:
	var per_hit := _amount("crow_peck_peck_peck")
	var hit_count := _hits("crow_peck_peck_peck")
	var upgraded_hits := _hits("crow_peck_peck_peck+")
	var combat := _crow_job(["dummy"], 226)
	combat.take_events()
	assert_eq(_play(combat, "crow_peck_peck_peck", 0), CombatEngine.OK)
	var hits := _enemy_hits(combat.take_events())
	assert_eq(hits.size(), hit_count)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - hit_count * per_hit)
	assert_eq(_play(combat, "crow_peck_peck_peck+", 0), CombatEngine.OK)
	assert_eq(_enemy_hits(combat.take_events()).size(), upgraded_hits, "upgraded hits")
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - hit_count * per_hit - upgraded_hits * _amount("crow_peck_peck_peck+"))


func test_multi_hits_add_per_hit_bonuses_to_every_hit() -> void:
	var focus: StatusDef = Fixture.db().statuses[&"focus"]
	var hit_count := _hits("crow_peck_peck_peck")
	var combat := _crow_job(["dummy"], 227)
	combat.add_status(combat.heroes[0], &"focus", 1)
	assert_eq(_play(combat, "crow_peck_peck_peck", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp,
		DUMMY_TROUBLE - hit_count * (_amount("crow_peck_peck_peck") + focus.progress_bonus_per_stack),
		"1 Focus adds to each hit")


func test_multi_hits_are_absorbed_by_cool_head_one_hit_at_a_time() -> void:
	var per_hit := _amount("crow_peck_peck_peck")
	var total := _hits("crow_peck_peck_peck") * per_hit
	# Two hits fully blocked, then one partly blocked.
	var cool_head := 2 * per_hit + 1
	var combat := _crow_job(["dummy"], 228)
	var enemy := combat.enemies[0]
	enemy.cool_head = cool_head
	assert_eq(_play(combat, "crow_peck_peck_peck", 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, maxi(0, cool_head - total))
	assert_eq(enemy.hp, DUMMY_TROUBLE - maxi(0, total - cool_head))


func test_dive_bomb_makes_its_progress() -> void:
	var progress := _amount("crow_dive_bomb")
	var combat := _crow_job(["dummy"], 229)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_dive_bomb", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - progress)
	assert_eq(hero.energy, _energy_per_turn() - _def("crow_dive_bomb").cost, "Dive Bomb costs its Energy")
	hero.energy = _def("crow_dive_bomb+").cost
	assert_eq(_play(combat, "crow_dive_bomb+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - progress - _amount("crow_dive_bomb+"))

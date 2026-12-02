extends GutTest
## The Crow's mechanics (spec 10.4): Magpie, Shiny spending, Cool Head stealing, multi-hits and Powers.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
const CROW_JOB_SECURITY := 65
const DUMMY_TROUBLE := 999
const POKE := 5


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

func test_magpie_gives_two_shiny_at_job_start() -> void:
	var combat := Fixture.engine(["crow"], ["dummy"], 201)
	var hero := combat.heroes[0]
	assert_eq(hero.stacks(&"magpie"), 1, "trait status given")
	assert_eq(hero.stacks(&"shiny"), 2, "Magpie: start the Job with 2 Shiny")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), 2, "Magpie fires once per Job, not every turn")


# ================================================================ stealing Cool Head

func test_snatch_strips_cool_head_before_its_progress_then_gains_shiny() -> void:
	var combat := _crow_job(["dummy"], 202)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	enemy.cool_head = 8
	assert_eq(_play(combat, "crow_snatch", 0), CombatEngine.OK)
	# Strip 5 (8 -> 3), then 5 Progress: 3 blocked, 2 lost. Stripping after the hit would leave 999.
	assert_eq(enemy.cool_head, 0)
	assert_eq(enemy.hp, DUMMY_TROUBLE - 2)
	assert_eq(hero.stacks(&"shiny"), 2 + 1, "gains 1 Shiny")
	assert_eq(hero.energy, 2, "Snatch costs 1")


func test_snatch_strips_only_what_the_enemy_has() -> void:
	var combat := _crow_job(["dummy"], 203)
	var enemy := combat.enemies[0]
	enemy.cool_head = 3
	assert_eq(_play(combat, "crow_snatch", 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 0, "up to 5: only 3 to take")
	assert_eq(enemy.hp, DUMMY_TROUBLE - 5, "the full 5 Progress lands")


func test_upgraded_snatch_strips_7_and_makes_7() -> void:
	var combat := _crow_job(["dummy"], 204)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	enemy.cool_head = 10
	assert_eq(_play(combat, "crow_snatch+", 0), CombatEngine.OK)
	# Strip 7 (10 -> 3), then 7 Progress: 3 blocked, 4 lost.
	assert_eq(enemy.cool_head, 0)
	assert_eq(enemy.hp, DUMMY_TROUBLE - 4)
	assert_eq(hero.stacks(&"shiny"), 3)


func test_pilfer_strips_up_to_12_cool_head_and_gains_two_shiny() -> void:
	var combat := _crow_job(["dummy"], 205)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	enemy.cool_head = 15
	assert_eq(_play(combat, "crow_pilfer", 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 3, "12 of 15 removed")
	assert_eq(enemy.hp, DUMMY_TROUBLE, "Pilfer makes no Progress")
	assert_eq(hero.stacks(&"shiny"), 2 + 2)
	enemy.cool_head = 5
	assert_eq(_play(combat, "crow_pilfer", 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 0, "up to 12: only 5 to take")
	assert_eq(hero.stacks(&"shiny"), 2 + 2 + 2)


func test_upgraded_pilfer_strips_up_to_16() -> void:
	var combat := _crow_job(["dummy"], 206)
	var enemy := combat.enemies[0]
	enemy.cool_head = 20
	assert_eq(_play(combat, "crow_pilfer+", 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 4)
	assert_eq(combat.heroes[0].stacks(&"shiny"), 4)


# ================================================================ spending Shiny

func test_show_off_spends_two_shiny_for_the_bonus_only_with_at_least_two() -> void:
	# [Shiny before, total Progress, Shiny after, hits]
	for row: Array in [[2, 14, 0, 2], [3, 14, 1, 2], [1, 6, 1, 1], [0, 6, 0, 1]]:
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


func test_upgraded_show_off_makes_8_plus_10() -> void:
	var combat := _crow_job(["dummy"], 208)
	assert_eq(_play(combat, "crow_show_off+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - (8 + 10), "spent the 2 Shiny from Magpie")
	assert_eq(combat.heroes[0].stacks(&"shiny"), 0)


func test_trinket_toss_does_nothing_without_shiny() -> void:
	var combat := _crow_job(["dummy"], 209)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 0)
	combat.take_events()
	var card := Fixture.give(combat, "crow_trinket_toss")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK, "still playable with 0 Shiny")
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE, "no Progress")
	assert_eq(_enemy_hits(combat.take_events()).size(), 0, "no hit at all")
	assert_eq(hero.energy, 3, "costs 0")
	assert_true(hero.discard_pile.has(card))


func test_trinket_toss_spends_one_shiny_for_8_progress() -> void:
	var combat := _crow_job(["dummy"], 210)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_trinket_toss", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 8)
	assert_eq(hero.stacks(&"shiny"), 1)
	assert_eq(_play(combat, "crow_trinket_toss+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 8 - 11, "upgraded: 11")
	assert_eq(hero.stacks(&"shiny"), 0)


func test_glint_draws_one_plus_two_when_it_spends_a_shiny() -> void:
	var combat := _crow_job(["dummy"], 211)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 2)
	assert_eq(_play(combat, "crow_glint"), CombatEngine.OK)
	assert_eq(hero.hand.size(), 1 + 2)
	assert_eq(hero.stacks(&"shiny"), 1, "spent exactly 1 Shiny")
	assert_eq(hero.energy, 3, "costs 0")


func test_glint_without_shiny_draws_only_one() -> void:
	var combat := _crow_job(["dummy"], 212)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 0)
	assert_eq(_play(combat, "crow_glint"), CombatEngine.OK)
	assert_eq(hero.hand.size(), 1)
	assert_eq(hero.stacks(&"shiny"), 0)


func test_upgraded_glint_draws_two_plus_two() -> void:
	var combat := _crow_job(["dummy"], 213)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_glint+"), CombatEngine.OK)
	assert_eq(hero.hand.size(), 2 + 2)
	assert_eq(hero.stacks(&"shiny"), 1)


func test_treasure_trove_spends_all_shiny_for_5_progress_each() -> void:
	var combat := _crow_job(["dummy"], 214)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 4)
	combat.take_events()
	assert_eq(_play(combat, "crow_treasure_trove", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 4 * 5)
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
	assert_eq(hero.energy, 2, "the card still costs 1")


func test_upgraded_treasure_trove_makes_7_per_shiny() -> void:
	var combat := _crow_job(["dummy"], 216)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"shiny", 3)
	assert_eq(_play(combat, "crow_treasure_trove+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 3 * 7)
	assert_eq(hero.stacks(&"shiny"), 0)


# ================================================================ other skills

func test_caw_distracts_all_enemies_and_gains_a_shiny() -> void:
	var combat := _crow_job(["poke_dummy", "poke_dummy"], 217)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "crow_caw")
	assert_false(card.def.needs_target, "Caw! needs no chosen enemy")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.stacks(&"distracted"), 1, "enemy %d is Distracted" % enemy.index)
	assert_eq(hero.stacks(&"shiny"), 2 + 1)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, CROW_JOB_SECURITY - 2 * 3, "each Poke is 5 x0.75 = 3.75, rounded down")
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.stacks(&"distracted"), 0, "Distracted ticks down at the enemy's turn end")


func test_upgraded_caw_applies_two_distracted() -> void:
	var combat := _crow_job(["dummy", "dummy", "dummy"], 218)
	assert_eq(_play(combat, "crow_caw+"), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.stacks(&"distracted"), 2)
	assert_eq(combat.heroes[0].stacks(&"shiny"), 3)


func test_hoard_gains_cool_head_and_shiny() -> void:
	var combat := _crow_job(["dummy"], 219)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_hoard"), CombatEngine.OK)
	assert_eq(hero.cool_head, 4)
	assert_eq(hero.stacks(&"shiny"), 2 + 2)
	assert_eq(_play(combat, "crow_hoard+"), CombatEngine.OK)
	assert_eq(hero.cool_head, 4 + 6, "upgraded: 6 Cool Head")
	assert_eq(hero.stacks(&"shiny"), 2 + 2 + 3, "upgraded: 3 Shiny")


func test_flutter_gains_cool_head() -> void:
	var combat := _crow_job(["dummy"], 220)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_flutter"), CombatEngine.OK)
	assert_eq(hero.cool_head, 5)
	assert_eq(_play(combat, "crow_flutter+"), CombatEngine.OK)
	assert_eq(hero.cool_head, 5 + 8)


# ================================================================ Powers

func test_gleaming_nest_gains_a_shiny_at_each_turn_start() -> void:
	var combat := _crow_job(["dummy"], 221)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "crow_gleaming_nest")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.energy, 2, "Gleaming Nest costs 1")
	assert_true(hero.powers_played.has(card), "a Power leaves the deck for the Job")
	assert_eq(hero.stacks(&"shiny"), 2, "no Shiny until the next turn starts")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), 3)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), 4)


func test_upgraded_gleaming_nest_costs_zero() -> void:
	var combat := _crow_job(["dummy"], 222)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_gleaming_nest+"), CombatEngine.OK)
	assert_eq(hero.energy, 3)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), 3)


func test_murder_of_crows_hits_all_enemies_at_each_turn_start() -> void:
	var combat := _crow_job(["dummy", "dummy"], 223)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "crow_murder_of_crows")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.energy, 1, "Murder of Crows costs 2")
	assert_true(hero.powers_played.has(card))
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.hp, DUMMY_TROUBLE, "nothing happens until the next turn starts")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.hp, DUMMY_TROUBLE - 3, "turn 2 start: enemy %d hit" % enemy.index)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.hp, DUMMY_TROUBLE - 6, "turn 3 start: enemy %d hit again" % enemy.index)


func test_upgraded_murder_of_crows_makes_4() -> void:
	var combat := _crow_job(["dummy", "dummy"], 224)
	assert_eq(_play(combat, "crow_murder_of_crows+"), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.hp, DUMMY_TROUBLE - 4)


# ================================================================ multi-hits

func test_peck_hits_twice() -> void:
	var combat := _crow_job(["dummy"], 225)
	combat.take_events()
	assert_eq(_play(combat, "crow_peck", 0), CombatEngine.OK)
	var hits := _enemy_hits(combat.take_events())
	assert_eq(hits.size(), 2)
	for hit: CombatEvent in hits:
		assert_eq(int(hit.data["amount"]), 3)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 6)
	assert_eq(_play(combat, "crow_peck+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 6 - 2 * 4, "upgraded: 4 twice")


func test_peck_peck_peck_hits_four_times() -> void:
	var combat := _crow_job(["dummy"], 226)
	combat.take_events()
	assert_eq(_play(combat, "crow_peck_peck_peck", 0), CombatEngine.OK)
	var hits := _enemy_hits(combat.take_events())
	assert_eq(hits.size(), 4)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 4 * 2)
	assert_eq(_play(combat, "crow_peck_peck_peck+", 0), CombatEngine.OK)
	assert_eq(_enemy_hits(combat.take_events()).size(), 5, "upgraded: 5 hits")
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 8 - 5 * 2)


func test_multi_hits_add_per_hit_bonuses_to_every_hit() -> void:
	var combat := _crow_job(["dummy"], 227)
	combat.add_status(combat.heroes[0], &"focus", 1)
	assert_eq(_play(combat, "crow_peck_peck_peck", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 4 * (2 + 1), "+1 Focus on each of 4 hits")


func test_multi_hits_are_absorbed_by_cool_head_one_hit_at_a_time() -> void:
	var combat := _crow_job(["dummy"], 228)
	var enemy := combat.enemies[0]
	enemy.cool_head = 5
	assert_eq(_play(combat, "crow_peck_peck_peck", 0), CombatEngine.OK)
	# 2 + 2 blocked, then 1 blocked and 1 lost, then 2 lost.
	assert_eq(enemy.cool_head, 0)
	assert_eq(enemy.hp, DUMMY_TROUBLE - 3)


func test_dive_bomb_makes_16_progress() -> void:
	var combat := _crow_job(["dummy"], 229)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "crow_dive_bomb", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 16)
	assert_eq(hero.energy, 1, "Dive Bomb costs 2")
	hero.energy = 2
	assert_eq(_play(combat, "crow_dive_bomb+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 16 - 21)

extends GutTest
## A Job starts by the setup rules and a full turn cycle runs.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")


func test_job_starts_with_hand_energy_and_demands() -> void:
	var combat := Fixture.engine(["helper"], ["stubborn_goat"])
	var hero := combat.heroes[0]
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN)
	assert_eq(combat.turn_number, 1)
	assert_eq(hero.hand.size(), 5)
	assert_eq(hero.draw_pile.size(), 5)
	assert_eq(hero.energy, 3)
	assert_eq(hero.hp, 80)
	assert_eq(hero.stacks(&"good_intentions"), 1, "trait status given")
	var goat := combat.enemies[0]
	assert_between(goat.hp, goat.def.trouble_min, goat.def.trouble_max)
	assert_not_null(goat.demand, "enemy announces a Demand")


func test_attack_card_makes_progress() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"])
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_get_to_it")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 6)
	assert_eq(combat.heroes[0].energy, 2)
	assert_true(combat.heroes[0].discard_pile.has(card))


func test_end_turn_runs_enemy_turn_and_starts_next_turn() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"])
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 2)
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN)
	assert_eq(combat.heroes[0].hp, 80 - 5)
	assert_eq(combat.heroes[0].hand.size(), 5)

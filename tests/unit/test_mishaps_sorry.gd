extends GutTest
## Spec 7: Mishaps fill the Sorry Meter, and a full meter lets a hero Say Sorry.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")


func _mishaps(pile: Array[CardInstance]) -> int:
	var count: int = 0
	for card: CardInstance in pile:
		if card.is_mishap():
			count += 1
	return count


# ================================================================ filling the meter

func test_sorry_meter_max_is_five() -> void:
	assert_eq(Fixture.db().config_int("sorry_meter_max"), 5)


func test_mishap_from_own_card_fills_meter_by_one() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 101)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(hero.sorry, 0)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.sorry, 1)
	assert_eq(_mishaps(hero.discard_pile), 1)


func test_each_mishap_created_fills_meter_by_one() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 102)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_exactly_what_you_said")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.mishaps_in_piles(), 3, "Literal (3) adds three Mishaps")
	assert_eq(hero.sorry, 3, "one Sorry per Mishap")


func test_mishap_from_enemy_demand_fills_meter() -> void:
	var combat := Fixture.engine(["helper"], ["mess_dummy"], 103)
	var hero := combat.heroes[0]
	assert_eq(hero.sorry, 0)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 2)
	assert_eq(hero.mishaps_in_piles(), 1, "the Demand added a Mishap")
	assert_eq(hero.sorry, 1)


func test_meter_from_enemy_demands_is_capped_at_max() -> void:
	var combat := Fixture.engine(["helper"], ["mess_dummy"], 104)
	var hero := combat.heroes[0]
	for i: int in 7:
		assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.mishaps_in_piles(), 7, "every Demand still adds its Mishap")
	assert_eq(hero.sorry, 5, "the meter stops at sorry_meter_max")


func test_meter_from_own_cards_is_capped_at_max() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 105)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	hero.energy = 4
	var first := Fixture.give(combat, "helper_exactly_what_you_said")
	var second := Fixture.give(combat, "helper_exactly_what_you_said")
	assert_eq(combat.play_card(0, first.uid, 0), CombatEngine.OK)
	assert_eq(combat.play_card(0, second.uid, 0), CombatEngine.OK)
	assert_eq(hero.mishaps_in_piles(), 6)
	assert_eq(hero.sorry, 5)


# ================================================================ Say Sorry: failures

func test_say_sorry_needs_full_meter() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 106)
	var hero := combat.heroes[0]
	var mishap := Fixture.give(combat, "mishap")
	combat.gain_sorry(hero, 4)
	assert_eq(combat.say_sorry(0, 0), CombatEngine.ERR_METER_NOT_FULL)
	assert_eq(hero.sorry, 4, "meter unchanged")
	assert_false(combat.enemies[0].demand.cancelled, "Demand unchanged")
	assert_true(hero.hand.has(mishap), "Mishap still in hand")


func test_say_sorry_fails_on_already_cancelled_demand() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 107)
	var hero := combat.heroes[0]
	combat.gain_sorry(hero, 5)
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	combat.gain_sorry(hero, 5)
	var mishap := Fixture.give(combat, "mishap")
	assert_eq(combat.say_sorry(0, 0), CombatEngine.ERR_NO_DEMAND)
	assert_eq(hero.sorry, 5, "meter not spent")
	assert_true(hero.hand.has(mishap), "Mishap still in hand")


func test_say_sorry_fails_on_sorted_enemy() -> void:
	var combat := Fixture.engine(["helper"], ["dummy", "glass_dummy"], 108)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var first := Fixture.give(combat, "helper_get_to_it")
	var second := Fixture.give(combat, "helper_get_to_it")
	assert_eq(combat.play_card(0, first.uid, 1), CombatEngine.OK)
	assert_eq(combat.play_card(0, second.uid, 1), CombatEngine.OK)
	assert_false(combat.enemies[1].is_alive(), "glass dummy is sorted")
	combat.gain_sorry(hero, 5)
	assert_eq(combat.say_sorry(0, 1), CombatEngine.ERR_BAD_TARGET)
	assert_eq(hero.sorry, 5, "meter not spent")


func test_say_sorry_fails_on_invalid_enemy_index() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 109)
	var hero := combat.heroes[0]
	combat.gain_sorry(hero, 5)
	assert_eq(combat.say_sorry(0, -1), CombatEngine.ERR_BAD_TARGET)
	assert_eq(combat.say_sorry(0, 1), CombatEngine.ERR_BAD_TARGET)
	assert_eq(combat.say_sorry(0, 99), CombatEngine.ERR_BAD_TARGET)
	assert_eq(hero.sorry, 5, "meter not spent")
	assert_false(combat.enemies[0].demand.cancelled)


# ================================================================ Say Sorry: success

func test_say_sorry_empties_meter_and_cancels_demand() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 110)
	var hero := combat.heroes[0]
	combat.gain_sorry(hero, 5)
	combat.take_events()
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	assert_eq(hero.sorry, 0)
	assert_true(combat.enemies[0].demand.cancelled)
	var events := combat.take_events()
	assert_eq(Fixture.of_type(events, "said_sorry").size(), 1)
	assert_eq(Fixture.of_type(events, "demand_cancelled").size(), 1)


func test_say_sorry_exhausts_every_mishap_in_hand_only() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 111)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var mishap_a := Fixture.give(combat, "mishap")
	var mishap_b := Fixture.give(combat, "mishap")
	var mess := Fixture.give(combat, "mess")
	var brace := Fixture.give(combat, "helper_brace")
	var outside := combat.create_card(hero, &"mishap", &"discard")
	combat.gain_sorry(hero, 5)
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	for card: CardInstance in [mishap_a, mishap_b, mess]:
		assert_true(hero.exhaust_pile.has(card), "%s exhausted" % card)
		assert_false(hero.hand.has(card), "%s left the hand" % card)
	assert_true(hero.hand.has(brace), "other cards stay in hand")
	assert_true(hero.discard_pile.has(outside), "Mishaps outside the hand are not exhausted")
	assert_eq(hero.mishaps_in_hand(), 0)


func test_say_sorry_fires_said_sorry_trigger() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 112)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	combat.add_status(enemy, &"unimpressed", 2)
	combat.gain_sorry(hero, 5)
	combat.take_events()
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	assert_eq(enemy.stacks(&"focus"), 2, "any-scoped said_sorry trigger ran")
	var said_sorry_triggers: int = 0
	for event: CombatEvent in Fixture.of_type(combat.take_events(), "status_triggered"):
		if event.data["event"] == &"said_sorry":
			said_sorry_triggers += 1
	assert_eq(said_sorry_triggers, 2, "Good Intentions and Unimpressed both fired")


func test_cancelled_demand_skips_that_enemy_turn_only() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 113)
	var hero := combat.heroes[0]
	combat.gain_sorry(hero, 5)
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 2)
	assert_eq(hero.hp, 80, "the cancelled poke did not happen")
	assert_false(combat.enemies[0].demand.cancelled, "a fresh Demand is announced")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, 75, "the next Demand acts normally")


func test_can_say_sorry_again_after_refilling() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy", "poke_dummy"], 114)
	var hero := combat.heroes[0]
	combat.gain_sorry(hero, 5)
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	assert_eq(combat.say_sorry(0, 1), CombatEngine.ERR_METER_NOT_FULL)
	combat.gain_sorry(hero, 5)
	assert_eq(combat.say_sorry(0, 1), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, 80, "neither enemy acted")


# ================================================================ Mishap cards

func test_mishap_card_costs_one_and_exhausts_when_played() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 115)
	var hero := combat.heroes[0]
	var mishap := Fixture.give(combat, "mishap")
	assert_eq(mishap.def.cost, 1)
	assert_true(mishap.is_mishap())
	assert_eq(combat.play_card(0, mishap.uid), CombatEngine.OK)
	assert_eq(hero.energy, 2)
	assert_true(hero.exhaust_pile.has(mishap))
	assert_false(hero.discard_pile.has(mishap))
	assert_false(hero.hand.has(mishap))


func test_mishap_card_needs_energy() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 116)
	var hero := combat.heroes[0]
	var mishap := Fixture.give(combat, "mishap")
	hero.energy = 0
	assert_eq(combat.play_card(0, mishap.uid), CombatEngine.ERR_NO_ENERGY)
	assert_true(hero.hand.has(mishap))


func test_big_mess_is_unplayable() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 117)
	var hero := combat.heroes[0]
	var mess := Fixture.give(combat, "mess")
	assert_true(mess.is_mishap())
	assert_eq(combat.play_card(0, mess.uid), CombatEngine.ERR_UNPLAYABLE)
	assert_true(hero.hand.has(mess), "still in hand")
	assert_eq(hero.energy, 3, "no Energy spent")
	assert_false(combat.playable_cards(0).has(mess))


func test_big_mess_is_exhausted_at_end_of_turn() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 118)
	var hero := combat.heroes[0]
	var mess := Fixture.give(combat, "mess")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_true(hero.exhaust_pile.has(mess), "Ethereal")
	assert_false(hero.discard_pile.has(mess))
	assert_false(hero.hand.has(mess))

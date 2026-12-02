extends GutTest
## Spec 10.1: The Helper's trait and cards.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")


func _mishaps(pile: Array[CardInstance]) -> int:
	var count: int = 0
	for card: CardInstance in pile:
		if card.is_mishap():
			count += 1
	return count


# ================================================================ trait

func test_good_intentions_draws_two_on_say_sorry() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 301)
	var hero := combat.heroes[0]
	assert_eq(hero.stacks(&"good_intentions"), 1, "trait given at Job start")
	Fixture.clear_hand(combat)
	var draw_before := hero.draw_pile.size()
	combat.gain_sorry(hero, 5)
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	assert_eq(hero.hand.size(), 2)
	assert_eq(hero.draw_pile.size(), draw_before - 2)


func test_good_intentions_does_not_draw_without_say_sorry() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 302)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_grand_apology")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.hand.size(), 0, "filling the meter alone draws nothing")


# ================================================================ cards

func test_tidy_up_gains_cool_head_per_mishap_exhausted_from_hand() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 303)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_tidy_up")
	var mishap_a := Fixture.give(combat, "mishap")
	var mishap_b := Fixture.give(combat, "mishap")
	var brace := Fixture.give(combat, "helper_brace")
	var outside := combat.create_card(hero, &"mishap", &"discard")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 3 + 3 * 2)
	assert_true(hero.exhaust_pile.has(mishap_a))
	assert_true(hero.exhaust_pile.has(mishap_b))
	assert_true(hero.hand.has(brace), "other cards stay in hand")
	assert_true(hero.discard_pile.has(outside), "only Mishaps in hand are exhausted")
	assert_true(hero.discard_pile.has(card), "Tidy Up itself is discarded")


func test_tidy_up_without_mishaps_gains_three() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 304)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_tidy_up")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 3)


func test_sorry_sorry_sorry_gains_cool_head_and_sorry() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 305)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 4)
	assert_eq(hero.sorry, 2)
	assert_eq(hero.energy, 2)


func test_sorry_sorry_sorry_respects_meter_cap() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 306)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.gain_sorry(hero, 4)
	var card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.sorry, 5)


func test_learn_from_mistakes_counts_mishaps_in_hand_draw_and_discard() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 307)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var exhausted := Fixture.give(combat, "mishap")
	assert_eq(combat.play_card(0, exhausted.uid), CombatEngine.OK)
	assert_true(hero.exhaust_pile.has(exhausted))
	Fixture.give(combat, "mishap")
	combat.create_card(hero, &"mishap", &"draw")
	combat.create_card(hero, &"mishap", &"draw")
	combat.create_card(hero, &"mishap", &"discard")
	assert_eq(hero.mishaps_in_piles(), 4)
	var card := Fixture.give(combat, "helper_learn_from_mistakes")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - (4 + 2 * 4), "exhausted Mishaps do not count")


func test_learn_from_mistakes_without_mishaps_makes_four() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 308)
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_learn_from_mistakes")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 4)


func test_eager_to_please_gains_cool_head_per_sorry_point() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 309)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var power := Fixture.give(combat, "helper_eager_to_please")
	var sorry_card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	var literal_card := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"eager_to_please"), 2)
	assert_true(hero.powers_played.has(power), "a Power stays in play")
	assert_eq(combat.play_card(0, sorry_card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 4 + 2 * 2, "2 Cool Head per Sorry point")
	assert_eq(combat.play_card(0, literal_card.uid, 0), CombatEngine.OK)
	assert_eq(hero.cool_head, 8 + 2, "Sorry from a Mishap counts too")
	assert_eq(hero.sorry, 3)


func test_eager_to_please_only_counts_points_actually_gained() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 310)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.gain_sorry(hero, 4)
	var power := Fixture.give(combat, "helper_eager_to_please")
	var sorry_card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, sorry_card.uid), CombatEngine.OK)
	assert_eq(hero.sorry, 5)
	assert_eq(hero.cool_head, 4 + 2, "only 1 of the 2 Sorry fit in the meter")


func test_eager_to_please_does_nothing_when_meter_is_full() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 311)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.gain_sorry(hero, 5)
	var power := Fixture.give(combat, "helper_eager_to_please")
	var sorry_card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	var literal_card := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, sorry_card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 4, "no bonus from Sorry Sorry Sorry")
	assert_eq(combat.play_card(0, literal_card.uid, 0), CombatEngine.OK)
	assert_eq(hero.cool_head, 4, "no bonus from the Literal Mishap")
	assert_eq(hero.sorry, 5)


func test_clumsy_genius_adds_mishap_to_hand_and_energy_at_turn_start() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 312)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var power := Fixture.give(combat, "helper_clumsy_genius")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"clumsy_genius"), 1)
	assert_true(hero.powers_played.has(power))
	assert_eq(hero.mishaps_in_piles(), 0, "nothing happens when played")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 2)
	assert_eq(hero.energy, 3 + 1)
	assert_eq(hero.mishaps_in_hand(), 1)
	assert_eq(hero.hand.size(), 5 + 1, "normal draw plus the Mishap")
	assert_eq(hero.sorry, 1, "the Mishap fills the meter")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.energy, 4, "again every turn")
	assert_eq(hero.mishaps_in_piles(), 2)


func test_grand_apology_fills_meter_and_exhausts() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 313)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_grand_apology")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.sorry, 5)
	assert_true(hero.exhaust_pile.has(card))
	assert_false(hero.discard_pile.has(card))
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK, "meter is full enough to Say Sorry")


func test_grand_apology_upgrade_retains() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 314)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_grand_apology+")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_true(hero.hand.has(card), "Retain keeps it in hand")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.sorry, 5)
	assert_true(hero.exhaust_pile.has(card))


func test_overdo_it_hits_all_enemies_literally() -> void:
	var combat := Fixture.engine(["helper"], ["dummy", "poke_dummy", "glass_dummy"], 315)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_overdo_it")
	assert_false(card.def.needs_target)
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 16)
	assert_eq(combat.enemies[1].hp, 999 - 16)
	assert_false(combat.enemies[2].is_alive(), "16 sorts the 10 Trouble dummy")
	assert_eq(hero.energy, 3 - 2)
	assert_eq(_mishaps(hero.discard_pile), 2, "Literal (2)")
	assert_eq(hero.sorry, 2)


func test_exactly_what_you_said_is_literal_three() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 316)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_exactly_what_you_said")
	assert_eq(card.def.literal, 3)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 26, "13 doubled")
	assert_eq(hero.energy, 3 - 2)
	assert_eq(_mishaps(hero.discard_pile), 3)
	assert_eq(hero.sorry, 3)


func test_polish_everything_is_literal_cool_head() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 317)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_polish_everything")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 12, "6 doubled")
	assert_eq(_mishaps(hero.discard_pile), 1)
	assert_eq(hero.sorry, 1)

extends GutTest
## Spec 8: a Literal (N) card has its numbers doubled, then adds N Mishaps to the discard pile.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")


func _mishaps(pile: Array[CardInstance]) -> int:
	var count: int = 0
	for card: CardInstance in pile:
		if card.is_mishap():
			count += 1
	return count


## Amounts of every hit event, in order.
func _hit_amounts(events: Array[CombatEvent]) -> Array[int]:
	var out: Array[int] = []
	for event: CombatEvent in Fixture.of_type(events, "hit"):
		out.append(int(event.data["amount"]))
	return out


# ================================================================ Literal (N) cards

func test_do_exactly_as_told_makes_double_progress_and_one_mishap() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 201)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(card.def.literal, 1)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 10, "5 Progress doubled")
	assert_eq(_mishaps(hero.discard_pile), 1, "one Mishap to the discard pile")
	assert_eq(_mishaps(hero.hand), 0)
	assert_eq(_mishaps(hero.draw_pile), 0)
	assert_eq(hero.sorry, 1)


func test_literal_does_not_change_the_card_itself() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 202)
	Fixture.clear_hand(combat)
	var first := Fixture.give(combat, "helper_do_exactly_as_told")
	var second := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(combat.play_card(0, first.uid, 0), CombatEngine.OK)
	assert_eq(combat.play_card(0, second.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 20, "each play doubles 5, not the previous result")
	assert_eq(int(first.def.effects[0]["amount"]), 5, "card data untouched")


func test_fetch_draws_four() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 203)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_fetch")
	var draw_before := hero.draw_pile.size()
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.hand.size(), 4, "Draw 2 doubled")
	assert_eq(hero.draw_pile.size(), draw_before - 4)
	assert_eq(_mishaps(hero.discard_pile), 1)
	assert_eq(hero.sorry, 1)


func test_literal_cost_is_not_doubled() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 204)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_exactly_what_you_said")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.energy, 3 - 2)


func test_card_played_event_marks_literal() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 205)
	Fixture.clear_hand(combat)
	var literal_card := Fixture.give(combat, "helper_do_exactly_as_told")
	var plain_card := Fixture.give(combat, "helper_get_to_it")
	combat.take_events()
	assert_eq(combat.play_card(0, literal_card.uid, 0), CombatEngine.OK)
	assert_eq(combat.play_card(0, plain_card.uid, 0), CombatEngine.OK)
	var played := Fixture.of_type(combat.take_events(), "card_played")
	assert_eq(played.size(), 2)
	assert_true(bool(played[0].data["literal"]))
	assert_false(bool(played[1].data["literal"]))


# ================================================================ what is and is not doubled

func test_literal_doubles_bonus_per() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 206)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	Fixture.give(combat, "mishap")
	Fixture.give(combat, "mishap")
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "helper_learn_from_mistakes")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	# (4 + 2 per Mishap) doubled, with the 2 Mishaps in hand: 8 + 4 * 2.
	assert_eq(combat.enemies[0].hp, 999 - 16)
	assert_eq(hero.mishaps_in_piles(), 3, "the Literal Mishap comes after the hit")


func test_literal_does_not_double_hit_count() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 207)
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "hunter_double_barrel")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	var hits := _hit_amounts(combat.take_events())
	assert_eq(hits.size(), 2, "still two hits")
	for amount: int in hits:
		assert_eq(amount, 8, "each hit doubled from 4")
	assert_eq(combat.enemies[0].hp, 999 - 16)


func test_literal_does_not_double_spend_cost() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 208)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.set_status(hero, &"shiny", 4)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "crow_show_off")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), 2, "spent 2 Shiny, not 4")
	assert_eq(combat.enemies[0].hp, 999 - 12 - 16, "both Progress amounts doubled")


func test_literal_does_not_double_add_mishap_count() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 209)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "hunter_brag")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"bravado"), 4, "Apply Status doubled")
	assert_eq(_mishaps(hero.discard_pile), 2, "1 from the card plus 1 from Literal")
	assert_eq(hero.sorry, 2)


func test_literal_doubles_strip_cool_head_and_apply_status() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 210)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	Fixture.clear_hand(combat)
	enemy.cool_head = 30
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "crow_pilfer")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 30 - 24, "strip 12 doubled")
	assert_eq(hero.stacks(&"shiny"), 4, "Shiny 2 doubled")


func test_literal_doubles_cool_head_and_gain_sorry() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 211)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 8, "Cool Head 4 doubled")
	assert_eq(hero.sorry, 4 + 1, "Sorry 2 doubled, plus 1 for the Literal Mishap")


func test_literal_scheme_doubles_progress_but_not_timer() -> void:
	var combat := Fixture.engine(["minister"], ["dummy"], 212)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.add_status(hero, &"take_it_literally", 1)
	var card := Fixture.give(combat, "minister_cunning_plan", 0)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.schemes.size(), 1)
	assert_eq(hero.schemes[0].turns_left, 2, "Scheme timer not doubled")
	assert_eq(_mishaps(hero.discard_pile), 1)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999, "not yet on turn 2")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 3)
	assert_eq(combat.enemies[0].hp, 999 - 28, "14 Progress doubled on turn 3")


# ================================================================ Take It Literally

func test_take_it_literally_makes_only_the_next_card_literal() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 213)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var first := Fixture.give(combat, "helper_get_to_it")
	var second := Fixture.give(combat, "helper_get_to_it")
	assert_eq(til.def.cost, 0)
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"take_it_literally"), 1)
	assert_eq(hero.sorry, 0, "Take It Literally itself is not Literal")
	assert_eq(hero.energy, 3)
	assert_eq(combat.play_card(0, first.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 12, "Literal (1): 6 doubled")
	assert_eq(_mishaps(hero.discard_pile), 1)
	assert_eq(hero.stacks(&"take_it_literally"), 0, "consumed")
	assert_eq(combat.play_card(0, second.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 12 - 6, "the card after is normal")
	assert_eq(_mishaps(hero.discard_pile), 1, "no second Mishap")
	assert_eq(hero.sorry, 1)


func test_take_it_literally_is_cleared_at_end_of_turn() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 214)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"take_it_literally"), 1)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 2)
	assert_eq(hero.stacks(&"take_it_literally"), 0, "unused, cleared at end of turn")
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_get_to_it")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 6, "not Literal on the next turn")
	assert_eq(hero.mishaps_in_piles(), 0)
	assert_eq(hero.sorry, 0)


func test_take_it_literally_adds_one_mishap_to_literal_n() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 215)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "helper_exactly_what_you_said")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 26, "numbers doubled once, not twice")
	assert_eq(_mishaps(hero.discard_pile), 3 + 1, "Literal (3) plus 1")
	assert_eq(hero.sorry, 4)
	assert_eq(hero.stacks(&"take_it_literally"), 0)


func test_take_it_literally_on_literal_one_card() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 216)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 10)
	assert_eq(_mishaps(hero.discard_pile), 2)
	assert_eq(hero.sorry, 2)

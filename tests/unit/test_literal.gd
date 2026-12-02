extends GutTest
## Spec 8: a Literal (N) card has its numbers doubled, then adds N Mishaps to the discard pile.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
## The fixture dummy's Trouble (tests/fixtures/data).
const DUMMY_TROUBLE := 999


## A card's rules as loaded ("+" gives the upgraded form). Tuning numbers are read from here,
## so rebalancing the data does not break the tests.
func _def(card_id: String) -> CardDef:
	return Fixture.db().card_def(StringName(card_id))


## The amount of one of a card's effects.
func _amount(card_id: String, effect_index: int = 0) -> int:
	return int(_def(card_id).effects[effect_index]["amount"])


## A number as a Literal card uses it (multiplied by literal_multiplier).
func _literal(value: int) -> int:
	return value * Fixture.db().config_int("literal_multiplier")


## Extra Mishaps Take It Literally adds to the card it makes Literal.
func _til_mishaps() -> int:
	return Fixture.db().config_int("take_it_literally_mishaps")


## The Sorry Meter after gaining this many points from empty.
func _sorry_after(points: int) -> int:
	return mini(points, Fixture.db().config_int("sorry_meter_max"))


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

func test_do_exactly_as_told_makes_literal_progress_and_its_mishaps() -> void:
	var literal := _def("helper_do_exactly_as_told").literal
	var combat := Fixture.engine(["helper"], ["dummy"], 201)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_gt(card.def.literal, 0, "a Literal card")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _literal(_amount("helper_do_exactly_as_told")), "its Progress doubled")
	assert_eq(_mishaps(hero.discard_pile), literal, "its Mishaps to the discard pile")
	assert_eq(_mishaps(hero.hand), 0)
	assert_eq(_mishaps(hero.draw_pile), 0)
	assert_eq(hero.sorry, _sorry_after(literal))


func test_literal_does_not_change_the_card_itself() -> void:
	var base := _amount("helper_do_exactly_as_told")
	var combat := Fixture.engine(["helper"], ["dummy"], 202)
	Fixture.clear_hand(combat)
	var first := Fixture.give(combat, "helper_do_exactly_as_told")
	var second := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(combat.play_card(0, first.uid, 0), CombatEngine.OK)
	assert_eq(combat.play_card(0, second.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - 2 * _literal(base), "each play doubles the card's number, not the previous result")
	assert_eq(int(first.def.effects[0]["amount"]), base, "card data untouched")


func test_fetch_draws_its_cards_literally() -> void:
	var drawn := _literal(_amount("helper_fetch"))
	var literal := _def("helper_fetch").literal
	# A deck with a hand plus enough cards left to draw, so the draw never reshuffles.
	var deck: Array = []
	for i: int in Fixture.db().config_int("hand_size") + drawn:
		deck.append("helper_brace")
	var combat := Fixture.engine(["helper"], ["dummy"], 203, {0: deck})
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_fetch")
	var draw_before := hero.draw_pile.size()
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.hand.size(), mini(drawn, Fixture.db().config_int("max_hand_size")), "its Draw doubled")
	assert_eq(hero.draw_pile.size(), draw_before - drawn)
	assert_eq(_mishaps(hero.discard_pile), literal)
	assert_eq(hero.sorry, _sorry_after(literal))


func test_literal_cost_is_not_doubled() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 204)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_exactly_what_you_said")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.energy, Fixture.db().config_int("energy_per_turn") - _def("helper_exactly_what_you_said").cost)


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
	var base := _amount("helper_learn_from_mistakes")
	var bonus_per := int(_def("helper_learn_from_mistakes").effects[0]["bonus_per"])
	var combat := Fixture.engine(["helper"], ["dummy"], 206)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	Fixture.give(combat, "mishap")
	Fixture.give(combat, "mishap")
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "helper_learn_from_mistakes")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	# (base + bonus per Mishap) doubled, with the 2 Mishaps in hand.
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - (_literal(base) + _literal(bonus_per) * 2))
	assert_eq(hero.mishaps_in_piles(), 2 + _til_mishaps(), "the Literal Mishap comes after the hit")


func test_literal_does_not_double_hit_count() -> void:
	var per_hit := _literal(_amount("hunter_double_barrel"))
	var hit_count := int(_def("hunter_double_barrel").effects[0].get("hits", 1))
	var combat := Fixture.engine(["helper"], ["dummy"], 207)
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "hunter_double_barrel")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	var hits := _hit_amounts(combat.take_events())
	assert_eq(hits.size(), hit_count, "still the card's number of hits")
	for amount: int in hits:
		assert_eq(amount, per_hit, "each hit doubled")
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - hit_count * per_hit)


func test_literal_does_not_double_spend_cost() -> void:
	var spend := _amount("crow_show_off", 1)
	var then_effects: Array = _def("crow_show_off").effects[1]["then"]
	var then_progress: Dictionary = then_effects[0]
	# Enough Shiny that a doubled spend would also succeed, so the difference shows.
	var shiny := _literal(spend)
	var combat := Fixture.engine(["helper"], ["dummy"], 208)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.set_status(hero, &"shiny", shiny)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "crow_show_off")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.stacks(&"shiny"), shiny - spend, "spent the card's Shiny, not double")
	assert_eq(combat.enemies[0].hp,
		DUMMY_TROUBLE - _literal(_amount("crow_show_off", 0)) - _literal(int(then_progress["amount"])),
		"both Progress amounts doubled")


func test_literal_does_not_double_add_mishap_count() -> void:
	var mishaps := _amount("hunter_brag", 1) + _til_mishaps()
	var combat := Fixture.engine(["helper"], ["dummy"], 209)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "hunter_brag")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"bravado"), _literal(_amount("hunter_brag", 0)), "Apply Status doubled")
	assert_eq(_mishaps(hero.discard_pile), mishaps, "the card's Mishaps plus the ones from Literal")
	assert_eq(hero.sorry, _sorry_after(mishaps))


func test_literal_doubles_strip_cool_head_and_apply_status() -> void:
	var strip := _literal(_amount("crow_pilfer", 0))
	var combat := Fixture.engine(["helper"], ["dummy"], 210)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	Fixture.clear_hand(combat)
	enemy.cool_head = strip + 6
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "crow_pilfer")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 6, "its strip doubled")
	assert_eq(hero.stacks(&"shiny"), _literal(_amount("crow_pilfer", 1)), "its Shiny doubled")


func test_literal_doubles_cool_head_and_gain_sorry() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 211)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, _literal(_amount("helper_sorry_sorry_sorry", 0)), "its Cool Head doubled")
	assert_eq(hero.sorry, _sorry_after(_literal(_amount("helper_sorry_sorry_sorry", 1)) + _til_mishaps()),
		"its Sorry doubled, plus 1 for each Literal Mishap")


func test_literal_scheme_doubles_progress_but_not_timer() -> void:
	var db := Fixture.db()
	var scheme: Array = db.card_def(&"minister_cunning_plan").effects[0]["effects"]
	var scheme_progress: Dictionary = scheme[0]
	var doubled := int(scheme_progress["amount"]) * db.config_int("literal_multiplier")
	var combat := Fixture.engine(["minister"], ["dummy"], 212)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.add_status(hero, &"take_it_literally", 1)
	var card := Fixture.give(combat, "minister_cunning_plan", 0)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.schemes.size(), 1)
	assert_eq(hero.schemes[0].turns_left, 2, "Scheme timer not doubled")
	assert_eq(_mishaps(hero.discard_pile), db.config_int("take_it_literally_mishaps"))
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE, "not yet on turn 2")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 3)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - doubled, "the Scheme's Progress doubled on turn 3")


# ================================================================ Take It Literally

func test_take_it_literally_makes_only_the_next_card_literal() -> void:
	var get_to_it := _amount("helper_get_to_it")
	var combat := Fixture.engine(["helper"], ["dummy"], 213)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var first := Fixture.give(combat, "helper_get_to_it")
	var second := Fixture.give(combat, "helper_get_to_it")
	assert_eq(til.def.cost, _def("helper_take_it_literally").cost)
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"take_it_literally"), _amount("helper_take_it_literally"))
	assert_eq(hero.sorry, 0, "Take It Literally itself is not Literal")
	assert_eq(hero.energy, Fixture.db().config_int("energy_per_turn") - til.def.cost)
	assert_eq(combat.play_card(0, first.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _literal(get_to_it), "Literal: its Progress doubled")
	assert_eq(_mishaps(hero.discard_pile), _til_mishaps())
	assert_eq(hero.stacks(&"take_it_literally"), 0, "consumed")
	assert_eq(combat.play_card(0, second.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _literal(get_to_it) - get_to_it, "the card after is normal")
	assert_eq(_mishaps(hero.discard_pile), _til_mishaps(), "no second Mishap")
	assert_eq(hero.sorry, _sorry_after(_til_mishaps()))


func test_take_it_literally_is_cleared_at_end_of_turn() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 214)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"take_it_literally"), _amount("helper_take_it_literally"))
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 2)
	assert_eq(hero.stacks(&"take_it_literally"), 0, "unused, cleared at end of turn")
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_get_to_it")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _amount("helper_get_to_it"), "not Literal on the next turn")
	assert_eq(hero.mishaps_in_piles(), 0)
	assert_eq(hero.sorry, 0)


func test_take_it_literally_adds_its_mishaps_to_literal_n() -> void:
	var mishaps := _def("helper_exactly_what_you_said").literal + _til_mishaps()
	var combat := Fixture.engine(["helper"], ["dummy"], 215)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "helper_exactly_what_you_said")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _literal(_amount("helper_exactly_what_you_said")),
		"numbers doubled once, not twice")
	assert_eq(_mishaps(hero.discard_pile), mishaps, "Literal (N) plus Take It Literally's")
	assert_eq(hero.sorry, _sorry_after(mishaps))
	assert_eq(hero.stacks(&"take_it_literally"), 0)


func test_take_it_literally_on_do_exactly_as_told() -> void:
	var mishaps := _def("helper_do_exactly_as_told").literal + _til_mishaps()
	var combat := Fixture.engine(["helper"], ["dummy"], 216)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var til := Fixture.give(combat, "helper_take_it_literally")
	var card := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(combat.play_card(0, til.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _literal(_amount("helper_do_exactly_as_told")))
	assert_eq(_mishaps(hero.discard_pile), mishaps)
	assert_eq(hero.sorry, _sorry_after(mishaps))

extends GutTest
## Spec 10.1: The Helper's trait and cards.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
## Test-fixture enemies (tests/fixtures/data): dummy has 999 Trouble, glass_dummy 10.
const DUMMY_TROUBLE := 999
const GLASS_TROUBLE := 10


## A card's rules as loaded ("+" gives the upgraded form). Tuning numbers are read from here,
## so rebalancing the data does not break the tests.
func _def(card_id: String) -> CardDef:
	return Fixture.db().card_def(StringName(card_id))


## The amount of one of a card's effects.
func _amount(card_id: String, effect_index: int = 0) -> int:
	return int(_def(card_id).effects[effect_index]["amount"])


## The amount of the first effect in one of a card's nested lists (such as "per_card").
func _nested_amount(card_id: String, effect_index: int, key: String) -> int:
	var nested: Array = _def(card_id).effects[effect_index][key]
	var first: Dictionary = nested[0]
	return int(first["amount"])


## A number as a Literal card uses it (multiplied by literal_multiplier).
func _literal(value: int) -> int:
	return value * Fixture.db().config_int("literal_multiplier")


## Cards the Good Intentions trait draws whenever the Helper Says Sorry.
func _good_intentions_draw() -> int:
	var good_intentions: StatusDef = Fixture.db().statuses[&"good_intentions"]
	for trigger: StatusTrigger in good_intentions.triggers:
		for effect: Dictionary in trigger.effects:
			if EffectData.op_of(effect) == &"draw":
				return int(effect["amount"])
	return 0


func _sorry_max() -> int:
	return Fixture.db().config_int("sorry_meter_max")


func _energy_per_turn() -> int:
	return Fixture.db().config_int("energy_per_turn")


func _mishaps(pile: Array[CardInstance]) -> int:
	var count: int = 0
	for card: CardInstance in pile:
		if card.is_mishap():
			count += 1
	return count


# ================================================================ trait

func test_good_intentions_draws_its_cards_on_say_sorry() -> void:
	var drawn := _good_intentions_draw()
	assert_gt(drawn, 0, "Good Intentions draws some cards")
	var combat := Fixture.engine(["helper"], ["dummy"], 301)
	var hero := combat.heroes[0]
	assert_eq(hero.stacks(&"good_intentions"), 1, "trait given at Job start")
	Fixture.clear_hand(combat)
	var draw_before := hero.draw_pile.size()
	combat.gain_sorry(hero, _sorry_max())
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	assert_eq(hero.hand.size(), drawn)
	assert_eq(hero.draw_pile.size(), draw_before - drawn)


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
	assert_eq(hero.cool_head, _amount("helper_tidy_up", 0) + _nested_amount("helper_tidy_up", 1, "per_card") * 2)
	assert_true(hero.exhaust_pile.has(mishap_a))
	assert_true(hero.exhaust_pile.has(mishap_b))
	assert_true(hero.hand.has(brace), "other cards stay in hand")
	assert_true(hero.discard_pile.has(outside), "only Mishaps in hand are exhausted")
	assert_true(hero.discard_pile.has(card), "Tidy Up itself is discarded")


func test_tidy_up_without_mishaps_gains_only_its_base_cool_head() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 304)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_tidy_up")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, _amount("helper_tidy_up", 0))


func test_sorry_sorry_sorry_gains_cool_head_and_sorry() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 305)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, _amount("helper_sorry_sorry_sorry", 0))
	assert_eq(hero.sorry, mini(_amount("helper_sorry_sorry_sorry", 1), _sorry_max()))
	assert_eq(hero.energy, _energy_per_turn() - _def("helper_sorry_sorry_sorry").cost)


func test_sorry_sorry_sorry_respects_meter_cap() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 306)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.gain_sorry(hero, _sorry_max() - 1)
	var card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.sorry, _sorry_max())


func test_learn_from_mistakes_counts_mishaps_in_hand_draw_and_discard() -> void:
	var base := _amount("helper_learn_from_mistakes")
	var bonus_per := int(_def("helper_learn_from_mistakes").effects[0]["bonus_per"])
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
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - (base + bonus_per * 4), "exhausted Mishaps do not count")


func test_learn_from_mistakes_without_mishaps_makes_its_base_progress() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 308)
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_learn_from_mistakes")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _amount("helper_learn_from_mistakes"))


func test_eager_to_please_gains_cool_head_per_sorry_point() -> void:
	var eager := _amount("helper_eager_to_please")
	var sorry_cool_head := _amount("helper_sorry_sorry_sorry", 0)
	var sorry_points := _amount("helper_sorry_sorry_sorry", 1)
	var literal := _def("helper_do_exactly_as_told").literal
	var combat := Fixture.engine(["helper"], ["dummy"], 309)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var power := Fixture.give(combat, "helper_eager_to_please")
	var sorry_card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	var literal_card := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"eager_to_please"), eager)
	assert_true(hero.powers_played.has(power), "a Power stays in play")
	assert_eq(combat.play_card(0, sorry_card.uid), CombatEngine.OK)
	var after_sorry := sorry_cool_head + eager * sorry_points
	assert_eq(hero.cool_head, after_sorry, "its Cool Head per Sorry point")
	assert_eq(combat.play_card(0, literal_card.uid, 0), CombatEngine.OK)
	assert_eq(hero.cool_head, after_sorry + eager * literal, "Sorry from a Mishap counts too")
	assert_eq(hero.sorry, sorry_points + literal)


func test_eager_to_please_only_counts_points_actually_gained() -> void:
	var start := _sorry_max() - 1
	var combat := Fixture.engine(["helper"], ["dummy"], 310)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.gain_sorry(hero, start)
	var power := Fixture.give(combat, "helper_eager_to_please")
	var sorry_card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, sorry_card.uid), CombatEngine.OK)
	assert_eq(hero.sorry, _sorry_max())
	assert_eq(hero.cool_head, _amount("helper_sorry_sorry_sorry", 0) + _amount("helper_eager_to_please") * (_sorry_max() - start),
		"only the Sorry that fit in the meter counts")


func test_eager_to_please_does_nothing_when_meter_is_full() -> void:
	var sorry_cool_head := _amount("helper_sorry_sorry_sorry", 0)
	var combat := Fixture.engine(["helper"], ["dummy"], 311)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	combat.gain_sorry(hero, _sorry_max())
	var power := Fixture.give(combat, "helper_eager_to_please")
	var sorry_card := Fixture.give(combat, "helper_sorry_sorry_sorry")
	var literal_card := Fixture.give(combat, "helper_do_exactly_as_told")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, sorry_card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, sorry_cool_head, "no bonus from Sorry Sorry Sorry")
	assert_eq(combat.play_card(0, literal_card.uid, 0), CombatEngine.OK)
	assert_eq(hero.cool_head, sorry_cool_head, "no bonus from the Literal Mishap")
	assert_eq(hero.sorry, _sorry_max())


func test_clumsy_genius_adds_mishap_to_hand_and_energy_at_turn_start() -> void:
	var stacks := _amount("helper_clumsy_genius")
	var combat := Fixture.engine(["helper"], ["dummy"], 312)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var power := Fixture.give(combat, "helper_clumsy_genius")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"clumsy_genius"), stacks)
	assert_true(hero.powers_played.has(power))
	assert_eq(hero.mishaps_in_piles(), 0, "nothing happens when played")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 2)
	assert_eq(hero.energy, _energy_per_turn() + stacks)
	assert_eq(hero.mishaps_in_hand(), stacks)
	assert_eq(hero.hand.size(), Fixture.db().config_int("hand_size") + stacks, "normal draw plus the Mishap")
	assert_eq(hero.sorry, mini(stacks, _sorry_max()), "the Mishap fills the meter")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() + stacks, "again every turn")
	assert_eq(hero.mishaps_in_piles(), 2 * stacks)


func test_grand_apology_fills_meter_and_exhausts() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 313)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_grand_apology")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.sorry, _sorry_max())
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
	assert_eq(hero.sorry, _sorry_max())
	assert_true(hero.exhaust_pile.has(card))


func test_overdo_it_hits_all_enemies_literally() -> void:
	var progress := _literal(_amount("helper_overdo_it"))
	var literal := _def("helper_overdo_it").literal
	var combat := Fixture.engine(["helper"], ["dummy", "poke_dummy", "glass_dummy"], 315)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	# At most Overdo It's own Progress left, so it always sorts the glass dummy whatever the tuning.
	combat.enemies[2].hp = mini(GLASS_TROUBLE, progress)
	var card := Fixture.give(combat, "helper_overdo_it")
	assert_false(card.def.needs_target)
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - progress)
	assert_eq(combat.enemies[1].hp, DUMMY_TROUBLE - progress)
	assert_false(combat.enemies[2].is_alive(), "its doubled Progress sorts the glass dummy")
	assert_eq(hero.energy, _energy_per_turn() - _def("helper_overdo_it").cost)
	assert_eq(_mishaps(hero.discard_pile), literal, "Literal (N)")
	assert_eq(hero.sorry, mini(literal, _sorry_max()))


func test_exactly_what_you_said_is_literal() -> void:
	var literal := _def("helper_exactly_what_you_said").literal
	var combat := Fixture.engine(["helper"], ["dummy"], 316)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_exactly_what_you_said")
	assert_gt(card.def.literal, 0, "a Literal card")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _literal(_amount("helper_exactly_what_you_said")), "its Progress doubled")
	assert_eq(hero.energy, _energy_per_turn() - _def("helper_exactly_what_you_said").cost)
	assert_eq(_mishaps(hero.discard_pile), literal)
	assert_eq(hero.sorry, mini(literal, _sorry_max()))


func test_polish_everything_is_literal_cool_head() -> void:
	var literal := _def("helper_polish_everything").literal
	var combat := Fixture.engine(["helper"], ["dummy"], 317)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_polish_everything")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, _literal(_amount("helper_polish_everything")), "its Cool Head doubled")
	assert_eq(_mishaps(hero.discard_pile), literal)
	assert_eq(hero.sorry, mini(literal, _sorry_max()))

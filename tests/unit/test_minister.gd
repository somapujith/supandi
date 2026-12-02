extends GutTest
## Spec 10.3: The Minister's Schemes, trait and cards.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
## The fixture dummy's Trouble and poke_dummy's Pressure each turn (tests/fixtures/data).
const DUMMY_TROUBLE := 999
const POKE := 5


## A card's rules as loaded ("+" gives the upgraded form). Tuning numbers are read from here,
## so rebalancing the data does not break the tests.
func _def(card_id: String) -> CardDef:
	return Fixture.db().card_def(StringName(card_id))


## The amount of one of a card's effects.
func _amount(card_id: String, effect_index: int = 0) -> int:
	return int(_def(card_id).effects[effect_index]["amount"])


## What a Scheme card does when it goes off: the amount of the first effect inside its Scheme.
func _scheme_amount(card_id: String, effect_index: int = 0) -> int:
	var inner: Array = _def(card_id).effects[effect_index]["effects"]
	var first: Dictionary = inner[0]
	return int(first["amount"])


## The amount of the effect with this op in one of a card's "per_card" lists.
func _per_card_amount(card_id: String, op: StringName, status_id: String) -> int:
	var per_card: Array = _def(card_id).effects[0]["per_card"]
	for effect: Dictionary in per_card:
		if EffectData.op_of(effect) == op and str(effect.get("status", "")) == status_id:
			return int(effect["amount"])
	return 0


## Cool Head the Paper Trail trait gives whenever a Scheme goes off.
func _paper_trail_cool_head() -> int:
	var paper_trail: StatusDef = Fixture.db().statuses[&"paper_trail"]
	for trigger: StatusTrigger in paper_trail.triggers:
		for effect: Dictionary in trigger.effects:
			if EffectData.op_of(effect) == &"cool_head":
				return int(effect["amount"])
	return 0


func _energy_per_turn() -> int:
	return Fixture.db().config_int("energy_per_turn")


func _mishaps(pile: Array[CardInstance]) -> int:
	var count: int = 0
	for card: CardInstance in pile:
		if card.is_mishap():
			count += 1
	return count


## A deck of only Make Excuses, so draws never bring in other card effects.
func _plain_deck(size: int) -> Array:
	var deck: Array = []
	for i: int in size:
		deck.append("minister_make_excuses")
	return deck


# ================================================================ Schemes

func test_cunning_plan_goes_off_at_start_of_turn_three() -> void:
	var combat := Fixture.engine(["minister"], ["dummy", "dummy"], 401)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_cunning_plan")
	assert_true(card.def.needs_target)
	assert_eq(combat.play_card(0, card.uid, 1), CombatEngine.OK)
	assert_eq(hero.schemes.size(), 1)
	assert_eq(hero.schemes[0].turns_left, 2)
	assert_eq(hero.schemes[0].target_enemy, 1)
	assert_eq(combat.enemies[1].hp, DUMMY_TROUBLE, "nothing yet on turn 1")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 2)
	assert_eq(combat.enemies[1].hp, DUMMY_TROUBLE, "nothing yet on turn 2")
	assert_eq(hero.schemes.size(), 1)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 3)
	assert_eq(combat.enemies[1].hp, DUMMY_TROUBLE - _scheme_amount("minister_cunning_plan"), "goes off at the start of turn 3")
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE, "only the chosen enemy")
	assert_eq(hero.schemes.size(), 0, "a Scheme goes off once")


func test_scheme_retargets_random_living_enemy_when_target_is_sorted() -> void:
	var combat := Fixture.engine(["minister"], ["dummy", "glass_dummy"], 402)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	# More Trouble than one Decree and no more than two, so the second sorts it whatever the tuning.
	var decree := _amount("minister_issue_decree")
	combat.enemies[1].hp = clampi(combat.enemies[1].hp, decree + 1, 2 * decree)
	var plan := Fixture.give(combat, "minister_cunning_plan")
	var first := Fixture.give(combat, "minister_issue_decree")
	var second := Fixture.give(combat, "minister_issue_decree")
	assert_eq(combat.play_card(0, plan.uid, 1), CombatEngine.OK)
	assert_eq(combat.play_card(0, first.uid, 1), CombatEngine.OK)
	assert_eq(combat.play_card(0, second.uid, 1), CombatEngine.OK)
	assert_false(combat.enemies[1].is_alive(), "the chosen enemy is sorted")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	combat.take_events()
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 3)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _scheme_amount("minister_cunning_plan"), "the only living enemy takes it")
	assert_eq(hero.schemes.size(), 0)
	var resolved := Fixture.of_type(combat.take_events(), "scheme_resolved")
	assert_eq(resolved.size(), 1)
	assert_eq(int(resolved[0].data["target"]), 0)


func test_paper_trail_gives_cool_head_when_scheme_goes_off() -> void:
	var combat := Fixture.engine(["minister"], ["dummy"], 403)
	var hero := combat.heroes[0]
	assert_eq(hero.stacks(&"paper_trail"), 1, "trait given at Job start")
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_cunning_plan")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.cool_head, 0, "nothing when the Scheme is made")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.cool_head, 0, "no Scheme went off on turn 2")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.cool_head, _paper_trail_cool_head(), "kept after the turn-start reset")


func test_red_herring_gives_cool_head_now_and_next_turn() -> void:
	var now := _amount("minister_red_herring", 0)
	var later := _scheme_amount("minister_red_herring", 1)
	var combat := Fixture.engine(["minister"], ["dummy"], 404)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_red_herring")
	assert_false(card.def.needs_target)
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, now)
	assert_eq(hero.schemes.size(), 1)
	assert_eq(hero.schemes[0].turns_left, 1)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.cool_head, later + _paper_trail_cool_head(), "the delayed Cool Head plus Paper Trail")
	assert_eq(hero.schemes.size(), 0)


func test_red_herring_delayed_cool_head_without_paper_trail() -> void:
	var combat := Fixture.engine(["minister"], ["dummy"], 405)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"paper_trail", 0)
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_red_herring")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.cool_head, _scheme_amount("minister_red_herring", 1))


func test_long_con_hits_all_enemies_after_three_turns() -> void:
	var progress := _scheme_amount("minister_long_con")
	var combat := Fixture.engine(["minister"], ["dummy", "dummy"], 406)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_long_con")
	assert_false(card.def.needs_target)
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - _def("minister_long_con").cost)
	assert_eq(hero.schemes[0].turns_left, 3)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 3)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE, "nothing yet on turn 3")
	assert_eq(combat.enemies[1].hp, DUMMY_TROUBLE)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 4)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - progress)
	assert_eq(combat.enemies[1].hp, DUMMY_TROUBLE - progress)


func test_hasten_the_plot_advances_schemes_by_one() -> void:
	var combat := Fixture.engine(["minister"], ["dummy"], 407)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var plan := Fixture.give(combat, "minister_cunning_plan")
	var con := Fixture.give(combat, "minister_long_con")
	var hasten := Fixture.give(combat, "minister_hasten_the_plot")
	assert_eq(combat.play_card(0, plan.uid, 0), CombatEngine.OK)
	assert_eq(combat.play_card(0, con.uid), CombatEngine.OK)
	var plan_progress := _scheme_amount("minister_cunning_plan")
	var hand_before := hero.hand.size()
	assert_eq(combat.play_card(0, hasten.uid), CombatEngine.OK)
	assert_eq(hero.hand.size(), hand_before - 1 + _amount("minister_hasten_the_plot", 1), "draws its cards")
	assert_eq(hero.schemes.size(), 2)
	assert_eq(hero.schemes[0].turns_left, 1)
	assert_eq(hero.schemes[1].turns_left, 2)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - plan_progress, "Cunning Plan goes off on turn 2")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - plan_progress - _scheme_amount("minister_long_con"), "Long Con goes off on turn 3")


func test_hasten_the_plot_resolves_schemes_reaching_zero_immediately() -> void:
	var combat := Fixture.engine(["minister"], ["dummy"], 408)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var plan := Fixture.give(combat, "minister_cunning_plan")
	assert_eq(combat.play_card(0, plan.uid, 0), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.schemes[0].turns_left, 1)
	Fixture.clear_hand(combat)
	var hasten := Fixture.give(combat, "minister_hasten_the_plot")
	assert_eq(combat.play_card(0, hasten.uid), CombatEngine.OK)
	assert_eq(combat.turn_number, 2)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - _scheme_amount("minister_cunning_plan"), "went off during the turn")
	assert_eq(hero.schemes.size(), 0)
	assert_eq(hero.cool_head, _paper_trail_cool_head(), "Paper Trail fires for it")


func test_conspiracy_draws_per_scheme_resolved() -> void:
	var per_scheme := _amount("minister_conspiracy")
	var combat := Fixture.engine(["minister"], ["dummy"], 409, {0: _plain_deck(15)})
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var power := Fixture.give(combat, "minister_conspiracy")
	var herring_a := Fixture.give(combat, "minister_red_herring")
	var herring_b := Fixture.give(combat, "minister_red_herring")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"conspiracy"), per_scheme)
	assert_true(hero.powers_played.has(power))
	assert_eq(combat.play_card(0, herring_a.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, herring_b.uid), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hand.size(), Fixture.db().config_int("hand_size") + 2 * per_scheme, "normal draw plus its cards per Scheme")
	assert_eq(hero.cool_head, (_scheme_amount("minister_red_herring", 1) + _paper_trail_cool_head()) * 2)


func test_conspiracy_draws_when_hasten_resolves_a_scheme() -> void:
	var herring_now := _amount("minister_red_herring", 0)
	var herring_later := _scheme_amount("minister_red_herring", 1)
	var combat := Fixture.engine(["minister"], ["dummy"], 410, {0: _plain_deck(15)})
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var power := Fixture.give(combat, "minister_conspiracy")
	var herring := Fixture.give(combat, "minister_red_herring")
	var hasten := Fixture.give(combat, "minister_hasten_the_plot")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(combat.play_card(0, herring.uid), CombatEngine.OK)
	assert_eq(hero.hand.size(), 1)
	assert_eq(combat.play_card(0, hasten.uid), CombatEngine.OK)
	assert_eq(hero.hand.size(), _amount("minister_conspiracy") + _amount("minister_hasten_the_plot", 1),
		"the draws from Conspiracy plus the ones from Hasten the Plot")
	assert_eq(hero.cool_head, herring_now + herring_later + _paper_trail_cool_head())


func test_master_plan_makes_a_scheme_each_turn_start() -> void:
	var stacks := _amount("minister_master_plan")
	var combat := Fixture.engine(["minister"], ["dummy"], 411)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var power := Fixture.give(combat, "minister_master_plan")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - _def("minister_master_plan").cost)
	assert_eq(hero.stacks(&"master_plan"), stacks)
	assert_true(hero.powers_played.has(power))
	assert_eq(hero.schemes.size(), 0, "nothing on the turn it is played")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.schemes.size(), 1, "one Scheme at the start of turn 2")
	var scheme := hero.schemes[0]
	assert_eq(scheme.turns_left, 2)
	var amount: Variant = scheme.effects[0]["amount"]
	assert_typeof(amount, TYPE_INT, "the stacks token is baked into a number")
	assert_eq(int(amount), stacks)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.schemes.size(), 2, "another at the start of turn 3")
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.turn_number, 4)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - stacks, "the turn 2 Scheme goes off on turn 4")
	assert_eq(hero.schemes.size(), 2)
	assert_eq(hero.cool_head, _paper_trail_cool_head(), "Paper Trail")


func test_master_plan_scheme_keeps_the_amount_baked_when_made() -> void:
	var stacks := _amount("minister_master_plan")
	var combat := Fixture.engine(["minister"], ["dummy"], 412)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var power := Fixture.give(combat, "minister_master_plan")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	combat.set_status(hero, &"master_plan", stacks + 11)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - stacks, "made with the card's stacks, still that")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - stacks - (stacks + 11), "the next one was made with the new stacks")


# ================================================================ Blame and Mishaps

func test_shift_the_blame_applies_rattled_and_distracted_per_mishap() -> void:
	var rattled := _per_card_amount("minister_shift_the_blame", &"apply_status", "rattled")
	var distracted := _per_card_amount("minister_shift_the_blame", &"apply_status", "distracted")
	var combat := Fixture.engine(["minister"], ["dummy", "dummy"], 413)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_shift_the_blame")
	var mishap_a := Fixture.give(combat, "mishap")
	var mishap_b := Fixture.give(combat, "mishap")
	var outside := combat.create_card(hero, &"mishap", &"discard")
	assert_true(card.def.needs_target)
	assert_eq(combat.play_card(0, card.uid, 1), CombatEngine.OK)
	assert_eq(combat.enemies[1].stacks(&"rattled"), 2 * rattled)
	assert_eq(combat.enemies[1].stacks(&"distracted"), 2 * distracted)
	assert_eq(combat.enemies[0].stacks(&"rattled"), 0, "only the chosen enemy")
	assert_true(hero.exhaust_pile.has(mishap_a))
	assert_true(hero.exhaust_pile.has(mishap_b))
	assert_true(hero.discard_pile.has(outside), "Mishaps outside the hand stay")


func test_shift_the_blame_without_mishaps_does_nothing() -> void:
	var combat := Fixture.engine(["minister"], ["dummy"], 414)
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_shift_the_blame")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].stacks(&"rattled"), 0)
	assert_eq(combat.enemies[0].stacks(&"distracted"), 0)


func test_delegate_draws_then_adds_mishap_to_hand() -> void:
	var drawn := _amount("minister_delegate", 0)
	var mishaps := _amount("minister_delegate", 1)
	var combat := Fixture.engine(["minister"], ["dummy"], 415)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_delegate")
	assert_eq(card.def.cost, _def("minister_delegate").cost)
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - card.def.cost)
	assert_eq(hero.hand.size(), drawn + mishaps)
	assert_eq(hero.mishaps_in_hand(), mishaps)
	assert_true(hero.hand[drawn].is_mishap(), "the Mishap comes after the draws")
	assert_eq(hero.sorry, mishaps)
	var order: Array[StringName] = []
	for event: CombatEvent in combat.take_events():
		if event.type == &"card_drawn" or event.type == &"card_created":
			order.append(event.type)
	assert_eq(order.size(), drawn + mishaps)
	if order.size() == drawn + mishaps:
		for i: int in order.size():
			assert_eq(order[i], &"card_drawn" if i < drawn else &"card_created")


func test_backroom_deal_gains_energy_and_adds_mishap_to_draw_pile() -> void:
	var mishaps := _amount("minister_backroom_deal", 1)
	var combat := Fixture.engine(["minister"], ["dummy"], 416)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_backroom_deal")
	var draw_before := hero.draw_pile.size()
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - card.def.cost + _amount("minister_backroom_deal", 0), "pays its cost, gains its Energy")
	assert_eq(hero.draw_pile.size(), draw_before + mishaps)
	assert_eq(_mishaps(hero.draw_pile), mishaps)
	assert_eq(_mishaps(hero.hand), 0)
	assert_eq(_mishaps(hero.discard_pile), 0)
	assert_eq(hero.sorry, mishaps)


func test_scapegoat_cancels_a_demand_and_exhausts() -> void:
	var minister: HeroDef = Fixture.db().heroes[&"minister"]
	var combat := Fixture.engine(["minister"], ["poke_dummy"], 417)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "minister_scapegoat")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - _def("minister_scapegoat").cost)
	assert_true(combat.enemies[0].demand.cancelled)
	assert_true(hero.exhaust_pile.has(card))
	assert_false(hero.discard_pile.has(card))
	assert_eq(hero.sorry, 0, "does not use the Sorry Meter")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, minister.job_security, "the poke was cancelled")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, minister.job_security - POKE, "only for one enemy turn")

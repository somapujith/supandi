extends GutTest
## Edge cases found in the M1/M2 Codex review: Job end stops effects, stacking Powers,
## baked Literal tokens, malformed effect lists, refreshed previews and Cool Head reset events.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
## poke_dummy's Pressure every turn (tests/fixtures/data).
const POKE := 5


## The amount of one of a card's effects. Tuning numbers are read from the data, so
## rebalancing it does not break the tests.
func _amount(card_id: String, effect_index: int = 0) -> int:
	var card: CardDef = Fixture.db().card_def(StringName(card_id))
	return int(card.effects[effect_index]["amount"])


# ---------------------------------------------------------------- a won Job stops everything

func test_trailing_effects_stop_after_the_last_enemy_is_sorted() -> void:
	var combat := Fixture.engine(["crow"], ["glass_dummy"])
	var shiny_before := combat.heroes[0].stacks(&"shiny")
	combat.enemies[0].hp = mini(3, _amount("crow_snatch", 1))
	Fixture.clear_hand(combat)
	var snatch := Fixture.give(combat, "crow_snatch")
	assert_eq(combat.play_card(0, snatch.uid, 0), CombatEngine.OK)
	assert_eq(combat.phase, CombatEngine.Phase.WON)
	assert_eq(combat.heroes[0].stacks(&"shiny"), shiny_before, "Snatch's Shiny comes after its Progress, so it never happens")


func test_literal_mishaps_are_not_added_after_victory() -> void:
	var combat := Fixture.engine(["helper"], ["glass_dummy"])
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_do_exactly_as_told")
	# No more Trouble than the card's doubled Progress, so it wins whatever the tuning.
	var doubled := _amount("helper_do_exactly_as_told") * Fixture.db().config_int("literal_multiplier")
	combat.enemies[0].hp = mini(combat.enemies[0].hp, doubled)
	var created_before := combat.heroes[0].cards_created
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.phase, CombatEngine.Phase.WON)
	assert_eq(combat.heroes[0].cards_created, created_before, "no Literal Mishap after the win")
	assert_eq(combat.heroes[0].sorry, 0)


func test_a_scheme_that_wins_at_turn_start_stops_the_turn() -> void:
	var combat := Fixture.engine(["minister"], ["glass_dummy"])
	Fixture.clear_hand(combat)
	# No more Trouble than the Scheme's Progress, so it wins whatever the tuning.
	var scheme: Array = Fixture.db().card_def(&"minister_cunning_plan").effects[0]["effects"]
	var scheme_progress: Dictionary = scheme[0]
	combat.enemies[0].hp = mini(combat.enemies[0].hp, int(scheme_progress["amount"]))
	var plan := Fixture.give(combat, "minister_cunning_plan")
	combat.play_card(0, plan.uid, 0)
	combat.end_turn(0)
	combat.take_events()
	combat.end_turn(0)
	assert_eq(combat.phase, CombatEngine.Phase.WON)
	assert_eq(Fixture.of_type(combat.take_events(), "card_drawn").size(), 0, "no draw after the Scheme won the Job")


func test_multi_hit_stops_once_the_job_is_won() -> void:
	var combat := Fixture.engine(["crow"], ["glass_dummy"])
	Fixture.clear_hand(combat)
	combat.add_status(combat.heroes[0], &"focus", 10)
	var pecks := Fixture.give(combat, "crow_peck_peck_peck")
	combat.take_events()
	combat.play_card(0, pecks.uid, 0)
	assert_eq(Fixture.of_type(combat.take_events(), "hit").size(), 1, "the first peck wins; the later ones never land")


# ---------------------------------------------------------------- stacking Powers

func test_two_clumsy_geniuses_stack_their_mishaps_and_energy() -> void:
	var stacks := 2 * _amount("helper_clumsy_genius")
	var combat := Fixture.engine(["helper"], ["dummy"])
	Fixture.clear_hand(combat)
	for i: int in 2:
		var power := Fixture.give(combat, "helper_clumsy_genius")
		combat.heroes[0].energy = Fixture.db().config_int("energy_per_turn")
		combat.play_card(0, power.uid)
	assert_eq(combat.heroes[0].stacks(&"clumsy_genius"), stacks)
	combat.end_turn(0)
	assert_eq(combat.heroes[0].energy, Fixture.db().config_int("energy_per_turn") + stacks)
	assert_eq(combat.heroes[0].mishaps_in_hand(), stacks)


# ---------------------------------------------------------------- baked Literal tokens

func test_bake_keeps_the_literal_multiplier_of_a_token_amount() -> void:
	var effects: Array[Dictionary] = [{"op": "progress", "amount": "$stacks", "target": "enemy"}]
	var doubled := EffectData.literalize(effects, 2, [&"progress"])
	var baked := EffectData.bake(doubled, {"$stacks": 3, "$spent": 0})
	assert_eq(int(baked[0]["amount"]), 6)
	assert_false(baked[0].has("amount_mult"), "the multiplier is folded in")


# ---------------------------------------------------------------- malformed effect lists

func test_malformed_effect_lists_are_reported() -> void:
	var db := ContentDb.new()
	db._check_effect_shapes({"id": "x", "effects": [42, {"op": "draw", "amount": 1}]}, "card x")
	db._check_effect_shapes({"id": "y", "effects": {"op": "draw"}}, "card y")
	db._check_effect_shapes({"id": "z", "moves": [{"effects": [{"op": "spend_status", "then": "oops"}]}]}, "enemy z")
	var joined := "\n".join(db.load_errors)
	assert_string_contains(joined, "card x: 'effects' entry 0 is not an object")
	assert_string_contains(joined, "card y: 'effects' must be a list")
	assert_string_contains(joined, "'then' must be a list")


# ---------------------------------------------------------------- previews and events

func test_demand_previews_are_refreshed_after_round_end() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"])
	combat.add_status(combat.enemies[0], &"distracted", 1)
	combat.take_events()
	combat.end_turn(0)
	var events := combat.take_events()
	var set_event: CombatEvent = Fixture.of_type(events, "demand_set")[0]
	var updated: Array[CombatEvent] = Fixture.of_type(events, "demand_updated")
	var distracted: StatusDef = Fixture.db().statuses[&"distracted"]
	assert_eq(int(set_event.data["per_hit"]), floori(POKE * distracted.outgoing_mult), "picked while still Distracted")
	assert_eq(updated.size(), 1)
	assert_eq(int(updated[0].data["per_hit"]), POKE, "Distracted wore off at round end")
	assert_eq(int(updated[0].data["per_hit"]), int(combat.demand_preview(0)["per_hit"]))


func test_cool_head_resets_emit_events() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"])
	combat.heroes[0].cool_head = 5
	combat.enemies[0].cool_head = 4
	combat.take_events()
	combat.end_turn(0)
	var resets: Array[Dictionary] = []
	for event: CombatEvent in Fixture.of_type(combat.take_events(), "cool_head_changed"):
		if str(event.data.get("reason", "")) == "reset":
			resets.append(event.data)
	assert_eq(resets.size(), 2, "one reset for the enemy, one for the hero")
	for data: Dictionary in resets:
		assert_eq(int(data["cool_head"]), 0)

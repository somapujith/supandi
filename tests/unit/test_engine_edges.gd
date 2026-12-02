extends GutTest
## Edge cases found in the M1/M2 Codex review: Job end stops effects, stacking Powers,
## baked Literal tokens, malformed effect lists, refreshed previews and Cool Head reset events.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")


# ---------------------------------------------------------------- a won Job stops everything

func test_trailing_effects_stop_after_the_last_enemy_is_sorted() -> void:
	var combat := Fixture.engine(["crow"], ["glass_dummy"])
	var shiny_before := combat.heroes[0].stacks(&"shiny")
	combat.enemies[0].hp = 3
	Fixture.clear_hand(combat)
	var snatch := Fixture.give(combat, "crow_snatch")
	assert_eq(combat.play_card(0, snatch.uid, 0), CombatEngine.OK)
	assert_eq(combat.phase, CombatEngine.Phase.WON)
	assert_eq(combat.heroes[0].stacks(&"shiny"), shiny_before, "Snatch's Shiny comes after its Progress, so it never happens")


func test_literal_mishaps_are_not_added_after_victory() -> void:
	var combat := Fixture.engine(["helper"], ["glass_dummy"])
	Fixture.clear_hand(combat)
	var card := Fixture.give(combat, "helper_do_exactly_as_told")
	var created_before := combat.heroes[0].cards_created
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(combat.phase, CombatEngine.Phase.WON)
	assert_eq(combat.heroes[0].cards_created, created_before, "no Literal Mishap after the win")
	assert_eq(combat.heroes[0].sorry, 0)


func test_a_scheme_that_wins_at_turn_start_stops_the_turn() -> void:
	var combat := Fixture.engine(["minister"], ["glass_dummy"])
	Fixture.clear_hand(combat)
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
	assert_eq(Fixture.of_type(combat.take_events(), "hit").size(), 1, "the first peck wins; the other three never land")


# ---------------------------------------------------------------- stacking Powers

func test_two_clumsy_geniuses_add_two_mishaps_and_two_energy() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"])
	Fixture.clear_hand(combat)
	for i: int in 2:
		var power := Fixture.give(combat, "helper_clumsy_genius")
		combat.heroes[0].energy = 3
		combat.play_card(0, power.uid)
	assert_eq(combat.heroes[0].stacks(&"clumsy_genius"), 2)
	combat.end_turn(0)
	assert_eq(combat.heroes[0].energy, 3 + 2)
	assert_eq(combat.heroes[0].mishaps_in_hand(), 2)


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
	assert_eq(int(set_event.data["per_hit"]), 3, "picked while still Distracted")
	assert_eq(updated.size(), 1)
	assert_eq(int(updated[0].data["per_hit"]), 5, "Distracted wore off at round end")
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

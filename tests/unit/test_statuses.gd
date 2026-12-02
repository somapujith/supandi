extends GutTest
## Statuses (spec 5.4 and 9): hit and Cool Head modifiers, decay rules and triggers.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
const TIMED: Array[StringName] = [&"distracted", &"rattled", &"fumbling"]


# ================================================================ helpers

## The "amount" of every hit event in a list, in order.
func _hit_amounts(events: Array[CombatEvent]) -> Array[int]:
	var out: Array[int] = []
	for event: CombatEvent in Fixture.of_type(events, "hit"):
		out.append(int(event.data["amount"]))
	return out


func _assert_hits(events: Array[CombatEvent], expected: Array[int], text: String) -> void:
	assert_eq(_hit_amounts(events), expected, text)


## status_triggered events for one status, as "side:index" strings of the owner.
func _triggered_by(events: Array[CombatEvent], status_id: String) -> Array[String]:
	var out: Array[String] = []
	for event: CombatEvent in Fixture.of_type(events, "status_triggered"):
		if str(event.data["status"]) == status_id:
			var who: Dictionary = event.data["who"]
			out.append("%s:%d" % [str(who["side"]), int(who["index"])])
	return out


# ================================================================ Focus

func test_focus_adds_one_per_stack_to_a_hit() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 101)
	combat.add_status(combat.heroes[0], &"focus", 2)
	var card := Fixture.give(combat, "helper_get_to_it")
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	_assert_hits(combat.take_events(), [8] as Array[int], "6 + 2 Focus")
	assert_eq(combat.enemies[0].hp, 999 - 8)


func test_focus_adds_to_every_hit_of_a_multi_hit_card() -> void:
	var combat := Fixture.engine(["crow"], ["dummy"], 102)
	combat.add_status(combat.heroes[0], &"focus", 2)
	var peck := Fixture.give(combat, "crow_peck")
	combat.take_events()
	assert_eq(combat.play_card(0, peck.uid, 0), CombatEngine.OK)
	_assert_hits(combat.take_events(), [5, 5] as Array[int], "3 + 2 Focus, twice")
	assert_eq(combat.enemies[0].hp, 999 - 10)


func test_enemy_focus_adds_to_pressure() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 103)
	combat.add_status(combat.enemies[0], &"focus", 2)
	combat.take_events()
	combat.end_turn(0)
	_assert_hits(combat.take_events(), [7] as Array[int], "5 + 2 Focus")
	assert_eq(combat.heroes[0].hp, 80 - 7)


func test_focus_does_not_add_cool_head() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 104)
	var hero := combat.heroes[0]
	combat.add_status(hero, &"focus", 3)
	var brace := Fixture.give(combat, "helper_brace")
	assert_eq(combat.play_card(0, brace.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 5)


# ================================================================ Distracted and Rattled

func test_distracted_cuts_hits_by_a_quarter_rounding_down() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 111)
	combat.add_status(combat.heroes[0], &"distracted", 1)
	var card := Fixture.give(combat, "helper_get_to_it")
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	_assert_hits(combat.take_events(), [4] as Array[int], "6 x 0.75 = 4.5, rounded down")
	assert_eq(combat.enemies[0].hp, 999 - 4)


func test_distracted_multiplier_does_not_stack() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 112)
	combat.add_status(combat.heroes[0], &"distracted", 3)
	var card := Fixture.give(combat, "helper_get_to_it")
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	_assert_hits(combat.take_events(), [4] as Array[int], "3 stacks is still x0.75")


func test_enemy_distracted_cuts_pressure() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 113)
	combat.add_status(combat.enemies[0], &"distracted", 1)
	combat.take_events()
	combat.end_turn(0)
	_assert_hits(combat.take_events(), [3] as Array[int], "5 x 0.75 = 3.75, rounded down")
	assert_eq(combat.heroes[0].hp, 80 - 3)


func test_rattled_raises_hits_by_half_rounding_down() -> void:
	var combat := Fixture.engine(["crow"], ["dummy"], 114)
	combat.add_status(combat.enemies[0], &"rattled", 1)
	var peck := Fixture.give(combat, "crow_peck")
	combat.take_events()
	assert_eq(combat.play_card(0, peck.uid, 0), CombatEngine.OK)
	_assert_hits(combat.take_events(), [4, 4] as Array[int], "3 x 1.5 = 4.5, rounded down, each hit")
	assert_eq(combat.enemies[0].hp, 999 - 8)


func test_rattled_multiplier_does_not_stack() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 115)
	combat.add_status(combat.enemies[0], &"rattled", 3)
	var card := Fixture.give(combat, "helper_get_to_it")
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	_assert_hits(combat.take_events(), [9] as Array[int], "3 stacks is still x1.5")


func test_rattled_hero_takes_more_pressure() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 116)
	# 2 stacks: one ticks off when the hero ends the turn, one is left for the Poke.
	combat.add_status(combat.heroes[0], &"rattled", 2)
	combat.take_events()
	combat.end_turn(0)
	_assert_hits(combat.take_events(), [7] as Array[int], "5 x 1.5 = 7.5, rounded down")
	assert_eq(combat.heroes[0].hp, 80 - 7)


func test_hit_order_is_flat_bonus_then_outgoing_then_incoming() -> void:
	# Base 6, Focus 3, Distracted, Rattled: (6 + 3) x 0.75 x 1.5 = 10.125 -> 10.
	# Other orders give different numbers: Focus last 9, Focus between 11, rounding each step 9.
	var combat := Fixture.engine(["helper"], ["dummy"], 117)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	combat.add_status(hero, &"focus", 3)
	combat.add_status(hero, &"distracted", 1)
	combat.add_status(enemy, &"rattled", 1)
	assert_eq(combat.compute_hit(hero, enemy, 6, false), 10)
	var card := Fixture.give(combat, "helper_get_to_it")
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	_assert_hits(combat.take_events(), [10] as Array[int], "combined modifiers")
	assert_eq(enemy.hp, 999 - 10)


func test_hit_rounds_down_once_at_the_end() -> void:
	# 5 x 0.75 x 1.5 = 5.625 -> 5. Rounding after each step would give 3 then 4.
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 118)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	combat.add_status(enemy, &"distracted", 1)
	combat.add_status(hero, &"rattled", 2)
	assert_eq(combat.compute_hit(enemy, hero, 5, false), 5)
	combat.take_events()
	combat.end_turn(0)
	_assert_hits(combat.take_events(), [5] as Array[int], "Distracted Poke on a Rattled hero")
	assert_eq(hero.hp, 80 - 5)


# ================================================================ Steady and Fumbling

func test_steady_adds_to_cool_head_gained() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 121)
	var hero := combat.heroes[0]
	combat.add_status(hero, &"steady", 2)
	var brace := Fixture.give(combat, "helper_brace")
	assert_eq(combat.play_card(0, brace.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 7, "5 + 2 Steady")


func test_steady_does_not_add_to_hits() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 122)
	combat.add_status(combat.heroes[0], &"steady", 3)
	var card := Fixture.give(combat, "helper_get_to_it")
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	_assert_hits(combat.take_events(), [6] as Array[int], "Steady is for Cool Head only")


func test_fumbling_cuts_cool_head_rounding_down() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 123)
	var hero := combat.heroes[0]
	combat.add_status(hero, &"fumbling", 1)
	var brace := Fixture.give(combat, "helper_brace")
	assert_eq(combat.play_card(0, brace.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 3, "5 x 0.75 = 3.75, rounded down")


func test_steady_applies_before_fumbling() -> void:
	# Hoard gives 4: (4 + 1) x 0.75 = 3.75 -> 3. Fumbling first would give 3 + 1 = 4.
	var combat := Fixture.engine(["crow"], ["dummy"], 124)
	var hero := combat.heroes[0]
	combat.add_status(hero, &"steady", 1)
	combat.add_status(hero, &"fumbling", 1)
	var hoard := Fixture.give(combat, "crow_hoard")
	assert_eq(combat.play_card(0, hoard.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, 3)


# ================================================================ decay

func test_hero_timed_statuses_tick_at_round_end() -> void:
	var combat := Fixture.engine(["helper", "helper"], ["dummy"], 131)
	var first := combat.heroes[0]
	var second := combat.heroes[1]
	for status_id: StringName in TIMED:
		combat.add_status(first, status_id, 2)
		combat.add_status(second, status_id, 2)
	combat.end_turn(0)
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN, "hero 1 has not ended yet")
	for status_id: StringName in TIMED:
		assert_eq(first.stacks(status_id), 2, "%s does not tick at a hero's end_turn" % status_id)
	combat.end_turn(1)
	assert_eq(combat.turn_number, 2)
	for status_id: StringName in TIMED:
		assert_eq(first.stacks(status_id), 1, "%s ticks once at round end" % status_id)
		assert_eq(second.stacks(status_id), 1, "%s ticks once at round end" % status_id)
	combat.end_turn(0)
	combat.end_turn(1)
	for status_id: StringName in TIMED:
		assert_false(first.statuses.has(status_id), "%s is removed at 0 stacks" % status_id)
		assert_false(second.statuses.has(status_id), "%s is removed at 0 stacks" % status_id)


func test_status_gained_in_the_enemy_turn_skips_that_round_end() -> void:
	# Spec 9: an enemy's 1-stack debuff on a hero lasts through the hero's next turn and the next enemy turn.
	var combat := Fixture.engine(["helper"], ["rival_clerk"], 1)
	assert_eq(combat.enemies[0].demand.move.id, &"gossip")
	combat.end_turn(0)
	assert_eq(combat.heroes[0].stacks(&"rattled"), 1, "Gossip's Rattled survived its own round end")
	combat.end_turn(0)
	assert_eq(combat.heroes[0].stacks(&"rattled"), 0, "and ticked off at the next round end")


func test_enemy_timed_statuses_tick_at_the_end_of_its_turn() -> void:
	var combat := Fixture.engine(["helper", "helper"], ["dummy"], 132)
	var enemy := combat.enemies[0]
	for status_id: StringName in TIMED:
		combat.add_status(enemy, status_id, 2)
	combat.end_turn(0)
	for status_id: StringName in TIMED:
		assert_eq(enemy.stacks(status_id), 2, "%s does not tick when a hero ends the turn" % status_id)
	combat.end_turn(1)
	for status_id: StringName in TIMED:
		assert_eq(enemy.stacks(status_id), 1, "%s ticks once in the enemy turn" % status_id)
	combat.end_turn(0)
	combat.end_turn(1)
	for status_id: StringName in TIMED:
		assert_false(enemy.statuses.has(status_id), "%s is gone after two enemy turns" % status_id)


func test_enemy_distracted_applies_to_its_demand_before_it_ticks() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 133)
	var enemy := combat.enemies[0]
	combat.add_status(enemy, &"distracted", 1)
	combat.end_turn(0)
	assert_eq(combat.heroes[0].hp, 80 - 3, "the Poke was still Distracted")
	assert_eq(enemy.stacks(&"distracted"), 0, "then the last stack ticked off")
	combat.end_turn(0)
	assert_eq(combat.heroes[0].hp, 80 - 3 - 5, "next Poke is full strength")


func test_rattled_from_the_hero_lasts_through_the_hero_turn() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 134)
	var enemy := combat.enemies[0]
	combat.add_status(enemy, &"rattled", 1)
	var first := Fixture.give(combat, "helper_get_to_it")
	var second := Fixture.give(combat, "helper_get_to_it")
	combat.take_events()
	assert_eq(combat.play_card(0, first.uid, 0), CombatEngine.OK)
	assert_eq(combat.play_card(0, second.uid, 0), CombatEngine.OK)
	_assert_hits(combat.take_events(), [9, 9] as Array[int], "Rattled holds for every hit this turn")
	combat.end_turn(0)
	assert_eq(enemy.stacks(&"rattled"), 0)


func test_clear_turn_end_status_is_removed_when_the_turn_ends() -> void:
	var combat := Fixture.engine(["helper", "helper"], ["dummy"], 135)
	var first := combat.heroes[0]
	var second := combat.heroes[1]
	combat.set_status(first, &"take_it_literally", 2)
	combat.set_status(second, &"take_it_literally", 2)
	combat.end_turn(0)
	assert_false(first.statuses.has(&"take_it_literally"), "all stacks removed, not just one")
	assert_eq(second.stacks(&"take_it_literally"), 2, "hero 1 has not ended yet")
	combat.end_turn(1)
	assert_false(second.statuses.has(&"take_it_literally"))


func test_clear_turn_end_status_from_the_card_does_not_carry_over() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 136)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "helper_take_it_literally")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.stacks(&"take_it_literally"), 1)
	combat.end_turn(0)
	assert_eq(hero.stacks(&"take_it_literally"), 0)


func test_statuses_with_no_decay_persist() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 137)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	combat.add_status(hero, &"focus", 3)
	combat.add_status(hero, &"steady", 2)
	combat.add_status(hero, &"shiny", 4)
	combat.add_status(enemy, &"focus", 2)
	combat.add_status(enemy, &"steady", 1)
	for round_index: int in 3:
		combat.end_turn(0)
	assert_eq(combat.turn_number, 4)
	assert_eq(hero.stacks(&"focus"), 3)
	assert_eq(hero.stacks(&"steady"), 2)
	assert_eq(hero.stacks(&"shiny"), 4)
	assert_eq(hero.stacks(&"good_intentions"), 1, "trait stays")
	assert_eq(enemy.stacks(&"focus"), 2)
	assert_eq(enemy.stacks(&"steady"), 1)


# ================================================================ triggers

func test_self_trigger_fires_only_for_its_owner() -> void:
	# Good Intentions (self, said_sorry): only the hero who Says Sorry draws 2.
	var combat := Fixture.engine(["helper", "helper"], ["dummy"], 141)
	var first := combat.heroes[0]
	var second := combat.heroes[1]
	first.sorry = 5
	assert_eq(first.hand.size(), 5)
	assert_eq(second.hand.size(), 5)
	combat.take_events()
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	assert_eq(first.hand.size(), 7, "the owner draws 2")
	assert_eq(second.hand.size(), 5, "the other Helper's trait does not fire")
	assert_eq(_triggered_by(combat.take_events(), "good_intentions"), ["hero:0"] as Array[String])


func test_self_hurt_trigger_fires_only_for_the_hurt_combatant() -> void:
	# Bravado (self, hurt): only the hero who loses Job Security is halved.
	var combat := Fixture.engine(["hunter", "hunter"], ["dummy"], 142)
	var first := combat.heroes[0]
	var second := combat.heroes[1]
	var enemy := combat.enemies[0]
	assert_eq(first.stacks(&"bravado"), 2)
	assert_eq(second.stacks(&"bravado"), 2)
	combat.deal_hit(enemy, second, 5, false)
	assert_eq(second.hp, 75 - 5)
	assert_eq(second.stacks(&"bravado"), 1, "hurt hero loses half")
	assert_eq(first.stacks(&"bravado"), 2, "other hero keeps theirs")
	combat.deal_hit(first, enemy, 5, false)
	assert_eq(first.stacks(&"bravado"), 2, "an enemy being hurt does not fire the hero's trigger")


func test_any_trigger_nitpick_fires_when_a_hero_gains_a_mishap() -> void:
	var combat := Fixture.engine(["helper", "hunter"], ["the_auditor"], 143)
	var auditor := combat.enemies[0]
	assert_eq(auditor.stacks(&"nitpick"), 1, "passive from data")
	assert_eq(auditor.stacks(&"focus"), 0)
	var literal_card := Fixture.give(combat, "helper_do_exactly_as_told", 0)
	combat.take_events()
	assert_eq(combat.play_card(0, literal_card.uid, 0), CombatEngine.OK)
	assert_eq(auditor.stacks(&"focus"), 1, "the Helper's Literal Mishap")
	assert_eq(_triggered_by(combat.take_events(), "nitpick"), ["enemy:0"] as Array[String])
	var brag := Fixture.give(combat, "hunter_brag", 1)
	assert_eq(combat.play_card(1, brag.uid), CombatEngine.OK)
	assert_eq(auditor.stacks(&"focus"), 2, "another hero's Mishap counts too")


func test_any_trigger_unimpressed_fires_when_a_hero_says_sorry() -> void:
	var combat := Fixture.engine(["helper"], ["the_inspector"], 144)
	var inspector := combat.enemies[0]
	assert_eq(inspector.stacks(&"unimpressed"), 2, "passive from data")
	combat.heroes[0].sorry = 5
	combat.take_events()
	assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
	assert_eq(inspector.stacks(&"focus"), 2, "Focus equal to the stacks")
	assert_eq(_triggered_by(combat.take_events(), "unimpressed"), ["enemy:0"] as Array[String])


# ================================================================ unmodified hits

func test_trap_ignores_attacker_bonuses_but_not_rattled() -> void:
	var combat := Fixture.engine(["hunter"], ["dummy"], 151)
	var hunter := combat.heroes[0]
	var enemy := combat.enemies[0]
	combat.add_status(hunter, &"focus", 2)
	assert_eq(hunter.stacks(&"bravado"), 2, "Big Talk")
	combat.add_status(enemy, &"focus", 3)
	combat.add_status(enemy, &"distracted", 1)
	combat.add_status(enemy, &"rattled", 1)
	var trap := Fixture.give(combat, "hunter_bear_trap")
	assert_eq(combat.play_card(0, trap.uid, 0), CombatEngine.OK)
	assert_eq(enemy.stacks(&"trapped"), 10)
	combat.take_events()
	combat.end_turn(0)
	_assert_hits(combat.take_events(), [15] as Array[int], "10 x 1.5 Rattled; no Focus, Bravado or Distracted")
	assert_eq(enemy.hp, 999 - 15)
	assert_false(enemy.statuses.has(&"trapped"), "the Trap is removed")


func test_unmodified_hit_skips_source_modifiers_only() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 152)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	combat.add_status(hero, &"focus", 2)
	combat.add_status(hero, &"distracted", 1)
	assert_eq(combat.compute_hit(hero, enemy, 10, true), 10, "source Focus and Distracted skipped")
	assert_eq(combat.compute_hit(hero, enemy, 10, false), 9, "(10 + 2) x 0.75")
	combat.add_status(enemy, &"rattled", 1)
	assert_eq(combat.compute_hit(hero, enemy, 10, true), 15, "target Rattled still applies")
	assert_eq(combat.compute_hit(hero, enemy, 10, false), 13, "(10 + 2) x 0.75 x 1.5 = 13.5")

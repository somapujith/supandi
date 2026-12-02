extends GutTest
## Enemies pick Demands by their AI rule (spec 11), aim them at living heroes (spec 5.3), and
## demand_preview shows the Pressure per hit after modifiers (spec 5.4 and 11).

const Fixture := preload("res://tests/helpers/combat_fixture.gd")

const ALL_HEROES: Array = ["helper", "hunter", "minister", "crow"]
## poke_dummy's Pressure every turn (tests/fixtures/data).
const POKE := 5


# ---------------------------------------------------------------- helpers

func _status(status_id: StringName) -> StatusDef:
	return Fixture.db().statuses[status_id]


## Flat bonus to each hit from this many stacks of Focus (read from the data, like every tuning number here).
func _focus(stacks: int) -> int:
	return stacks * _status(&"focus").progress_bonus_per_stack


## A hit by the rule of spec 5.4: flat bonus, then outgoing, then incoming multiplier, rounded down once.
func _hit(base: int, outgoing: float = 1.0, incoming: float = 1.0) -> int:
	var value := float(base)
	value *= outgoing
	value *= incoming
	return maxi(0, floori(value))


## Ends the turn of every hero still acting, which runs one enemy turn.
func _end_round(combat: CombatEngine) -> void:
	for hero: HeroState in combat.living_heroes():
		if combat.phase == CombatEngine.Phase.HERO_TURN and not hero.ended_turn:
			combat.end_turn(hero.index)


## The Demand one enemy announces at the start of each of the next turns, while heroes only end turns.
func _announced_moves(combat: CombatEngine, enemy_index: int, turns: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for i: int in turns:
		if combat.is_over() or combat.enemies[enemy_index].demand == null:
			break
		out.append(combat.enemies[enemy_index].demand.move.id)
		_end_round(combat)
	return out


## Runs the engine's Demand pick count times without resolving any Demand.
func _choose_many(combat: CombatEngine, enemy: EnemyState, count: int) -> void:
	for i: int in count:
		combat._choose_demand(enemy)


## Longest run of the same move in a row.
func _longest_run(history: Array[StringName]) -> int:
	var longest: int = 0
	var run_length: int = 0
	for i: int in history.size():
		run_length = run_length + 1 if i > 0 and history[i] == history[i - 1] else 1
		longest = maxi(longest, run_length)
	return longest


func _living_indexes(combat: CombatEngine) -> Array[int]:
	var out: Array[int] = []
	for hero: HeroState in combat.living_heroes():
		out.append(hero.index)
	return out


func _per_hit(combat: CombatEngine, enemy_index: int = 0) -> int:
	return int(combat.demand_preview(enemy_index)["per_hit"])


# ---------------------------------------------------------------- sequence AI

func test_sequence_ai_cycles_in_order() -> void:
	var combat := Fixture.engine(["helper"], ["leaky_tap"], 11)
	var expected: Array[StringName] = [&"drip", &"drip", &"flood", &"drip", &"drip", &"flood", &"drip"]
	assert_eq(_announced_moves(combat, 0, 7), expected)


func test_two_leaky_taps_each_follow_the_cycle() -> void:
	var combat := Fixture.engine(["helper"], ["leaky_tap", "leaky_tap"], 12)
	var expected: Array[StringName] = [&"drip", &"drip", &"flood", &"drip", &"drip", &"flood"]
	var first_tap: Array[StringName] = []
	var second_tap: Array[StringName] = []
	for i: int in expected.size():
		first_tap.append(combat.enemies[0].demand.move.id)
		second_tap.append(combat.enemies[1].demand.move.id)
		_end_round(combat)
	assert_eq(first_tap, expected, "first tap")
	assert_eq(second_tap, expected, "second tap")


func test_every_sequence_enemy_cycles_through_its_order() -> void:
	for enemy_def: EnemyDef in Fixture.db().enemies.values():
		if enemy_def.ai_type != &"sequence":
			continue
		var combat := Fixture.engine(["helper"], [String(enemy_def.id)], 5)
		var enemy := combat.enemies[0]
		var length := enemy_def.order.size() * 3
		_choose_many(combat, enemy, length - 1)
		var expected: Array[StringName] = []
		for i: int in length:
			expected.append(enemy_def.order[i % enemy_def.order.size()])
		assert_eq(enemy.move_history, expected, "%s cycles through %s" % [enemy_def.id, enemy_def.order])


# ---------------------------------------------------------------- first move

func test_first_move_is_always_used_first() -> void:
	var firsts: Dictionary[String, StringName] = {"rival_clerk": &"gossip", "the_auditor": &"recount"}
	for enemy_id: String in firsts:
		var wrong: Array[String] = []
		for seed_value: int in range(1, 41):
			var combat := Fixture.engine(["helper"], [enemy_id], seed_value)
			var opening := combat.enemies[0].demand.move.id
			if opening != firsts[enemy_id]:
				wrong.append("seed %d: %s" % [seed_value, opening])
		assert_eq(wrong.size(), 0, "%s always opens with %s; wrong openings: %s" % [enemy_id, firsts[enemy_id], wrong])


func test_first_move_only_forces_the_first_demand() -> void:
	var second_moves: Dictionary[StringName, int] = {}
	for seed_value: int in range(1, 41):
		var combat := Fixture.engine(["helper"], ["rival_clerk"], seed_value)
		combat._choose_demand(combat.enemies[0])
		var second := combat.enemies[0].demand.move.id
		second_moves[second] = int(second_moves.get(second, 0)) + 1
	assert_gt(second_moves.size(), 1, "the second Demand is a weighted pick: %s" % second_moves)


func test_first_move_counts_toward_max_repeat() -> void:
	# The Auditor opens with Recount and allows each move max_repeat times in a row, so the forced
	# opening counts: Recount can never fill the next max_repeat Demands too.
	var auditor: EnemyDef = Fixture.db().enemies[&"the_auditor"]
	assert_gt(auditor.max_repeat, 0, "the Auditor limits repeats")
	var repeats: Array[int] = []
	for seed_value: int in range(1, 41):
		var combat := Fixture.engine(["helper"], ["the_auditor"], seed_value)
		var enemy := combat.enemies[0]
		_choose_many(combat, enemy, auditor.max_repeat)
		if enemy.move_history.count(auditor.first_move) == enemy.move_history.size():
			repeats.append(seed_value)
	assert_eq(repeats.size(), 0, "seeds where %s came more than %d times in a row: %s" % [auditor.first_move, auditor.max_repeat, repeats])


# ---------------------------------------------------------------- weighted AI

func test_weighted_ai_never_repeats_a_move_more_than_max_repeat() -> void:
	var checked: int = 0
	for enemy_def: EnemyDef in Fixture.db().enemies.values():
		if enemy_def.ai_type != &"weighted" or enemy_def.max_repeat <= 0:
			continue
		checked += 1
		var combat := Fixture.engine(["helper"], [String(enemy_def.id)], 77)
		var enemy := combat.enemies[0]
		_choose_many(combat, enemy, 600)
		assert_eq(_longest_run(enemy.move_history), enemy_def.max_repeat,
			"%s repeats a move at most (and sometimes exactly) %d times in a row" % [enemy_def.id, enemy_def.max_repeat])
		for move_id: StringName in enemy_def.move_order:
			assert_has(enemy.move_history, move_id, "%s sometimes uses %s" % [enemy_def.id, move_id])
	assert_gte(checked, 5, "at least goat, customer, clerk, pigeon and auditor are weighted with a max_repeat")


func test_weighted_picks_follow_the_weights() -> void:
	# Office Pigeon: two weighted moves with a max_repeat. Over many picks the heavier one still leads.
	var pigeon: EnemyDef = Fixture.db().enemies[&"pigeon"]
	var peck_weight := pigeon.moves[&"peck"].weight
	var coo_weight := pigeon.moves[&"coo"].weight
	var combat := Fixture.engine(["helper"], ["pigeon"], 13)
	var enemy := combat.enemies[0]
	_choose_many(combat, enemy, 999)
	var pecks := enemy.move_history.count(&"peck")
	var coos := enemy.move_history.count(&"coo")
	assert_eq(enemy.move_history.size(), 1000)
	assert_eq(pecks + coos, 1000, "only its own moves")
	assert_between(pecks, 1, 999, "both moves are picked")
	if peck_weight > coo_weight:
		assert_gt(pecks, coos, "Peck (%d) is picked more often than Coo (%d)" % [peck_weight, coo_weight])
	elif coo_weight > peck_weight:
		assert_gt(coos, pecks, "Coo (%d) is picked more often than Peck (%d)" % [coo_weight, peck_weight])


func test_max_repeat_holds_over_real_enemy_turns() -> void:
	for enemy_id: String in ["stubborn_goat", "angry_customer", "rival_clerk", "pigeon", "the_auditor"]:
		var combat := Fixture.engine(ALL_HEROES, [enemy_id], 21)
		var rounds: int = 0
		while not combat.is_over() and rounds < 30:
			_end_round(combat)
			rounds += 1
		var enemy := combat.enemies[0]
		assert_gt(enemy.move_history.size(), 5, "%s took several turns" % enemy_id)
		assert_lte(_longest_run(enemy.move_history), enemy.def.max_repeat,
			"%s history %s" % [enemy_id, enemy.move_history])


# ---------------------------------------------------------------- Demand targets

func test_demand_target_is_always_a_living_hero() -> void:
	var combat := Fixture.engine(ALL_HEROES, ["stubborn_goat"], 9)
	combat.deal_hit(null, combat.heroes[1], 999, true)
	combat.deal_hit(null, combat.heroes[3], 999, true)
	assert_eq(_living_indexes(combat), [0, 2] as Array[int], "heroes 1 and 3 are out")
	var enemy := combat.enemies[0]
	var counts: Dictionary[int, int] = {}
	for i: int in 200:
		combat._choose_demand(enemy)
		var target := enemy.demand.target_hero
		counts[target] = int(counts.get(target, 0)) + 1
	var bad: Array[int] = []
	for target: int in counts:
		if target != 0 and target != 2:
			bad.append(target)
	assert_eq(bad.size(), 0, "Demands aimed at heroes who are out: %s (counts %s)" % [bad, counts])
	assert_true(counts.has(0) and counts.has(2), "both living heroes get targeted: %s" % counts)


func test_solo_demand_targets_the_only_hero() -> void:
	var combat := Fixture.engine(["crow"], ["pigeon", "pigeon", "pigeon"], 4)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.demand.target_hero, 0)


func test_demand_aimed_at_a_fallen_hero_hits_another_living_hero() -> void:
	var combat := Fixture.engine(["helper", "hunter"], ["poke_dummy"], 3)
	var enemy := combat.enemies[0]
	enemy.demand.target_hero = 1
	combat.deal_hit(null, combat.heroes[1], 999, true)
	combat.take_events()
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	var resolved := Fixture.of_type(combat.take_events(), "demand_resolved")
	assert_eq(resolved.size(), 1)
	assert_eq(int(resolved[0].data["target_hero"]), 0, "the Demand switches to the living hero")
	var helper: HeroDef = Fixture.db().heroes[&"helper"]
	assert_eq(combat.heroes[0].hp, helper.job_security - POKE, "and its Pressure lands there")
	assert_eq(enemy.demand.target_hero, 0, "the next Demand also aims at the living hero")


func test_demands_aim_only_at_living_heroes_as_heroes_fall() -> void:
	var combat := Fixture.engine(ALL_HEROES, ["the_auditor"], 8)
	# Leave heroes 1 and 2 nearly out so they fall during the Job.
	for index: int in [1, 2]:
		var hero := combat.heroes[index]
		combat.deal_hit(null, hero, hero.hp - 3, true)
	combat.take_events()
	var bad: Array[String] = []
	var resolved_count: int = 0
	for round_index: int in 25:
		if combat.is_over():
			break
		var living_before := _living_indexes(combat)
		_end_round(combat)
		for event: CombatEvent in Fixture.of_type(combat.take_events(), "demand_resolved"):
			resolved_count += 1
			var target := int(event.data["target_hero"])
			if not living_before.has(target):
				bad.append("round %d: Demand resolved at hero %d, living were %s" % [round_index, target, living_before])
		for enemy: EnemyState in combat.living_enemies():
			var aimed := enemy.demand.target_hero if enemy.demand != null else -1
			if not combat.is_over() and not _living_indexes(combat).has(aimed):
				bad.append("round %d: next Demand aims at hero %d, living are %s" % [round_index, aimed, _living_indexes(combat)])
	assert_eq(bad.size(), 0, "\n".join(bad))
	assert_gt(resolved_count, 2, "several Demands resolved")
	assert_lt(combat.living_heroes().size(), 4, "some heroes fell")


# ---------------------------------------------------------------- demand_preview

func test_preview_shows_the_base_demand() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"])
	var preview := combat.demand_preview(0)
	assert_eq(preview["move"], &"poke")
	assert_eq(preview["intent"], &"attack")
	assert_eq(int(preview["per_hit"]), POKE)
	assert_eq(int(preview["hits"]), 1)
	assert_eq(int(preview["target_hero"]), 0)
	assert_false(bool(preview["cancelled"]))


func test_focus_on_the_enemy_adds_to_per_hit() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"])
	combat.add_status(combat.enemies[0], &"focus", 2)
	assert_eq(_per_hit(combat), POKE + _focus(2))


func test_rattled_on_the_hero_multiplies_per_hit_rounded_down() -> void:
	var rattled := _status(&"rattled").incoming_mult
	var combat := Fixture.engine(["helper"], ["poke_dummy"])
	combat.add_status(combat.heroes[0], &"rattled", 1)
	assert_eq(_per_hit(combat), _hit(POKE, 1.0, rattled), "5 x Rattled, rounded down")
	combat.add_status(combat.enemies[0], &"focus", 2)
	assert_eq(_per_hit(combat), _hit(POKE + _focus(2), 1.0, rattled), "(5 + 2 Focus) x Rattled, rounded down")


func test_distracted_and_rattled_round_down_once_at_the_end() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"])
	var distracted := _status(&"distracted").outgoing_mult
	var rattled := _status(&"rattled").incoming_mult
	combat.add_status(combat.enemies[0], &"distracted", 1)
	assert_eq(_per_hit(combat), _hit(POKE, distracted), "5 x Distracted")
	combat.add_status(combat.heroes[0], &"rattled", 1)
	assert_eq(_per_hit(combat), _hit(POKE, distracted, rattled), "5 x Distracted x Rattled, rounded once")


func test_preview_of_a_multi_hit_demand() -> void:
	var combat := Fixture.engine(["helper"], ["angry_customer"])
	var enemy := combat.enemies[0]
	var complain := enemy.def.moves[&"complain"]
	var base := int(complain.effects[0]["amount"])
	enemy.demand = Demand.new(complain, 0)
	assert_eq(_per_hit(combat), base)
	assert_eq(int(combat.demand_preview(0)["hits"]), int(complain.effects[0].get("hits", 1)))
	combat.add_status(enemy, &"focus", 2)
	assert_eq(_per_hit(combat), base + _focus(2), "Focus adds to every hit")


func test_preview_of_a_demand_without_pressure() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"])
	var preview := combat.demand_preview(0)
	assert_eq(int(preview["per_hit"]), -1)
	assert_eq(int(preview["hits"]), 0)
	assert_eq(preview["intent"], &"buff")
	assert_true(combat.demand_preview(5).is_empty(), "no such enemy")
	assert_true(combat.demand_preview(-1).is_empty(), "negative index")


func test_preview_changes_nothing() -> void:
	var combat := Fixture.engine(["helper", "hunter"], ["stubborn_goat", "pigeon"], 4)
	combat.add_status(combat.heroes[0], &"rattled", 1)
	combat.take_events()
	var rng_before := combat.rng.get_state()
	var state_before := _state_text(combat)
	for i: int in combat.enemies.size():
		combat.demand_preview(i)
	assert_eq(combat.take_events().size(), 0, "no events")
	assert_eq(combat.rng.get_state(), rng_before, "no random draws")
	assert_eq(_state_text(combat), state_before, "no state changes")


func test_preview_matches_the_pressure_the_hero_takes() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"])
	combat.add_status(combat.enemies[0], &"focus", 2)
	var per_hit := _per_hit(combat)
	var hp_before := combat.heroes[0].hp
	combat.end_turn(0)
	assert_eq(hp_before - combat.heroes[0].hp, per_hit)


func test_demand_set_event_reports_per_hit_after_modifiers() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"])
	combat.add_status(combat.enemies[0], &"focus", 2)
	combat.take_events()
	combat.end_turn(0)
	var set_events := Fixture.of_type(combat.take_events(), "demand_set")
	assert_eq(set_events.size(), 1)
	assert_eq(int(set_events[0].data["enemy"]), 0)
	assert_eq(int(set_events[0].data["per_hit"]), POKE + _focus(2))


func test_gossip_rattled_shown_in_the_preview_applies_to_the_next_demand() -> void:
	# Spec 11: Gossip puts 1 Rattled on the hero; spec 11 again: the Demand shows Pressure per hit
	# after modifiers. During the hero turn the preview counts that Rattled, so the hit that follows
	# should too.
	var combat := Fixture.engine(["helper"], ["rival_clerk"], 1)
	var clerk := combat.enemies[0]
	assert_eq(clerk.demand.move.id, &"gossip")
	var gossip_rattled: int = 0
	for effect: Dictionary in clerk.def.moves[&"gossip"].effects:
		if str(effect.get("status", "")) == "rattled":
			gossip_rattled = int(effect["amount"])
	combat.end_turn(0)
	assert_eq(combat.heroes[0].stacks(&"rattled"), gossip_rattled, "Gossip left its Rattled on the hero")
	var complaint := clerk.def.moves[&"file_complaint"]
	clerk.demand = Demand.new(complaint, 0)
	var shown := _per_hit(combat)
	assert_eq(shown, _hit(int(complaint.effects[0]["amount"]), 1.0, _status(&"rattled").incoming_mult), "Pressure x Rattled, rounded down")
	var hp_before := combat.heroes[0].hp
	combat.end_turn(0)
	assert_eq(hp_before - combat.heroes[0].hp, shown, "the hero takes the Pressure the Demand showed")


## Text of everything a preview could change: Trouble, Job Security, Cool Head, statuses, Demands.
func _state_text(combat: CombatEngine) -> String:
	var parts: Array[String] = []
	for hero: HeroState in combat.heroes:
		parts.append("hero %d hp=%d ch=%d st=%s hand=%d" % [hero.index, hero.hp, hero.cool_head, hero.statuses, hero.hand.size()])
	for enemy: EnemyState in combat.enemies:
		var demand_text := "none" if enemy.demand == null else "%s@%d" % [enemy.demand.move.id, enemy.demand.target_hero]
		parts.append("enemy %d hp=%d ch=%d st=%s demand=%s history=%s" % [enemy.index, enemy.hp, enemy.cool_head, enemy.statuses, demand_text, enemy.move_history])
	return "\n".join(parts)

extends GutTest
## The Hunter's mechanics (spec 10.2): Big Talk, Bravado, Fearless, Traps and his card pool.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
## Test-fixture enemies (tests/fixtures/data): dummy and poke_dummy have 999 Trouble,
## poke_dummy makes 5 Pressure every turn, glass_dummy has 10 Trouble.
const DUMMY_TROUBLE := 999
const GLASS_TROUBLE := 10
const POKE := 5


## A card's rules as loaded ("+" gives the upgraded form). Tuning numbers are read from here,
## so rebalancing the data does not break the tests.
func _def(card_id: String) -> CardDef:
	return Fixture.db().card_def(StringName(card_id))


## The amount of one of a card's effects.
func _amount(card_id: String, effect_index: int = 0) -> int:
	return int(_def(card_id).effects[effect_index]["amount"])


## How many hits one of a card's effects makes.
func _hits(card_id: String, effect_index: int = 0) -> int:
	return int(_def(card_id).effects[effect_index].get("hits", 1))


## The amount of the first effect with this op in one of a card's nested lists (such as "on_defeat").
func _nested_amount(card_id: String, effect_index: int, key: String, op: StringName) -> int:
	var nested: Array = _def(card_id).effects[effect_index][key]
	for effect: Dictionary in nested:
		if EffectData.op_of(effect) == op:
			return int(effect["amount"])
	return 0


func _status(status_id: StringName) -> StatusDef:
	return Fixture.db().statuses[status_id]


## Bravado the Big Talk trait gives at the start of each Job.
func _big_talk_bravado() -> int:
	for trigger: StatusTrigger in _status(&"big_talk").triggers:
		for effect: Dictionary in trigger.effects:
			if EffectData.op_of(effect) == &"apply_status" and str(effect.get("status", "")) == "bravado":
				return int(effect["amount"])
	return 0


## Progress each Bravado stack adds to each hit.
func _bravado_bonus(stacks: int) -> int:
	return stacks * _status(&"bravado").progress_bonus_per_stack


## A hit on a Rattled target, rounded down the way the engine does.
func _rattled(base: int) -> int:
	return floori(float(base) * _status(&"rattled").incoming_mult)


func _job_security() -> int:
	var hunter: HeroDef = Fixture.db().heroes[&"hunter"]
	return hunter.job_security


func _energy_per_turn() -> int:
	return Fixture.db().config_int("energy_per_turn")


## A Hunter Job with an empty hand, so each test controls exactly what is played.
func _hunter_job(enemy_ids: Array, seed_value: int) -> CombatEngine:
	var combat := Fixture.engine(["hunter"], enemy_ids, seed_value)
	Fixture.clear_hand(combat)
	return combat


## Gives the Hunter a fresh copy of a card and plays it.
func _play(combat: CombatEngine, card_id: String, target_index: int = -1) -> StringName:
	var card := Fixture.give(combat, card_id)
	return combat.play_card(0, card.uid, target_index)


## Hit events that landed on an enemy.
func _enemy_hits(events: Array[CombatEvent]) -> Array[CombatEvent]:
	var out: Array[CombatEvent] = []
	for event: CombatEvent in Fixture.of_type(events, "hit"):
		var target: Dictionary = event.data["target"]
		if str(target["side"]) == "enemy":
			out.append(event)
	return out


func _first_index_of(events: Array[CombatEvent], type: String) -> int:
	for i: int in events.size():
		if events[i].type == StringName(type):
			return i
	return -1


func _first_trigger_of(events: Array[CombatEvent], status_id: StringName) -> int:
	for i: int in events.size():
		if events[i].type == &"status_triggered" and StringName(str(events[i].data["status"])) == status_id:
			return i
	return -1


# ================================================================ Big Talk and Bravado

func test_big_talk_gives_its_bravado_at_job_start() -> void:
	var big_talk := _big_talk_bravado()
	assert_gt(big_talk, 0, "Big Talk gives some Bravado")
	var combat := Fixture.engine(["hunter"], ["dummy"], 101)
	var hero := combat.heroes[0]
	assert_eq(hero.stacks(&"big_talk"), 1, "trait status given")
	assert_eq(hero.stacks(&"bravado"), big_talk, "Big Talk: start the Job with its Bravado")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"bravado"), big_talk, "Big Talk fires once per Job, not every turn")


func test_bravado_adds_its_progress_per_stack_per_hit() -> void:
	var fire := _amount("hunter_fire")
	var first_hit := fire + _bravado_bonus(_big_talk_bravado())
	var combat := _hunter_job(["dummy"], 102)
	var enemy := combat.enemies[0]
	assert_eq(_play(combat, "hunter_fire", 0), CombatEngine.OK)
	assert_eq(enemy.hp, DUMMY_TROUBLE - first_hit, "Fire! with the Bravado from Big Talk")
	combat.set_status(combat.heroes[0], &"bravado", 5)
	assert_eq(_play(combat, "hunter_fire", 0), CombatEngine.OK)
	assert_eq(enemy.hp, DUMMY_TROUBLE - first_hit - (fire + _bravado_bonus(5)), "Fire! with 5 Bravado")


func test_bravado_does_not_add_cool_head() -> void:
	var combat := _hunter_job(["dummy"], 103)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"bravado", 4)
	assert_eq(_play(combat, "hunter_take_cover"), CombatEngine.OK)
	assert_eq(hero.cool_head, _amount("hunter_take_cover"), "Bravado is a Progress bonus only")


func test_tall_tale_gains_bravado_and_draws() -> void:
	var big_talk := _big_talk_bravado()
	var combat := _hunter_job(["dummy"], 104)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "hunter_tall_tale"), CombatEngine.OK)
	assert_eq(hero.stacks(&"bravado"), big_talk + _amount("hunter_tall_tale", 0))
	assert_eq(hero.hand.size(), _amount("hunter_tall_tale", 1), "draws its cards")
	assert_eq(_play(combat, "hunter_tall_tale+"), CombatEngine.OK)
	assert_eq(hero.stacks(&"bravado"), big_talk + _amount("hunter_tall_tale", 0) + _amount("hunter_tall_tale+", 0),
		"upgraded Bravado")


func test_losing_job_security_halves_bravado_rounding_down() -> void:
	# Spec 9: Bravado loses half its stacks rounded up, so the stacks that remain round down.
	for pair: Array in [[5, 2], [4, 2], [7, 3], [1, 0]]:
		var before: int = int(pair[0])
		var after: int = int(pair[1])
		var combat := _hunter_job(["poke_dummy"], 105)
		var hero := combat.heroes[0]
		combat.set_status(hero, &"bravado", before)
		assert_eq(combat.end_turn(0), CombatEngine.OK)
		assert_eq(hero.hp, _job_security() - POKE, "the Poke landed unblocked")
		assert_eq(hero.stacks(&"bravado"), after, "%d Bravado is halved to %d" % [before, after])


func test_fully_blocked_pressure_does_not_halve_bravado() -> void:
	var combat := _hunter_job(["poke_dummy"], 106)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"bravado", 5)
	assert_eq(_play(combat, "hunter_take_cover"), CombatEngine.OK)
	assert_eq(hero.cool_head, _amount("hunter_take_cover"), "Take Cover gives its Cool Head")
	hero.cool_head = POKE
	assert_eq(hero.cool_head, POKE, "exactly enough Cool Head for the Poke")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, _job_security(), "no Job Security lost")
	assert_eq(hero.stacks(&"bravado"), 5, "no Job Security lost, so Bravado stays")


func test_partly_blocked_pressure_still_halves_bravado() -> void:
	var combat := _hunter_job(["poke_dummy"], 107)
	var hero := combat.heroes[0]
	combat.set_status(hero, &"bravado", 5)
	hero.cool_head = 3
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, _job_security() - (POKE - 3), "Cool Head absorbed 3 of the 5")
	assert_eq(hero.stacks(&"bravado"), 2)


func test_fearless_stops_bravado_being_halved() -> void:
	var combat := _hunter_job(["poke_dummy"], 108)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "hunter_fearless")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - _def("hunter_fearless").cost, "Fearless costs its Energy")
	assert_true(hero.powers_played.has(card), "a Power leaves the deck for the Job")
	assert_eq(hero.stacks(&"fearless"), _amount("hunter_fearless"))
	combat.set_status(hero, &"bravado", 5)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, _job_security() - POKE)
	assert_eq(hero.stacks(&"bravado"), 5, "Fearless: Bravado kept after losing Job Security")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, _job_security() - 2 * POKE)
	assert_eq(hero.stacks(&"bravado"), 5, "still kept on later turns")


# ================================================================ Traps

func test_bear_trap_goes_off_when_the_demand_starts_and_is_removed() -> void:
	var trap := _amount("hunter_bear_trap")
	var combat := _hunter_job(["poke_dummy"], 109)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	combat.set_status(hero, &"bravado", 5)
	assert_eq(_play(combat, "hunter_bear_trap", 0), CombatEngine.OK)
	assert_eq(enemy.stacks(&"trapped"), trap, "its Trap is set")
	assert_eq(enemy.hp, DUMMY_TROUBLE, "setting a Trap makes no Progress yet")
	combat.take_events()
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	var events := combat.take_events()
	assert_eq(enemy.hp, DUMMY_TROUBLE - trap, "unmodified: the Hunter's 5 Bravado is not added")
	assert_eq(enemy.stacks(&"trapped"), 0, "the Trap is removed once it goes off")
	var trap_at := _first_trigger_of(events, &"trapped")
	var demand_at := _first_index_of(events, "demand_resolved")
	assert_gt(trap_at, -1, "the Trap went off")
	assert_gt(demand_at, trap_at, "the Trap goes off before the Demand happens")
	assert_eq(hero.hp, _job_security() - POKE, "the Demand still happened")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(enemy.hp, DUMMY_TROUBLE - trap, "a Trap goes off only once")


func test_upgraded_bear_trap_sets_its_upgraded_trap() -> void:
	var trap := _amount("hunter_bear_trap+")
	var combat := _hunter_job(["dummy"], 110)
	var enemy := combat.enemies[0]
	assert_eq(_play(combat, "hunter_bear_trap+", 0), CombatEngine.OK)
	assert_eq(enemy.stacks(&"trapped"), trap)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(enemy.hp, DUMMY_TROUBLE - trap)


func test_trap_ignores_the_trapped_enemys_own_bonuses() -> void:
	var combat := _hunter_job(["dummy"], 111)
	var enemy := combat.enemies[0]
	combat.add_status(enemy, &"focus", 3)
	combat.add_status(enemy, &"distracted", 1)
	assert_eq(_play(combat, "hunter_bear_trap", 0), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(enemy.hp, DUMMY_TROUBLE - _amount("hunter_bear_trap"), "unmodified hits skip Focus and Distracted")


func test_trap_that_sorts_the_last_enemy_wins_before_its_demand() -> void:
	var combat := _hunter_job(["poke_dummy"], 112)
	var hero := combat.heroes[0]
	var enemy := combat.enemies[0]
	enemy.hp = mini(6, _amount("hunter_bear_trap"))
	assert_eq(_play(combat, "hunter_bear_trap", 0), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_false(enemy.is_alive(), "the Trap sorted it")
	assert_eq(combat.phase, CombatEngine.Phase.WON)
	assert_eq(hero.hp, _job_security(), "the hero takes no Pressure")


func test_trap_that_sorts_an_enemy_stops_only_its_demand() -> void:
	var combat := _hunter_job(["poke_dummy", "poke_dummy"], 113)
	var hero := combat.heroes[0]
	var trapped := combat.enemies[0]
	trapped.hp = mini(6, _amount("hunter_bear_trap"))
	assert_eq(_play(combat, "hunter_bear_trap", 0), CombatEngine.OK)
	combat.take_events()
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	var events := combat.take_events()
	assert_false(trapped.is_alive(), "the Trap sorted it")
	assert_null(trapped.demand, "a sorted enemy has no Demand")
	assert_eq(hero.hp, _job_security() - POKE, "only the other enemy's Poke landed")
	var resolved := Fixture.of_type(events, "demand_resolved")
	assert_eq(resolved.size(), 1, "one Demand happened")
	if resolved.size() == 1:
		assert_eq(int(resolved[0].data["enemy"]), 1, "it was the untrapped enemy's")
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN, "the Job goes on")
	assert_eq(combat.turn_number, 2)


func test_trap_line_traps_all_enemies() -> void:
	var trap := _amount("hunter_trap_line")
	var combat := _hunter_job(["dummy", "dummy", "dummy"], 114)
	var card := Fixture.give(combat, "hunter_trap_line")
	assert_false(card.def.needs_target, "Trap Line needs no chosen enemy")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.stacks(&"trapped"), trap, "enemy %d is trapped" % enemy.index)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.hp, DUMMY_TROUBLE - trap, "enemy %d's Trap went off" % enemy.index)
		assert_eq(enemy.stacks(&"trapped"), 0, "enemy %d's Trap is removed" % enemy.index)


func test_upgraded_trap_line_sets_its_upgraded_traps() -> void:
	var combat := _hunter_job(["dummy", "dummy"], 115)
	assert_eq(_play(combat, "hunter_trap_line+"), CombatEngine.OK)
	for enemy: EnemyState in combat.enemies:
		assert_eq(enemy.stacks(&"trapped"), _amount("hunter_trap_line+"))


func test_lure_rattles_and_traps_and_rattled_boosts_the_trap() -> void:
	var rattled := _amount("hunter_lure", 0)
	var trap := _amount("hunter_lure", 1)
	var combat := _hunter_job(["dummy"], 116)
	var enemy := combat.enemies[0]
	assert_eq(_play(combat, "hunter_lure", 0), CombatEngine.OK)
	assert_eq(enemy.stacks(&"rattled"), rattled)
	assert_eq(enemy.stacks(&"trapped"), trap)
	assert_eq(enemy.hp, DUMMY_TROUBLE, "Lure makes no Progress itself")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(enemy.hp, DUMMY_TROUBLE - _rattled(trap), "the Trap x Rattled, rounded down")
	assert_eq(enemy.stacks(&"trapped"), 0)
	assert_eq(enemy.stacks(&"rattled"), rattled - 1, "Rattled ticks down at the enemy's turn end")


func test_lure_rattled_boosts_the_hunters_hits() -> void:
	var combat := _hunter_job(["dummy"], 117)
	var enemy := combat.enemies[0]
	assert_eq(_play(combat, "hunter_lure+", 0), CombatEngine.OK)
	assert_eq(enemy.stacks(&"rattled"), _amount("hunter_lure+", 0), "upgraded Rattled")
	assert_eq(enemy.stacks(&"trapped"), _amount("hunter_lure+", 1), "upgraded Trap")
	assert_eq(_play(combat, "hunter_fire", 0), CombatEngine.OK)
	assert_eq(enemy.hp, DUMMY_TROUBLE - _rattled(_amount("hunter_fire") + _bravado_bonus(_big_talk_bravado())),
		"(Fire! + Big Talk Bravado) x Rattled")


# ================================================================ attacks

func test_double_barrel_adds_bravado_to_each_of_its_hits() -> void:
	var hits := _hits("hunter_double_barrel")
	var per_hit := _amount("hunter_double_barrel") + _bravado_bonus(3)
	var combat := _hunter_job(["dummy"], 118)
	var enemy := combat.enemies[0]
	combat.set_status(combat.heroes[0], &"bravado", 3)
	combat.take_events()
	assert_eq(_play(combat, "hunter_double_barrel", 0), CombatEngine.OK)
	var hit_events := _enemy_hits(combat.take_events())
	assert_eq(hit_events.size(), hits, "its hits")
	for hit: CombatEvent in hit_events:
		assert_eq(int(hit.data["amount"]), per_hit, "Bravado is added to each hit")
	assert_eq(enemy.hp, DUMMY_TROUBLE - hits * per_hit)
	assert_eq(_play(combat, "hunter_double_barrel+", 0), CombatEngine.OK)
	assert_eq(enemy.hp, DUMMY_TROUBLE - hits * per_hit
		- _hits("hunter_double_barrel+") * (_amount("hunter_double_barrel+") + _bravado_bonus(3)), "upgraded hits")


func test_wild_shot_hits_random_enemies_several_times() -> void:
	var hits := _hits("hunter_wild_shot")
	var combat := _hunter_job(["dummy", "dummy", "dummy"], 119)
	var card := Fixture.give(combat, "hunter_wild_shot")
	assert_false(card.def.needs_target, "Wild Shot picks its own targets")
	combat.take_events()
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	var hit_events := _enemy_hits(combat.take_events())
	assert_eq(hit_events.size(), hits, "its hits")
	var total: int = 0
	for enemy: EnemyState in combat.enemies:
		total += DUMMY_TROUBLE - enemy.hp
	assert_eq(total, hits * (_amount("hunter_wild_shot") + _bravado_bonus(_big_talk_bravado())),
		"each hit is its Progress + Big Talk Bravado")


func test_upgraded_wild_shot_hits_its_upgraded_number_of_times() -> void:
	var combat := _hunter_job(["dummy", "dummy"], 120)
	combat.take_events()
	assert_eq(_play(combat, "hunter_wild_shot+"), CombatEngine.OK)
	assert_eq(_enemy_hits(combat.take_events()).size(), _hits("hunter_wild_shot+"))


func test_wild_shot_is_seeded_and_spreads_across_enemies() -> void:
	var hit_enemies: Dictionary = {}
	for seed_value: int in range(1, 21):
		var first := _wild_shot_result(seed_value)
		assert_eq(_wild_shot_result(seed_value), first, "seed %d gives the same targets" % seed_value)
		for i: int in first.size():
			if first[i] < DUMMY_TROUBLE:
				hit_enemies[i] = true
	assert_gt(hit_enemies.size(), 1, "over 20 seeds, more than one enemy gets hit")


func _wild_shot_result(seed_value: int) -> Array[int]:
	var combat := _hunter_job(["dummy", "dummy", "dummy"], seed_value)
	_play(combat, "hunter_wild_shot")
	var out: Array[int] = []
	for enemy: EnemyState in combat.enemies:
		out.append(enemy.hp)
	return out


func test_wild_shot_only_hits_living_enemies() -> void:
	var hits := _hits("hunter_wild_shot")
	var combat := _hunter_job(["glass_dummy", "dummy"], 121)
	# At most Big Game's own Progress left, so it always sorts the glass dummy whatever the tuning.
	combat.enemies[0].hp = mini(GLASS_TROUBLE, _amount("hunter_big_game"))
	assert_eq(_play(combat, "hunter_big_game", 0), CombatEngine.OK)
	assert_false(combat.enemies[0].is_alive(), "Big Game sorted the glass dummy")
	combat.take_events()
	assert_eq(_play(combat, "hunter_wild_shot"), CombatEngine.OK)
	var hit_events := _enemy_hits(combat.take_events())
	assert_eq(hit_events.size(), hits)
	for hit: CombatEvent in hit_events:
		var target: Dictionary = hit.data["target"]
		assert_eq(int(target["index"]), 1, "every hit lands on the living enemy")
	assert_eq(combat.enemies[1].hp,
		DUMMY_TROUBLE - hits * (_amount("hunter_wild_shot") + _bravado_bonus(_big_talk_bravado())))


func test_trophy_shot_that_sorts_gains_energy_and_draws() -> void:
	var combat := _hunter_job(["glass_dummy", "dummy"], 122)
	var hero := combat.heroes[0]
	# At most Trophy Shot's own Progress left, so it always sorts the glass dummy whatever the tuning.
	combat.enemies[0].hp = mini(GLASS_TROUBLE, _amount("hunter_trophy_shot"))
	assert_eq(_play(combat, "hunter_trophy_shot", 0), CombatEngine.OK)
	assert_false(combat.enemies[0].is_alive(), "Trophy Shot sorts the glass dummy")
	assert_eq(hero.energy, _energy_per_turn() - _def("hunter_trophy_shot").cost
		+ _nested_amount("hunter_trophy_shot", 0, "on_defeat", &"gain_energy"), "paid its cost, gained its Energy")
	assert_eq(hero.hand.size(), _nested_amount("hunter_trophy_shot", 0, "on_defeat", &"draw"), "drew its cards")
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN)


func test_trophy_shot_that_does_not_sort_gives_nothing_extra() -> void:
	var combat := _hunter_job(["dummy"], 123)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "hunter_trophy_shot", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - (_amount("hunter_trophy_shot") + _bravado_bonus(_big_talk_bravado())))
	assert_eq(hero.energy, _energy_per_turn() - _def("hunter_trophy_shot").cost, "no Energy gained")
	assert_eq(hero.hand.size(), 0, "no cards drawn")


func test_upgraded_trophy_shot_makes_its_upgraded_progress() -> void:
	var combat := _hunter_job(["dummy"], 124)
	assert_eq(_play(combat, "hunter_trophy_shot+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - (_amount("hunter_trophy_shot+") + _bravado_bonus(_big_talk_bravado())))
	assert_eq(combat.heroes[0].energy, _energy_per_turn() - _def("hunter_trophy_shot+").cost)


func test_point_blank_counts_bravado_as_card_bonus_and_flat_bonus() -> void:
	var base := _amount("hunter_point_blank")
	var bonus_per := int(_def("hunter_point_blank").effects[0]["bonus_per"])
	for bravado: int in [0, 2, 4]:
		var combat := _hunter_job(["dummy"], 125)
		combat.set_status(combat.heroes[0], &"bravado", bravado)
		assert_eq(_play(combat, "hunter_point_blank", 0), CombatEngine.OK)
		assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - (base + bonus_per * bravado + _bravado_bonus(bravado)),
			"base + %d (card bonus) + %d (Bravado per hit)" % [bravado, bravado])


func test_upgraded_point_blank_starts_from_its_upgraded_base() -> void:
	var bonus_per := int(_def("hunter_point_blank+").effects[0]["bonus_per"])
	var combat := _hunter_job(["dummy"], 126)
	combat.set_status(combat.heroes[0], &"bravado", 4)
	assert_eq(_play(combat, "hunter_point_blank+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - (_amount("hunter_point_blank+") + bonus_per * 4 + _bravado_bonus(4)))


func test_big_game_makes_its_progress() -> void:
	var first_hit := _amount("hunter_big_game") + _bravado_bonus(_big_talk_bravado())
	var combat := _hunter_job(["dummy"], 127)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "hunter_big_game", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - first_hit)
	assert_eq(hero.energy, _energy_per_turn() - _def("hunter_big_game").cost, "Big Game costs its Energy")
	hero.energy = _def("hunter_big_game+").cost
	assert_eq(_play(combat, "hunter_big_game+", 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, DUMMY_TROUBLE - first_hit
		- (_amount("hunter_big_game+") + _bravado_bonus(_big_talk_bravado())), "upgraded Progress")


# ================================================================ skills and powers

func test_brag_gains_bravado_and_adds_a_mishap() -> void:
	var big_talk := _big_talk_bravado()
	var mishaps := _amount("hunter_brag", 1)
	var combat := _hunter_job(["dummy"], 128)
	var hero := combat.heroes[0]
	var mishaps_before := hero.mishaps_in_piles()
	var discard_before := hero.discard_pile.size()
	assert_eq(_play(combat, "hunter_brag"), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - _def("hunter_brag").cost, "Brag costs its Energy")
	assert_eq(hero.stacks(&"bravado"), big_talk + _amount("hunter_brag", 0))
	assert_eq(hero.mishaps_in_piles(), mishaps_before + mishaps, "its Mishaps added")
	assert_eq(hero.discard_pile.size(), discard_before + mishaps + 1, "the Mishaps and Brag itself are discarded")
	assert_eq(hero.mishaps_in_hand(), 0, "the Mishap goes to the discard pile, not the hand")
	assert_eq(hero.sorry, mishaps, "a Mishap fills the Sorry Meter by 1")
	assert_eq(_play(combat, "hunter_brag+"), CombatEngine.OK)
	assert_eq(hero.stacks(&"bravado"), big_talk + _amount("hunter_brag", 0) + _amount("hunter_brag+", 0),
		"upgraded Bravado")
	assert_eq(hero.mishaps_in_piles(), mishaps_before + mishaps + _amount("hunter_brag+", 1))


func test_camouflage_gives_cool_head() -> void:
	var cool_head := _amount("hunter_camouflage")
	var combat := _hunter_job(["dummy"], 129)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "hunter_camouflage"), CombatEngine.OK)
	assert_eq(hero.cool_head, cool_head)
	assert_eq(_play(combat, "hunter_camouflage+"), CombatEngine.OK)
	assert_eq(hero.cool_head, cool_head + _amount("hunter_camouflage+"), "upgraded Cool Head")


func test_camouflage_is_retained_at_end_of_turn() -> void:
	# A deck of exactly two hands, so next turn's draw does not reshuffle the discarded card back.
	var deck: Array = []
	for i: int in 2 * Fixture.db().config_int("hand_size"):
		deck.append("hunter_take_cover")
	var combat := Fixture.engine(["hunter"], ["dummy"], 130, {0: deck})
	Fixture.clear_hand(combat)
	var hero := combat.heroes[0]
	var camouflage := Fixture.give(combat, "hunter_camouflage")
	var other := Fixture.give(combat, "hunter_fire")
	assert_true(camouflage.def.has_keyword(&"retain"))
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_true(hero.hand.has(camouflage), "Camouflage stays in hand")
	assert_false(hero.discard_pile.has(camouflage))
	assert_true(hero.discard_pile.has(other), "a card without Retain is discarded")
	assert_eq(hero.hand.size(), 1 + Fixture.db().config_int("hand_size"), "retained card plus the new draw")


func test_legendary_hunt_adds_bravado_at_each_turn_start() -> void:
	var big_talk := _big_talk_bravado()
	var per_turn := _amount("hunter_legendary_hunt")
	var combat := _hunter_job(["dummy"], 131)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "hunter_legendary_hunt")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - _def("hunter_legendary_hunt").cost, "Legendary Hunt costs its Energy")
	assert_true(hero.powers_played.has(card))
	assert_eq(hero.stacks(&"bravado"), big_talk, "no Bravado until the next turn starts")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"bravado"), big_talk + per_turn, "turn 2 start: more Bravado")
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"bravado"), big_talk + 2 * per_turn, "turn 3 start: more again")


func test_upgraded_legendary_hunt_adds_its_upgraded_bravado() -> void:
	var combat := _hunter_job(["dummy"], 132)
	var hero := combat.heroes[0]
	assert_eq(_play(combat, "hunter_legendary_hunt+"), CombatEngine.OK)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.stacks(&"bravado"), _big_talk_bravado() + _amount("hunter_legendary_hunt+"))

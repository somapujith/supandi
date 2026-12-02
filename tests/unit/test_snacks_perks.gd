extends GutTest
## Combat side of Snacks and Perks (spec 14): use_snack, Perk statuses from the loadout,
## energy_per_turn_bonus and first-turn Cool Head.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")


func _engine_with(loadout_setup: Callable, enemy_ids: Array = ["dummy"]) -> CombatEngine:
	var combat := CombatEngine.new(Fixture.db(), RngService.new(7))
	var loadout := HeroLoadout.starter(Fixture.db(), &"helper")
	loadout_setup.call(loadout)
	var loadouts: Array[HeroLoadout] = [loadout]
	var enemies: Array[StringName] = []
	for enemy_id: Variant in enemy_ids:
		enemies.append(StringName(str(enemy_id)))
	combat.start(loadouts, enemies)
	return combat


# ---------------------------------------------------------------- Snacks

func test_snack_without_target_runs_and_leaves_the_slot() -> void:
	var combat := _engine_with(func(l: HeroLoadout) -> void: l.snacks.append(&"energy_bar"))
	assert_eq(combat.heroes[0].snacks.size(), 1)
	assert_eq(combat.use_snack(0, 0), CombatEngine.OK)
	assert_eq(combat.heroes[0].energy, 3 + 2, "no Energy cost, +2 Energy")
	assert_eq(combat.heroes[0].snacks.size(), 0)


func test_targeted_snack_needs_a_living_enemy() -> void:
	var combat := _engine_with(func(l: HeroLoadout) -> void: l.snacks.append(&"spicy_chips"))
	assert_eq(combat.use_snack(0, 0), CombatEngine.ERR_BAD_TARGET)
	assert_eq(combat.heroes[0].snacks.size(), 1, "nothing changed on error")
	assert_eq(combat.use_snack(0, 0, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 999 - 15)


func test_bad_snack_slot_is_rejected() -> void:
	var combat := _engine_with(func(l: HeroLoadout) -> void: pass)
	assert_eq(combat.use_snack(0, 0), CombatEngine.ERR_NO_SNACK)
	assert_eq(combat.use_snack(0, -1), CombatEngine.ERR_NO_SNACK)


func test_snack_is_rejected_after_the_hero_ended_the_turn() -> void:
	var combat := Fixture.engine(["helper", "helper"], ["dummy"])
	combat.heroes[0].snacks.append(&"hot_tea")
	combat.end_turn(0)
	assert_eq(combat.use_snack(0, 0), CombatEngine.ERR_TURN_ENDED)
	assert_eq(combat.heroes[0].snacks.size(), 1)


func test_every_snack_can_be_used() -> void:
	for snack_id: StringName in Fixture.db().snacks:
		var combat := _engine_with(func(l: HeroLoadout) -> void: l.snacks.append(snack_id), ["dummy", "dummy"])
		var error := combat.use_snack(0, 0, 0)
		assert_eq(error, CombatEngine.OK, "%s can be used" % snack_id)
		assert_eq(Fixture.of_type(combat.take_events(), "trigger_depth_exceeded").size(), 0, snack_id)


# ---------------------------------------------------------------- Perks through the loadout

func test_perk_status_from_loadout_triggers_at_combat_start() -> void:
	var combat := _engine_with(func(l: HeroLoadout) -> void: l.statuses[&"perk_lucky_mug"] = 1)
	assert_eq(combat.heroes[0].stacks(&"focus"), 1)


func test_stress_ball_cool_head_lasts_through_the_first_turn() -> void:
	var combat := _engine_with(func(l: HeroLoadout) -> void: l.statuses[&"perk_stress_ball"] = 1, ["poke_dummy"])
	assert_eq(combat.heroes[0].cool_head, 8)
	combat.end_turn(0)
	assert_eq(combat.heroes[0].hp, 80, "8 Cool Head blocked the 5 Pressure")
	assert_eq(combat.heroes[0].cool_head, 0, "and from turn 2 Cool Head resets as normal")


func test_extra_stapler_draws_two_extra_on_turn_one() -> void:
	var combat := _engine_with(func(l: HeroLoadout) -> void: l.statuses[&"perk_extra_stapler"] = 1)
	assert_eq(combat.heroes[0].hand.size(), 7)


func test_bosss_old_mug_gives_energy_every_turn_and_mishaps() -> void:
	var combat := _engine_with(func(l: HeroLoadout) -> void: l.statuses[&"perk_bosss_old_mug"] = 1)
	assert_eq(combat.heroes[0].energy, 4)
	assert_eq(combat.heroes[0].mishaps_in_piles(), 2)
	assert_eq(combat.heroes[0].sorry, 2, "the Mishaps filled the Sorry Meter")
	combat.end_turn(0)
	assert_eq(combat.heroes[0].energy, 4, "every turn")


func test_every_perk_status_survives_a_few_turns() -> void:
	for perk: PerkDef in Fixture.db().perks.values():
		if perk.status == &"":
			continue
		var status_id := perk.status
		var combat := _engine_with(func(l: HeroLoadout) -> void: l.statuses[status_id] = 1, ["mess_dummy"])
		for i: int in 3:
			assert_eq(combat.end_turn(0), CombatEngine.OK, "%s turn %d" % [perk.id, i])
		assert_eq(Fixture.of_type(combat.take_events(), "trigger_depth_exceeded").size(), 0, perk.id)


func test_loadout_max_job_security_raises_the_cap() -> void:
	var combat := _engine_with(func(l: HeroLoadout) -> void:
		l.max_job_security = 90
		l.job_security = 85)
	assert_eq(combat.heroes[0].max_hp, 90)
	assert_eq(combat.heroes[0].hp, 85)

extends GutTest
## RunEngine: the map, fights, rewards, perks in combat, winning, losing and determinism (spec 13, 16.5).
## Every test builds its own small ActMap, so none depends on MapGenerator.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")

## How many seeds the statistical reward checks try.
const SEEDS := 30
const FULL_PATH: Array = ["job", "tea_break", "supply_room", "gossip", "bonus", "hard_job", "boss"]


# ================================================================ setup and map

func test_new_run_starts_on_the_map_with_starting_pay_and_starter_decks() -> void:
	var run := _run(["job"])
	assert_eq(run.phase, RunEngine.Phase.MAP)
	assert_eq(run.current_node, -1)
	assert_eq(run.pay, _starting_pay())
	assert_eq(run.seed_value, 1)
	assert_eq(run.act, 1)
	assert_eq(run.heroes.size(), 1)
	var hero := run.heroes[0]
	assert_eq(hero.hero_id, &"helper")
	assert_eq(hero.job_security, _job_security(&"helper"))
	assert_eq(hero.max_job_security, _job_security(&"helper"))
	assert_eq(hero.deck, Fixture.db().heroes[&"helper"].deck)
	assert_true(hero.snacks.is_empty())
	assert_true(run.perks.is_empty())
	assert_null(run.combat)
	assert_eq(_types(run.take_events()), [&"run_started"] as Array[StringName])


func test_available_nodes_follow_the_map_edges() -> void:
	var run := RunEngine.new(Fixture.db(), 1, _ids(["helper"]), _branch_map())
	assert_eq(_node_ids(run.available_nodes()), [0, 1] as Array[int], "floor-1 nodes before the first move")
	assert_eq(run.choose_node(2), RunEngine.ERR_BAD_NODE, "floor 2 is not reachable yet")
	assert_eq(run.choose_node(99), RunEngine.ERR_BAD_NODE)
	assert_eq(run.current_node, -1, "nothing changed on error")
	assert_eq(run.choose_node(1), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.MAP, "a Bonus returns to the map")
	assert_eq(run.current_node, 1)
	assert_eq(_node_ids(run.available_nodes()), [2] as Array[int])
	assert_eq(run.choose_node(0), RunEngine.ERR_BAD_NODE, "cannot go sideways")


func test_choose_node_only_on_the_map() -> void:
	var run := _run(["job", "job"])
	assert_eq(run.choose_node(0), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.COMBAT)
	assert_true(run.available_nodes().is_empty(), "no nodes offered during a fight")
	assert_eq(run.choose_node(1), RunEngine.ERR_WRONG_PHASE)


func test_node_entered_event() -> void:
	var run := _run(["job"])
	run.take_events()
	run.choose_node(0)
	var entered := _of_type(run.take_events(), &"node_entered")
	assert_eq(entered.size(), 1)
	assert_eq(entered[0].data, {"node": 0, "type": "job", "floor": 1})


# ================================================================ fights

func test_job_fights_an_act_one_normal_encounter() -> void:
	var run := _run(["job"])
	run.choose_node(0)
	assert_eq(run.phase, RunEngine.Phase.COMBAT)
	assert_not_null(run.combat)
	var encounter: EncounterDef = Fixture.db().encounters[run.current_encounter]
	assert_eq(encounter.tier, &"normal")
	assert_eq(encounter.act, 1)
	assert_eq(run.combat.phase, CombatEngine.Phase.HERO_TURN)
	assert_eq(run.combat.heroes.size(), 1)
	assert_eq(run.combat.heroes[0].hp, _job_security(&"helper"))
	assert_eq(run.combat.enemies.size(), encounter.enemies.size())
	for i: int in encounter.enemies.size():
		assert_eq(run.combat.enemies[i].def.id, encounter.enemies[i])
	assert_eq(run.combat_heroes, [0] as Array[int])
	assert_false(run.combat_rng_state.is_empty(), "RNG state kept for replaying the fight from a save")


func test_hard_job_and_boss_use_their_pools() -> void:
	var hard := _run(["hard_job"])
	hard.choose_node(0)
	assert_eq(Fixture.db().encounters[hard.current_encounter].tier, &"hard")
	var boss := _run(["boss"])
	boss.choose_node(0)
	assert_eq(boss.current_encounter, &"inspector")


func test_normal_encounter_never_repeats_twice_in_a_row() -> void:
	var types: Array = []
	for i: int in 12:
		types.append("job")
	var run := _run(types, 5)
	var previous: StringName = &""
	var seen: Dictionary = {}
	for node_id: int in types.size():
		run.choose_node(node_id)
		assert_ne(run.current_encounter, previous, "fight %d differs from the one before" % node_id)
		previous = run.current_encounter
		seen[previous] = true
		_win_fight(run)
		run.finish_combat()
		run.leave_rewards()
	assert_gt(seen.size(), 2, "several encounters were used")


func test_finish_combat_errors() -> void:
	var run := _run(["job"])
	assert_eq(run.finish_combat(), RunEngine.ERR_WRONG_PHASE)
	run.choose_node(0)
	assert_eq(run.finish_combat(), RunEngine.ERR_COMBAT_NOT_OVER)
	assert_eq(run.phase, RunEngine.Phase.COMBAT)
	assert_not_null(run.combat)


func test_won_fight_syncs_job_security_and_snacks() -> void:
	var run := _run(["job"])
	run.heroes[0].snacks = [&"hot_tea", &"energy_bar"] as Array[StringName]
	run.choose_node(0)
	var hero := run.combat.heroes[0]
	assert_eq(hero.snacks, [&"hot_tea", &"energy_bar"] as Array[StringName], "snacks reach combat")
	assert_eq(run.combat.use_snack(0, 0), CombatEngine.OK)
	hero.hp = 50
	_win_fight(run)
	run.take_events()
	assert_eq(run.finish_combat(), RunEngine.OK)
	assert_eq(run.heroes[0].job_security, 50)
	assert_eq(run.heroes[0].snacks, [&"energy_bar"] as Array[StringName])
	assert_null(run.combat)
	assert_eq(run.phase, RunEngine.Phase.REWARDS)
	var types := _types(run.take_events())
	for type: StringName in [&"job_security_changed", &"snacks_changed", &"combat_finished", &"rewards_rolled", &"phase_changed"]:
		assert_has(types, type)


func test_job_security_carries_into_the_next_fight() -> void:
	var run := _run(["job", "job"])
	_enter_and_win(run, 0, 42)
	run.leave_rewards()
	run.choose_node(1)
	assert_eq(run.combat.heroes[0].hp, 42)


func test_lost_fight_loses_the_run() -> void:
	var run := _run(["job", "job"])
	run.choose_node(0)
	_lose_fight(run)
	run.take_events()
	assert_eq(run.finish_combat(), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.LOST)
	assert_true(run.is_over())
	assert_eq(run.heroes[0].job_security, 0)
	assert_true(run.heroes[0].is_out())
	assert_null(run.rewards)
	var types := _types(run.take_events())
	assert_has(types, &"hero_out")
	assert_has(types, &"run_lost")
	assert_eq(run.choose_node(1), RunEngine.ERR_WRONG_PHASE)
	assert_eq(run.claim_pay(), RunEngine.ERR_WRONG_PHASE)
	assert_true(run.available_nodes().is_empty())


func test_perk_statuses_reach_combat() -> void:
	var run := _run(["job"])
	run.perks = [&"lucky_mug", &"stress_ball", &"tea_flask"] as Array[StringName]
	assert_eq(run.perk_statuses(), {&"perk_lucky_mug": 1, &"perk_stress_ball": 1} as Dictionary[StringName, int])
	run.choose_node(0)
	var hero := run.combat.heroes[0]
	assert_eq(hero.stacks(&"perk_lucky_mug"), 1)
	assert_eq(hero.stacks(&"focus"), _trigger_amount(&"perk_lucky_mug", &"apply_status"), "Lucky Mug: start with its Focus")
	assert_eq(hero.cool_head, _trigger_amount(&"perk_stress_ball", &"cool_head"), "Stress Ball: start with its Cool Head")


func test_heal_after_job_perk() -> void:
	var max_job_security := _job_security(&"helper")
	var heal: int = Fixture.db().perks[&"tea_flask"].heal_after_job
	var run := _run(["job", "job"])
	run.perks = [&"tea_flask"] as Array[StringName]
	_enter_and_win(run, 0, max_job_security - 30)
	assert_eq(run.heroes[0].job_security, mini(max_job_security, max_job_security - 30 + heal), "Tea Flask: recover its Job Security after a won fight")
	run.leave_rewards()
	_enter_and_win(run, 1, max_job_security - 1)
	assert_eq(run.heroes[0].job_security, max_job_security, "capped at max")


# ================================================================ rewards: rolls

func test_reward_pay_ranges_by_tier() -> void:
	var pay_config: Dictionary = _rewards_config()["pay"]
	var ranges := {"job": pay_config["normal"], "hard_job": pay_config["hard"], "boss": pay_config["boss"]}
	for node_type: String in ranges:
		var low: int = 999
		var high: int = 0
		for seed_value: int in range(1, SEEDS + 1):
			var run := _run([node_type], seed_value)
			_enter_and_win(run, 0)
			assert_between(run.rewards.pay, int(ranges[node_type][0]), int(ranges[node_type][1]), "%s pay" % node_type)
			low = mini(low, run.rewards.pay)
			high = maxi(high, run.rewards.pay)
		assert_lt(low, high, "%s pay varies with the seed" % node_type)


func test_pay_bonus_perk() -> void:
	for seed_value: int in range(1, 11):
		var plain := _run(["job"], seed_value)
		_enter_and_win(plain, 0)
		var bonus := _run(["job"], seed_value)
		bonus.perks = [&"gold_star"] as Array[StringName]
		_enter_and_win(bonus, 0)
		var base := plain.rewards.pay
		var percent: int = Fixture.db().perks[&"gold_star"].pay_bonus_percent
		assert_eq(bonus.rewards.pay, base + floori(base * percent / 100.0), "Gold Star: its bonus %% of Pay (seed %d)" % seed_value)


func test_card_offers_are_distinct_and_from_the_heros_pool() -> void:
	for hero_id: String in ["helper", "hunter", "minister", "crow"]:
		for seed_value: int in range(1, 11):
			var run := _run(["job"], seed_value, [hero_id])
			_enter_and_win(run, 0)
			var offers := run.rewards.offers(0)
			assert_eq(offers.size(), _card_choices(), "%s: card_choices offers" % hero_id)
			var unique: Dictionary = {}
			for card_id: StringName in offers:
				unique[card_id] = true
				var card := Fixture.db().card_def(card_id)
				assert_eq(card.hero, StringName(hero_id), "%s offered own card" % hero_id)
				assert_does_not_have([&"starter", &"special"], card.rarity, "%s: no starter or special cards" % hero_id)
			assert_eq(unique.size(), _card_choices(), "%s: offers are different cards" % hero_id)


func test_normal_offers_follow_the_rarity_weights() -> void:
	var counts: Dictionary = {&"common": 0, &"uncommon": 0, &"rare": 0}
	for seed_value: int in range(1, SEEDS + 1):
		var run := _run(["job"], seed_value)
		_enter_and_win(run, 0)
		for card_id: StringName in run.rewards.offers(0):
			counts[Fixture.db().card_def(card_id).rarity] += 1
	# The rarities from most to least likely by their normal weights: the counts follow that order.
	var weights: Dictionary = _rewards_config()["rarity_weights"]["normal"]
	var by_weight: Array[StringName] = [&"common", &"uncommon", &"rare"]
	by_weight.sort_custom(func(a: StringName, b: StringName) -> bool:
		return int(weights.get(String(a), 0)) > int(weights.get(String(b), 0)))
	for i: int in by_weight.size() - 1:
		var more := by_weight[i]
		var fewer := by_weight[i + 1]
		assert_gt(counts[more], counts[fewer], "%s %d beats %s %d" % [more, int(weights.get(String(more), 0)), fewer, int(weights.get(String(fewer), 0))])


func test_boss_offers_rare_cards_and_falls_back_when_rares_run_out() -> void:
	var choices := _card_choices()
	var helper_rares := _rare_pool(&"helper")
	var hunter_rares := _rare_pool(&"hunter")
	for seed_value: int in range(1, 6):
		var helper := _run(["boss"], seed_value, ["helper"])
		_enter_and_win(helper, 0)
		assert_eq(_rares_in(helper.rewards.offers(0)), mini(choices, helper_rares.size()),
			"Helper offers rares while it has them (%d rares)" % helper_rares.size())
		# When the Hunter has fewer rare cards than choices, the rest of the offers fall back to another rarity.
		var hunter := _run(["boss"], seed_value, ["hunter"])
		_enter_and_win(hunter, 0)
		var offers := hunter.rewards.offers(0)
		assert_eq(offers.size(), choices)
		assert_eq(_rares_in(offers), mini(choices, hunter_rares.size()), "every Hunter rare offered, then fallback cards")
		if hunter_rares.size() <= choices:
			for rare_id: StringName in hunter_rares:
				assert_true(offers.has(rare_id), "%s offered" % rare_id)


func test_snack_drops_only_with_a_free_slot() -> void:
	var drops: int = 0
	for seed_value: int in range(1, SEEDS + 1):
		var run := _run(["job"], seed_value)
		_enter_and_win(run, 0)
		if run.rewards.snacks[0] != &"":
			drops += 1
			assert_true(Fixture.db().snacks.has(run.rewards.snacks[0]))
		var full := _run(["job"], seed_value)
		full.heroes[0].snacks = _full_snack_slots()
		_enter_and_win(full, 0)
		assert_eq(full.rewards.snacks[0], &"", "no Snack when every slot is full")
	var chance := int(_rewards_config()["snack_chance_percent"])
	if chance >= 100:
		assert_eq(drops, SEEDS, "a certain Snack drops every time")
	elif chance <= 0:
		assert_eq(drops, 0, "no chance, no Snack")
	else:
		assert_between(drops, 1, SEEDS - 1, "%d%% chance: some fights drop a Snack, some do not" % chance)


func test_perk_only_after_a_hard_job_and_never_one_already_owned() -> void:
	for seed_value: int in range(1, 11):
		var job := _run(["job"], seed_value)
		_enter_and_win(job, 0)
		assert_eq(job.rewards.perk, &"", "no Perk after a normal Job")
		var boss := _run(["boss"], seed_value)
		_enter_and_win(boss, 0)
		assert_eq(boss.rewards.perk, &"", "no Perk after the Boss Job")
		var hard := _run(["hard_job"], seed_value)
		hard.perks = _all_perks_but(&"desk_plant")
		_enter_and_win(hard, 0)
		assert_eq(hard.rewards.perk, &"desk_plant", "the only Perk the team does not own")
	var owns_all := _run(["hard_job"])
	owns_all.perks = _all_perks_but(&"")
	_enter_and_win(owns_all, 0)
	assert_eq(owns_all.rewards.perk, &"", "nothing left to give")


# ================================================================ rewards: commands

func test_claim_pay() -> void:
	var run := _run(["job"])
	assert_eq(run.claim_pay(), RunEngine.ERR_WRONG_PHASE)
	_enter_and_win(run, 0)
	run.take_events()
	var amount := run.rewards.pay
	assert_eq(run.claim_pay(), RunEngine.OK)
	assert_eq(run.pay, _starting_pay() + amount)
	var changed := _of_type(run.take_events(), &"pay_changed")
	assert_eq(changed.size(), 1)
	assert_eq(changed[0].data["delta"], amount)
	assert_eq(run.claim_pay(), RunEngine.ERR_ALREADY_DONE)
	assert_eq(run.pay, _starting_pay() + amount)


func test_pick_card_and_skip_card() -> void:
	var run := _run(["job"])
	assert_eq(run.pick_card(0, 0), RunEngine.ERR_WRONG_PHASE)
	assert_eq(run.skip_card(0), RunEngine.ERR_WRONG_PHASE)
	_enter_and_win(run, 0)
	var offers := run.rewards.offers(0)
	var deck_size := _starter_deck_size(&"helper")
	assert_eq(run.pick_card(1, 0), RunEngine.ERR_BAD_HERO)
	assert_eq(run.pick_card(-1, 0), RunEngine.ERR_BAD_HERO)
	assert_eq(run.pick_card(0, offers.size()), RunEngine.ERR_BAD_INDEX)
	assert_eq(run.pick_card(0, -1), RunEngine.ERR_BAD_INDEX)
	assert_eq(run.heroes[0].deck.size(), deck_size, "nothing changed on error")
	run.take_events()
	assert_eq(run.pick_card(0, 1), RunEngine.OK)
	assert_eq(run.heroes[0].deck.size(), deck_size + 1)
	assert_eq(run.heroes[0].deck[deck_size], offers[1])
	assert_eq(_of_type(run.take_events(), &"card_added").size(), 1)
	assert_eq(run.pick_card(0, 0), RunEngine.ERR_ALREADY_DONE, "one card per hero")
	assert_eq(run.skip_card(0), RunEngine.ERR_ALREADY_DONE)

	var skipper := _run(["job"])
	_enter_and_win(skipper, 0)
	assert_eq(skipper.skip_card(0), RunEngine.OK)
	assert_eq(skipper.heroes[0].deck.size(), _starter_deck_size(&"helper"))
	assert_eq(skipper.pick_card(0, 0), RunEngine.ERR_ALREADY_DONE)


func test_claim_snack() -> void:
	var run := _run_with_snack_drop()
	var snack_id := run.rewards.snacks[0]
	assert_eq(run.claim_snack(1), RunEngine.ERR_BAD_HERO)
	run.heroes[0].snacks = _full_snack_slots()
	assert_eq(run.claim_snack(0), RunEngine.ERR_NO_SLOT)
	run.heroes[0].snacks.clear()
	run.take_events()
	assert_eq(run.claim_snack(0), RunEngine.OK)
	assert_eq(run.heroes[0].snacks, [snack_id] as Array[StringName])
	assert_eq(_of_type(run.take_events(), &"snack_gained").size(), 1)
	assert_eq(run.claim_snack(0), RunEngine.ERR_ALREADY_DONE)

	var no_drop := _run(["job"])
	no_drop.heroes[0].snacks = _full_snack_slots()
	_enter_and_win(no_drop, 0)
	no_drop.heroes[0].snacks.clear()
	assert_eq(no_drop.claim_snack(0), RunEngine.ERR_BAD_INDEX, "no Snack dropped")


func test_claim_perk() -> void:
	var job := _run(["job"])
	_enter_and_win(job, 0)
	assert_eq(job.claim_perk(), RunEngine.ERR_BAD_INDEX, "no Perk after a normal Job")
	var hard := _run(["hard_job"])
	assert_eq(hard.claim_perk(), RunEngine.ERR_WRONG_PHASE)
	_enter_and_win(hard, 0)
	var perk_id := hard.rewards.perk
	assert_ne(perk_id, &"")
	hard.take_events()
	assert_eq(hard.claim_perk(), RunEngine.OK)
	assert_eq(hard.perks, [perk_id] as Array[StringName])
	assert_eq(_of_type(hard.take_events(), &"perk_gained").size(), 1)
	assert_eq(hard.claim_perk(), RunEngine.ERR_ALREADY_DONE)


func test_leave_rewards_drops_unclaimed_rewards() -> void:
	var run := _run(["job", "job"])
	assert_eq(run.leave_rewards(), RunEngine.ERR_WRONG_PHASE)
	_enter_and_win(run, 0)
	assert_eq(run.leave_rewards(), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.MAP)
	assert_null(run.rewards)
	assert_eq(run.pay, _starting_pay(), "unclaimed Pay is lost")
	assert_eq(run.heroes[0].deck.size(), _starter_deck_size(&"helper"))
	assert_eq(run.claim_pay(), RunEngine.ERR_WRONG_PHASE)
	assert_eq(_node_ids(run.available_nodes()), [1] as Array[int])


func test_beating_the_boss_wins_after_leaving_rewards() -> void:
	var run := _run(["boss"])
	_enter_and_win(run, 0)
	assert_eq(run.phase, RunEngine.Phase.REWARDS)
	assert_eq(run.rewards.tier, &"boss")
	assert_eq(run.claim_pay(), RunEngine.OK)
	run.take_events()
	assert_eq(run.leave_rewards(), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.WON)
	assert_true(run.is_over())
	assert_has(_types(run.take_events()), &"run_won")
	assert_true(run.available_nodes().is_empty())
	assert_eq(run.choose_node(0), RunEngine.ERR_WRONG_PHASE)


# ================================================================ Bonus

func test_bonus_grants_a_random_unowned_perk() -> void:
	var run := _run(["bonus"])
	run.perks = _all_perks_but(&"gold_star")
	run.take_events()
	assert_eq(run.choose_node(0), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.MAP)
	assert_has(run.perks, &"gold_star")
	var gained := _of_type(run.take_events(), &"perk_gained")
	assert_eq(gained.size(), 1)
	assert_eq(gained[0].data["perk"], "gold_star")

	var owns_all := _run(["bonus"])
	owns_all.perks = _all_perks_but(&"")
	assert_eq(owns_all.choose_node(0), RunEngine.OK)
	assert_eq(owns_all.perks.size(), Fixture.db().perks.size(), "nothing to give")
	assert_eq(owns_all.phase, RunEngine.Phase.MAP)


# ================================================================ teams

func test_heroes_who_are_out_skip_fights_and_rewards() -> void:
	var run := _run(["job"], 1, ["helper", "hunter"])
	run.heroes[0].job_security = 0
	run.choose_node(0)
	assert_eq(run.combat.heroes.size(), 1, "only the living hero fights")
	assert_eq(run.combat.heroes[0].def.id, &"hunter")
	assert_eq(run.combat_heroes, [1] as Array[int])
	run.combat.heroes[0].hp = 30
	_win_fight(run)
	assert_eq(run.finish_combat(), RunEngine.OK)
	assert_eq(run.heroes[1].job_security, 30, "synced back to the right hero")
	assert_eq(run.heroes[0].job_security, 0)
	assert_true(run.rewards.offers(0).is_empty())
	assert_eq(run.rewards.offers(1).size(), _card_choices())
	for card_id: StringName in run.rewards.offers(1):
		assert_eq(Fixture.db().card_def(card_id).hero, &"hunter")
	assert_eq(run.pick_card(0, 0), RunEngine.ERR_BAD_HERO)
	assert_eq(run.pick_card(1, 0), RunEngine.OK)


func test_two_heroes_fight_together_with_their_own_loadouts() -> void:
	var run := _run(["job"], 3, ["helper", "crow"])
	run.heroes[1].job_security = 40
	run.choose_node(0)
	assert_eq(run.combat.heroes.size(), 2)
	assert_eq(run.combat.heroes[0].hp, Fixture.db().heroes[&"helper"].job_security)
	assert_eq(run.combat.heroes[1].hp, 40)
	assert_eq(run.combat.heroes[1].max_hp, Fixture.db().heroes[&"crow"].job_security)


# ================================================================ full run

func test_full_scripted_run_from_first_job_to_boss_win() -> void:
	var deck_size := _starter_deck_size(&"helper")
	var run := _run(FULL_PATH, 11)
	# Job -> rewards
	assert_eq(run.choose_node(0), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.COMBAT)
	_win_fight(run)
	assert_eq(run.finish_combat(), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.REWARDS)
	assert_eq(run.claim_pay(), RunEngine.OK)
	assert_eq(run.pick_card(0, 0), RunEngine.OK)
	assert_eq(run.leave_rewards(), RunEngine.OK)
	assert_eq(run.heroes[0].deck.size(), deck_size + 1)
	assert_gt(run.pay, _starting_pay())
	# Tea Break
	var first_card := run.heroes[0].deck[0]
	assert_eq(run.choose_node(1), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.TEA_BREAK)
	assert_eq(run.upgrade_card(0, 0), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.MAP)
	assert_eq(run.heroes[0].deck[0], StringName(String(first_card) + "+"))
	# Supply Room: remove a card
	assert_eq(run.choose_node(2), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.SUPPLY_ROOM)
	var removal_price := int(_shop_config()["removal_price"])
	assert_eq(run.shop.removal_price, removal_price, "the first removal costs the base price")
	run.pay = maxi(run.pay, removal_price)
	var pay_before := run.pay
	assert_eq(run.remove_card(0, 4), RunEngine.OK)
	assert_eq(run.pay, pay_before - removal_price)
	assert_eq(run.heroes[0].deck.size(), deck_size)
	assert_eq(run.leave_shop(), RunEngine.OK)
	# Office Gossip
	assert_eq(run.choose_node(3), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.GOSSIP)
	assert_ne(run.current_event, &"")
	assert_eq(run.choose_option(_first_choosable_option(run)), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.MAP)
	# Bonus
	var perks_before := run.perks.size()
	assert_eq(run.choose_node(4), RunEngine.OK)
	assert_eq(run.perks.size(), perks_before + 1)
	# Hard Job -> rewards with a Perk
	assert_eq(run.choose_node(5), RunEngine.OK)
	assert_eq(Fixture.db().encounters[run.current_encounter].tier, &"hard")
	_win_fight(run)
	assert_eq(run.finish_combat(), RunEngine.OK)
	assert_ne(run.rewards.perk, &"")
	assert_eq(run.claim_perk(), RunEngine.OK)
	assert_eq(run.perks.size(), perks_before + 2)
	assert_eq(run.leave_rewards(), RunEngine.OK)
	# Boss Job -> WON
	assert_eq(run.choose_node(6), RunEngine.OK)
	assert_eq(run.current_encounter, &"inspector")
	_win_fight(run)
	assert_eq(run.finish_combat(), RunEngine.OK)
	assert_eq(run.claim_pay(), RunEngine.OK)
	assert_eq(run.leave_rewards(), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.WON)


func test_same_seed_and_choices_give_the_same_run() -> void:
	var first := _bot_log(2024)
	var second := _bot_log(2024)
	assert_eq(first.size(), second.size())
	assert_eq(_first_mismatch(first, second), -1, "same seed: identical run and combat event logs")
	assert_true(first.has("run run_won"), "the bot reached the end")
	assert_ne(_first_mismatch(first, _bot_log(2025)), -1, "another seed gives another run")


# ================================================================ state classes

func test_run_hero_round_trips_through_a_dictionary() -> void:
	var hero := RunHero.create(Fixture.db(), &"crow")
	hero.deck.append(&"crow_caw+")
	hero.job_security = 12
	hero.max_job_security = 70
	hero.snacks = [&"hot_tea"] as Array[StringName]
	var data := hero.to_dict()
	var copy := RunHero.from_dict(JSON.parse_string(JSON.stringify(data)))
	assert_eq(copy.to_dict(), data)
	assert_eq(copy.deck, hero.deck)
	assert_eq(copy.snacks, hero.snacks)
	var loadout := copy.to_loadout({&"perk_lucky_mug": 1} as Dictionary[StringName, int])
	assert_eq(loadout.hero_id, &"crow")
	assert_eq(loadout.deck, hero.deck)
	assert_eq(loadout.job_security, 12)
	assert_eq(loadout.max_job_security, 70)
	assert_eq(loadout.statuses, {&"perk_lucky_mug": 1} as Dictionary[StringName, int])
	assert_eq(loadout.snacks, hero.snacks)


func test_rewards_and_shop_round_trip_through_a_dictionary() -> void:
	var run := _run(["hard_job", "supply_room"])
	_enter_and_win(run, 0)
	run.pick_card(0, 2)
	var rewards_data := run.rewards.to_dict()
	var rewards_copy := RunRewards.from_dict(JSON.parse_string(JSON.stringify(rewards_data)))
	assert_eq(rewards_copy.to_dict(), rewards_data)
	assert_eq(rewards_copy.offers(0), run.rewards.offers(0))
	run.leave_rewards()
	run.pay = 1000
	run.choose_node(1)
	run.buy_snack(0, 0)
	var shop_data := run.shop.to_dict()
	var shop_copy := ShopStock.from_dict(JSON.parse_string(JSON.stringify(shop_data)))
	assert_eq(shop_copy.to_dict(), shop_data)
	assert_true(shop_copy.snacks[0].sold)


# ================================================================ helpers

## Tuning read from the data, so rebalancing it does not break the tests.
func _starting_pay() -> int:
	return int(Fixture.db().run_config["starting_pay"])


func _rewards_config() -> Dictionary:
	return Fixture.db().run_config["rewards"]


func _shop_config() -> Dictionary:
	return Fixture.db().run_config["shop"]


func _card_choices() -> int:
	return int(_rewards_config()["card_choices"])


func _job_security(hero_id: StringName) -> int:
	var hero: HeroDef = Fixture.db().heroes[hero_id]
	return hero.job_security


func _starter_deck_size(hero_id: StringName) -> int:
	var hero: HeroDef = Fixture.db().heroes[hero_id]
	return hero.deck.size()


## The amount of the first trigger effect with this op on a (Perk) status.
func _trigger_amount(status_id: StringName, op: StringName) -> int:
	var status: StatusDef = Fixture.db().statuses[status_id]
	for trigger: StatusTrigger in status.triggers:
		for effect: Dictionary in trigger.effects:
			if EffectData.op_of(effect) == op:
				return int(effect["amount"])
	return 0


## A Snack list that fills every snack slot.
func _full_snack_slots() -> Array[StringName]:
	var out: Array[StringName] = []
	for i: int in int(Fixture.db().run_config["snack_slots"]):
		out.append(&"hot_tea")
	return out


## A hero's rare cards that can be offered as rewards.
func _rare_pool(hero_id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for card: CardDef in Fixture.db().cards_for_hero(hero_id):
		if card.rarity == &"rare" and card.type != &"mishap":
			out.append(card.id)
	return out


func _rares_in(offers: Array[StringName]) -> int:
	var count: int = 0
	for card_id: StringName in offers:
		if Fixture.db().card_def(card_id).rarity == &"rare":
			count += 1
	return count


func _run(types: Array, seed_value: int = 1, hero_ids: Array = ["helper"]) -> RunEngine:
	return RunEngine.new(Fixture.db(), seed_value, _ids(hero_ids), _line_map(types))


func _ids(hero_ids: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for hero_id: Variant in hero_ids:
		out.append(StringName(str(hero_id)))
	return out


## One node per floor, of the given types, each leading to the next.
func _line_map(types: Array) -> ActMap:
	var act_map := ActMap.new()
	for i: int in types.size():
		var map_node := MapNode.new()
		map_node.id = i
		map_node.floor_number = i + 1
		map_node.column = 3
		map_node.type = StringName(str(types[i]))
		if i + 1 < types.size():
			map_node.next.append(i + 1)
		act_map.nodes[i] = map_node
		if map_node.type == &"boss":
			act_map.boss_node_id = i
	return act_map


## Floor 1: a Job (id 0, column 1) and a Bonus (id 1, column 4); both lead to a Job (id 2) on floor 2.
func _branch_map() -> ActMap:
	var act_map := ActMap.new()
	for spec: Array in [[0, 1, 1, "job", [2]], [1, 1, 4, "bonus", [2]], [2, 2, 2, "job", []]]:
		var map_node := MapNode.new()
		map_node.id = int(spec[0])
		map_node.floor_number = int(spec[1])
		map_node.column = int(spec[2])
		map_node.type = StringName(str(spec[3]))
		for next_id: Variant in spec[4]:
			map_node.next.append(int(next_id))
		act_map.nodes[map_node.id] = map_node
	return act_map


func _win_fight(run: RunEngine) -> void:
	for enemy: EnemyState in run.combat.enemies:
		if enemy.is_alive():
			run.combat.deal_hit(run.combat.heroes[0], enemy, 9999, true)
	assert_eq(run.combat.phase, CombatEngine.Phase.WON)


func _lose_fight(run: RunEngine) -> void:
	for hero: HeroState in run.combat.heroes:
		run.combat.deal_hit(null, hero, 9999, true)
	assert_eq(run.combat.phase, CombatEngine.Phase.LOST)


## Enters a fight node, optionally sets the first hero's Job Security, wins and finishes the fight.
func _enter_and_win(run: RunEngine, node_id: int, hp: int = -1) -> void:
	assert_eq(run.choose_node(node_id), RunEngine.OK)
	if hp > 0:
		run.combat.heroes[0].hp = hp
	_win_fight(run)
	assert_eq(run.finish_combat(), RunEngine.OK)


## A run in its rewards phase where the fight dropped a Snack for hero 0.
func _run_with_snack_drop() -> RunEngine:
	for seed_value: int in range(1, 100):
		var run := _run(["job"], seed_value)
		_enter_and_win(run, 0)
		if run.rewards.snacks[0] != &"":
			return run
	fail_test("no seed dropped a Snack")
	return null


func _all_perks_but(kept_out: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for perk_id: StringName in Fixture.db().perks:
		if perk_id != kept_out:
			out.append(perk_id)
	return out


func _first_choosable_option(run: RunEngine) -> int:
	for i: int in Fixture.db().events[run.current_event].options.size():
		if run.can_choose_option(i):
			return i
	return -1


func _node_ids(nodes: Array[MapNode]) -> Array[int]:
	var out: Array[int] = []
	for map_node: MapNode in nodes:
		out.append(map_node.id)
	return out


func _types(events: Array[RunEvent]) -> Array[StringName]:
	var out: Array[StringName] = []
	for event: RunEvent in events:
		out.append(event.type)
	return out


func _of_type(events: Array[RunEvent], type: StringName) -> Array[RunEvent]:
	var out: Array[RunEvent] = []
	for event: RunEvent in events:
		if event.type == type:
			out.append(event)
	return out


## Plays FULL_PATH with a fixed bot and returns every run and combat event as text.
func _bot_log(seed_value: int) -> Array[String]:
	var run := _run(FULL_PATH, seed_value)
	var lines: Array[String] = []
	var steps: int = 0
	while not run.is_over() and steps < 100:
		steps += 1
		match run.phase:
			RunEngine.Phase.MAP:
				run.choose_node(run.available_nodes()[0].id)
			RunEngine.Phase.COMBAT:
				_win_fight(run)
				_record_combat(lines, run.combat.take_events())
				run.finish_combat()
			RunEngine.Phase.REWARDS:
				run.claim_pay()
				run.pick_card(0, 0)
				run.claim_snack(0)
				run.claim_perk()
				run.leave_rewards()
			RunEngine.Phase.TEA_BREAK:
				run.upgrade_card(0, run.upgradable_indices(0)[0])
			RunEngine.Phase.SUPPLY_ROOM:
				run.buy_card(0, 0)
				run.buy_snack(0, 0)
				run.leave_shop()
			RunEngine.Phase.GOSSIP:
				run.choose_option(_first_choosable_option(run))
		for event: RunEvent in run.take_events():
			lines.append("run %s %s" % [event.type, var_to_str(event.data)])
	lines.append("run run_won" if run.phase == RunEngine.Phase.WON else "run ended %d" % run.phase)
	return lines


func _record_combat(lines: Array[String], events: Array[CombatEvent]) -> void:
	for event: CombatEvent in events:
		lines.append("combat %s %s" % [event.type, var_to_str(event.data)])


func _first_mismatch(first: Array[String], second: Array[String]) -> int:
	var shared: int = mini(first.size(), second.size())
	for i: int in shared:
		if first[i] != second[i]:
			return i
	return -1 if first.size() == second.size() else shared

extends GutTest
## RunSave (spec 16.5): JSON round trips in every phase; after a load the same commands give the
## same RunEvents and CombatEvents (a save made mid-fight restarts that fight identically); RNG
## states and seeds above 2^53 survive JSON; the save file; and bad data loading as null.
## Runs are driven by a scripted bot. Fights use real combat commands, then end outright, so the
## script always reaches every room.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")

const FULL_PATH: Array = ["job", "tea_break", "supply_room", "gossip", "bonus", "hard_job", "boss"]
const TEMP_PATH := "user://test_run_save_tmp.json"
## Real combat commands the bot plays in each fight before it wins (or loses) the fight outright.
const REAL_COMMANDS_PER_FIGHT := 10
const MAX_COMMANDS := 800
## 2^53: above this a JSON number (a double) can no longer hold every whole number.
const TWO_POW_53: int = 9007199254740992
## Values the fuzz test puts in place of a field.
const GARBAGE: Array = ["x", "", -1, 2.5, 1e300, true, null, [], [null], {}, {"a": 1}]


## A scripted run: each command sent, what it produced, and a save made before each command.
class Session extends RefCounted:
	var commands: Array[Array] = []
	## Per command: "command", "result", "run" (RunEvent lines) and "combat" (CombatEvent lines).
	var logs: Array[Dictionary] = []
	## dicts[i] and saves[i] (its JSON text) are a save made just before commands[i]; the last pair
	## is made after the final command.
	var dicts: Array[Dictionary] = []
	var saves: Array[String] = []
	var phases: Array[int] = []
	## fight_starts[i]: index of the command that began the fight in progress at saves[i], or -1.
	var fight_starts: Array[int] = []


static var _full_path: Session


func after_each() -> void:
	RunSave.delete_save(TEMP_PATH)


# ================================================================ format

func test_save_has_a_version_every_key_and_big_numbers_as_strings() -> void:
	var data := RunSave.to_dict(_run(["job"], 3))
	assert_eq(data["version"], 1)
	for key: String in RunSave.KEYS:
		assert_true(data.has(key), "save has '%s'" % key)
	assert_eq(data["seed"], "3")
	assert_typeof(data["rng"]["master_seed"], TYPE_STRING)
	for stream_name: StringName in RngService.STREAMS:
		assert_typeof(data["rng"]["streams"][String(stream_name)], TYPE_STRING, "stream %s is a string" % stream_name)
	assert_eq(data["phase"], "MAP")
	assert_eq(data["current_node"], -1)
	assert_null(data["rewards"])
	assert_null(data["shop"])
	assert_eq(data["combat_rng_state"], {})


func test_rng_states_above_2_pow_53_survive_json_exactly() -> void:
	var run := _run(["job", "job"], 2024)
	run.choose_node(0)
	var state := run.rng.get_state()
	var big: int = 0
	for key: Variant in state["streams"]:
		var value: int = state["streams"][key]
		if absi(value) > TWO_POW_53:
			big += 1
			assert_ne(int(float(value)), value, "%s: a JSON number would round this state" % key)
	assert_gt(big, 0, "some stream states need more than 53 bits")
	var mid_fight := _through_json(run)
	assert_eq(mid_fight.combat_rng_state, run.combat_rng_state, "the fight's RNG state is restored exactly")

	_end_fight(run.combat, true)
	run.finish_combat()
	var loaded := _through_json(run)
	assert_eq(loaded.rng.get_state(), run.rng.get_state(), "every stream state is restored exactly")
	for stream_name: StringName in RngService.STREAMS:
		for i: int in 3:
			assert_eq(loaded.rng.range_int(stream_name, 0, 1 << 30), run.rng.range_int(stream_name, 0, 1 << 30),
				"stream %s draws the same numbers" % stream_name)


func test_a_seed_above_2_pow_53_survives_exactly() -> void:
	var big_seed: int = TWO_POW_53 + 1
	assert_ne(int(float(big_seed)), big_seed, "a JSON number cannot hold this seed")
	var run := RunEngine.new(Fixture.db(), big_seed, _ids(["helper"]), _line_map(["job"]))
	var loaded := _through_json(run)
	assert_eq(loaded.seed_value, big_seed)
	assert_eq(loaded.rng.master_seed, big_seed)


func test_loading_keeps_the_map_and_draws_nothing() -> void:
	var run := RunEngine.new(Fixture.db(), 77, _ids(["helper"]))
	var before := run.rng.get_state()
	var loaded := _through_json(run)
	assert_eq(loaded.act_map.to_dict(), run.act_map.to_dict(), "the saved map, not a new one")
	assert_eq(loaded.rng.get_state(), before, "no RNG draws while loading")
	assert_eq(loaded.take_events().size(), 0, "a loaded run has no pending events")
	assert_eq(loaded.choose_node(loaded.available_nodes()[0].id), RunEngine.OK, "and it plays on")


# ================================================================ round trips and replays

func test_every_phase_round_trips_and_replays_the_same_from_every_save() -> void:
	var session := _full_path_session()
	var seen: Dictionary = {}
	for phase: int in session.phases:
		seen[phase] = true
	for phase: RunEngine.Phase in [RunEngine.Phase.MAP, RunEngine.Phase.COMBAT, RunEngine.Phase.REWARDS,
			RunEngine.Phase.TEA_BREAK, RunEngine.Phase.SUPPLY_ROOM, RunEngine.Phase.GOSSIP, RunEngine.Phase.WON]:
		assert_true(seen.has(phase), "the script saved in phase %s" % _phase_name(phase))
	for i: int in session.saves.size():
		_assert_round_trip(session, i)
		_assert_replay(session, i)


func test_a_lost_run_round_trips_and_replays() -> void:
	var session := _play(_run(["job", "job"], 5), true)
	assert_eq(session.phases.back(), RunEngine.Phase.LOST)
	for i: int in session.saves.size():
		_assert_round_trip(session, i)
		_assert_replay(session, i)


func test_generated_maps_with_two_heroes_round_trip_after_every_command() -> void:
	for seed_value: int in [7, 31]:
		var run := RunEngine.new(Fixture.db(), seed_value, _ids(["helper", "minister"]))
		run.pay = 700
		var session := _play(run, false)
		assert_true(session.phases.back() == RunEngine.Phase.WON or session.phases.back() == RunEngine.Phase.LOST)
		for i: int in session.saves.size():
			_assert_round_trip(session, i)
		for i: int in range(0, session.saves.size(), 9):
			_assert_replay(session, i)


func test_a_save_made_mid_fight_restarts_that_fight_from_its_start() -> void:
	var run := _run(["job", "job"], 9)
	run.heroes[0].snacks = [&"spicy_chips"] as Array[StringName]
	run.take_events()
	assert_eq(run.choose_node(0), RunEngine.OK)
	run.take_events()
	var opening := _combat_lines(run.combat.take_events())
	var opening_hand := _hand(run.combat)
	var opening_trouble := _trouble(run.combat)
	var fight_rng := run.combat_rng_state.duplicate(true)
	var commands: Array[Array] = []
	var expected: Array[String] = []
	for i: int in 6:
		var command := _fight_command(run.combat, i + 1, false)
		commands.append(command)
		expected.append_array(_log_lines(_apply_and_log(run, command)))
	assert_eq(run.combat.heroes[0].snacks.size(), 0, "the Snack was used before the save")

	var loaded := _through_json(run)
	assert_eq(loaded.phase, RunEngine.Phase.COMBAT)
	assert_eq(loaded.current_encounter, run.current_encounter)
	assert_eq(loaded.combat_rng_state, fight_rng)
	assert_eq(loaded.combat.turn_number, 1, "the fight starts over")
	assert_eq(_hand(loaded.combat), opening_hand, "same opening hand, same card uids")
	assert_eq(_trouble(loaded.combat), opening_trouble, "same enemy Trouble rolls")
	assert_eq(loaded.combat.heroes[0].snacks, [&"spicy_chips"] as Array[StringName], "the used Snack is back")
	assert_eq(loaded.take_events().size(), 0, "no pending run events")
	assert_eq(_combat_lines(loaded.combat.take_events()), opening, "the same opening events")
	var got: Array[String] = []
	for command: Array in commands:
		got.append_array(_log_lines(_apply_and_log(loaded, command)))
	assert_eq(_first_mismatch(expected, got), -1, "the same commands replay the fight identically")
	assert_eq(RunSave.to_dict(loaded), RunSave.to_dict(run))


# ================================================================ the save file

func test_save_run_load_run_has_save_and_delete_save() -> void:
	RunSave.delete_save(TEMP_PATH)
	assert_false(RunSave.has_save(TEMP_PATH))
	assert_null(RunSave.load_run(Fixture.db(), TEMP_PATH), "nothing to load")
	assert_ne(RunSave.last_error, "")

	var run := _run(FULL_PATH, 4)
	run.choose_node(0)
	_end_fight(run.combat, true)
	run.finish_combat()
	assert_eq(RunSave.save_run(run, TEMP_PATH), OK)
	assert_true(RunSave.has_save(TEMP_PATH))
	var loaded := RunSave.load_run(Fixture.db(), TEMP_PATH)
	assert_not_null(loaded)
	assert_eq(RunSave.last_error, "")
	if loaded != null:
		assert_eq(loaded.phase, RunEngine.Phase.REWARDS)
		assert_eq(RunSave.to_dict(loaded), RunSave.to_dict(run))

	run.claim_pay()
	run.leave_rewards()
	assert_eq(RunSave.save_run(run, TEMP_PATH), OK, "a later save replaces the earlier one")
	var reloaded := RunSave.load_run(Fixture.db(), TEMP_PATH)
	assert_not_null(reloaded)
	if reloaded != null:
		assert_eq(RunSave.to_dict(reloaded), RunSave.to_dict(run))

	RunSave.delete_save(TEMP_PATH)
	assert_false(RunSave.has_save(TEMP_PATH))
	assert_null(RunSave.load_run(Fixture.db(), TEMP_PATH))
	RunSave.delete_save(TEMP_PATH)
	assert_false(RunSave.has_save(TEMP_PATH), "deleting when there is no save is fine")


func test_load_run_returns_null_for_files_it_cannot_use() -> void:
	var wrong_version := RunSave.to_dict(_run(["job"]))
	wrong_version["version"] = 2
	for text: String in ["", "{ not json", "[1, 2, 3]", "42", "{\"version\": 1}", JSON.stringify(wrong_version)]:
		var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		assert_true(RunSave.has_save(TEMP_PATH))
		assert_null(RunSave.load_run(Fixture.db(), TEMP_PATH), "'%s' does not load" % text.left(30))
		assert_ne(RunSave.last_error, "", "with a reason")


# ================================================================ bad data

func test_unknown_or_missing_versions_are_rejected() -> void:
	var base := _plain(RunSave.to_dict(_run(["job"])))
	for version: Variant in [0, 2, 1.5, "1", null, true, [1]]:
		var data := base.duplicate(true)
		data["version"] = version
		assert_null(RunSave.from_dict(Fixture.db(), data), "version %s" % str(version))
		assert_string_contains(RunSave.last_error, "version")
	var missing := base.duplicate(true)
	missing.erase("version")
	assert_null(RunSave.from_dict(Fixture.db(), missing), "no version")
	assert_not_null(RunSave.from_dict(Fixture.db(), base), "version 1 (a JSON float) loads")


func test_every_key_is_required() -> void:
	var bases := _bases()
	for phase: int in bases:
		for key: String in RunSave.KEYS:
			var data: Dictionary = (bases[phase] as Dictionary).duplicate(true)
			data.erase(key)
			assert_null(RunSave.from_dict(Fixture.db(), data), "%s save without '%s'" % [_phase_name(phase), key])


func test_bad_values_are_rejected() -> void:
	var bases := _bases()
	for phase: int in bases:
		assert_not_null(RunSave.from_dict(Fixture.db(), (bases[phase] as Dictionary).duplicate(true)),
			"the unchanged %s save loads (%s)" % [_phase_name(phase), RunSave.last_error])
	for case: Array in _bad_cases(bases[RunEngine.Phase.MAP]):
		var phase: int = case[0]
		var data := _set_path((bases[phase] as Dictionary).duplicate(true), case[1], case[2])
		var label := "%s save, %s" % [_phase_name(phase), case[3]]
		assert_null(RunSave.from_dict(Fixture.db(), data), label)
		assert_ne(RunSave.last_error, "", label + " has a reason")


func test_garbage_in_any_field_loads_as_null_or_as_a_run_that_saves_again() -> void:
	var bases := _bases()
	var failures: Array[String] = []
	var rejected: int = 0
	var accepted: int = 0
	for phase: int in bases:
		var base: Dictionary = bases[phase]
		for path: Array in _paths(base, [], 4):
			for value: Variant in GARBAGE:
				var label := "%s %s = %s" % [_phase_name(phase), str(path), str(value)]
				var loaded := RunSave.from_dict(Fixture.db(), _set_path(base.duplicate(true), path, value))
				if loaded == null:
					rejected += 1
					if RunSave.last_error == "":
						failures.append(label + ": rejected with no reason")
					continue
				accepted += 1
				var saved := _plain(RunSave.to_dict(loaded))
				var again := RunSave.from_dict(Fixture.db(), saved)
				if again == null:
					failures.append("%s: loaded, but its own save does not (%s)" % [label, RunSave.last_error])
				elif RunSave.to_dict(again) != RunSave.to_dict(loaded):
					failures.append(label + ": loaded, but does not round trip")
	assert_eq(failures, [] as Array[String])
	assert_gt(rejected, 100, "most garbage is rejected")
	gut.p("garbage loads: %d rejected, %d accepted as harmless" % [rejected, accepted])


# ================================================================ checks

## to_dict -> JSON -> from_dict -> to_dict gives the original save.
func _assert_round_trip(session: Session, index: int) -> void:
	var label := "save %d (%s)" % [index, _phase_name(session.phases[index])]
	var loaded := RunSave.from_dict(Fixture.db(), JSON.parse_string(session.saves[index]))
	assert_not_null(loaded, "%s loads: %s" % [label, RunSave.last_error])
	if loaded != null:
		assert_eq(RunSave.to_dict(loaded), session.dicts[index], label + " round trips")


## Loads saves[index] and sends the commands the original run sent after it (from the fight's
## start for a mid-fight save). Every RunEvent and CombatEvent must match, and so must the end state.
func _assert_replay(session: Session, index: int) -> void:
	var label := "replay from save %d (%s)" % [index, _phase_name(session.phases[index])]
	var loaded := RunSave.from_dict(Fixture.db(), JSON.parse_string(session.saves[index]))
	if loaded == null:
		fail_test("%s: does not load: %s" % [label, RunSave.last_error])
		return
	assert_eq(loaded.take_events().size(), 0, label + ": no pending run events")
	var start := index
	if session.phases[index] == RunEngine.Phase.COMBAT:
		start = session.fight_starts[index]
		assert_eq(_combat_lines(loaded.combat.take_events()), session.logs[start]["combat"] as Array[String],
			label + ": the fight restarts with the same opening events")
		start += 1
	var expected: Array[String] = []
	var got: Array[String] = []
	for i: int in range(start, session.commands.size()):
		expected.append_array(_log_lines(session.logs[i]))
		got.append_array(_log_lines(_apply_and_log(loaded, session.commands[i])))
	var mismatch := _first_mismatch(expected, got)
	if mismatch >= 0:
		fail_test("%s: line %d differs:\n  expected %s\n  got      %s" % [label, mismatch,
			expected[mismatch] if mismatch < expected.size() else "(end)", got[mismatch] if mismatch < got.size() else "(end)"])
	else:
		assert_eq(RunSave.to_dict(loaded), session.dicts.back(), label + ": same end state")


# ================================================================ the scripted bot

## FULL_PATH with one Helper, lots of Pay and a Snack, played to the win. Built once and shared.
func _full_path_session() -> Session:
	if _full_path == null:
		var run := _run(FULL_PATH, 11)
		run.pay = 700
		run.heroes[0].snacks = [&"spicy_chips"] as Array[StringName]
		_full_path = _play(run, false)
		assert_eq(_full_path.phases.back(), RunEngine.Phase.WON, "the scripted run wins")
	return _full_path


## Plays a run to its end with the scripted bot, saving before every command. lose: fights are
## lost outright instead of won.
func _play(run: RunEngine, lose: bool) -> Session:
	var session := Session.new()
	run.take_events()
	var fight_start: int = -1
	while true:
		var data := RunSave.to_dict(run)
		session.dicts.append(data)
		session.saves.append(JSON.stringify(data))
		session.phases.append(run.phase)
		session.fight_starts.append(fight_start)
		if run.is_over() or session.commands.size() >= MAX_COMMANDS:
			break
		var index := session.commands.size()
		var command := _next_command(run, index - fight_start - 1, lose)
		session.commands.append(command)
		var log := _apply_and_log(run, command)
		session.logs.append(log)
		if log["result"] != "":
			fail_test("the bot's command %s failed: %s" % [log["command"], log["result"]])
			break
		if run.phase != RunEngine.Phase.COMBAT:
			fight_start = -1
		elif fight_start < 0:
			fight_start = index
	assert_true(run.is_over(), "the scripted run ends")
	return session


func _next_command(run: RunEngine, fight_commands: int, lose: bool) -> Array:
	var living := run.living_hero_indices()
	match run.phase:
		RunEngine.Phase.MAP:
			return [&"choose_node", run.available_nodes()[0].id]
		RunEngine.Phase.COMBAT:
			return _fight_command(run.combat, fight_commands, lose)
		RunEngine.Phase.REWARDS:
			var rewards := run.rewards
			if not rewards.pay_claimed:
				return [&"claim_pay"]
			for i: int in living:
				if rewards.snacks[i] != &"" and not rewards.snack_claimed[i] and run.has_free_slot(i):
					return [&"claim_snack", i]
			if rewards.perk != &"" and not rewards.perk_claimed and not run.perks.has(rewards.perk):
				return [&"claim_perk"]
			for i: int in living:
				if not rewards.card_done[i]:
					return [&"pick_card", i, 0] if i % 2 == 0 else [&"skip_card", i]
			return [&"leave_rewards"]
		RunEngine.Phase.TEA_BREAK:
			for i: int in living:
				if not run.tea_break_done.has(i):
					var upgradable := run.upgradable_indices(i)
					if i % 2 == 0 and not upgradable.is_empty():
						return [&"upgrade_card", i, upgradable[0]]
					return [&"rest", i]
		RunEngine.Phase.SUPPLY_ROOM:
			var shop := run.shop
			var pick := _cheapest_unsold(shop.cards, run.pay)
			if pick >= 0 and not _any_sold(shop.cards):
				return [&"buy_card", pick, shop.cards[pick].hero]
			pick = _cheapest_unsold(shop.snacks, run.pay)
			if pick >= 0 and not _any_sold(shop.snacks) and run.has_free_slot(living[0]):
				return [&"buy_snack", pick, living[0]]
			pick = _cheapest_unsold(shop.perks, run.pay)
			if pick >= 0 and not _any_sold(shop.perks):
				return [&"buy_perk", pick]
			if not shop.removal_used and run.pay >= shop.removal_price:
				return [&"remove_card", living[0], run.heroes[living[0]].deck.size() - 1]
			return [&"leave_shop"]
		RunEngine.Phase.GOSSIP:
			for i: int in Fixture.db().events[run.current_event].options.size():
				if run.can_choose_option(i):
					return [&"choose_option", i]
	return [&"none"]


## A few real commands (a Snack, then cards in hand order, then end turn), then the fight ends outright.
func _fight_command(combat: CombatEngine, fight_commands: int, lose: bool) -> Array:
	if combat.is_over():
		return [&"finish_combat"]
	if fight_commands >= REAL_COMMANDS_PER_FIGHT:
		return [&"lose_fight" if lose else &"win_fight"]
	var target: int = combat.living_enemies()[0].index
	for hero: HeroState in combat.heroes:
		if not hero.is_alive() or hero.ended_turn:
			continue
		if fight_commands == 1 and not hero.snacks.is_empty():
			return [&"use_snack", hero.index, 0, target]
		var playable := combat.playable_cards(hero.index)
		if not playable.is_empty():
			var card := playable[0]
			return [&"play_card", hero.index, card.uid, target if card.def.needs_target else -1]
		return [&"end_turn", hero.index]
	return [&"lose_fight" if lose else &"win_fight"]


func _apply(run: RunEngine, command: Array) -> StringName:
	match command[0]:
		&"choose_node":
			return run.choose_node(command[1])
		&"play_card":
			return run.combat.play_card(command[1], command[2], command[3])
		&"use_snack":
			return run.combat.use_snack(command[1], command[2], command[3])
		&"end_turn":
			return run.combat.end_turn(command[1])
		&"win_fight":
			_end_fight(run.combat, true)
			return RunEngine.OK
		&"lose_fight":
			_end_fight(run.combat, false)
			return RunEngine.OK
		&"finish_combat":
			return run.finish_combat()
		&"claim_pay":
			return run.claim_pay()
		&"claim_snack":
			return run.claim_snack(command[1])
		&"claim_perk":
			return run.claim_perk()
		&"pick_card":
			return run.pick_card(command[1], command[2])
		&"skip_card":
			return run.skip_card(command[1])
		&"leave_rewards":
			return run.leave_rewards()
		&"rest":
			return run.rest(command[1])
		&"upgrade_card":
			return run.upgrade_card(command[1], command[2])
		&"buy_card":
			return run.buy_card(command[1], command[2])
		&"buy_snack":
			return run.buy_snack(command[1], command[2])
		&"buy_perk":
			return run.buy_perk(command[1])
		&"remove_card":
			return run.remove_card(command[1], command[2])
		&"leave_shop":
			return run.leave_shop()
		&"choose_option":
			return run.choose_option(command[1])
	return &"unknown_command"


func _apply_and_log(run: RunEngine, command: Array) -> Dictionary:
	var result := _apply(run, command)
	var combat_lines: Array[String] = []
	if run.combat != null:
		combat_lines = _combat_lines(run.combat.take_events())
	return {"command": str(command), "result": String(result), "run": _run_lines(run.take_events()), "combat": combat_lines}


## Wins (every enemy takes a huge hit) or loses (every hero does) the fight on the spot.
func _end_fight(combat: CombatEngine, win: bool) -> void:
	if win:
		var source: HeroState = combat.living_heroes()[0]
		for enemy: EnemyState in combat.enemies:
			combat.deal_hit(source, enemy, 9999, true)
	else:
		for hero: HeroState in combat.heroes:
			combat.deal_hit(null, hero, 9999, true)


func _cheapest_unsold(items: Array[ShopStock.Item], pay: int) -> int:
	var best: int = -1
	for i: int in items.size():
		if not items[i].sold and items[i].price <= pay and (best < 0 or items[i].price < items[best].price):
			best = i
	return best


func _any_sold(items: Array[ShopStock.Item]) -> bool:
	for item: ShopStock.Item in items:
		if item.sold:
			return true
	return false


# ================================================================ bad data cases

## One base save (parsed JSON) per phase, from the full-path script. The COMBAT one is mid-fight.
func _bases() -> Dictionary:
	var session := _full_path_session()
	var out: Dictionary = {}
	for i: int in session.saves.size():
		var phase := session.phases[i]
		if phase == RunEngine.Phase.COMBAT and i - session.fight_starts[i] < 4:
			continue
		if not out.has(phase):
			out[phase] = JSON.parse_string(session.saves[i])
	return out


## [phase, path, value, what is wrong]. Values that depend on tuning (Job Security, snack slots)
## are worked out from the data and the MAP-phase base save, so rebalancing does not break them.
func _bad_cases(map_base: Dictionary) -> Array[Array]:
	var map_phase: int = RunEngine.Phase.MAP
	var map_hero: Dictionary = (map_base["heroes"] as Array)[0]
	var too_many_snacks: Array = []
	for i: int in int(Fixture.db().run_config["snack_slots"]) + 1:
		too_many_snacks.append("hot_tea")
	var cases: Array[Array] = [
		[map_phase, ["seed"], 5, "seed as a JSON number"],
		[map_phase, ["seed"], "12x", "seed not a number"],
		[map_phase, ["rng", "streams", "shuffle"], "abc", "stream state not a number"],
		[map_phase, ["rng", "streams", "loot"], 1234.0, "stream state as a JSON number"],
		[map_phase, ["rng", "streams", "map"], "99999999999999999999", "stream state beyond 64 bits"],
		[map_phase, ["rng", "streams"], {}, "no streams"],
		[map_phase, ["rng", "master_seed"], null, "no master seed"],
		[map_phase, ["heroes"], [], "no heroes"],
		[map_phase, ["heroes", 0, "hero_id"], "nobody", "unknown hero"],
		[map_phase, ["heroes", 0, "deck"], ["helper_get_to_it", "no_such_card"], "unknown card"],
		[map_phase, ["heroes", 0, "deck"], ["helper_get_to_it++"], "card upgraded twice"],
		[map_phase, ["heroes", 0, "max_job_security"], int(map_hero["job_security"]) - 1, "Job Security above max"],
		[map_phase, ["heroes", 0, "job_security"], -1, "negative Job Security"],
		[map_phase, ["heroes", 0, "snacks"], too_many_snacks, "more Snacks than slots"],
		[map_phase, ["heroes", 0, "snacks"], ["no_snack"], "unknown Snack"],
		[map_phase, ["phase"], "PARTY", "unknown phase"],
		[map_phase, ["phase"], 0, "phase as a number"],
		[map_phase, ["current_node"], 999, "current node not on the map"],
		[map_phase, ["act"], 2, "act differs from the map's"],
		[map_phase, ["map", "nodes", 0, "type"], "lava", "unknown node type"],
		[map_phase, ["map", "nodes", 0, "next"], [999], "edge to a missing node"],
		[map_phase, ["map", "nodes", 1, "id"], 0, "two nodes with one id"],
		[map_phase, ["map", "nodes"], [], "empty map"],
		[map_phase, ["map", "boss_node_id"], 999, "Boss node not on the map"],
		[map_phase, ["pay"], -5, "negative Pay"],
		[map_phase, ["pay"], 1.5, "fractional Pay"],
		[map_phase, ["pay"], "99", "Pay as a string"],
		[map_phase, ["perks"], ["lucky_mug", "lucky_mug"], "the same Perk twice"],
		[map_phase, ["perks"], ["no_perk"], "unknown Perk"],
		[map_phase, ["seen_events"], ["no_event"], "unknown seen event"],
		[map_phase, ["tea_break_done"], [5], "Tea Break hero index out of range"],
		[map_phase, ["combat_heroes"], [-1], "negative combat hero index"],
		[map_phase, ["current_encounter"], "no_encounter", "unknown encounter"],
		[map_phase, ["combat_rng_state"], {"master_seed": "1"}, "half an RNG state"],
		[map_phase, ["removal_uses"], -1, "negative removal count"],
		[RunEngine.Phase.REWARDS, ["rewards"], null, "rewards phase without rewards"],
		[RunEngine.Phase.REWARDS, ["rewards", "card_done"], [], "card_done not one per hero"],
		[RunEngine.Phase.REWARDS, ["rewards", "card_offers"], [["no_card"]], "unknown offered card"],
		[RunEngine.Phase.REWARDS, ["rewards", "pay_claimed"], "yes", "pay_claimed not a bool"],
		[RunEngine.Phase.REWARDS, ["rewards", "snacks"], ["no_snack"], "unknown Snack reward"],
		[RunEngine.Phase.REWARDS, ["rewards", "perk"], "no_perk", "unknown Perk reward"],
		[RunEngine.Phase.SUPPLY_ROOM, ["shop"], null, "Supply Room without stock"],
		[RunEngine.Phase.SUPPLY_ROOM, ["shop", "cards", 0, "id"], "no_card", "unknown card for sale"],
		[RunEngine.Phase.SUPPLY_ROOM, ["shop", "cards", 0, "hero"], 3, "card for a hero who is not there"],
		[RunEngine.Phase.SUPPLY_ROOM, ["shop", "perks", 0, "price"], -10, "negative price"],
		[RunEngine.Phase.SUPPLY_ROOM, ["shop", "removal_used"], 0, "removal_used not a bool"],
		[RunEngine.Phase.GOSSIP, ["current_event"], "", "Office Gossip without an event"],
		[RunEngine.Phase.GOSSIP, ["current_event"], "no_event", "unknown event"],
		[RunEngine.Phase.TEA_BREAK, ["tea_break_done"], [0], "Tea Break where everyone has chosen"],
		[RunEngine.Phase.COMBAT, ["combat_rng_state"], {}, "fight without its RNG state"],
		[RunEngine.Phase.COMBAT, ["current_encounter"], "", "fight without an encounter"],
		[RunEngine.Phase.COMBAT, ["heroes", 0, "job_security"], 0, "fight with every hero out"],
	]
	return cases


## Every path to a value in data, down to depth levels; lists contribute their first item only.
func _paths(value: Variant, prefix: Array, depth: int) -> Array[Array]:
	var out: Array[Array] = []
	if depth <= 0:
		return out
	var keys: Array = []
	if value is Dictionary:
		keys = (value as Dictionary).keys()
	elif value is Array and not (value as Array).is_empty():
		keys = [0]
	for key: Variant in keys:
		var path := prefix.duplicate()
		path.append(key)
		out.append(path)
		out.append_array(_paths(value[key], path, depth - 1))
	return out


func _set_path(data: Dictionary, path: Array, value: Variant) -> Dictionary:
	var holder: Variant = data
	for i: int in path.size() - 1:
		holder = holder[path[i]]
	holder[path.back()] = value
	return data


# ================================================================ helpers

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


## Saves a run, sends the save through JSON text and loads it.
func _through_json(run: RunEngine) -> RunEngine:
	var loaded := RunSave.from_dict(Fixture.db(), _plain(RunSave.to_dict(run)))
	assert_not_null(loaded, "the save loads: %s" % RunSave.last_error)
	return loaded


## data as it comes back from a JSON file.
func _plain(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data))


func _hand(combat: CombatEngine) -> Array[String]:
	var out: Array[String] = []
	for card: CardInstance in combat.heroes[0].hand:
		out.append(str(card))
	return out


func _trouble(combat: CombatEngine) -> Array[int]:
	var out: Array[int] = []
	for enemy: EnemyState in combat.enemies:
		out.append(enemy.max_hp)
	return out


func _phase_name(phase: int) -> String:
	return str(RunEngine.Phase.find_key(phase))


func _run_lines(events: Array[RunEvent]) -> Array[String]:
	var out: Array[String] = []
	for event: RunEvent in events:
		out.append("run %s %s" % [event.type, var_to_str(event.data)])
	return out


func _combat_lines(events: Array[CombatEvent]) -> Array[String]:
	var out: Array[String] = []
	for event: CombatEvent in events:
		out.append("combat %s %s" % [event.type, var_to_str(event.data)])
	return out


func _log_lines(log: Dictionary) -> Array[String]:
	var out: Array[String] = ["> %s -> %s" % [log["command"], log["result"]]]
	out.append_array(log["run"])
	out.append_array(log["combat"])
	return out


func _first_mismatch(first: Array[String], second: Array[String]) -> int:
	var shared: int = mini(first.size(), second.size())
	for i: int in shared:
		if first[i] != second[i]:
			return i
	return -1 if first.size() == second.size() else shared

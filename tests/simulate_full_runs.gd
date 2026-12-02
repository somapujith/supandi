extends SceneTree
## Headless full-run simulator (spec 17). Plays whole Act 1 runs (map, fights, rewards, Tea Breaks,
## Supply Rooms, Office Gossip, Bonus, Boss) with a bot, one solo run per hero and seed. It checks
## the run and combat invariants after every command, saves and reloads the run (RunSave) on every
## room entry and checks the copy matches, then prints win rates and how runs end.
## Not a GUT test: the file name has no test_ prefix. Run it with:
##   godot --headless --path . -s res://tests/simulate_full_runs.gd -- --runs=20
## Options after "--":
##   --runs=N      runs per hero (default 20)
##   --seed=S      first seed (default 1); seeds S to S+N-1 are played, the same seeds for every hero
##   --hero=id     only this hero
##   --verbose     print every room, fight and run result
## Exit code 0 means no invariant was broken; 1 means a violation, bad content or bad arguments.
##
## The bot: on the map it prefers fights while Job Security is above 50% and a Tea Break when it is
## lower. In fights it plays greedily (see _combat_action). It claims every reward and takes the
## first card offered (skipping once the deck is over 25 cards), rests below 70% Job Security at a
## Tea Break (else upgrades a card), buys the cheapest card or Perk it can afford in a Supply Room,
## and picks the first option it can at Office Gossip. It has no randomness, so a seed replays exactly.

const HERO: int = 0
## Commands one hero turn may take before the simulator calls it a runaway loop.
const MAX_ACTIONS_PER_TURN: int = 300
## Commands one run may take before the simulator calls it stalled.
const MAX_RUN_COMMANDS: int = 8000
const FIGHT_ABOVE_PERCENT: int = 50
const REST_BELOW_PERCENT: int = 70
const MAX_DECK_FOR_PICKS: int = 25
## Map preferences, best first.
const HEALTHY_ORDER: Array[StringName] = [&"job", &"hard_job", &"boss", &"bonus", &"supply_room", &"gossip", &"tea_break"]
const HURT_ORDER: Array[StringName] = [&"tea_break", &"bonus", &"gossip", &"supply_room", &"job", &"boss", &"hard_job"]


## One bot decision in a fight: play a card, Say Sorry, use a Snack, or end the turn.
class BotAction extends RefCounted:
	var kind: StringName = &"end"
	var card: CardInstance = null
	var slot: int = -1
	var target: int = -1

	func _init(action_kind: StringName, action_card: CardInstance = null, action_target: int = -1, snack_slot: int = -1) -> void:
		kind = action_kind
		card = action_card
		target = action_target
		slot = snack_slot


## Results of the runs of one hero.
class HeroTally extends RefCounted:
	var runs: int = 0
	var wins: int = 0
	var floors: int = 0
	var deck_sizes: int = 0
	var pay: int = 0
	var perks: int = 0
	var boss_reached: int = 0
	var fights: int = 0
	## Cause of loss (encounter id, or "event:<id>") to how many runs it ended.
	var losses: Dictionary[String, int] = {}


## Fights of one encounter inside full runs.
class EncounterTally extends RefCounted:
	var fights: int = 0
	var lost: int = 0
	var turns: int = 0
	var job_security_lost: int = 0


var db: ContentDb
var runs_per_hero: int = 20
var first_seed: int = 1
var hero_filter: StringName = &""
var verbose: bool = false
var turn_cap: int = 0
var sorry_max: int = 0

## Every broken invariant: kind, run label, command, detail and how often it repeated in that run.
var _violations: Array[Dictionary] = []
## Violation kind to its index in _violations, for the current run (repeats are counted, not listed).
var _run_seen: Dictionary[String, int] = {}
var _run: RunEngine
var _run_label: String = ""
var _last_command: String = ""
var _commands: int = 0
## Set when the run cannot go on (a stalled fight or a failed command loop).
var _aborted: bool = false
## Set when the current run enters the Boss Job.
var _boss_reached: bool = false
var _round_trips: int = 0
var _encounters: Dictionary[StringName, EncounterTally] = {}


func _init() -> void:
	quit(_main())


func _main() -> int:
	if not _parse_args(OS.get_cmdline_user_args()):
		return 1
	db = ContentDb.load_default()
	var errors := db.validate()
	if not errors.is_empty():
		printerr("Content has %d validation error(s):" % errors.size())
		for line: String in errors:
			printerr("  " + line)
		return 1
	turn_cap = db.config_int("turn_cap")
	sorry_max = db.config_int("sorry_meter_max")
	if hero_filter != &"" and not db.heroes.has(hero_filter):
		printerr("Unknown hero '%s'. Heroes: %s" % [hero_filter, ", ".join(_names(db.heroes.keys()))])
		return 1

	var hero_ids: Array[StringName] = []
	for hero_id: StringName in db.heroes:
		if hero_filter == &"" or hero_id == hero_filter:
			hero_ids.append(hero_id)
	for encounter_id: StringName in db.encounters:
		_encounters[encounter_id] = EncounterTally.new()

	print("Sorry Boss full-run simulation: Act 1, seeds %d to %d (%d per hero), turn cap %d" % [
		first_seed, first_seed + runs_per_hero - 1, runs_per_hero, turn_cap])
	var started_ms := Time.get_ticks_msec()
	var tallies: Dictionary[StringName, HeroTally] = {}
	for hero_id: StringName in hero_ids:
		var tally := HeroTally.new()
		tallies[hero_id] = tally
		for i: int in runs_per_hero:
			_play_run(hero_id, first_seed + i, tally)

	_print_summary(hero_ids, tallies)
	print("")
	print("Simulated %d runs (%d save round trips) in %.1f s." % [
		hero_ids.size() * runs_per_hero, _round_trips, (Time.get_ticks_msec() - started_ms) / 1000.0])
	_print_violations()
	return 0 if _violations.is_empty() else 1


# ================================================================ arguments

func _parse_args(args: PackedStringArray) -> bool:
	for arg: String in args:
		if arg == "--verbose":
			verbose = true
		elif arg.begins_with("--runs="):
			var runs_text := arg.trim_prefix("--runs=")
			if not runs_text.is_valid_int() or runs_text.to_int() < 1:
				printerr("--runs needs a whole number of 1 or more, got '%s'" % runs_text)
				return false
			runs_per_hero = runs_text.to_int()
		elif arg.begins_with("--seed="):
			var seed_text := arg.trim_prefix("--seed=")
			if not seed_text.is_valid_int():
				printerr("--seed needs a whole number, got '%s'" % seed_text)
				return false
			first_seed = seed_text.to_int()
		elif arg.begins_with("--hero="):
			hero_filter = StringName(arg.trim_prefix("--hero="))
		else:
			printerr("Unknown argument '%s'. Use --runs=N --seed=S --hero=id --verbose" % arg)
			return false
	return true


# ================================================================ one run

func _play_run(hero_id: StringName, seed_value: int, tally: HeroTally) -> void:
	_run_label = "seed=%d hero=%s" % [seed_value, hero_id]
	_run_seen.clear()
	_last_command = "start"
	_commands = 0
	_aborted = false
	_boss_reached = false
	var hero_ids: Array[StringName] = [hero_id]
	_run = RunEngine.new(db, seed_value, hero_ids)
	_run.take_events()
	if verbose:
		print("  run %s" % _run_label)
	var loss_cause: String = ""
	var fights: int = 0

	while not _run.is_over() and not _aborted:
		if _commands >= MAX_RUN_COMMANDS:
			_violate("stalled_run", "run not over after %d commands (phase %s)" % [_commands, _phase_name()])
			break
		match _run.phase:
			RunEngine.Phase.MAP:
				_map_step()
			RunEngine.Phase.COMBAT:
				fights += 1
				var encounter := _run.current_encounter
				_fight()
				if _run.phase == RunEngine.Phase.LOST:
					loss_cause = String(encounter)
			RunEngine.Phase.REWARDS:
				_rewards_step()
			RunEngine.Phase.TEA_BREAK:
				_tea_break_step()
			RunEngine.Phase.SUPPLY_ROOM:
				_shop_step()
			RunEngine.Phase.GOSSIP:
				var event_id := _run.current_event
				_gossip_step()
				if _run.phase == RunEngine.Phase.LOST:
					loss_cause = "event:%s" % event_id
			_:
				_violate("bad_phase", "unexpected phase %s" % _phase_name())
				break
	if _run.is_over():
		_check_save_round_trip()

	var won := _run.phase == RunEngine.Phase.WON
	var hero := _run.heroes[HERO]
	tally.runs += 1
	tally.floors += _floor_reached()
	tally.deck_sizes += hero.deck.size()
	tally.pay += _run.pay
	tally.perks += _run.perks.size()
	tally.fights += fights
	if won:
		tally.wins += 1
	else:
		if loss_cause == "":
			loss_cause = "unfinished"
		tally.losses[loss_cause] = tally.losses.get(loss_cause, 0) + 1
	if _boss_reached:
		tally.boss_reached += 1
	if verbose:
		print("  -> %s on floor %d: deck %d, Job Security %d/%d, Pay %d, Perks %s%s" % [
			"WON" if won else "LOST", _floor_reached(), hero.deck.size(), hero.job_security, hero.max_job_security,
			_run.pay, _strings(_run.perks), "" if won else ", lost to %s" % loss_cause])


func _map_step() -> void:
	var options := _run.available_nodes()
	if options.is_empty():
		_violate("stuck_on_map", "no node to enter from node %d" % _run.current_node)
		_aborted = true
		return
	var hero := _run.heroes[HERO]
	var order: Array[StringName] = HEALTHY_ORDER if hero.job_security * 100 > hero.max_job_security * FIGHT_ABOVE_PERCENT else HURT_ORDER
	var best: MapNode = options[0]
	for map_node: MapNode in options:
		if _rank(order, map_node.type) < _rank(order, best.type):
			best = map_node
	if verbose:
		print("    floor %d: %s (Job Security %d/%d, Pay %d)" % [best.floor_number, best.type, hero.job_security, hero.max_job_security, _run.pay])
	if best.type == &"boss":
		_boss_reached = true
	var result := _run.choose_node(best.id)
	_after_command("choose_node %d (%s)" % [best.id, best.type], result, false)
	if result == RunEngine.OK:
		_check_save_round_trip()
		_check_invariants()


func _rewards_step() -> void:
	var rewards := _run.rewards
	if not rewards.pay_claimed:
		_after_command("claim_pay", _run.claim_pay())
	elif rewards.snacks[HERO] != &"" and not rewards.snack_claimed[HERO] and _run.has_free_slot(HERO):
		_after_command("claim_snack", _run.claim_snack(HERO))
	elif rewards.perk != &"" and not rewards.perk_claimed and not _run.perks.has(rewards.perk):
		_after_command("claim_perk", _run.claim_perk())
	elif not rewards.card_done[HERO]:
		var pick: int = -1
		if _run.heroes[HERO].deck.size() <= MAX_DECK_FOR_PICKS:
			var offers := rewards.offers(HERO)
			for i: int in offers.size():
				if db.card_def(offers[i]).type != &"mishap":
					pick = i
					break
		if pick >= 0:
			_after_command("pick_card %s" % rewards.offers(HERO)[pick], _run.pick_card(HERO, pick))
		else:
			_after_command("skip_card", _run.skip_card(HERO))
	else:
		_after_command("leave_rewards", _run.leave_rewards())


func _tea_break_step() -> void:
	var hero := _run.heroes[HERO]
	var upgradable := _run.upgradable_indices(HERO)
	if hero.job_security * 100 < hero.max_job_security * REST_BELOW_PERCENT or upgradable.is_empty():
		_after_command("rest", _run.rest(HERO))
	else:
		_after_command("upgrade_card %s" % hero.deck[upgradable[0]], _run.upgrade_card(HERO, upgradable[0]))


## Buys the cheapest card or Perk it can afford, then leaves.
func _shop_step() -> void:
	var shop := _run.shop
	var bought := false
	for item: ShopStock.Item in shop.cards + shop.perks:
		bought = bought or item.sold
	if not bought:
		var best: ShopStock.Item = null
		for item: ShopStock.Item in shop.cards + shop.perks:
			if item.price <= _run.pay and not _run.perks.has(item.id) and (best == null or item.price < best.price):
				best = item
		if best != null:
			var card_index := shop.cards.find(best)
			if card_index >= 0:
				_after_command("buy_card %s for %d" % [best.id, best.price], _run.buy_card(card_index, HERO))
			else:
				_after_command("buy_perk %s for %d" % [best.id, best.price], _run.buy_perk(shop.perks.find(best)))
			return
	_after_command("leave_shop", _run.leave_shop())


func _gossip_step() -> void:
	var event_def: EventDef = db.events[_run.current_event]
	for i: int in event_def.options.size():
		if _run.can_choose_option(i):
			_after_command("choose_option %s %d" % [_run.current_event, i], _run.choose_option(i))
			return
	_violate("no_option", "event %s has no option the team can choose" % _run.current_event)
	_aborted = true


# ================================================================ fights

## Plays the fight to its end, then calls finish_combat().
func _fight() -> void:
	var combat := _run.combat
	var encounter_id := _run.current_encounter
	var job_security_before := _run.heroes[HERO].job_security
	while not combat.is_over():
		if combat.turn_number > turn_cap:
			_violate("stalled_fight", "%s not over after %d turns (%s)" % [encounter_id, turn_cap, _state_line()])
			_aborted = true
			return
		if combat.phase != CombatEngine.Phase.HERO_TURN:
			_violate("bad_phase", "combat phase is %s between commands" % CombatEngine.Phase.keys()[combat.phase])
			_aborted = true
			return
		if not _play_turn(combat):
			_aborted = true
			return
	var turns := combat.turn_number
	var result := _run.finish_combat()
	_after_command("finish_combat", result)
	var tally := _encounters[encounter_id]
	tally.fights += 1
	tally.turns += turns
	tally.job_security_lost += maxi(0, job_security_before - _run.heroes[HERO].job_security)
	if _run.phase == RunEngine.Phase.LOST:
		tally.lost += 1
	if verbose:
		print("      %s %s in %d turns, Job Security %d -> %d" % [
			encounter_id, "lost" if _run.phase == RunEngine.Phase.LOST else "won", turns,
			job_security_before, _run.heroes[HERO].job_security])


## Plays one hero turn. Returns false when the run has to stop because end_turn failed.
func _play_turn(combat: CombatEngine) -> bool:
	var turn := combat.turn_number
	for i: int in MAX_ACTIONS_PER_TURN:
		var action := _combat_action(combat)
		var result := _execute(combat, action)
		if combat.is_over() or combat.turn_number != turn:
			return true
		if action.kind == &"end":
			if result == CombatEngine.OK:
				_violate("bad_phase", "end_turn returned OK but no new turn started")
			return false
		if result != CombatEngine.OK:
			return _execute(combat, BotAction.new(&"end")) == CombatEngine.OK
	_violate("action_cap", "more than %d commands in one turn (%s)" % [MAX_ACTIONS_PER_TURN, _state_line()])
	return _execute(combat, BotAction.new(&"end")) == CombatEngine.OK


func _execute(combat: CombatEngine, action: BotAction) -> StringName:
	var label: String
	var result: StringName
	match action.kind:
		&"card":
			label = "play_card %s target %d" % [action.card, action.target]
			result = combat.play_card(HERO, action.card.uid, action.target)
		&"sorry":
			label = "say_sorry target %d" % action.target
			result = combat.say_sorry(HERO, action.target)
		&"snack":
			label = "use_snack %s target %d" % [combat.heroes[HERO].snacks[action.slot], action.target]
			result = combat.use_snack(HERO, action.slot, action.target)
		_:
			label = "end_turn"
			result = combat.end_turn(HERO)
	_after_command("T%d %s" % [combat.turn_number, label], result)
	return result


## Greedy: Say Sorry at the biggest Demand when the meter is full; Snacks against the Boss; Powers;
## free setup cards; Cool Head while incoming Pressure exceeds Cool Head; a Snack when the hero
## would still go out this turn; other setup cards; attacks on the enemy with the least Trouble;
## Mishaps last. Ends the turn when nothing useful is left.
func _combat_action(combat: CombatEngine) -> BotAction:
	var hero := combat.heroes[HERO]
	if hero.sorry >= sorry_max:
		var sorry_target := _biggest_threat(combat)
		if sorry_target >= 0:
			return BotAction.new(&"sorry", null, sorry_target)
	if not hero.snacks.is_empty() and db.encounters[_run.current_encounter].tier == &"boss":
		return _snack_action(combat, 0)
	var playable := combat.playable_cards(HERO)
	var pick: CardInstance = _first_card(playable, &"power", -1)
	if pick == null:
		pick = _first_card(playable, &"utility", 0)
	var incoming := _incoming_pressure(combat)
	if pick == null and incoming > 0:
		pick = _first_card(playable, &"defend", -1)
	if pick == null and incoming >= hero.hp and not hero.snacks.is_empty():
		return _snack_action(combat, _defensive_snack_slot(hero))
	if pick == null:
		pick = _first_card(playable, &"utility", -1)
	if pick == null:
		pick = _first_card(playable, &"offense", -1)
	if pick == null:
		pick = _first_card(playable, &"mishap", -1)
	if pick == null:
		return BotAction.new(&"end")
	var target: int = _weakest_enemy(combat) if pick.def.needs_target else -1
	return BotAction.new(&"card", pick, target)


func _snack_action(combat: CombatEngine, slot: int) -> BotAction:
	var snack: SnackDef = db.snacks[combat.heroes[HERO].snacks[slot]]
	return BotAction.new(&"snack", null, _weakest_enemy(combat) if snack.needs_target else -1, slot)


## The first Snack that gives Cool Head, else slot 0.
func _defensive_snack_slot(hero: HeroState) -> int:
	for slot: int in hero.snacks.size():
		if _has_op(db.snacks[hero.snacks[slot]].effects, &"cool_head"):
			return slot
	return 0


## First card of a category in hand order. max_cost -1 means any cost.
func _first_card(cards: Array[CardInstance], category: StringName, max_cost: int) -> CardInstance:
	for card: CardInstance in cards:
		if _category(card.def) == category and (max_cost < 0 or card.def.cost <= max_cost):
			return card
	return null


## mishap, power, defend (gains Cool Head), offense (attacks, Progress, enemy-targeted) or utility.
func _category(card_def: CardDef) -> StringName:
	match card_def.type:
		&"mishap":
			return &"mishap"
		&"power":
			return &"power"
		&"attack":
			return &"offense"
	if _has_op(card_def.effects, &"cool_head"):
		return &"defend"
	if card_def.needs_target or _has_op(card_def.effects, &"progress"):
		return &"offense"
	return &"utility"


func _has_op(effects: Array[Dictionary], op: StringName) -> bool:
	for effect: Dictionary in effects:
		if EffectData.op_of(effect) == op:
			return true
		for key: String in EffectData.NESTED_KEYS:
			if effect.has(key) and _has_op(EffectData.to_effects(effect[key]), op):
				return true
	return false


## Living enemy with the least Trouble (lowest index on ties).
func _weakest_enemy(combat: CombatEngine) -> int:
	var best: int = -1
	var best_hp: int = 0
	for enemy: EnemyState in combat.living_enemies():
		if best < 0 or enemy.hp < best_hp:
			best = enemy.index
			best_hp = enemy.hp
	return best


## Living enemy with a live Demand showing the most total Pressure, or -1 if none can be cancelled.
func _biggest_threat(combat: CombatEngine) -> int:
	var best: int = -1
	var best_pressure: int = -1
	for enemy: EnemyState in combat.living_enemies():
		if enemy.demand == null or enemy.demand.cancelled:
			continue
		var pressure := _demand_pressure(combat.demand_preview(enemy.index))
		if pressure > best_pressure:
			best = enemy.index
			best_pressure = pressure
	return best


## Pressure still coming at the hero this enemy turn, after their current Cool Head.
func _incoming_pressure(combat: CombatEngine) -> int:
	var total: int = 0
	for enemy: EnemyState in combat.living_enemies():
		var preview := combat.demand_preview(enemy.index)
		if preview.is_empty() or bool(preview.get("cancelled", false)) or int(preview.get("target_hero", -1)) != HERO:
			continue
		total += _demand_pressure(preview)
	return total - combat.heroes[HERO].cool_head


func _demand_pressure(preview: Dictionary) -> int:
	if preview.is_empty():
		return 0
	return maxi(0, int(preview.get("per_hit", -1))) * int(preview.get("hits", 0))


# ================================================================ invariants

## Records a failed command, then checks every invariant.
func _after_command(label: String, result: StringName, check: bool = true) -> void:
	_commands += 1
	_last_command = label
	if verbose and result != RunEngine.OK:
		print("    %s -> %s" % [label, result])
	if result != RunEngine.OK:
		_violate("command_failed", "%s returned '%s'" % [label, result])
	if check:
		_check_invariants()


func _check_invariants() -> void:
	_run.take_events()
	if _run.pay < 0:
		_violate("pay", "Pay is %d" % _run.pay)
	for i: int in _run.heroes.size():
		var hero := _run.heroes[i]
		if hero.max_job_security <= 0 or hero.job_security < 0 or hero.job_security > hero.max_job_security:
			_violate("run_job_security", "hero %d Job Security %d is outside 0 to %d" % [i, hero.job_security, hero.max_job_security])
		if hero.snacks.size() > int(db.run_config.get("snack_slots", 0)):
			_violate("snack_slots", "hero %d carries %d Snacks" % [i, hero.snacks.size()])
	match _run.phase:
		RunEngine.Phase.COMBAT:
			if _run.combat == null:
				_violate("phase_state", "COMBAT phase with no combat")
		RunEngine.Phase.REWARDS:
			if _run.rewards == null:
				_violate("phase_state", "REWARDS phase with no rewards")
		RunEngine.Phase.SUPPLY_ROOM:
			if _run.shop == null:
				_violate("phase_state", "SUPPLY_ROOM phase with no shop")
		RunEngine.Phase.GOSSIP:
			if _run.current_event == &"":
				_violate("phase_state", "GOSSIP phase with no event")
		RunEngine.Phase.WON:
			if _run.current_node != _run.act_map.boss_node_id:
				_violate("won_early", "run won on node %d, not the Boss node %d" % [_run.current_node, _run.act_map.boss_node_id])
	if _run.combat != null:
		_check_combat(_run.combat)


func _check_combat(combat: CombatEngine) -> void:
	_scan_combat_events(combat.take_events())
	for i: int in combat.heroes.size():
		var hero := combat.heroes[i]
		if hero.hp < 0 or hero.hp > hero.max_hp:
			_violate("hero_hp", "hero Job Security %d is outside 0 to %d" % [hero.hp, hero.max_hp])
		if hero.energy < 0:
			_violate("energy", "hero Energy is %d" % hero.energy)
		if hero.sorry < 0 or hero.sorry > sorry_max:
			_violate("sorry", "hero Sorry Meter %d is outside 0 to %d" % [hero.sorry, sorry_max])
		var seen_uids: Dictionary[int, bool] = {}
		for pile: Array[CardInstance] in [hero.draw_pile, hero.hand, hero.discard_pile, hero.exhaust_pile, hero.powers_played]:
			for card: CardInstance in pile:
				if seen_uids.has(card.uid):
					_violate("card_duplicated", "card uid %d (%s) is in more than one place" % [card.uid, card.def.id])
				seen_uids[card.uid] = true
		var deck_size := _run.heroes[_run.combat_heroes[i]].deck.size()
		if hero.card_count() != deck_size + hero.cards_created:
			_violate("card_count", "hero has %d cards, expected %d (deck %d + created %d)" % [
				hero.card_count(), deck_size + hero.cards_created, deck_size, hero.cards_created])
	for enemy: EnemyState in combat.enemies:
		if enemy.hp < 0 or enemy.hp > enemy.max_hp:
			_violate("enemy_hp", "enemy %d (%s) Trouble %d is outside 0 to %d" % [enemy.index, enemy.def.id, enemy.hp, enemy.max_hp])


func _scan_combat_events(events: Array[CombatEvent]) -> void:
	for event: CombatEvent in events:
		if event.type == &"trigger_depth_exceeded":
			_violate("trigger_depth_exceeded", "trigger depth exceeded on event '%s'" % event.data.get("event", ""))


## Saves the run through JSON text and loads it: the copy must save the same. In a fight, the
## copy restarts the fight, which must open with the same events as the original.
func _check_save_round_trip() -> void:
	_round_trips += 1
	var data := RunSave.to_dict(_run)
	var parsed: Variant = JSON.parse_string(JSON.stringify(data))
	if not parsed is Dictionary:
		_violate("save_json", "the save is not a JSON object after a text round trip")
		return
	var loaded := RunSave.from_dict(db, parsed)
	if loaded == null:
		_violate("save_load", "RunSave.from_dict returned null: %s" % RunSave.last_error)
		return
	var again := RunSave.to_dict(loaded)
	if again != data:
		_violate("save_round_trip", "the reloaded run saves differently: %s" % _first_difference(data, again))
	if _run.combat != null:
		var opening := _run.combat.take_events()
		_scan_combat_events(opening)
		if _event_lines(loaded.combat.take_events()) != _event_lines(opening):
			_violate("save_fight_replay", "the reloaded fight %s opens differently" % _run.current_encounter)


## Records a broken invariant for the current run. A kind already seen in this run only bumps its count.
func _violate(kind: String, detail: String) -> void:
	if _run_seen.has(kind):
		_violations[_run_seen[kind]]["count"] += 1
		return
	_run_seen[kind] = _violations.size()
	_violations.append({"kind": kind, "run": _run_label, "command": _last_command, "detail": detail, "count": 1})
	if verbose:
		print("    VIOLATION [%s] %s" % [kind, detail])


# ================================================================ output

func _print_summary(hero_ids: Array[StringName], tallies: Dictionary[StringName, HeroTally]) -> void:
	print("")
	print("hero".rpad(10) + "runs".lpad(5) + "win%".lpad(7) + "avg floor".lpad(11) + "avg deck".lpad(10)
		+ "boss%".lpad(7) + "fights".lpad(8) + "avg Pay".lpad(9) + "perks".lpad(7) + "   most common cause of loss")
	for hero_id: StringName in hero_ids:
		var tally: HeroTally = tallies[hero_id]
		print(String(hero_id).rpad(10) + str(tally.runs).lpad(5) + _pct(tally.wins, tally.runs).lpad(7)
			+ _avg(tally.floors, tally.runs).lpad(11) + _avg(tally.deck_sizes, tally.runs).lpad(10)
			+ _pct(tally.boss_reached, tally.runs).lpad(7) + _avg(tally.fights, tally.runs).lpad(8)
			+ _avg(tally.pay, tally.runs).lpad(9) + _avg(tally.perks, tally.runs).lpad(7) + "   " + _top_losses(tally))
	print("  boss% = runs that reached the Boss Job; fights, Pay and perks are per run, Pay and deck at the end.")
	print("")
	print("encounter".rpad(11) + "tier".rpad(7) + "fights".lpad(7) + "lost".lpad(6) + "lost%".lpad(7)
		+ "avg turns".lpad(11) + "avg JS lost".lpad(13))
	for encounter_id: StringName in _encounters:
		var tally: EncounterTally = _encounters[encounter_id]
		if tally.fights == 0:
			continue
		print(String(encounter_id).rpad(11) + String(db.encounters[encounter_id].tier).rpad(7) + str(tally.fights).lpad(7)
			+ str(tally.lost).lpad(6) + _pct(tally.lost, tally.fights).lpad(7) + _avg(tally.turns, tally.fights).lpad(11)
			+ _avg(tally.job_security_lost, tally.fights).lpad(13))


func _print_violations() -> void:
	print("")
	if _violations.is_empty():
		print("No invariant violations")
		return
	print("%d invariant violation(s):" % _violations.size())
	for violation: Dictionary in _violations:
		var repeats: int = int(violation["count"])
		var repeat_note: String = " (x%d in this run)" % repeats if repeats > 1 else ""
		print("  [%s] %s after '%s': %s%s" % [violation["kind"], violation["run"], violation["command"], violation["detail"], repeat_note])


## The causes of loss, most common first: "inspector 9, auditor 3".
func _top_losses(tally: HeroTally) -> String:
	if tally.losses.is_empty():
		return "-"
	var causes: Array = tally.losses.keys()
	causes.sort_custom(func(a: String, b: String) -> bool: return tally.losses[a] > tally.losses[b] or (tally.losses[a] == tally.losses[b] and a < b))
	var parts := PackedStringArray()
	for cause: String in causes.slice(0, 3):
		parts.append("%s %d" % [cause, tally.losses[cause]])
	return ", ".join(parts)


func _floor_reached() -> int:
	var map_node := _run.act_map.node(_run.current_node)
	return map_node.floor_number if map_node != null else 0


func _rank(order: Array[StringName], node_type: StringName) -> int:
	var index := order.find(node_type)
	return index if index >= 0 else order.size()


func _state_line() -> String:
	if _run.combat == null:
		return "no fight"
	var hero := _run.combat.heroes[HERO]
	var parts := PackedStringArray()
	for enemy: EnemyState in _run.combat.enemies:
		parts.append("%s %d/%d ch%d" % [enemy.def.id, enemy.hp, enemy.max_hp, enemy.cool_head])
	return "JS %d/%d E%d sorry %d ch%d hand %d | %s" % [
		hero.hp, hero.max_hp, hero.energy, hero.sorry, hero.cool_head, hero.hand.size(), ", ".join(parts)]


func _phase_name() -> String:
	return str(RunEngine.Phase.find_key(_run.phase))


## The first top-level key whose value differs between two saves.
func _first_difference(first: Dictionary, second: Dictionary) -> String:
	for key: Variant in first:
		if not second.has(key) or second[key] != first[key]:
			return "'%s': %s vs %s" % [key, str(first[key]).left(200), str(second.get(key)).left(200)]
	return "(extra keys)"


func _event_lines(events: Array[CombatEvent]) -> Array[String]:
	var out: Array[String] = []
	for event: CombatEvent in events:
		out.append("%s %s" % [event.type, var_to_str(event.data)])
	return out


func _pct(part: int, whole: int) -> String:
	return "-" if whole == 0 else "%.1f" % (100.0 * part / whole)


func _avg(total: int, count: int) -> String:
	return "-" if count == 0 else "%.1f" % (float(total) / count)


func _strings(names: Array[StringName]) -> String:
	return ", ".join(PackedStringArray(names.map(func(item: StringName) -> String: return String(item))))


func _names(keys: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for key: Variant in keys:
		out.append(str(key))
	return out

extends SceneTree
## Headless combat simulator (spec 17). Plays every hero against every encounter with a bot,
## checks the combat invariants after every command, and prints win rates.
## Not a GUT test: the file name has no test_ prefix. Run it with:
##   godot --headless --path . -s res://tests/simulate_runs.gd -- --runs=20 --bot=greedy
## Options after "--":
##   --runs=N              seeds per hero/encounter pair (default 20)
##   --seed=S              first seed (default 1); seeds S to S+N-1 are played
##   --hero=id             only this hero
##   --encounter=id        only this encounter
##   --bot=greedy|random   which bot plays (default greedy)
##   --verbose             print every command and every run result
## Exit code 0 means no invariant was broken; 1 means a violation, bad content or bad arguments.

const HERO: int = 0
## Commands one hero turn may take before the simulator calls it a runaway loop.
const MAX_ACTIONS_PER_TURN: int = 300
const BOTS: Array[String] = ["greedy", "random"]


## One bot decision: play a card, Say Sorry, or end the turn.
class BotAction extends RefCounted:
	var kind: StringName = &"end"
	var card: CardInstance = null
	var target: int = -1

	func _init(action_kind: StringName, action_card: CardInstance = null, action_target: int = -1) -> void:
		kind = action_kind
		card = action_card
		target = action_target


## Results for a group of runs.
class Tally extends RefCounted:
	var runs: int = 0
	var wins: int = 0
	var turns: int = 0
	var job_security_on_wins: int = 0

	func add(won: bool, turn_count: int, job_security: int) -> void:
		runs += 1
		turns += turn_count
		if won:
			wins += 1
			job_security_on_wins += job_security


var db: ContentDb
var runs_per_pair: int = 20
var first_seed: int = 1
var hero_filter: StringName = &""
var encounter_filter: StringName = &""
var bot: String = "greedy"
var verbose: bool = false
var turn_cap: int = 0
var sorry_max: int = 0

## Every broken invariant: kind, run label, turn, command, detail and how often it repeated in that run.
var _violations: Array[Dictionary] = []
var _combat: CombatEngine
var _bot_rng: RandomNumberGenerator
var _deck_size: int = 0
var _run_label: String = ""
## Violation kind to its index in _violations, for the current run (repeats are counted, not listed).
var _run_seen: Dictionary[String, int] = {}
var _last_command: String = ""
var _command_turn: int = 0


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
	if encounter_filter != &"" and not db.encounters.has(encounter_filter):
		printerr("Unknown encounter '%s'. Encounters: %s" % [encounter_filter, ", ".join(_names(db.encounters.keys()))])
		return 1

	var hero_ids: Array[StringName] = []
	for hero_id: StringName in db.heroes:
		if hero_filter == &"" or hero_id == hero_filter:
			hero_ids.append(hero_id)
	var encounter_ids: Array[StringName] = []
	for encounter_id: StringName in db.encounters:
		if encounter_filter == &"" or encounter_id == encounter_filter:
			encounter_ids.append(encounter_id)

	print("Sorry Boss combat simulation: bot=%s, seeds %d to %d (%d per pair), turn cap %d" % [
		bot, first_seed, first_seed + runs_per_pair - 1, runs_per_pair, turn_cap])
	var started_ms := Time.get_ticks_msec()
	var pairs: Dictionary[String, Tally] = {}
	var by_hero: Dictionary[StringName, Tally] = {}
	var by_encounter: Dictionary[StringName, Tally] = {}
	for encounter_id: StringName in encounter_ids:
		by_encounter[encounter_id] = Tally.new()
	for hero_id: StringName in hero_ids:
		by_hero[hero_id] = Tally.new()
		for encounter_id: StringName in encounter_ids:
			var pair := Tally.new()
			pairs[_pair_key(hero_id, encounter_id)] = pair
			for i: int in runs_per_pair:
				_play_run(hero_id, db.encounters[encounter_id], first_seed + i)
				var won: bool = _combat.phase == CombatEngine.Phase.WON
				var turns: int = mini(_combat.turn_number, turn_cap)
				var job_security: int = _combat.heroes[HERO].hp
				pair.add(won, turns, job_security)
				by_hero[hero_id].add(won, turns, job_security)
				by_encounter[encounter_id].add(won, turns, job_security)

	_print_summary(hero_ids, encounter_ids, pairs, by_hero, by_encounter)
	print("")
	print("Simulated %d runs in %.1f s." % [hero_ids.size() * encounter_ids.size() * runs_per_pair, (Time.get_ticks_msec() - started_ms) / 1000.0])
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
			runs_per_pair = runs_text.to_int()
		elif arg.begins_with("--seed="):
			var seed_text := arg.trim_prefix("--seed=")
			if not seed_text.is_valid_int():
				printerr("--seed needs a whole number, got '%s'" % seed_text)
				return false
			first_seed = seed_text.to_int()
		elif arg.begins_with("--hero="):
			hero_filter = StringName(arg.trim_prefix("--hero="))
		elif arg.begins_with("--encounter="):
			encounter_filter = StringName(arg.trim_prefix("--encounter="))
		elif arg.begins_with("--bot="):
			bot = arg.trim_prefix("--bot=")
			if not BOTS.has(bot):
				printerr("--bot must be one of %s, got '%s'" % [", ".join(PackedStringArray(BOTS)), bot])
				return false
		else:
			printerr("Unknown argument '%s'. Use --runs=N --seed=S --hero=id --encounter=id --bot=greedy|random --verbose" % arg)
			return false
	return true


# ================================================================ one run

func _play_run(hero_id: StringName, encounter: EncounterDef, seed_value: int) -> void:
	_run_label = "seed=%d hero=%s encounter=%s bot=%s" % [seed_value, hero_id, encounter.id, bot]
	_run_seen.clear()
	_last_command = "start"
	_command_turn = 1
	var loadouts: Array[HeroLoadout] = [HeroLoadout.starter(db, hero_id)]
	_deck_size = loadouts[0].deck.size()
	_combat = CombatEngine.new(db, RngService.new(seed_value))
	_bot_rng = RandomNumberGenerator.new()
	_bot_rng.seed = hash("%d:bot" % seed_value)
	if verbose:
		print("  run %s" % _run_label)
	_combat.start(loadouts, encounter.enemies)
	_check_invariants()

	while not _combat.is_over() and _combat.turn_number <= turn_cap:
		if _combat.phase != CombatEngine.Phase.HERO_TURN:
			_violate("bad_phase", "phase is %s between commands" % CombatEngine.Phase.keys()[_combat.phase])
			break
		if not _play_turn():
			break
	if not _combat.is_over() and _combat.turn_number > turn_cap:
		_command_turn = turn_cap
		_last_command = "turn cap"
		_violate("stalled", "Job not over after %d turns (%s)" % [turn_cap, _state_line()])

	if verbose:
		var outcome: String = "WON" if _combat.phase == CombatEngine.Phase.WON else ("LOST" if _combat.phase == CombatEngine.Phase.LOST else "UNFINISHED")
		print("  -> %s on turn %d, Job Security %d/%d" % [outcome, _combat.turn_number, _combat.heroes[HERO].hp, _combat.heroes[HERO].max_hp])


## Plays one hero turn. Returns false when the run has to stop because end_turn failed.
func _play_turn() -> bool:
	var turn := _combat.turn_number
	for i: int in MAX_ACTIONS_PER_TURN:
		var action: BotAction = _greedy_action() if bot == "greedy" else _random_action()
		var result := _execute(action)
		if _combat.is_over() or _combat.turn_number != turn:
			return true
		if action.kind == &"end":
			if result == CombatEngine.OK:
				_violate("bad_phase", "end_turn returned OK but no new turn started (phase %s)" % CombatEngine.Phase.keys()[_combat.phase])
			return false
		if result != CombatEngine.OK:
			# Already recorded; end the turn so the bot does not retry the same failing command.
			return _execute(BotAction.new(&"end")) == CombatEngine.OK
	_violate("action_cap", "more than %d commands in one turn (%s)" % [MAX_ACTIONS_PER_TURN, _state_line()])
	return _execute(BotAction.new(&"end")) == CombatEngine.OK


## Sends one command, records a violation if a command the bot chose as legal failed,
## then checks every invariant.
func _execute(action: BotAction) -> StringName:
	_command_turn = _combat.turn_number
	var result: StringName = CombatEngine.OK
	match action.kind:
		&"card":
			_last_command = "play_card %s target %d" % [action.card, action.target]
			result = _combat.play_card(HERO, action.card.uid, action.target)
		&"sorry":
			_last_command = "say_sorry target %d" % action.target
			result = _combat.say_sorry(HERO, action.target)
		_:
			_last_command = "end_turn"
			result = _combat.end_turn(HERO)
	if verbose:
		var shown: String = "OK" if result == CombatEngine.OK else String(result)
		print("    T%d %s -> %s | %s" % [_command_turn, _last_command, shown, _state_line()])
	if result != CombatEngine.OK:
		_violate("command_failed", "%s returned '%s'" % [_last_command, result])
	_check_invariants()
	return result


# ================================================================ invariants

func _check_invariants() -> void:
	for event: CombatEvent in _combat.take_events():
		if event.type == &"trigger_depth_exceeded":
			_violate("trigger_depth_exceeded", "trigger depth exceeded on event '%s'" % event.data.get("event", ""))
	for hero: HeroState in _combat.heroes:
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
		var expected := _deck_size + hero.cards_created
		if hero.card_count() != expected:
			_violate("card_count", "hero has %d cards, expected %d (deck %d + created %d): draw %d, hand %d, discard %d, exhaust %d, powers %d" % [
				hero.card_count(), expected, _deck_size, hero.cards_created, hero.draw_pile.size(), hero.hand.size(),
				hero.discard_pile.size(), hero.exhaust_pile.size(), hero.powers_played.size()])
	for enemy: EnemyState in _combat.enemies:
		if enemy.hp < 0 or enemy.hp > enemy.max_hp:
			_violate("enemy_hp", "enemy %d (%s) Trouble %d is outside 0 to %d" % [enemy.index, enemy.def.id, enemy.hp, enemy.max_hp])


## Records a broken invariant for the current run. A kind already seen in this run only bumps its count.
func _violate(kind: String, detail: String) -> void:
	if _run_seen.has(kind):
		_violations[_run_seen[kind]]["count"] += 1
		return
	_run_seen[kind] = _violations.size()
	_violations.append({
		"kind": kind, "run": _run_label, "turn": _command_turn,
		"command": _last_command, "detail": detail, "count": 1,
	})
	if verbose:
		print("    VIOLATION [%s] %s" % [kind, detail])


# ================================================================ bots

## Greedy heuristic: Say Sorry at the biggest threat when the meter is full; otherwise Powers,
## free setup cards, Cool Head while Pressure is still coming, other setup cards, attacks on the
## enemy with the least Trouble, and Mishaps last. Ends the turn when nothing useful is left.
func _greedy_action() -> BotAction:
	if _combat.heroes[HERO].sorry >= sorry_max:
		var sorry_target := _biggest_threat()
		if sorry_target >= 0:
			return BotAction.new(&"sorry", null, sorry_target)
	var playable := _combat.playable_cards(HERO)
	var pick: CardInstance = _first_card(playable, &"power", -1)
	if pick == null:
		pick = _first_card(playable, &"utility", 0)
	if pick == null and _incoming_pressure() > 0:
		pick = _first_card(playable, &"defend", -1)
	if pick == null:
		pick = _first_card(playable, &"utility", -1)
	if pick == null:
		pick = _first_card(playable, &"offense", -1)
	if pick == null:
		pick = _first_card(playable, &"mishap", -1)
	if pick == null:
		return BotAction.new(&"end")
	var target: int = _weakest_enemy() if pick.def.needs_target else -1
	return BotAction.new(&"card", pick, target)


## Random bot: any playable card at a random living enemy, or Say Sorry when it can.
## Ends the turn only when nothing is playable. Uses its own seeded RNG, never the global one.
func _random_action() -> BotAction:
	var options: Array[BotAction] = []
	var living := _combat.living_enemies()
	if _combat.heroes[HERO].sorry >= sorry_max:
		var sorry_targets: Array[int] = []
		for enemy: EnemyState in living:
			if enemy.demand != null and not enemy.demand.cancelled:
				sorry_targets.append(enemy.index)
		if not sorry_targets.is_empty():
			options.append(BotAction.new(&"sorry", null, sorry_targets[_bot_rng.randi_range(0, sorry_targets.size() - 1)]))
	for card: CardInstance in _combat.playable_cards(HERO):
		var target: int = -1
		if card.def.needs_target and not living.is_empty():
			target = living[_bot_rng.randi_range(0, living.size() - 1)].index
		options.append(BotAction.new(&"card", card, target))
	if options.is_empty():
		return BotAction.new(&"end")
	return options[_bot_rng.randi_range(0, options.size() - 1)]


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
func _weakest_enemy() -> int:
	var best: int = -1
	var best_hp: int = 0
	for enemy: EnemyState in _combat.living_enemies():
		if best < 0 or enemy.hp < best_hp:
			best = enemy.index
			best_hp = enemy.hp
	return best


## Living enemy with a live Demand showing the most total Pressure, or -1 if none can be cancelled.
func _biggest_threat() -> int:
	var best: int = -1
	var best_pressure: int = -1
	for enemy: EnemyState in _combat.living_enemies():
		if enemy.demand == null or enemy.demand.cancelled:
			continue
		var pressure := _demand_pressure(_combat.demand_preview(enemy.index))
		if pressure > best_pressure:
			best = enemy.index
			best_pressure = pressure
	return best


## Pressure still coming at the hero this enemy turn, after their current Cool Head.
func _incoming_pressure() -> int:
	var total: int = 0
	for enemy: EnemyState in _combat.living_enemies():
		var preview := _combat.demand_preview(enemy.index)
		if preview.is_empty() or bool(preview.get("cancelled", false)) or int(preview.get("target_hero", -1)) != HERO:
			continue
		total += _demand_pressure(preview)
	return total - _combat.heroes[HERO].cool_head


func _demand_pressure(preview: Dictionary) -> int:
	if preview.is_empty():
		return 0
	return maxi(0, int(preview.get("per_hit", -1))) * int(preview.get("hits", 0))


# ================================================================ output

func _state_line() -> String:
	var hero := _combat.heroes[HERO]
	var parts := PackedStringArray()
	for enemy: EnemyState in _combat.enemies:
		parts.append("%s %d/%d ch%d" % [enemy.def.id, enemy.hp, enemy.max_hp, enemy.cool_head])
	return "JS %d/%d E%d sorry %d ch%d hand %d | %s" % [
		hero.hp, hero.max_hp, hero.energy, hero.sorry, hero.cool_head, hero.hand.size(), ", ".join(parts)]


func _print_summary(hero_ids: Array[StringName], encounter_ids: Array[StringName], pairs: Dictionary[String, Tally],
		by_hero: Dictionary[StringName, Tally], by_encounter: Dictionary[StringName, Tally]) -> void:
	print("")
	print("hero".rpad(10) + "encounter".rpad(11) + "tier".rpad(7) + "runs".lpad(5) + "win%".lpad(8)
		+ "avg turns".lpad(11) + "avg JS left (wins)".lpad(20))
	for hero_id: StringName in hero_ids:
		var max_hp: int = db.heroes[hero_id].job_security
		for encounter_id: StringName in encounter_ids:
			var tally: Tally = pairs[_pair_key(hero_id, encounter_id)]
			print(String(hero_id).rpad(10) + String(encounter_id).rpad(11) + String(db.encounters[encounter_id].tier).rpad(7)
				+ str(tally.runs).lpad(5) + _win_pct(tally).lpad(8) + _avg_turns(tally).lpad(11)
				+ _avg_job_security(tally, max_hp).lpad(20))
	print("")
	print("hero".rpad(10) + "runs".lpad(6) + "win%".lpad(8) + "avg turns".lpad(11))
	for hero_id: StringName in hero_ids:
		var tally: Tally = by_hero[hero_id]
		print(String(hero_id).rpad(10) + str(tally.runs).lpad(6) + _win_pct(tally).lpad(8) + _avg_turns(tally).lpad(11))
	print("")
	print("encounter".rpad(11) + "tier".rpad(7) + "runs".lpad(6) + "win%".lpad(8) + "avg turns".lpad(11))
	for encounter_id: StringName in encounter_ids:
		var tally: Tally = by_encounter[encounter_id]
		print(String(encounter_id).rpad(11) + String(db.encounters[encounter_id].tier).rpad(7) + str(tally.runs).lpad(6)
			+ _win_pct(tally).lpad(8) + _avg_turns(tally).lpad(11))


func _print_violations() -> void:
	print("")
	if _violations.is_empty():
		print("No invariant violations")
		return
	print("%d invariant violation(s):" % _violations.size())
	for violation: Dictionary in _violations:
		var repeats: int = int(violation["count"])
		var repeat_note: String = " (x%d in this run)" % repeats if repeats > 1 else ""
		print("  [%s] %s turn=%d after '%s': %s%s" % [
			violation["kind"], violation["run"], int(violation["turn"]), violation["command"], violation["detail"], repeat_note])


func _win_pct(tally: Tally) -> String:
	if tally.runs == 0:
		return "-"
	return "%.1f" % (100.0 * tally.wins / tally.runs)


func _avg_turns(tally: Tally) -> String:
	if tally.runs == 0:
		return "-"
	return "%.1f" % (float(tally.turns) / tally.runs)


func _avg_job_security(tally: Tally, max_hp: int) -> String:
	if tally.wins == 0:
		return "-"
	return "%.1f/%d" % [float(tally.job_security_on_wins) / tally.wins, max_hp]


func _pair_key(hero_id: StringName, encounter_id: StringName) -> String:
	return "%s|%s" % [hero_id, encounter_id]


func _names(keys: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for key: Variant in keys:
		out.append(str(key))
	return out

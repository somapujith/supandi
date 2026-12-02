extends GutTest
## The same seed and the same commands give the same event log (spec 16.4 and 17).

const Fixture := preload("res://tests/helpers/combat_fixture.gd")

## Heroes and the Act 1 encounter they play in each scripted Job.
const MATCHUPS: Array[Dictionary] = [
	{"heroes": ["helper"], "encounter": "goat"},
	{"heroes": ["hunter"], "encounter": "customer"},
	{"heroes": ["minister"], "encounter": "clerk"},
	{"heroes": ["crow"], "encounter": "pigeons"},
	{"heroes": ["helper"], "encounter": "taps"},
	{"heroes": ["helper", "hunter", "minister", "crow"], "encounter": "pigeons"},
]
## The script stops once this many turns have passed.
const TURNS := 3
## Safety cap, so a script that never ends its turn still stops.
const MAX_COMMANDS := 300
## Streams a Job never draws from.
const UNUSED_STREAMS: Array[StringName] = [&"map", &"card_rewards", &"loot", &"events"]
## Enemies get this many times their rolled Trouble, so a whole team cannot sort every enemy before
## the first enemy turn, whatever the card and enemy tuning (the script must reach enemy turns).
const TROUBLE_FACTOR := 5


# ---------------------------------------------------------------- tests

func test_same_seed_and_commands_give_identical_event_logs() -> void:
	for matchup: Dictionary in MATCHUPS:
		var label := _label(matchup)
		var first := _scripted_log(matchup, RngService.new(2024))
		var second := _scripted_log(matchup, RngService.new(2024))
		_assert_logs_match(first, second, label)
		assert_gt(_count(first, "card_played"), 0, "%s: the script played cards" % label)
		assert_gt(_count(first, "enemy_turn_started"), 0, "%s: enemy turns ran" % label)


func test_different_seed_gives_a_different_event_log() -> void:
	for matchup: Dictionary in MATCHUPS:
		var first := _scripted_log(matchup, RngService.new(2024))
		var second := _scripted_log(matchup, RngService.new(2025))
		assert_ne(_first_mismatch(first, second), -1, "%s: seeds 2024 and 2025 give different logs" % _label(matchup))


func test_draws_from_unused_streams_do_not_change_the_log() -> void:
	for matchup: Dictionary in MATCHUPS:
		var quiet := _scripted_log(matchup, RngService.new(77))
		var noisy := _scripted_log(matchup, RngService.new(77), true)
		_assert_logs_match(quiet, noisy, "%s with map/loot/event draws between commands" % _label(matchup))


func test_restored_rng_state_replays_the_same_job() -> void:
	var matchup: Dictionary = {"heroes": ["minister", "crow"], "encounter": "clerk"}
	var rng := RngService.new(99)
	# Earlier parts of a run have already drawn from some streams.
	rng.range_int(&"map", 0, 100)
	rng.range_int(&"encounters", 0, 100)
	rng.pick_index(&"shuffle", 10)
	var saved := rng.get_state()
	var first := _scripted_log(matchup, rng)
	var reloaded := RngService.new(0)
	reloaded.set_state(saved)
	var second := _scripted_log(matchup, reloaded)
	_assert_logs_match(first, second, "Job replayed from saved RNG state")


# ---------------------------------------------------------------- script

## Plays a scripted Job and returns its log: one line per event (type + data) and one per command.
## The first hero still acting plays their first playable card at the first living enemy, or ends
## their turn when nothing is playable. Stops once TURNS turns have passed or the Job ends.
## With noise, it draws from streams the Job never uses between commands.
func _scripted_log(matchup: Dictionary, rng: RngService, noise: bool = false) -> Array[String]:
	var combat := _start_job(matchup, rng)
	var lines: Array[String] = []
	_record(lines, combat.take_events())
	var commands: int = 0
	while not combat.is_over() and combat.turn_number <= TURNS and commands < MAX_COMMANDS:
		var hero := _first_acting_hero(combat)
		if hero == null:
			break
		var playable := combat.playable_cards(hero.index)
		if playable.is_empty():
			var ended := combat.end_turn(hero.index)
			lines.append("cmd end_turn hero=%d -> '%s'" % [hero.index, ended])
		else:
			var card := playable[0]
			var target := _first_living_enemy(combat)
			var played := combat.play_card(hero.index, card.uid, target)
			lines.append("cmd play_card hero=%d uid=%d card=%s target=%d -> '%s'" % [hero.index, card.uid, card.def.id, target, played])
		_record(lines, combat.take_events())
		commands += 1
		if noise:
			for stream_name: StringName in UNUSED_STREAMS:
				rng.range_int(stream_name, 0, 1000)
	lines.append("end turn=%d phase=%d commands=%d" % [combat.turn_number, combat.phase, commands])
	return lines


## A started Job on the given RNG service, with starter decks and sturdier enemies (TROUBLE_FACTOR).
func _start_job(matchup: Dictionary, rng: RngService) -> CombatEngine:
	var combat := CombatEngine.new(Fixture.db(), rng)
	var loadouts: Array[HeroLoadout] = []
	for hero_id: Variant in matchup["heroes"]:
		loadouts.append(HeroLoadout.starter(Fixture.db(), StringName(str(hero_id))))
	var encounter: EncounterDef = Fixture.db().encounters[StringName(str(matchup["encounter"]))]
	combat.start(loadouts, encounter.enemies)
	for enemy: EnemyState in combat.enemies:
		enemy.max_hp *= TROUBLE_FACTOR
		enemy.hp = enemy.max_hp
	return combat


func _first_acting_hero(combat: CombatEngine) -> HeroState:
	for hero: HeroState in combat.living_heroes():
		if not hero.ended_turn:
			return hero
	return null


func _first_living_enemy(combat: CombatEngine) -> int:
	var living := combat.living_enemies()
	return living[0].index if not living.is_empty() else -1


func _record(lines: Array[String], events: Array[CombatEvent]) -> void:
	for event: CombatEvent in events:
		lines.append("%s %s" % [event.type, var_to_str(event.data)])


# ---------------------------------------------------------------- log helpers

func _label(matchup: Dictionary) -> String:
	return "%s vs %s" % [", ".join(PackedStringArray(matchup["heroes"])), matchup["encounter"]]


func _count(lines: Array[String], event_type: String) -> int:
	var count: int = 0
	for line: String in lines:
		if line.begins_with(event_type + " "):
			count += 1
	return count


## Index of the first line that differs, or -1 when both logs are identical.
func _first_mismatch(first: Array[String], second: Array[String]) -> int:
	var shared: int = mini(first.size(), second.size())
	for i: int in shared:
		if first[i] != second[i]:
			return i
	return -1 if first.size() == second.size() else shared


func _line_at(lines: Array[String], index: int) -> String:
	return lines[index] if index < lines.size() else "<end of log>"


func _assert_logs_match(first: Array[String], second: Array[String], label: String) -> void:
	var index := _first_mismatch(first, second)
	var detail := ""
	if index >= 0:
		detail = "\n  first run:  %s\n  second run: %s" % [_line_at(first, index), _line_at(second, index)]
	assert_eq(index, -1, "%s: logs of %d events match%s" % [label, first.size(), detail])

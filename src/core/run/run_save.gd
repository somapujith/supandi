class_name RunSave
extends RefCounted
## Saving and loading a run as JSON (spec 16.5). The UI saves after every successful run command
## and after finish_combat(), deletes the save when the run is won or lost, and offers
## "Continue" on the main menu when has_save() is true.
##
## Format (version 1): every RunEngine field as plain JSON values. The seed and every RNG state
## are strings, because JSON numbers are doubles and lose precision above 2^53.
## A fight in progress is not saved. A save made mid-fight holds the RNG state from when the fight
## began (in "rng" and "combat_rng_state"), and loading it restarts that fight from its start, so
## the same commands play it out the same way.
## Loading checks everything (types, ranges, content ids, the phase's room) and returns null on
## anything it cannot use, so a bad or old save never crashes the game. last_error says why.

const DEFAULT_PATH := "user://sorry_boss_run.json"
## The format version written by to_dict. from_dict rejects every other version.
const VERSION := 1
## Every key a save must have.
const KEYS: Array[String] = [
	"version", "seed", "act", "rng", "map", "current_node", "heroes", "pay", "perks", "phase",
	"current_encounter", "last_normal_encounter", "combat_heroes", "combat_rng_state", "rewards",
	"shop", "current_event", "seen_events", "removal_uses", "tea_break_done", "visited_nodes",
]
## The largest whole number a JSON double holds exactly (2^53).
const MAX_EXACT_NUMBER := 9007199254740992.0
const INT64_MAX_DIGITS := "9223372036854775807"
const INT64_MIN_DIGITS := "9223372036854775808"

## Why the last from_dict or load_run returned null, for logs and the UI; "" after a good load.
static var last_error: String = ""


## Every piece of run state as plain JSON-safe values. RNG stream states are strings.
static func to_dict(run: RunEngine) -> Dictionary:
	# Mid-fight the fight restarts on load, so the RNG to restore is the one from its start.
	var fight_saved := run.phase == RunEngine.Phase.COMBAT and not run.combat_rng_state.is_empty()
	var heroes: Array[Dictionary] = []
	for hero: RunHero in run.heroes:
		heroes.append(hero.to_dict())
	var rewards: Variant = null
	if run.rewards != null:
		rewards = run.rewards.to_dict()
	var shop: Variant = null
	if run.shop != null:
		shop = run.shop.to_dict()
	return {
		"version": VERSION,
		"seed": str(run.seed_value),
		"act": run.act,
		"rng": _rng_to_json(run.combat_rng_state if fight_saved else run.rng.get_state()),
		"map": run.act_map.to_dict(),
		"current_node": run.current_node,
		"heroes": heroes,
		"pay": run.pay,
		"perks": _strings(run.perks),
		"phase": str(RunEngine.Phase.find_key(run.phase)),
		"current_encounter": String(run.current_encounter),
		"last_normal_encounter": String(run.last_normal_encounter),
		"combat_heroes": run.combat_heroes.duplicate(),
		"combat_rng_state": {} if run.combat_rng_state.is_empty() else _rng_to_json(run.combat_rng_state),
		"rewards": rewards,
		"shop": shop,
		"current_event": String(run.current_event),
		"seen_events": _strings(run.seen_events),
		"removal_uses": run.removal_uses,
		"tea_break_done": run.tea_break_done.duplicate(),
		"visited_nodes": run.visited_nodes.duplicate(),
	}


## Rebuilds a run. Returns null when the data is invalid. A save made mid-fight restarts that
## fight from its start with the RNG state saved when the fight began.
## The loaded run has no pending RunEvents. After a mid-fight load, run.combat holds the restarted
## fight's opening CombatEvents, as when the fight first began.
static func from_dict(db: ContentDb, data: Dictionary) -> RunEngine:
	last_error = _problem(db, data)
	if last_error != "":
		return null

	var raw_heroes: Array = data["heroes"]
	var hero_ids: Array[StringName] = []
	var heroes: Array[RunHero] = []
	for raw_hero: Variant in raw_heroes:
		var hero := RunHero.from_dict(raw_hero)
		hero_ids.append(hero.hero_id)
		heroes.append(hero)
	# The saved map is passed in, so the constructor neither generates a map nor draws from the RNG.
	var run := RunEngine.new(db, _text_to_int(data["seed"]), hero_ids, ActMap.from_dict(data["map"]))
	run.heroes = heroes
	run.act = int(data["act"])
	run.current_node = int(data["current_node"])
	run.pay = int(data["pay"])
	run.perks = _names(data["perks"])
	run.phase = RunEngine.Phase[str(data["phase"])]
	run.current_encounter = StringName(str(data["current_encounter"]))
	run.last_normal_encounter = StringName(str(data["last_normal_encounter"]))
	run.combat_heroes = _ints(data["combat_heroes"])
	run.rewards = null
	if data["rewards"] != null:
		run.rewards = RunRewards.from_dict(data["rewards"])
	run.shop = null
	if data["shop"] != null:
		run.shop = ShopStock.from_dict(data["shop"])
	run.current_event = StringName(str(data["current_event"]))
	run.seen_events = _names(data["seen_events"])
	run.removal_uses = int(data["removal_uses"])
	run.tea_break_done = _ints(data["tea_break_done"])
	run.visited_nodes = _ints(data["visited_nodes"])
	run.rng.set_state(_rng_from_json(data["rng"]))
	var combat_state: Dictionary = data["combat_rng_state"]
	run.combat_rng_state = {} if combat_state.is_empty() else _rng_from_json(combat_state)
	if run.phase == RunEngine.Phase.COMBAT:
		var restarted := run.restart_combat()
		if restarted != RunEngine.OK:
			last_error = "the saved fight cannot restart (%s)" % restarted
			return null
	run.take_events()
	return run


static func save_run(run: RunEngine, path: String = DEFAULT_PATH) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(run), "\t"))
	var error := file.get_error()
	file.close()
	return error


## The saved run, or null when there is no save or it cannot be read.
static func load_run(db: ContentDb, path: String = DEFAULT_PATH) -> RunEngine:
	if not FileAccess.file_exists(path):
		last_error = "there is no save at %s" % path
		return null
	# JSON.parse (unlike JSON.parse_string) reports bad JSON without printing an engine error.
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		last_error = "%s is not valid JSON (line %d: %s)" % [path, json.get_error_line(), json.get_error_message()]
		return null
	var parsed: Variant = json.data
	if not parsed is Dictionary:
		last_error = "%s does not hold a JSON object" % path
		return null
	return from_dict(db, parsed)


static func has_save(path: String = DEFAULT_PATH) -> bool:
	return FileAccess.file_exists(path)


static func delete_save(path: String = DEFAULT_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path) if path.begins_with("user://") or path.begins_with("res://") else path)


# ================================================================ checks
# Each returns "" when the value is usable, else what is wrong with it.

static func _problem(db: ContentDb, data: Dictionary) -> String:
	if not _is_int(data.get("version")) or int(data["version"]) != VERSION:
		return "unsupported save version %s (this game reads version %d)" % [str(data.get("version")), VERSION]
	for key: String in KEYS:
		if not data.has(key):
			return "missing '%s'" % key
	if not _is_int_text(data["seed"]):
		return "the seed must be a whole number in a string"
	var problem := _rng_problem(data["rng"], "rng")
	if problem != "":
		return problem

	problem = _map_problem(data["map"])
	if problem != "":
		return problem
	var act_map := ActMap.from_dict(data["map"])
	if not _is_int(data["act"]) or int(data["act"]) != act_map.act:
		return "act %s does not match the map's act %d" % [str(data["act"]), act_map.act]
	if not _is_int(data["current_node"]) or (int(data["current_node"]) != -1 and not act_map.nodes.has(int(data["current_node"]))):
		return "current_node %s is not on the map" % str(data["current_node"])

	if not data["heroes"] is Array or (data["heroes"] as Array).is_empty():
		return "heroes must be a non-empty list"
	var raw_heroes: Array = data["heroes"]
	var hero_count := raw_heroes.size()
	var living: Array[int] = []
	for i: int in hero_count:
		problem = _hero_problem(db, raw_heroes[i])
		if problem != "":
			return problem
		if int((raw_heroes[i] as Dictionary)["job_security"]) > 0:
			living.append(i)

	if not _int_at_least(data["pay"], 0):
		return "pay must be a whole number of 0 or more"
	if not _ids_in(data["perks"], db.perks) or _has_repeats(data["perks"]):
		return "perks must be a list of different known Perk ids"
	if not data["phase"] is String or not RunEngine.Phase.has(str(data["phase"])):
		return "unknown phase %s" % str(data["phase"])
	var phase: RunEngine.Phase = RunEngine.Phase[str(data["phase"])]
	if not _is_id_or_empty(data["current_encounter"], db.encounters):
		return "unknown current_encounter %s" % str(data["current_encounter"])
	if not _is_id_or_empty(data["last_normal_encounter"], db.encounters):
		return "unknown last_normal_encounter %s" % str(data["last_normal_encounter"])
	if not _indices(data["combat_heroes"], hero_count):
		return "combat_heroes must be a list of hero indices"
	if not data["combat_rng_state"] is Dictionary:
		return "combat_rng_state must be an object"
	if not (data["combat_rng_state"] as Dictionary).is_empty():
		problem = _rng_problem(data["combat_rng_state"], "combat_rng_state")
		if problem != "":
			return problem
	if data["rewards"] != null:
		problem = _rewards_problem(db, data["rewards"], hero_count)
		if problem != "":
			return problem
	if data["shop"] != null:
		problem = _shop_problem(db, data["shop"], hero_count)
		if problem != "":
			return problem
	if not _is_id_or_empty(data["current_event"], db.events):
		return "unknown current_event %s" % str(data["current_event"])
	if not _ids_in(data["seen_events"], db.events):
		return "seen_events must be a list of known event ids"
	if not _int_at_least(data["removal_uses"], 0):
		return "removal_uses must be a whole number of 0 or more"
	if not _indices(data["tea_break_done"], hero_count) or _has_repeats(data["tea_break_done"]):
		return "tea_break_done must be a list of different hero indices"
	if not data["visited_nodes"] is Array:
		return "visited_nodes must be a list"
	for visited: Variant in data["visited_nodes"]:
		if not _is_int(visited) or act_map.node(int(visited)) == null:
			return "visited_nodes must hold node ids of the map"

	match phase:
		RunEngine.Phase.COMBAT:
			if str(data["current_encounter"]) == "" or (data["combat_rng_state"] as Dictionary).is_empty():
				return "a save made in a fight needs current_encounter and combat_rng_state"
			if living.is_empty():
				return "a save made in a fight needs a hero who is not out"
		RunEngine.Phase.REWARDS:
			if data["rewards"] == null:
				return "a save made in the rewards needs rewards"
		RunEngine.Phase.SUPPLY_ROOM:
			if data["shop"] == null:
				return "a save made in a Supply Room needs shop"
		RunEngine.Phase.GOSSIP:
			if str(data["current_event"]) == "":
				return "a save made in Office Gossip needs current_event"
		RunEngine.Phase.TEA_BREAK:
			var waiting := living.filter(func(i: int) -> bool: return not _ints(data["tea_break_done"]).has(i))
			if waiting.is_empty():
				return "a save made in a Tea Break needs a hero who has not chosen yet"
	return ""


static func _rng_problem(raw: Variant, where: String) -> String:
	if not raw is Dictionary:
		return "%s must be an object" % where
	var state: Dictionary = raw
	if not _is_int_text(state.get("master_seed")):
		return "%s.master_seed must be a whole number in a string" % where
	if not state.get("streams") is Dictionary:
		return "%s.streams must be an object" % where
	var streams: Dictionary = state["streams"]
	for stream_name: StringName in RngService.STREAMS:
		if not _is_int_text(streams.get(String(stream_name))):
			return "%s stream '%s' must be a whole number in a string" % [where, stream_name]
	return ""


static func _map_problem(raw: Variant) -> String:
	if not raw is Dictionary:
		return "map must be an object"
	var map_data: Dictionary = raw
	if not _int_at_least(map_data.get("act"), 1):
		return "map.act must be 1 or more"
	if not _is_int(map_data.get("boss_node_id")):
		return "map.boss_node_id must be a whole number"
	if not map_data.get("nodes") is Array or (map_data["nodes"] as Array).is_empty():
		return "map.nodes must be a non-empty list"
	var next_ids: Dictionary[int, Array] = {}
	for raw_node: Variant in map_data["nodes"]:
		if not raw_node is Dictionary:
			return "map node is not an object"
		var node_data: Dictionary = raw_node
		if not _int_at_least(node_data.get("id"), 0) or next_ids.has(int(node_data["id"])):
			return "map node ids must be different whole numbers of 0 or more"
		if not _int_at_least(node_data.get("floor"), 1) or not _int_at_least(node_data.get("column"), 0):
			return "map node %d needs a floor of 1 or more and a column of 0 or more" % int(node_data["id"])
		if not node_data.get("type") is String or not MapNode.TYPES.has(StringName(str(node_data["type"]))):
			return "map node %d has an unknown type %s" % [int(node_data["id"]), str(node_data.get("type"))]
		if not node_data.get("next") is Array:
			return "map node %d needs a next list" % int(node_data["id"])
		next_ids[int(node_data["id"])] = node_data["next"]
	for node_id: int in next_ids:
		for next_id: Variant in next_ids[node_id]:
			if not _is_int(next_id) or not next_ids.has(int(next_id)):
				return "map node %d leads to a node that is not on the map" % node_id
	var boss_id := int(map_data["boss_node_id"])
	if boss_id != -1 and not next_ids.has(boss_id):
		return "map.boss_node_id %d is not on the map" % boss_id
	return ""


static func _hero_problem(db: ContentDb, raw: Variant) -> String:
	if not raw is Dictionary:
		return "hero is not an object"
	var hero: Dictionary = raw
	if not _is_id(hero.get("hero_id"), db.heroes):
		return "unknown hero %s" % str(hero.get("hero_id"))
	if not _int_at_least(hero.get("max_job_security"), 1):
		return "hero max_job_security must be 1 or more"
	var job_security: Variant = hero.get("job_security")
	if not _int_at_least(job_security, 0) or int(job_security) > int(hero["max_job_security"]):
		return "hero job_security must be between 0 and max_job_security"
	if not hero.get("deck") is Array:
		return "hero deck must be a list"
	for entry: Variant in hero["deck"]:
		if not _is_card(db, entry):
			return "hero deck has an unknown card %s" % str(entry)
	if not _ids_in(hero.get("snacks"), db.snacks):
		return "hero snacks must be a list of known Snack ids"
	if (hero["snacks"] as Array).size() > int(db.run_config.get("snack_slots", 0)):
		return "hero has more Snacks than slots"
	return ""


static func _rewards_problem(db: ContentDb, raw: Variant, hero_count: int) -> String:
	if not raw is Dictionary:
		return "rewards must be an object or null"
	var rewards: Dictionary = raw
	if not rewards.get("tier") is String or str(rewards["tier"]) == "":
		return "rewards.tier must be a tier name"
	if not _int_at_least(rewards.get("pay"), 0):
		return "rewards.pay must be a whole number of 0 or more"
	for key: String in ["pay_claimed", "perk_claimed"]:
		if not rewards.get(key) is bool:
			return "rewards.%s must be true or false" % key
	if not _is_id_or_empty(rewards.get("perk"), db.perks):
		return "rewards.perk is an unknown Perk"
	for key: String in ["card_offers", "card_done", "snacks", "snack_claimed"]:
		if not rewards.get(key) is Array or (rewards[key] as Array).size() != hero_count:
			return "rewards.%s must be a list with one entry per hero" % key
	for offers: Variant in rewards["card_offers"]:
		if not offers is Array:
			return "rewards.card_offers must hold lists of cards"
		for card_id: Variant in offers:
			if not _is_card(db, card_id):
				return "rewards.card_offers has an unknown card %s" % str(card_id)
	for key: String in ["card_done", "snack_claimed"]:
		for done: Variant in rewards[key]:
			if not done is bool:
				return "rewards.%s must hold true or false" % key
	for snack_id: Variant in rewards["snacks"]:
		if not _is_id_or_empty(snack_id, db.snacks):
			return "rewards.snacks has an unknown Snack %s" % str(snack_id)
	return ""


static func _shop_problem(db: ContentDb, raw: Variant, hero_count: int) -> String:
	if not raw is Dictionary:
		return "shop must be an object or null"
	var shop: Dictionary = raw
	if not _int_at_least(shop.get("removal_price"), 0):
		return "shop.removal_price must be a whole number of 0 or more"
	if not shop.get("removal_used") is bool:
		return "shop.removal_used must be true or false"
	for key: String in ["cards", "perks", "snacks"]:
		if not shop.get(key) is Array:
			return "shop.%s must be a list" % key
		for raw_item: Variant in shop[key]:
			if not raw_item is Dictionary:
				return "shop.%s must hold objects" % key
			var item: Dictionary = raw_item
			var known: bool = false
			match key:
				"cards":
					known = _is_card(db, item.get("id"))
				"perks":
					known = _is_id(item.get("id"), db.perks)
				"snacks":
					known = _is_id(item.get("id"), db.snacks)
			if not known:
				return "shop.%s has an unknown id %s" % [key, str(item.get("id"))]
			if not _int_at_least(item.get("price"), 0) or not item.get("sold") is bool:
				return "shop.%s items need a price of 0 or more and sold true or false" % key
			if not _is_int(item.get("hero")) or int(item["hero"]) < -1 or int(item["hero"]) >= hero_count:
				return "shop.%s item hero must be -1 or a hero index" % key
	return ""


# ================================================================ value checks

## A whole number: an int, or a float holding one exactly (JSON numbers are floats).
static func _is_int(value: Variant) -> bool:
	if value is int:
		return true
	if value is float:
		var number: float = value
		return is_finite(number) and number == floorf(number) and absf(number) <= MAX_EXACT_NUMBER
	return false


static func _int_at_least(value: Variant, low: int) -> bool:
	return _is_int(value) and int(value) >= low


## A string holding a whole number that fits in 64 bits.
static func _is_int_text(value: Variant) -> bool:
	if not value is String:
		return false
	var text: String = value
	if not text.is_valid_int():
		return false
	var digits := text.trim_prefix("-").trim_prefix("+")
	if digits.length() != INT64_MAX_DIGITS.length():
		return digits.length() < INT64_MAX_DIGITS.length()
	return digits <= (INT64_MIN_DIGITS if text.begins_with("-") else INT64_MAX_DIGITS)


static func _is_id(value: Variant, table: Dictionary) -> bool:
	return value is String and table.has(StringName(str(value)))


static func _is_id_or_empty(value: Variant, table: Dictionary) -> bool:
	return value is String and (str(value) == "" or table.has(StringName(str(value))))


## A card id the content knows, upgraded ("+") or not.
static func _is_card(db: ContentDb, value: Variant) -> bool:
	return value is String and db.card_def(StringName(str(value))) != null


static func _ids_in(value: Variant, table: Dictionary) -> bool:
	if not value is Array:
		return false
	for item: Variant in value:
		if not _is_id(item, table):
			return false
	return true


## A list of hero indices (0 to hero_count - 1).
static func _indices(value: Variant, hero_count: int) -> bool:
	if not value is Array:
		return false
	for item: Variant in value:
		if not _is_int(item) or int(item) < 0 or int(item) >= hero_count:
			return false
	return true


static func _has_repeats(value: Variant) -> bool:
	var seen: Dictionary = {}
	for item: Variant in value:
		var key := str(int(item)) if _is_int(item) else str(item)
		if seen.has(key):
			return true
		seen[key] = true
	return false


# ================================================================ conversions

## An RngService state with every number as a string.
static func _rng_to_json(state: Dictionary) -> Dictionary:
	var streams: Dictionary = {}
	var raw_streams: Variant = state.get("streams", {})
	if raw_streams is Dictionary:
		for key: Variant in raw_streams:
			streams[str(key)] = str(raw_streams[key])
	return {"master_seed": str(state.get("master_seed", 0)), "streams": streams}


## The RngService state saved by _rng_to_json, with the numbers back as ints. Checked already.
static func _rng_from_json(data: Dictionary) -> Dictionary:
	var streams: Dictionary = {}
	var raw_streams: Dictionary = data["streams"]
	for stream_name: StringName in RngService.STREAMS:
		streams[String(stream_name)] = _text_to_int(raw_streams[String(stream_name)])
	return {"master_seed": _text_to_int(data["master_seed"]), "streams": streams}


static func _text_to_int(value: Variant) -> int:
	return str(value).to_int()


static func _strings(names: Array[StringName]) -> Array[String]:
	var out: Array[String] = []
	for item: StringName in names:
		out.append(String(item))
	return out


static func _names(raw: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	for item: Variant in raw:
		out.append(StringName(str(item)))
	return out


static func _ints(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	for item: Variant in raw:
		out.append(int(item))
	return out

class_name ContentDb
extends RefCounted
## Loads and validates every content file under one or more data roots (spec 16.1, 16.3).
## Tests add res://tests/fixtures/data as a second root for test-only content.

const DEFAULT_ROOT := "res://data"
const CARD_TYPES: Array[StringName] = [&"attack", &"skill", &"power", &"mishap"]
const RARITIES: Array[StringName] = [&"starter", &"common", &"uncommon", &"rare", &"special"]
const KEYWORDS: Array[StringName] = [&"exhaust", &"retain", &"ethereal"]
const REQUIRED_CONFIG: Array[String] = [
	"hand_size", "max_hand_size", "energy_per_turn", "sorry_meter_max", "literal_multiplier",
	"literal_doubled_ops", "take_it_literally_status", "take_it_literally_mishaps", "mishap_card",
	"max_trigger_depth", "turn_cap",
]

var cards: Dictionary[StringName, CardDef] = {}
var heroes: Dictionary[StringName, HeroDef] = {}
var statuses: Dictionary[StringName, StatusDef] = {}
var enemies: Dictionary[StringName, EnemyDef] = {}
var encounters: Dictionary[StringName, EncounterDef] = {}
var perks: Dictionary[StringName, PerkDef] = {}
var snacks: Dictionary[StringName, SnackDef] = {}
var events: Dictionary[StringName, EventDef] = {}
var config: Dictionary = {}
## Run-structure tuning from data/config/run.json (spec 13).
var run_config: Dictionary = {}
## Problems found while reading files (missing JSON, parse errors, duplicate ids).
var load_errors: PackedStringArray = []

var _upgraded: Dictionary[StringName, CardDef] = {}


static func load_default() -> ContentDb:
	return load_roots(PackedStringArray([DEFAULT_ROOT]))


static func load_roots(roots: PackedStringArray) -> ContentDb:
	var db := ContentDb.new()
	for root: String in roots:
		db._load_root(root)
	return db


# ---------------------------------------------------------------- lookups

## Card for a deck entry. A "+" suffix gives the upgraded form.
func card_def(entry: StringName) -> CardDef:
	var text := String(entry)
	if text.ends_with("+"):
		var base_id := StringName(text.trim_suffix("+"))
		if not _upgraded.has(base_id) and cards.has(base_id):
			_upgraded[base_id] = cards[base_id].upgraded()
		return _upgraded.get(base_id)
	return cards.get(entry)


func config_int(key: String) -> int:
	return int(config.get(key, 0))


func config_name(key: String) -> StringName:
	return StringName(str(config.get(key, "")))


func config_names(key: String) -> Array[StringName]:
	var out: Array[StringName] = []
	var raw: Variant = config.get(key, [])
	if raw is Array:
		for item: Variant in raw:
			out.append(StringName(str(item)))
	return out


func cards_for_hero(hero_id: StringName) -> Array[CardDef]:
	var out: Array[CardDef] = []
	for card: CardDef in cards.values():
		if card.hero == hero_id:
			out.append(card)
	return out


# ---------------------------------------------------------------- validation

## Every problem in the loaded content, as readable lines. Empty means the content is valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray(load_errors)
	for key: String in REQUIRED_CONFIG:
		if not config.has(key):
			errors.append("config: missing key '%s'" % key)
	if not cards.has(config_name("mishap_card")):
		errors.append("config: mishap_card '%s' is not a card" % config_name("mishap_card"))
	if not statuses.has(config_name("take_it_literally_status")):
		errors.append("config: take_it_literally_status '%s' is not a status" % config_name("take_it_literally_status"))
	for op: StringName in config_names("literal_doubled_ops"):
		if not EffectData.KNOWN_OPS.has(op):
			errors.append("config: literal_doubled_ops has unknown op '%s'" % op)

	for card: CardDef in cards.values():
		_validate_card(card, "card %s" % card.id, errors)
		if card.can_upgrade():
			_validate_card(card.upgraded(), "card %s (upgraded)" % card.id, errors)

	for hero: HeroDef in heroes.values():
		var where := "hero %s" % hero.id
		if hero.name.is_empty():
			errors.append("%s: missing name" % where)
		if hero.job_security <= 0:
			errors.append("%s: job_security must be above 0" % where)
		if not statuses.has(hero.hero_trait):
			errors.append("%s: trait '%s' is not a status" % [where, hero.hero_trait])
		if hero.deck.is_empty():
			errors.append("%s: empty deck" % where)
		for entry: StringName in hero.deck:
			if card_def(entry) == null:
				errors.append("%s: deck card '%s' does not exist" % [where, entry])

	for status: StatusDef in statuses.values():
		var where := "status %s" % status.id
		if status.name.is_empty():
			errors.append("%s: missing name" % where)
		if not StatusDef.DECAYS.has(status.decay):
			errors.append("%s: unknown decay '%s'" % [where, status.decay])
		if not StatusDef.KINDS.has(status.kind):
			errors.append("%s: unknown kind '%s'" % [where, status.kind])
		for trigger: StatusTrigger in status.triggers:
			if not StatusTrigger.EVENTS.has(trigger.on):
				errors.append("%s: unknown trigger event '%s'" % [where, trigger.on])
			if not StatusTrigger.SCOPES.has(trigger.scope):
				errors.append("%s: unknown trigger scope '%s'" % [where, trigger.scope])
			if trigger.unless_status != &"" and not statuses.has(trigger.unless_status):
				errors.append("%s: unless_status '%s' is not a status" % [where, trigger.unless_status])
			_validate_effects(trigger.effects, "%s trigger %s" % [where, trigger.on], errors)

	for enemy: EnemyDef in enemies.values():
		var where := "enemy %s" % enemy.id
		if enemy.name.is_empty():
			errors.append("%s: missing name" % where)
		if enemy.trouble_min <= 0 or enemy.trouble_max < enemy.trouble_min:
			errors.append("%s: bad trouble range %d-%d" % [where, enemy.trouble_min, enemy.trouble_max])
		if enemy.moves.is_empty():
			errors.append("%s: no moves" % where)
		if not EnemyDef.AI_TYPES.has(enemy.ai_type):
			errors.append("%s: unknown ai type '%s'" % [where, enemy.ai_type])
		if enemy.first_move != &"" and not enemy.moves.has(enemy.first_move):
			errors.append("%s: first move '%s' does not exist" % [where, enemy.first_move])
		if enemy.ai_type == &"sequence" and enemy.order.is_empty():
			errors.append("%s: sequence ai needs an order" % where)
		for move_id: StringName in enemy.order:
			if not enemy.moves.has(move_id):
				errors.append("%s: order move '%s' does not exist" % [where, move_id])
		for status_id: StringName in enemy.statuses:
			if not statuses.has(status_id):
				errors.append("%s: passive '%s' is not a status" % [where, status_id])
		for move: EnemyMove in enemy.moves.values():
			var move_where := "%s move %s" % [where, move.id]
			if move.name.is_empty() or move.intent == &"":
				errors.append("%s: needs a name and an intent" % move_where)
			if enemy.ai_type == &"weighted" and move.weight <= 0:
				errors.append("%s: weight must be above 0" % move_where)
			_validate_effects(move.effects, move_where, errors)

	for encounter: EncounterDef in encounters.values():
		var where := "encounter %s" % encounter.id
		if not EncounterDef.TIERS.has(encounter.tier):
			errors.append("%s: unknown tier '%s'" % [where, encounter.tier])
		if encounter.enemies.is_empty():
			errors.append("%s: no enemies" % where)
		for enemy_id: StringName in encounter.enemies:
			if not enemies.has(enemy_id):
				errors.append("%s: enemy '%s' does not exist" % [where, enemy_id])

	_validate_run_content(errors)
	return errors


## Perks, Snacks, events and run tuning (spec 13, 14).
func _validate_run_content(errors: PackedStringArray) -> void:
	for perk: PerkDef in perks.values():
		var where := "perk %s" % perk.id
		if perk.name.is_empty() or perk.text.is_empty():
			errors.append("%s: needs a name and text" % where)
		if not RARITIES.has(perk.rarity):
			errors.append("%s: unknown rarity '%s'" % [where, perk.rarity])
		if perk.price <= 0:
			errors.append("%s: price must be above 0" % where)
		if perk.status != &"" and not statuses.has(perk.status):
			errors.append("%s: status '%s' does not exist" % [where, perk.status])
		if perk.status == &"" and perk.heal_after_job <= 0 and perk.pay_bonus_percent <= 0:
			errors.append("%s: does nothing (no status and no run hook)" % where)

	for snack: SnackDef in snacks.values():
		var where := "snack %s" % snack.id
		if snack.name.is_empty() or snack.text.is_empty():
			errors.append("%s: needs a name and text" % where)
		if not RARITIES.has(snack.rarity):
			errors.append("%s: unknown rarity '%s'" % [where, snack.rarity])
		if snack.price <= 0:
			errors.append("%s: price must be above 0" % where)
		if snack.effects.is_empty():
			errors.append("%s: no effects" % where)
		_validate_effects(snack.effects, where, errors)

	for event: EventDef in events.values():
		var where := "event %s" % event.id
		if event.name.is_empty() or event.text.is_empty():
			errors.append("%s: needs a name and text" % where)
		if event.options.size() < 2:
			errors.append("%s: needs at least 2 options" % where)
		for i: int in event.options.size():
			var option := event.options[i]
			var option_where := "%s option %d" % [where, i]
			if option.text.is_empty():
				errors.append("%s: missing text" % option_where)
			for effect: Dictionary in option.effects:
				_validate_run_effect(effect, option_where, errors)

	if not run_config.is_empty():
		for key: String in ["starting_pay", "snack_slots", "map", "rewards", "tea_break_heal_percent", "shop"]:
			if not run_config.has(key):
				errors.append("run config: missing key '%s'" % key)
		var map_config: Variant = run_config.get("map", {})
		if map_config is Dictionary:
			for type_name: Variant in (map_config as Dictionary).get("weights", {}):
				if not MAP_NODE_TYPES.has(StringName(str(type_name))):
					errors.append("run config: unknown map node type '%s'" % type_name)


const MAP_NODE_TYPES: Array[StringName] = [&"job", &"hard_job", &"boss", &"tea_break", &"supply_room", &"gossip", &"bonus"]


func _validate_run_effect(effect: Dictionary, where: String, errors: PackedStringArray) -> void:
	var op := EffectData.op_of(effect)
	var here := "%s op %s" % [where, op]
	if not EventDef.RUN_OPS.has(op):
		errors.append("%s: unknown run op" % here)
		return
	match op:
		&"gain_pay", &"lose_pay", &"lose_job_security", &"gain_max_job_security", &"upgrade_random":
			if int(effect.get("amount", 0)) <= 0:
				errors.append("%s: amount must be above 0" % here)
		&"heal":
			if int(effect.get("amount", 0)) <= 0 and int(effect.get("percent", 0)) <= 0:
				errors.append("%s: needs an amount or a percent above 0" % here)
		&"add_card":
			if effect.has("card"):
				if card_def(StringName(str(effect["card"]))) == null:
					errors.append("%s: card '%s' does not exist" % [here, effect["card"]])
			elif not [&"common", &"uncommon", &"rare"].has(StringName(str(effect.get("rarity", "")))):
				errors.append("%s: needs a card or a rarity of common, uncommon or rare" % here)
		&"add_deck_mishap":
			var mishap: CardDef = cards.get(StringName(str(effect.get("card", config.get("mishap_card", "")))))
			if mishap == null or mishap.type != &"mishap":
				errors.append("%s: card is not a mishap card" % here)
		&"gain_perk":
			if effect.has("perk") and not perks.has(StringName(str(effect["perk"]))):
				errors.append("%s: perk '%s' does not exist" % [here, effect["perk"]])
		&"gain_snack":
			if effect.has("snack") and not snacks.has(StringName(str(effect["snack"]))):
				errors.append("%s: snack '%s' does not exist" % [here, effect["snack"]])


func _validate_card(card: CardDef, where: String, errors: PackedStringArray) -> void:
	if card.name.is_empty() or card.text.is_empty():
		errors.append("%s: needs a name and text" % where)
	if not CARD_TYPES.has(card.type):
		errors.append("%s: unknown type '%s'" % [where, card.type])
	if not RARITIES.has(card.rarity):
		errors.append("%s: unknown rarity '%s'" % [where, card.rarity])
	if card.cost < -1 or card.cost > 3:
		errors.append("%s: cost %d is outside -1 to 3" % [where, card.cost])
	if card.literal < 0:
		errors.append("%s: literal must not be negative" % where)
	if card.hero != &"neutral" and not heroes.has(card.hero):
		errors.append("%s: hero '%s' does not exist" % [where, card.hero])
	for keyword: StringName in card.keywords:
		if not KEYWORDS.has(keyword):
			errors.append("%s: unknown keyword '%s'" % [where, keyword])
	_validate_effects(card.effects, where, errors)


func _validate_effects(effects: Array[Dictionary], where: String, errors: PackedStringArray) -> void:
	for effect: Dictionary in effects:
		var op := EffectData.op_of(effect)
		var here := "%s op %s" % [where, op]
		if not EffectData.KNOWN_OPS.has(op):
			errors.append("%s: unknown op" % here)
			continue
		if effect.has("target") and not EffectData.TARGETS.has(StringName(str(effect["target"]))):
			errors.append("%s: unknown target '%s'" % [here, effect["target"]])
		match op:
			&"progress", &"pressure", &"cool_head", &"strip_cool_head", &"draw", &"gain_energy", &"gain_sorry", &"advance_schemes":
				_check_amount(effect, here, errors, false)
			&"apply_status":
				_check_status(effect, here, errors)
				_check_amount(effect, here, errors, false)
			&"remove_status", &"halve_status":
				_check_status(effect, here, errors)
			&"spend_status":
				_check_status(effect, here, errors)
				_check_amount(effect, here, errors, true)
			&"add_mishap":
				if effect.has("amount"):
					_check_amount(effect, here, errors, false)
				var card_id := StringName(str(effect.get("card", config.get("mishap_card", ""))))
				var mishap: CardDef = cards.get(card_id)
				if mishap == null or mishap.type != &"mishap":
					errors.append("%s: card '%s' is not a mishap card" % [here, card_id])
				if not EffectData.PILES.has(StringName(str(effect.get("pile", "discard")))):
					errors.append("%s: unknown pile '%s'" % [here, effect.get("pile")])
			&"scheme":
				if int(effect.get("turns", 0)) < 1:
					errors.append("%s: turns must be 1 or more" % here)
				if EffectData.to_effects(effect.get("effects", [])).is_empty():
					errors.append("%s: scheme needs effects" % here)
		if effect.has("bonus_per"):
			var source := str(effect.get("bonus_source", ""))
			var known_status := source.begins_with("status:") and statuses.has(StringName(source.trim_prefix("status:")))
			if not EffectData.BONUS_SOURCES.has(source) and not known_status:
				errors.append("%s: unknown bonus_source '%s'" % [here, source])
		for key: String in EffectData.NESTED_KEYS:
			if effect.has(key):
				if not effect[key] is Array:
					errors.append("%s: '%s' must be a list" % [here, key])
				else:
					_validate_effects(EffectData.to_effects(effect[key]), "%s/%s" % [here, key], errors)


func _check_amount(effect: Dictionary, here: String, errors: PackedStringArray, allow_all: bool) -> void:
	if not effect.has("amount"):
		errors.append("%s: missing amount" % here)
		return
	var amount: Variant = effect["amount"]
	if amount is String:
		var token := str(amount)
		if not EffectData.AMOUNT_TOKENS.has(token) and not (allow_all and token == "all"):
			errors.append("%s: unknown amount token '%s'" % [here, token])
	elif not (amount is float or amount is int):
		errors.append("%s: amount must be a number" % here)


func _check_status(effect: Dictionary, here: String, errors: PackedStringArray) -> void:
	var status_id := StringName(str(effect.get("status", "")))
	if not statuses.has(status_id):
		errors.append("%s: status '%s' does not exist" % [here, status_id])


# ---------------------------------------------------------------- loading

func _load_root(root: String) -> void:
	var combat_config: Variant = _read_json(root.path_join("config/combat.json"), false)
	if combat_config is Dictionary:
		config.merge(combat_config, true)
	for path: String in _json_files(root.path_join("cards")):
		for item: Dictionary in _items(_read_json(path, true), "cards", path):
			_add(cards, CardDef.from_dict(item), path)
	var hero_path := root.path_join("heroes.json")
	for item: Dictionary in _items(_read_json(hero_path, false), "heroes", hero_path):
		_add(heroes, HeroDef.from_dict(item), hero_path)
	var status_path := root.path_join("statuses.json")
	for item: Dictionary in _items(_read_json(status_path, false), "statuses", status_path):
		_add(statuses, StatusDef.from_dict(item), status_path)
	var enemy_path := root.path_join("enemies.json")
	for item: Dictionary in _items(_read_json(enemy_path, false), "enemies", enemy_path):
		_add(enemies, EnemyDef.from_dict(item), enemy_path)
	var encounter_path := root.path_join("encounters.json")
	for item: Dictionary in _items(_read_json(encounter_path, false), "encounters", encounter_path):
		_add(encounters, EncounterDef.from_dict(item), encounter_path)
	var run_tuning: Variant = _read_json(root.path_join("config/run.json"), false)
	if run_tuning is Dictionary:
		run_config.merge(run_tuning, true)
	var perk_path := root.path_join("perks.json")
	for item: Dictionary in _items(_read_json(perk_path, false), "perks", perk_path):
		_add(perks, PerkDef.from_dict(item), perk_path)
	var snack_path := root.path_join("snacks.json")
	for item: Dictionary in _items(_read_json(snack_path, false), "snacks", snack_path):
		_add(snacks, SnackDef.from_dict(item), snack_path)
	var event_path := root.path_join("events.json")
	for item: Dictionary in _items(_read_json(event_path, false), "events", event_path):
		_add(events, EventDef.from_dict(item), event_path)


func _add(table: Dictionary, entry: RefCounted, path: String) -> void:
	var entry_id: StringName = entry.get(&"id")
	if entry_id == &"":
		load_errors.append("%s: an entry has no id" % path)
	elif table.has(entry_id):
		load_errors.append("%s: duplicate id '%s'" % [path, entry_id])
	else:
		table[entry_id] = entry


func _items(parsed: Variant, key: String, path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if parsed == null:
		return out
	if not parsed is Dictionary or not (parsed as Dictionary).get(key) is Array:
		load_errors.append("%s: expected an object with a '%s' list" % [path, key])
		return out
	for item: Variant in parsed[key]:
		if item is Dictionary:
			_check_effect_shapes(item, "%s %s" % [path, (item as Dictionary).get("id", "?")])
			out.append(item)
		else:
			load_errors.append("%s: '%s' has an entry that is not an object" % [path, key])
	return out


## Effect lists are converted to typed arrays on load, which drops malformed entries silently.
## This walks the raw JSON first so a wrong shape (a number instead of an op object, or an
## object instead of a list) is reported instead of loading as a card that does nothing.
func _check_effect_shapes(value: Variant, where: String) -> void:
	if value is Dictionary:
		var dict: Dictionary = value
		for key: Variant in dict:
			var child: Variant = dict[key]
			if EffectData.NESTED_KEYS.has(str(key)):
				if not child is Array:
					load_errors.append("%s: '%s' must be a list" % [where, key])
					continue
				var list: Array = child
				for i: int in list.size():
					if not list[i] is Dictionary:
						load_errors.append("%s: '%s' entry %d is not an object" % [where, key, i])
			_check_effect_shapes(child, "%s/%s" % [where, key])
	elif value is Array:
		for item: Variant in value:
			_check_effect_shapes(item, where)


## Parsed JSON, or null when the file is missing (an error only when required) or invalid.
func _read_json(path: String, required: bool) -> Variant:
	if not FileAccess.file_exists(path):
		if required:
			load_errors.append("%s: file not found" % path)
		return null
	var parser := JSON.new()
	var result := parser.parse(FileAccess.get_file_as_string(path))
	if result != OK:
		load_errors.append("%s:%d: %s" % [path, parser.get_error_line(), parser.get_error_message()])
		return null
	return parser.data


func _json_files(directory: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(directory)
	if dir == null:
		return out
	for file_name: String in dir.get_files():
		if file_name.get_extension() == "json":
			out.append(directory.path_join(file_name))
	out.sort()
	return out

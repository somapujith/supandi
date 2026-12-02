class_name CombatEngine
extends RefCounted
## Runs one Job (fight) by the rules in spec section 5. Headless: no scene tree.
## The UI calls the commands (play_card, say_sorry, end_turn) and animates from take_events().
## Commands return OK (an empty StringName) or an error code, and change nothing on error.

enum Phase { SETUP, HERO_TURN, ENEMY_TURN, WON, LOST }

const OK := &""
const ERR_WRONG_PHASE := &"wrong_phase"
const ERR_BAD_HERO := &"bad_hero"
const ERR_TURN_ENDED := &"turn_ended"
const ERR_NOT_IN_HAND := &"card_not_in_hand"
const ERR_UNPLAYABLE := &"unplayable"
const ERR_NO_ENERGY := &"not_enough_energy"
const ERR_BAD_TARGET := &"bad_target"
const ERR_METER_NOT_FULL := &"sorry_meter_not_full"
const ERR_NO_DEMAND := &"no_demand_to_cancel"
const ERR_NO_SNACK := &"no_snack_in_slot"

var db: ContentDb
var rng: RngService
var heroes: Array[HeroState] = []
var enemies: Array[EnemyState] = []
var phase: Phase = Phase.SETUP
var turn_number: int = 0

var _events: Array[CombatEvent] = []
var _next_card_uid: int = 1
var _next_scheme_id: int = 1
var _trigger_depth: int = 0


func _init(content: ContentDb, rng_service: RngService) -> void:
	db = content
	rng = rng_service


# ================================================================ setup

## Starts a Job (spec 5.1). Each loadout becomes a hero, each id an enemy.
func start(loadouts: Array[HeroLoadout], enemy_ids: Array[StringName]) -> void:
	heroes.clear()
	enemies.clear()
	for i: int in loadouts.size():
		var loadout := loadouts[i]
		var hero_def: HeroDef = db.heroes[loadout.hero_id]
		var hero := HeroState.new()
		hero.index = i
		hero.def = hero_def
		hero.display_name = hero_def.name
		hero.max_hp = hero_def.job_security if loadout.max_job_security < 0 else loadout.max_job_security
		hero.hp = hero.max_hp if loadout.job_security < 0 else clampi(loadout.job_security, 1, hero.max_hp)
		for entry: StringName in loadout.deck:
			hero.draw_pile.append(_new_card(entry))
		rng.shuffle(&"shuffle", hero.draw_pile)
		if hero_def.hero_trait != &"":
			hero.statuses[hero_def.hero_trait] = 1
		for status_id: StringName in loadout.statuses:
			hero.statuses[status_id] = hero.stacks(status_id) + loadout.statuses[status_id]
		hero.snacks = loadout.snacks.duplicate()
		heroes.append(hero)
	for i: int in enemy_ids.size():
		var enemy_def: EnemyDef = db.enemies[enemy_ids[i]]
		var enemy := EnemyState.new()
		enemy.index = i
		enemy.def = enemy_def
		enemy.display_name = enemy_def.name
		enemy.max_hp = rng.range_int(&"encounters", enemy_def.trouble_min, enemy_def.trouble_max)
		enemy.hp = enemy.max_hp
		for status_id: StringName in enemy_def.statuses:
			enemy.statuses[status_id] = enemy_def.statuses[status_id]
		enemies.append(enemy)

	turn_number = 1
	phase = Phase.HERO_TURN
	_emit(&"combat_started", {
		"heroes": heroes.map(func(h: HeroState) -> Dictionary: return {"id": h.def.id, "hp": h.hp, "max_hp": h.max_hp}),
		"enemies": enemies.map(func(e: EnemyState) -> Dictionary: return {"id": e.def.id, "hp": e.hp, "max_hp": e.max_hp}),
	})
	for combatant: Combatant in _all_combatants():
		fire(&"combat_start", combatant)
	for enemy: EnemyState in enemies:
		_choose_demand(enemy)
	_start_hero_turn()


# ================================================================ commands

func play_card(hero_index: int, card_uid: int, target_index: int = -1) -> StringName:
	var error := _check_hero_can_act(hero_index)
	if error != OK:
		return error
	var hero := heroes[hero_index]
	var card := hero.find_in_hand(card_uid)
	if card == null:
		return ERR_NOT_IN_HAND
	error = can_play(hero_index, card, target_index)
	if error != OK:
		return error

	var target: EnemyState = enemies[target_index] if card.def.needs_target else null
	hero.energy -= card.def.cost
	hero.hand.erase(card)

	# Literal (spec 8): the card's own Literal (N), plus Take It Literally if active.
	var literal_mishaps := card.def.literal
	var literally_status := db.config_name("take_it_literally_status")
	if hero.stacks(literally_status) > 0:
		literal_mishaps += db.config_int("take_it_literally_mishaps")
		set_status(hero, literally_status, hero.stacks(literally_status) - 1)
	var effects := card.def.effects
	if literal_mishaps > 0:
		effects = EffectData.literalize(effects, db.config_int("literal_multiplier"), db.config_names("literal_doubled_ops"))

	_emit(&"card_played", {
		"hero": hero_index, "uid": card.uid, "card": card.def.id, "target": target_index,
		"literal": literal_mishaps > 0, "energy": hero.energy,
	})
	var ctx := EffectContext.new(hero, target)
	ctx.card = card
	EffectRunner.run(self, effects, ctx)
	if literal_mishaps > 0 and not is_over():
		add_mishaps(hero, literal_mishaps, db.config_name("mishap_card"), &"discard")
	_settle_played_card(hero, card)
	if not is_over():
		fire(&"card_played", hero)
	return OK


## Spends a full Sorry Meter: cancels one Demand and exhausts the Mishaps in hand (spec 7).
func say_sorry(hero_index: int, enemy_index: int) -> StringName:
	var error := _check_hero_can_act(hero_index)
	if error != OK:
		return error
	var hero := heroes[hero_index]
	if hero.sorry < db.config_int("sorry_meter_max"):
		return ERR_METER_NOT_FULL
	if not _is_living_enemy(enemy_index):
		return ERR_BAD_TARGET
	var enemy := enemies[enemy_index]
	if enemy.demand == null or enemy.demand.cancelled:
		return ERR_NO_DEMAND
	hero.sorry = 0
	_emit(&"sorry_changed", {"hero": hero_index, "sorry": 0})
	_emit(&"said_sorry", {"hero": hero_index, "enemy": enemy_index})
	cancel_demand(enemy)
	clean_up(hero)
	fire(&"said_sorry", hero)
	return OK


## Uses the Snack in a hero's slot (spec 14). Costs no Energy. Targets an enemy if the Snack needs one.
func use_snack(hero_index: int, slot: int, target_index: int = -1) -> StringName:
	var error := _check_hero_can_act(hero_index)
	if error != OK:
		return error
	var hero := heroes[hero_index]
	if slot < 0 or slot >= hero.snacks.size():
		return ERR_NO_SNACK
	var snack: SnackDef = db.snacks.get(hero.snacks[slot])
	if snack == null:
		return ERR_NO_SNACK
	if snack.needs_target and not _is_living_enemy(target_index):
		return ERR_BAD_TARGET
	hero.snacks.remove_at(slot)
	_emit(&"snack_used", {"hero": hero_index, "snack": snack.id, "slot": slot, "target": target_index})
	var target: EnemyState = enemies[target_index] if snack.needs_target else null
	EffectRunner.run(self, snack.effects, EffectContext.new(hero, target))
	return OK


func end_turn(hero_index: int) -> StringName:
	var error := _check_hero_can_act(hero_index)
	if error != OK:
		return error
	var hero := heroes[hero_index]
	fire(&"turn_end", hero)
	if is_over():
		return OK
	for card: CardInstance in hero.hand.duplicate():
		if card.def.has_keyword(&"ethereal"):
			_move_to_exhaust(hero, card, &"ethereal")
		elif not card.def.has_keyword(&"retain"):
			hero.hand.erase(card)
			hero.discard_pile.append(card)
			_emit(&"card_discarded", {"hero": hero_index, "uid": card.uid, "card": card.def.id})
	_decay_statuses(hero)
	hero.ended_turn = true
	_emit(&"turn_ended", {"hero": hero_index})
	if _all_heroes_done():
		_run_enemy_turn()
	return OK


# ================================================================ queries

func is_over() -> bool:
	return phase == Phase.WON or phase == Phase.LOST


func can_play(hero_index: int, card: CardInstance, target_index: int = -1) -> StringName:
	var error := _check_hero_can_act(hero_index)
	if error != OK:
		return error
	if not card.def.is_playable():
		return ERR_UNPLAYABLE
	if heroes[hero_index].energy < card.def.cost:
		return ERR_NO_ENERGY
	if card.def.needs_target and not _is_living_enemy(target_index):
		return ERR_BAD_TARGET
	return OK


## Cards in hand that could be played now against some living enemy.
func playable_cards(hero_index: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	if _check_hero_can_act(hero_index) != OK:
		return out
	var any_enemy: int = living_enemies()[0].index if not living_enemies().is_empty() else -1
	for card: CardInstance in heroes[hero_index].hand:
		if can_play(hero_index, card, any_enemy) == OK:
			out.append(card)
	return out


func living_enemies() -> Array[EnemyState]:
	var out: Array[EnemyState] = []
	for enemy: EnemyState in enemies:
		if enemy.is_alive():
			out.append(enemy)
	return out


func living_heroes() -> Array[HeroState]:
	var out: Array[HeroState] = []
	for hero: HeroState in heroes:
		if hero.is_alive():
			out.append(hero)
	return out


## What an enemy's Demand will do, with every current modifier applied. Changes nothing.
func demand_preview(enemy_index: int) -> Dictionary:
	if enemy_index < 0 or enemy_index >= enemies.size():
		return {}
	var enemy := enemies[enemy_index]
	if enemy.demand == null:
		return {}
	var target_hero: HeroState = _hero_at(enemy.demand.target_hero)
	var per_hit: int = -1
	var hits: int = 0
	for effect: Dictionary in enemy.demand.move.effects:
		if EffectData.op_of(effect) == &"pressure":
			var hit_target: Combatant = target_hero if str(effect.get("target", "hero")) == "hero" else null
			per_hit = compute_hit(enemy, hit_target, int(effect.get("amount", 0)), bool(effect.get("unmodified", false)))
			hits += maxi(1, int(effect.get("hits", 1)))
	return {
		"enemy": enemy_index, "move": enemy.demand.move.id, "name": enemy.demand.move.name,
		"intent": enemy.demand.move.intent, "per_hit": per_hit, "hits": hits,
		"target_hero": enemy.demand.target_hero, "cancelled": enemy.demand.cancelled,
	}


## Returns and clears the events produced since the last call.
func take_events() -> Array[CombatEvent]:
	var out := _events.duplicate()
	_events.clear()
	return out


# ================================================================ rules used by effects

## Hit size after modifiers (spec 5.4 steps 1 to 5), before Cool Head. Target may be null.
func compute_hit(source: Combatant, target: Combatant, base: int, unmodified: bool) -> int:
	var value: float = float(base)
	if source != null and not unmodified:
		value += float(_flat_bonus(source, true))
		value *= _multiplier(source, &"outgoing")
	if target != null:
		value *= _multiplier(target, &"incoming")
	return maxi(0, floori(value))


## Deals one hit. Returns how much Job Security or Trouble was lost after Cool Head.
func deal_hit(source: Combatant, target: Combatant, base: int, unmodified: bool) -> int:
	if target == null or not target.is_alive() or is_over():
		return 0
	var total := compute_hit(source, target, base, unmodified)
	var blocked := mini(target.cool_head, total)
	target.cool_head -= blocked
	var lost := total - blocked
	target.hp = maxi(0, target.hp - lost)
	_emit(&"hit", {
		"source": source.ref() if source != null else {}, "target": target.ref(),
		"amount": total, "blocked": blocked, "lost": lost, "hp": target.hp, "cool_head": target.cool_head,
	})
	if lost > 0 and target.is_alive():
		fire(&"hurt", target)
	if not target.is_alive():
		_on_defeated(target)
	return lost


## Adds Cool Head after Steady and Fumbling (spec 5.4). Returns the amount gained.
func gain_cool_head(target: Combatant, base: int) -> int:
	if not target.is_alive():
		return 0
	var value: float = float(base + _flat_bonus(target, false)) * _multiplier(target, &"cool_head")
	var gained := maxi(0, floori(value))
	target.cool_head += gained
	_emit(&"cool_head_changed", {"who": target.ref(), "gained": gained, "cool_head": target.cool_head})
	return gained


func strip_cool_head(target: Combatant, amount: int) -> int:
	var removed := clampi(amount, 0, target.cool_head)
	target.cool_head -= removed
	_emit(&"cool_head_changed", {"who": target.ref(), "gained": -removed, "cool_head": target.cool_head})
	return removed


func add_status(target: Combatant, status_id: StringName, amount: int) -> void:
	set_status(target, status_id, target.stacks(status_id) + amount)


func set_status(target: Combatant, status_id: StringName, value: int) -> void:
	if not target.is_alive() or target.stacks(status_id) == value:
		return
	if value <= 0:
		target.statuses.erase(status_id)
		target.fresh_statuses.erase(status_id)
	else:
		if phase == Phase.ENEMY_TURN and value > target.stacks(status_id):
			target.fresh_statuses[status_id] = true
		target.statuses[status_id] = value
	_emit(&"status_changed", {"who": target.ref(), "status": status_id, "stacks": maxi(value, 0)})


## Draws up to count cards, reshuffling the discard pile when the draw pile runs out.
## Cards past max_hand_size go to the discard pile. Returns how many cards were drawn.
func draw_cards(hero: HeroState, count: int) -> int:
	var drawn: int = 0
	for i: int in count:
		if hero.draw_pile.is_empty():
			if hero.discard_pile.is_empty():
				break
			hero.draw_pile.append_array(hero.discard_pile)
			hero.discard_pile.clear()
			rng.shuffle(&"shuffle", hero.draw_pile)
			_emit(&"discard_reshuffled", {"hero": hero.index, "count": hero.draw_pile.size()})
		var card: CardInstance = hero.draw_pile.pop_back()
		if hero.hand.size() >= db.config_int("max_hand_size"):
			hero.discard_pile.append(card)
			_emit(&"card_discarded", {"hero": hero.index, "uid": card.uid, "card": card.def.id, "reason": "hand_full"})
		else:
			hero.hand.append(card)
			_emit(&"card_drawn", {"hero": hero.index, "uid": card.uid, "card": card.def.id})
		drawn += 1
	return drawn


func gain_energy(hero: HeroState, amount: int) -> void:
	hero.energy = maxi(0, hero.energy + amount)
	_emit(&"energy_changed", {"hero": hero.index, "energy": hero.energy})


## Creates a card for a hero in a pile ("hand", "draw" at a random spot, or "discard").
func create_card(hero: HeroState, entry: StringName, pile: StringName) -> CardInstance:
	var card := _new_card(entry)
	hero.cards_created += 1
	var where := pile
	if where == &"hand" and hero.hand.size() >= db.config_int("max_hand_size"):
		where = &"discard"
	match where:
		&"hand":
			hero.hand.append(card)
		&"draw":
			hero.draw_pile.insert(rng.range_int(&"shuffle", 0, hero.draw_pile.size()), card)
		_:
			where = &"discard"
			hero.discard_pile.append(card)
	_emit(&"card_created", {"hero": hero.index, "uid": card.uid, "card": card.def.id, "pile": where})
	return card


## Adds Mishaps. Each one fills the hero's Sorry Meter by 1 (spec 7).
func add_mishaps(hero: HeroState, count: int, card_id: StringName, pile: StringName) -> void:
	for i: int in count:
		if is_over() or not hero.is_alive():
			return
		create_card(hero, card_id, pile)
		gain_sorry(hero, 1)
		fire(&"mishap_created", hero)


## Raises the Sorry Meter up to its maximum. Fires sorry_gained once per point gained.
func gain_sorry(hero: HeroState, amount: int) -> void:
	var before := hero.sorry
	hero.sorry = clampi(before + amount, 0, db.config_int("sorry_meter_max"))
	var gained := hero.sorry - before
	if gained == 0:
		return
	_emit(&"sorry_changed", {"hero": hero.index, "sorry": hero.sorry})
	for i: int in gained:
		fire(&"sorry_gained", hero)


## Exhausts every Mishap in the hero's hand. Returns how many.
func clean_up(hero: HeroState) -> int:
	var removed: int = 0
	for card: CardInstance in hero.hand.duplicate():
		if card.is_mishap():
			_move_to_exhaust(hero, card, &"clean_up")
			removed += 1
	return removed


func add_scheme(hero: HeroState, turns: int, effects: Array[Dictionary], target_enemy: int, source_name: String) -> void:
	var scheme := Scheme.new()
	scheme.id = _next_scheme_id
	_next_scheme_id += 1
	scheme.turns_left = turns
	scheme.effects = effects
	scheme.target_enemy = target_enemy
	scheme.source_name = source_name
	hero.schemes.append(scheme)
	_emit(&"scheme_created", {"hero": hero.index, "scheme": scheme.id, "turns": turns, "target": target_enemy, "name": source_name})


## Brings every Scheme of the hero closer by amount turns; any that reach 0 go off now.
func advance_schemes(hero: HeroState, amount: int) -> void:
	for scheme: Scheme in hero.schemes:
		scheme.turns_left -= amount
	_resolve_due_schemes(hero)


func cancel_demand(enemy: EnemyState) -> void:
	if enemy.demand == null or enemy.demand.cancelled:
		return
	enemy.demand.cancelled = true
	_emit(&"demand_cancelled", {"enemy": enemy.index, "move": enemy.demand.move.id})


func pick_random_enemy() -> EnemyState:
	var living := living_enemies()
	var picked := rng.pick_index(&"combat_misc", living.size())
	return living[picked] if picked >= 0 else null


func pick_random_hero() -> HeroState:
	var living := living_heroes()
	var picked := rng.pick_index(&"combat_misc", living.size())
	return living[picked] if picked >= 0 else null


## Runs every status trigger listening to this event (spec 9). Self-scoped triggers run only
## for the subject; any-scoped triggers run for every living combatant.
func fire(event: StringName, subject: Combatant) -> void:
	if is_over():
		return
	if _trigger_depth >= db.config_int("max_trigger_depth"):
		_emit(&"trigger_depth_exceeded", {"event": event})
		return
	_trigger_depth += 1
	for owner: Combatant in _all_combatants():
		if not owner.is_alive():
			continue
		for status_key: Variant in owner.statuses.keys():
			var status_id := StringName(str(status_key))
			var status_def: StatusDef = db.statuses.get(status_id)
			if status_def == null:
				continue
			for trigger: StatusTrigger in status_def.triggers:
				if trigger.on != event or (trigger.scope == &"self" and owner != subject):
					continue
				if trigger.unless_status != &"" and owner.stacks(trigger.unless_status) > 0:
					continue
				if owner.stacks(status_id) <= 0 or not owner.is_alive() or is_over():
					continue
				var ctx := EffectContext.new(owner, subject)
				ctx.stacks = owner.stacks(status_id)
				_emit(&"status_triggered", {"who": owner.ref(), "status": status_id, "event": event})
				EffectRunner.run(self, trigger.effects, ctx)
	_trigger_depth -= 1


# ================================================================ turn flow

func _start_hero_turn() -> void:
	phase = Phase.HERO_TURN
	_emit(&"hero_turn_started", {"turn": turn_number})
	for hero: HeroState in heroes:
		if not hero.is_alive():
			continue
		hero.ended_turn = false
		# Cool Head from combat_start effects (such as Stress Ball) lasts through the first turn.
		if turn_number > 1:
			_reset_cool_head(hero)
		hero.energy = db.config_int("energy_per_turn") + _energy_bonus(hero)
		_emit(&"energy_changed", {"hero": hero.index, "energy": hero.energy})
		for scheme: Scheme in hero.schemes:
			scheme.turns_left -= 1
		_resolve_due_schemes(hero)
		if is_over():
			return
		fire(&"turn_start", hero)
		if is_over():
			return
		draw_cards(hero, db.config_int("hand_size"))
	# Round-end decay and turn-start effects can change modifiers after a Demand was announced,
	# so send fresh previews for the UI (spec 16.2).
	for enemy: EnemyState in enemies:
		if enemy.is_alive() and enemy.demand != null:
			_emit(&"demand_updated", demand_preview(enemy.index))


func _reset_cool_head(combatant: Combatant) -> void:
	if combatant.cool_head == 0:
		return
	var removed := combatant.cool_head
	combatant.cool_head = 0
	_emit(&"cool_head_changed", {"who": combatant.ref(), "gained": -removed, "cool_head": 0, "reason": "reset"})


func _run_enemy_turn() -> void:
	phase = Phase.ENEMY_TURN
	_emit(&"enemy_turn_started", {"turn": turn_number})
	for enemy: EnemyState in enemies:
		if not enemy.is_alive():
			continue
		_reset_cool_head(enemy)
		fire(&"demand_start", enemy)
		if is_over():
			return
		if not enemy.is_alive():
			continue
		if enemy.demand != null and not enemy.demand.cancelled:
			_resolve_demand(enemy)
			if is_over():
				return
		if enemy.is_alive():
			fire(&"turn_end", enemy)
			if is_over():
				return
			_decay_statuses(enemy)
			_choose_demand(enemy)
	_end_round()
	turn_number += 1
	_start_hero_turn()


## Round end (spec 9): every round_end status loses 1 stack, except stacks gained during this
## enemy turn. So an enemy's 1-stack debuff on a hero lasts through the hero's next turn and
## the enemy turn after it, which keeps demand_preview truthful.
func _end_round() -> void:
	for combatant: Combatant in _all_combatants():
		for status_key: Variant in combatant.statuses.keys():
			var status_id := StringName(str(status_key))
			var status_def: StatusDef = db.statuses.get(status_id)
			if status_def == null or status_def.decay != &"round_end":
				continue
			if combatant.fresh_statuses.has(status_id):
				continue
			set_status(combatant, status_id, combatant.stacks(status_id) - 1)
		combatant.fresh_statuses.clear()
	_emit(&"round_ended", {"turn": turn_number})


func _resolve_demand(enemy: EnemyState) -> void:
	var demand := enemy.demand
	var target: HeroState = _hero_at(demand.target_hero)
	if target == null or not target.is_alive():
		target = _pick_demand_target()
		demand.target_hero = target.index if target != null else -1
	_emit(&"demand_resolved", {"enemy": enemy.index, "move": demand.move.id, "target_hero": demand.target_hero})
	EffectRunner.run(self, demand.move.effects, EffectContext.new(enemy, target))


## Picks the next Demand by the enemy's AI rule (spec 11).
func _choose_demand(enemy: EnemyState) -> void:
	var enemy_def := enemy.def
	var move_id: StringName
	if enemy.move_history.is_empty() and enemy_def.first_move != &"":
		move_id = enemy_def.first_move
	elif enemy_def.ai_type == &"sequence":
		move_id = enemy_def.order[enemy.move_history.size() % enemy_def.order.size()]
	else:
		move_id = _weighted_move(enemy)
	enemy.move_history.append(move_id)
	var target := _pick_demand_target()
	enemy.demand = Demand.new(enemy_def.moves[move_id], target.index if target != null else -1)
	var preview := demand_preview(enemy.index)
	preview["enemy"] = enemy.index
	_emit(&"demand_set", preview)


func _weighted_move(enemy: EnemyState) -> StringName:
	var enemy_def := enemy.def
	var candidates: Array[StringName] = []
	var weights: Array[int] = []
	for move_id: StringName in enemy_def.move_order:
		if enemy_def.max_repeat > 0 and _repeat_run(enemy, move_id) >= enemy_def.max_repeat:
			continue
		candidates.append(move_id)
		weights.append(enemy_def.moves[move_id].weight)
	if candidates.is_empty():
		candidates = enemy_def.move_order.duplicate()
		weights.clear()
		for move_id: StringName in candidates:
			weights.append(enemy_def.moves[move_id].weight)
	return candidates[maxi(0, rng.weighted_index(&"enemy_ai", weights))]


## How many times move_id was used in a row at the end of the history.
func _repeat_run(enemy: EnemyState, move_id: StringName) -> int:
	var run_length: int = 0
	for i: int in range(enemy.move_history.size() - 1, -1, -1):
		if enemy.move_history[i] != move_id:
			break
		run_length += 1
	return run_length


func _pick_demand_target() -> HeroState:
	var living := living_heroes()
	if living.size() <= 1:
		return living[0] if living.size() == 1 else null
	return living[rng.pick_index(&"enemy_ai", living.size())]


func _resolve_due_schemes(hero: HeroState) -> void:
	var due: Array[Scheme] = []
	for scheme: Scheme in hero.schemes:
		if scheme.turns_left <= 0:
			due.append(scheme)
	for scheme: Scheme in due:
		if is_over() or not hero.is_alive():
			return
		hero.schemes.erase(scheme)
		var target: EnemyState = null
		if scheme.target_enemy >= 0:
			target = enemies[scheme.target_enemy]
			if not target.is_alive():
				target = pick_random_enemy()
		_emit(&"scheme_resolved", {"hero": hero.index, "scheme": scheme.id, "target": target.index if target != null else -1, "name": scheme.source_name})
		EffectRunner.run(self, scheme.effects, EffectContext.new(hero, target))
		fire(&"scheme_resolved", hero)


func _decay_statuses(combatant: Combatant) -> void:
	for status_key: Variant in combatant.statuses.keys():
		var status_id := StringName(str(status_key))
		var status_def: StatusDef = db.statuses.get(status_id)
		if status_def == null:
			continue
		if status_def.decay == &"clear_turn_end":
			set_status(combatant, status_id, 0)


func _settle_played_card(hero: HeroState, card: CardInstance) -> void:
	if card.def.type == &"power":
		hero.powers_played.append(card)
		_emit(&"card_settled", {"hero": hero.index, "uid": card.uid, "pile": "power"})
	elif card.def.has_keyword(&"exhaust"):
		hero.exhaust_pile.append(card)
		_emit(&"card_exhausted", {"hero": hero.index, "uid": card.uid, "card": card.def.id, "reason": "exhaust"})
	else:
		hero.discard_pile.append(card)
		_emit(&"card_settled", {"hero": hero.index, "uid": card.uid, "pile": "discard"})


func _move_to_exhaust(hero: HeroState, card: CardInstance, reason: StringName) -> void:
	hero.hand.erase(card)
	hero.exhaust_pile.append(card)
	_emit(&"card_exhausted", {"hero": hero.index, "uid": card.uid, "card": card.def.id, "reason": reason})


func _on_defeated(combatant: Combatant) -> void:
	if combatant is EnemyState:
		(combatant as EnemyState).demand = null
	_emit(&"defeated", {"who": combatant.ref()})
	if living_enemies().is_empty():
		phase = Phase.WON
		_emit(&"combat_won", {"turn": turn_number})
	elif living_heroes().is_empty():
		phase = Phase.LOST
		_emit(&"combat_lost", {"turn": turn_number})
	else:
		fire(&"defeated", combatant)


# ================================================================ helpers

func _check_hero_can_act(hero_index: int) -> StringName:
	if phase != Phase.HERO_TURN:
		return ERR_WRONG_PHASE
	if hero_index < 0 or hero_index >= heroes.size() or not heroes[hero_index].is_alive():
		return ERR_BAD_HERO
	if heroes[hero_index].ended_turn:
		return ERR_TURN_ENDED
	return OK


## The hero at index, or null when the index is out of range (including -1).
func _hero_at(hero_index: int) -> HeroState:
	return heroes[hero_index] if hero_index >= 0 and hero_index < heroes.size() else null


func _is_living_enemy(enemy_index: int) -> bool:
	return enemy_index >= 0 and enemy_index < enemies.size() and enemies[enemy_index].is_alive()


func _all_heroes_done() -> bool:
	for hero: HeroState in heroes:
		if hero.is_alive() and not hero.ended_turn:
			return false
	return true


func _all_combatants() -> Array[Combatant]:
	var out: Array[Combatant] = []
	for hero: HeroState in heroes:
		out.append(hero)
	for enemy: EnemyState in enemies:
		out.append(enemy)
	return out


## Extra Energy per turn from statuses (energy_per_turn_bonus x stacks).
func _energy_bonus(combatant: Combatant) -> int:
	var total: int = 0
	for status_key: Variant in combatant.statuses:
		var status_def: StatusDef = db.statuses.get(StringName(str(status_key)))
		if status_def != null:
			total += status_def.energy_per_turn_bonus * combatant.stacks(status_def.id)
	return total


## Sum of per-stack flat bonuses: hits (Focus, Bravado) or Cool Head (Steady).
func _flat_bonus(combatant: Combatant, for_hits: bool) -> int:
	var total: int = 0
	for status_key: Variant in combatant.statuses:
		var status_def: StatusDef = db.statuses.get(StringName(str(status_key)))
		if status_def == null:
			continue
		var per_stack := status_def.progress_bonus_per_stack if for_hits else status_def.cool_head_bonus_per_stack
		total += per_stack * combatant.stacks(status_def.id)
	return total


## Product of multipliers from statuses with stacks: "outgoing", "incoming" or "cool_head".
func _multiplier(combatant: Combatant, kind: StringName) -> float:
	var product: float = 1.0
	for status_key: Variant in combatant.statuses:
		var status_def: StatusDef = db.statuses.get(StringName(str(status_key)))
		if status_def == null or combatant.stacks(status_def.id) <= 0:
			continue
		match kind:
			&"outgoing":
				product *= status_def.outgoing_mult
			&"incoming":
				product *= status_def.incoming_mult
			&"cool_head":
				product *= status_def.cool_head_mult
	return product


func _new_card(entry: StringName) -> CardInstance:
	var card_def := db.card_def(entry)
	assert(card_def != null, "Unknown card: %s" % entry)
	var card := CardInstance.new(_next_card_uid, card_def)
	_next_card_uid += 1
	return card


func _emit(type: StringName, data: Dictionary) -> void:
	_events.append(CombatEvent.new(type, data))

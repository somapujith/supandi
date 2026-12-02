class_name RunEngine
extends RefCounted
## Runs one run by spec 13 and 16.5: the act map, Jobs, rewards, Tea Breaks, Supply Rooms,
## Office Gossip and Bonus rooms. Headless: no scene tree.
## The UI calls the commands and animates from take_events(). During a fight it drives `combat`
## (a normal CombatEngine) and calls finish_combat() once combat.is_over().
## Commands return OK (an empty StringName) or an error code, and change nothing on error.
## All run state lives in the public fields below, so a save can read and restore it.

enum Phase { MAP, COMBAT, REWARDS, TEA_BREAK, SUPPLY_ROOM, GOSSIP, WON, LOST }

const OK := &""
const ERR_WRONG_PHASE := &"wrong_phase"
const ERR_BAD_NODE := &"bad_node"
const ERR_BAD_HERO := &"bad_hero"
const ERR_BAD_INDEX := &"bad_index"
const ERR_NOT_ENOUGH_PAY := &"not_enough_pay"
const ERR_ALREADY_DONE := &"already_done"
const ERR_NO_SLOT := &"no_free_slot"
const ERR_COMBAT_NOT_OVER := &"combat_not_over"
const ERR_REQUIREMENT := &"requirement_not_met"

## Card rarities never offered as rewards, in the shop or by events.
const UNOFFERED_RARITIES: Array[StringName] = [&"starter", &"special"]
## Encounter tier whose rarity weights the shop uses ("Job weights", spec 13.5).
const SHOP_WEIGHT_TIER := &"normal"
## Encounter tier whose rewards include a Perk (spec 13.4).
const PERK_REWARD_TIER := &"hard"

var db: ContentDb
var rng: RngService
var seed_value: int = 0
var act: int = 1
var act_map: ActMap
## The node the team is in; -1 before the first move.
var current_node: int = -1
## Every node entered this act, in order (for the map's visited path).
var visited_nodes: Array[int] = []
var heroes: Array[RunHero] = []
var pay: int = 0
var perks: Array[StringName] = []
var phase: Phase = Phase.MAP
## The fight in progress, or null outside fights.
var combat: CombatEngine = null
## The encounter being fought (or just won, while rewards are open).
var current_encounter: StringName = &""
## The last normal encounter fought, so the next Job picks a different one.
var last_normal_encounter: StringName = &""
## combat.heroes[i] is heroes[combat_heroes[i]] (heroes who are out do not fight).
var combat_heroes: Array[int] = []
## RNG state just before the current fight was built, so a loaded save can replay the fight (spec 16.5).
var combat_rng_state: Dictionary = {}
var rewards: RunRewards = null
var shop: ShopStock = null
var current_event: StringName = &""
var seen_events: Array[StringName] = []
## Card removals bought this run; each one raises the next removal price.
var removal_uses: int = 0
## Hero indices that have already chosen at the current Tea Break.
var tea_break_done: Array[int] = []

var _events: Array[RunEvent] = []


## A new run. Without prebuilt_map the act map comes from MapGenerator (stream "map").
func _init(content: ContentDb, run_seed: int, hero_ids: Array[StringName], prebuilt_map: ActMap = null) -> void:
	db = content
	seed_value = run_seed
	rng = RngService.new(run_seed)
	pay = int(db.run_config.get("starting_pay", 0))
	for hero_id: StringName in hero_ids:
		assert(db.heroes.has(hero_id), "Unknown hero: %s" % hero_id)
		heroes.append(RunHero.create(db, hero_id))
	if prebuilt_map != null:
		act_map = prebuilt_map
		act = prebuilt_map.act
	else:
		act_map = MapGenerator.generate(db, rng, act)
	_emit(&"run_started", {
		"seed": seed_value, "act": act, "pay": pay,
		"heroes": heroes.map(func(h: RunHero) -> String: return String(h.hero_id)),
	})


# ================================================================ map

## Nodes the team may enter now (MAP phase only): floor-1 nodes before the first move.
func available_nodes() -> Array[MapNode]:
	if phase != Phase.MAP:
		var none: Array[MapNode] = []
		return none
	return act_map.next_nodes(current_node)


## Enters a room: a fight starts `combat`; Tea Break, Supply Room and Gossip open their state;
## a Bonus grants a random Perk and stays on the map.
func choose_node(node_id: int) -> StringName:
	if phase != Phase.MAP:
		return ERR_WRONG_PHASE
	var target: MapNode = null
	for map_node: MapNode in available_nodes():
		if map_node.id == node_id:
			target = map_node
	if target == null:
		return ERR_BAD_NODE
	var tier := _fight_tier(target.type)
	if tier != &"" and _encounter_pool(tier).is_empty():
		return ERR_BAD_NODE

	current_node = node_id
	visited_nodes.append(node_id)
	_emit(&"node_entered", {"node": node_id, "type": String(target.type), "floor": target.floor_number})
	if tier != &"":
		_start_fight(tier)
		return OK
	match target.type:
		&"tea_break":
			tea_break_done.clear()
			_set_phase(Phase.TEA_BREAK)
		&"supply_room":
			_roll_shop()
			_set_phase(Phase.SUPPLY_ROOM)
		&"gossip":
			_start_gossip()
		&"bonus":
			var perk_id := random_unowned_perk(&"loot")
			if perk_id != &"":
				gain_perk(perk_id, &"bonus")
	return OK


# ================================================================ fights

## Ends the fight once combat.is_over(): Job Security and Snacks go back to the heroes.
## A lost fight (or every hero out) loses the run; a won one opens the rewards.
func finish_combat() -> StringName:
	if phase != Phase.COMBAT:
		return ERR_WRONG_PHASE
	if combat == null or not combat.is_over():
		return ERR_COMBAT_NOT_OVER
	var won := combat.phase == CombatEngine.Phase.WON
	for i: int in combat.heroes.size():
		var hero_index := combat_heroes[i]
		var state := combat.heroes[i]
		set_job_security(hero_index, state.hp, &"combat")
		if heroes[hero_index].snacks != state.snacks:
			heroes[hero_index].snacks = state.snacks.duplicate()
			_emit(&"snacks_changed", {"hero": hero_index, "snacks": _strings(heroes[hero_index].snacks)})
	combat = null
	combat_heroes.clear()
	combat_rng_state = {}
	_emit(&"combat_finished", {"encounter": String(current_encounter), "won": won})
	if not won or living_hero_indices().is_empty():
		_lose()
		return OK
	_heal_after_job()
	_roll_rewards(db.encounters[current_encounter].tier)
	_set_phase(Phase.REWARDS)
	return OK


## Builds the fight in progress again from its start, for a save loaded mid-fight (spec 16.5): the
## RNG goes back to combat_rng_state, so the fight plays out exactly as it did. RunSave calls this
## after restoring the run's fields. Emits the events of a fight start, like entering the node did.
func restart_combat() -> StringName:
	if phase != Phase.COMBAT:
		return ERR_WRONG_PHASE
	if combat_rng_state.is_empty() or not db.encounters.has(current_encounter):
		return ERR_REQUIREMENT
	rng.set_state(combat_rng_state)
	_begin_combat()
	return OK


# ================================================================ rewards

func claim_pay() -> StringName:
	if phase != Phase.REWARDS:
		return ERR_WRONG_PHASE
	if rewards.pay_claimed:
		return ERR_ALREADY_DONE
	rewards.pay_claimed = true
	_emit(&"reward_claimed", {"kind": "pay", "amount": rewards.pay})
	change_pay(rewards.pay, &"reward")
	return OK


func claim_snack(hero_index: int) -> StringName:
	if phase != Phase.REWARDS:
		return ERR_WRONG_PHASE
	if not _is_living_hero(hero_index):
		return ERR_BAD_HERO
	if rewards.snack_claimed[hero_index]:
		return ERR_ALREADY_DONE
	if rewards.snacks[hero_index] == &"":
		return ERR_BAD_INDEX
	if not has_free_slot(hero_index):
		return ERR_NO_SLOT
	rewards.snack_claimed[hero_index] = true
	_emit(&"reward_claimed", {"kind": "snack", "hero": hero_index, "snack": String(rewards.snacks[hero_index])})
	give_snack(hero_index, rewards.snacks[hero_index], &"reward")
	return OK


func claim_perk() -> StringName:
	if phase != Phase.REWARDS:
		return ERR_WRONG_PHASE
	if rewards.perk_claimed or perks.has(rewards.perk):
		return ERR_ALREADY_DONE
	if rewards.perk == &"":
		return ERR_BAD_INDEX
	rewards.perk_claimed = true
	_emit(&"reward_claimed", {"kind": "perk", "perk": String(rewards.perk)})
	gain_perk(rewards.perk, &"reward")
	return OK


## Takes one of the cards offered to a hero. Each hero takes one card or skips.
func pick_card(hero_index: int, offer_index: int) -> StringName:
	if phase != Phase.REWARDS:
		return ERR_WRONG_PHASE
	if not _is_living_hero(hero_index):
		return ERR_BAD_HERO
	if rewards.card_done[hero_index]:
		return ERR_ALREADY_DONE
	var offers := rewards.offers(hero_index)
	if offer_index < 0 or offer_index >= offers.size():
		return ERR_BAD_INDEX
	rewards.card_done[hero_index] = true
	_emit(&"reward_claimed", {"kind": "card", "hero": hero_index, "card": String(offers[offer_index])})
	add_card(hero_index, offers[offer_index], &"reward")
	return OK


func skip_card(hero_index: int) -> StringName:
	if phase != Phase.REWARDS:
		return ERR_WRONG_PHASE
	if not _is_living_hero(hero_index):
		return ERR_BAD_HERO
	if rewards.card_done[hero_index]:
		return ERR_ALREADY_DONE
	rewards.card_done[hero_index] = true
	_emit(&"card_skipped", {"hero": hero_index})
	return OK


## Leaves the rewards (anything unclaimed is lost): back to the map, or the run is won after the Boss Job.
func leave_rewards() -> StringName:
	if phase != Phase.REWARDS:
		return ERR_WRONG_PHASE
	rewards = null
	current_encounter = &""
	_emit(&"rewards_left", {})
	if _is_boss_node():
		_win()
	else:
		_set_phase(Phase.MAP)
	return OK


# ================================================================ Tea Break

## Recovers a percent of max Job Security, rounded down (spec 13.3).
func rest(hero_index: int) -> StringName:
	var error := _check_tea_break_hero(hero_index)
	if error != OK:
		return error
	var hero := heroes[hero_index]
	var amount := percent_of(hero.max_job_security, int(db.run_config.get("tea_break_heal_percent", 0)))
	tea_break_done.append(hero_index)
	_emit(&"rested", {"hero": hero_index, "amount": amount})
	heal_hero(hero_index, amount, &"rest")
	_end_tea_break_if_done()
	return OK


func upgrade_card(hero_index: int, deck_index: int) -> StringName:
	var error := _check_tea_break_hero(hero_index)
	if error != OK:
		return error
	var hero := heroes[hero_index]
	if deck_index < 0 or deck_index >= hero.deck.size():
		return ERR_BAD_INDEX
	if not can_upgrade(hero_index, deck_index):
		return ERR_REQUIREMENT
	tea_break_done.append(hero_index)
	upgrade_deck_card(hero_index, deck_index, &"tea_break")
	_end_tea_break_if_done()
	return OK


# ================================================================ Supply Room

func buy_card(stock_index: int, hero_index: int) -> StringName:
	if phase != Phase.SUPPLY_ROOM:
		return ERR_WRONG_PHASE
	if stock_index < 0 or stock_index >= shop.cards.size():
		return ERR_BAD_INDEX
	var item := shop.cards[stock_index]
	if item.sold:
		return ERR_ALREADY_DONE
	if not _is_living_hero(hero_index) or db.card_def(item.id).hero != heroes[hero_index].hero_id:
		return ERR_BAD_HERO
	if pay < item.price:
		return ERR_NOT_ENOUGH_PAY
	item.sold = true
	_emit(&"item_bought", {"kind": "card", "index": stock_index, "id": String(item.id), "price": item.price, "hero": hero_index})
	change_pay(-item.price, &"shop")
	add_card(hero_index, item.id, &"shop")
	return OK


func buy_perk(stock_index: int) -> StringName:
	if phase != Phase.SUPPLY_ROOM:
		return ERR_WRONG_PHASE
	if stock_index < 0 or stock_index >= shop.perks.size():
		return ERR_BAD_INDEX
	var item := shop.perks[stock_index]
	if item.sold or perks.has(item.id):
		return ERR_ALREADY_DONE
	if pay < item.price:
		return ERR_NOT_ENOUGH_PAY
	item.sold = true
	_emit(&"item_bought", {"kind": "perk", "index": stock_index, "id": String(item.id), "price": item.price})
	change_pay(-item.price, &"shop")
	gain_perk(item.id, &"shop")
	return OK


func buy_snack(stock_index: int, hero_index: int) -> StringName:
	if phase != Phase.SUPPLY_ROOM:
		return ERR_WRONG_PHASE
	if stock_index < 0 or stock_index >= shop.snacks.size():
		return ERR_BAD_INDEX
	var item := shop.snacks[stock_index]
	if item.sold:
		return ERR_ALREADY_DONE
	if not _is_living_hero(hero_index):
		return ERR_BAD_HERO
	if not has_free_slot(hero_index):
		return ERR_NO_SLOT
	if pay < item.price:
		return ERR_NOT_ENOUGH_PAY
	item.sold = true
	_emit(&"item_bought", {"kind": "snack", "index": stock_index, "id": String(item.id), "price": item.price, "hero": hero_index})
	change_pay(-item.price, &"shop")
	give_snack(hero_index, item.id, &"shop")
	return OK


## Pays to remove one card from a hero's deck. Once per Supply Room; each use raises the next price.
func remove_card(hero_index: int, deck_index: int) -> StringName:
	if phase != Phase.SUPPLY_ROOM:
		return ERR_WRONG_PHASE
	if shop.removal_used:
		return ERR_ALREADY_DONE
	if not _is_living_hero(hero_index):
		return ERR_BAD_HERO
	if deck_index < 0 or deck_index >= heroes[hero_index].deck.size():
		return ERR_BAD_INDEX
	if pay < shop.removal_price:
		return ERR_NOT_ENOUGH_PAY
	shop.removal_used = true
	removal_uses += 1
	_emit(&"item_bought", {"kind": "removal", "price": shop.removal_price, "hero": hero_index})
	change_pay(-shop.removal_price, &"shop")
	remove_deck_card(hero_index, deck_index, &"shop")
	return OK


func leave_shop() -> StringName:
	if phase != Phase.SUPPLY_ROOM:
		return ERR_WRONG_PHASE
	shop = null
	_emit(&"shop_left", {})
	_set_phase(Phase.MAP)
	return OK


# ================================================================ Office Gossip

func choose_option(option_index: int) -> StringName:
	if phase != Phase.GOSSIP:
		return ERR_WRONG_PHASE
	var event_def: EventDef = db.events[current_event]
	if option_index < 0 or option_index >= event_def.options.size():
		return ERR_BAD_INDEX
	var option := event_def.options[option_index]
	if pay < option.min_pay:
		return ERR_REQUIREMENT
	_emit(&"option_chosen", {"event": String(current_event), "option": option_index})
	RunEffects.apply(self, option.effects)
	current_event = &""
	if living_hero_indices().is_empty():
		_lose()
	else:
		_set_phase(Phase.MAP)
	return OK


## True when the option exists and its requirement (min Pay) is met. Changes nothing.
func can_choose_option(option_index: int) -> bool:
	if phase != Phase.GOSSIP:
		return false
	var event_def: EventDef = db.events.get(current_event)
	if event_def == null or option_index < 0 or option_index >= event_def.options.size():
		return false
	return pay >= event_def.options[option_index].min_pay


# ================================================================ queries

## Returns and clears the events produced since the last call.
func take_events() -> Array[RunEvent]:
	var out := _events.duplicate()
	_events.clear()
	return out


func is_over() -> bool:
	return phase == Phase.WON or phase == Phase.LOST


func living_hero_indices() -> Array[int]:
	var out: Array[int] = []
	for i: int in heroes.size():
		if not heroes[i].is_out():
			out.append(i)
	return out


func has_free_slot(hero_index: int) -> bool:
	return heroes[hero_index].snacks.size() < int(db.run_config.get("snack_slots", 0))


func can_upgrade(hero_index: int, deck_index: int) -> bool:
	var card := db.card_def(heroes[hero_index].deck[deck_index])
	return card != null and card.can_upgrade()


## Deck indices of a hero's cards that can be upgraded.
func upgradable_indices(hero_index: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in heroes[hero_index].deck.size():
		if can_upgrade(hero_index, i):
			out.append(i)
	return out


## Statuses every hero gets at the start of a Job from the team's Perks: 1 stack per Perk.
func perk_statuses() -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for perk_id: StringName in perks:
		var perk: PerkDef = db.perks.get(perk_id)
		if perk != null and perk.status != &"":
			out[perk.status] = out.get(perk.status, 0) + 1
	return out


## Extra Pay from fights, in percent, summed over the team's Perks.
func pay_bonus_percent() -> int:
	var total: int = 0
	for perk_id: StringName in perks:
		var perk: PerkDef = db.perks.get(perk_id)
		if perk != null:
			total += perk.pay_bonus_percent
	return total


## The cards a hero can be offered: their own cards that are not starter or special.
func reward_pool(hero_id: StringName) -> Array[CardDef]:
	var out: Array[CardDef] = []
	for card: CardDef in db.cards_for_hero(hero_id):
		if not UNOFFERED_RARITIES.has(card.rarity) and card.type != &"mishap":
			out.append(card)
	return out


## value * percent / 100, rounded down.
static func percent_of(value: int, percent: int) -> int:
	return floori(float(value * percent) / 100.0)


# ================================================================ rules used by effects
# RunEffects and the commands above change run state only through these, so every change emits.

## Adds delta Pay (Pay never goes below 0). Returns the change actually made.
func change_pay(delta: int, reason: StringName) -> int:
	var before := pay
	pay = maxi(0, pay + delta)
	if pay != before:
		_emit(&"pay_changed", {"pay": pay, "delta": pay - before, "reason": String(reason)})
	return pay - before


## Sets a hero's Job Security, clamped to 0..max. At 0 the hero is out.
func set_job_security(hero_index: int, value: int, reason: StringName) -> void:
	var hero := heroes[hero_index]
	var before := hero.job_security
	hero.job_security = clampi(value, 0, hero.max_job_security)
	if hero.job_security == before:
		return
	_emit(&"job_security_changed", {
		"hero": hero_index, "job_security": hero.job_security, "max_job_security": hero.max_job_security,
		"delta": hero.job_security - before, "reason": String(reason),
	})
	if hero.is_out():
		_emit(&"hero_out", {"hero": hero_index})


func heal_hero(hero_index: int, amount: int, reason: StringName) -> void:
	set_job_security(hero_index, heroes[hero_index].job_security + maxi(0, amount), reason)


## Raises max Job Security, and Job Security by the same amount.
func raise_max_job_security(hero_index: int, amount: int, reason: StringName) -> void:
	var hero := heroes[hero_index]
	hero.max_job_security += amount
	hero.job_security = clampi(hero.job_security + amount, 0, hero.max_job_security)
	_emit(&"job_security_changed", {
		"hero": hero_index, "job_security": hero.job_security, "max_job_security": hero.max_job_security,
		"delta": amount, "max_delta": amount, "reason": String(reason),
	})


func add_card(hero_index: int, entry: StringName, source: StringName) -> void:
	var hero := heroes[hero_index]
	hero.deck.append(entry)
	_emit(&"card_added", {"hero": hero_index, "card": String(entry), "index": hero.deck.size() - 1, "source": String(source)})


func remove_deck_card(hero_index: int, deck_index: int, reason: StringName) -> void:
	var hero := heroes[hero_index]
	var entry := hero.deck[deck_index]
	hero.deck.remove_at(deck_index)
	_emit(&"card_removed", {"hero": hero_index, "card": String(entry), "index": deck_index, "reason": String(reason)})


func upgrade_deck_card(hero_index: int, deck_index: int, reason: StringName) -> void:
	var hero := heroes[hero_index]
	var before := hero.deck[deck_index]
	hero.deck[deck_index] = StringName(String(before) + "+")
	_emit(&"card_upgraded", {
		"hero": hero_index, "index": deck_index, "from": String(before),
		"card": String(hero.deck[deck_index]), "reason": String(reason),
	})


## Adds a Perk the team does not own yet. Returns false when it was already owned.
func gain_perk(perk_id: StringName, source: StringName) -> bool:
	if perks.has(perk_id) or not db.perks.has(perk_id):
		return false
	perks.append(perk_id)
	_emit(&"perk_gained", {"perk": String(perk_id), "source": String(source)})
	return true


## Puts a Snack in a hero's free slot. Returns false when every slot is full.
func give_snack(hero_index: int, snack_id: StringName, source: StringName) -> bool:
	if not has_free_slot(hero_index):
		return false
	var hero := heroes[hero_index]
	hero.snacks.append(snack_id)
	_emit(&"snack_gained", {"hero": hero_index, "snack": String(snack_id), "slot": hero.snacks.size() - 1, "source": String(source)})
	return true


## count different cards from a hero's pool. Each card's rarity is rolled with weights (rarity
## name to weight) on stream "card_rewards"; rarities with no cards left are skipped, and when no
## weighted rarity has cards left any remaining card can be picked.
func roll_cards(hero_index: int, weights: Dictionary, count: int) -> Array[StringName]:
	var remaining := reward_pool(heroes[hero_index].hero_id)
	var out: Array[StringName] = []
	while out.size() < count and not remaining.is_empty():
		var rarities: Array[StringName] = []
		var rarity_weights: Array[int] = []
		for key: Variant in weights:
			var rarity := StringName(str(key))
			if not _of_rarity(remaining, rarity).is_empty():
				rarities.append(rarity)
				rarity_weights.append(int(weights[key]))
		var picked := rng.weighted_index(&"card_rewards", rarity_weights)
		var candidates: Array[CardDef] = remaining if picked < 0 else _of_rarity(remaining, rarities[picked])
		var card := candidates[rng.pick_index(&"card_rewards", candidates.size())]
		remaining.erase(card)
		out.append(card.id)
	return out


## A random card of a rarity from a hero's pool (any pool card when none has that rarity), or &"".
func random_card_of_rarity(hero_index: int, rarity: StringName, stream: StringName) -> StringName:
	var pool := reward_pool(heroes[hero_index].hero_id)
	var candidates := _of_rarity(pool, rarity)
	if candidates.is_empty():
		candidates = pool
	var picked := rng.pick_index(stream, candidates.size())
	return candidates[picked].id if picked >= 0 else &""


## A random Perk the team does not own, or &"" when it owns them all.
func random_unowned_perk(stream: StringName) -> StringName:
	var candidates := _unowned_perks()
	var picked := rng.pick_index(stream, candidates.size())
	return candidates[picked] if picked >= 0 else &""


func random_snack(stream: StringName) -> StringName:
	var candidates := _all_snacks()
	var picked := rng.pick_index(stream, candidates.size())
	return candidates[picked] if picked >= 0 else &""


# ================================================================ room setup

## Picks the encounter (stream "encounters") and starts the fight.
func _start_fight(tier: StringName) -> void:
	var pool := _encounter_pool(tier)
	if tier == &"normal" and pool.size() > 1:
		pool.erase(last_normal_encounter)
	current_encounter = pool[rng.pick_index(&"encounters", pool.size())]
	if tier == &"normal":
		last_normal_encounter = current_encounter
	combat_rng_state = rng.get_state()
	_begin_combat()
	_set_phase(Phase.COMBAT)


## Builds `combat` for current_encounter from the living heroes. Also used to replay a fight from a save.
func _begin_combat() -> void:
	var encounter: EncounterDef = db.encounters[current_encounter]
	var statuses := perk_statuses()
	var loadouts: Array[HeroLoadout] = []
	combat_heroes.clear()
	for i: int in living_hero_indices():
		loadouts.append(heroes[i].to_loadout(statuses))
		combat_heroes.append(i)
	_emit(&"combat_started", {
		"encounter": String(current_encounter), "tier": String(encounter.tier),
		"enemies": _strings(encounter.enemies), "heroes": combat_heroes.duplicate(),
	})
	combat = CombatEngine.new(db, rng)
	combat.start(loadouts, encounter.enemies)


func _encounter_pool(tier: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for encounter: EncounterDef in db.encounters.values():
		if encounter.act == act and encounter.tier == tier:
			out.append(encounter.id)
	return out


func _heal_after_job() -> void:
	var total: int = 0
	for perk_id: StringName in perks:
		var perk: PerkDef = db.perks.get(perk_id)
		if perk != null:
			total += perk.heal_after_job
	if total <= 0:
		return
	for i: int in living_hero_indices():
		heal_hero(i, total, &"perk")


## Rolls the rewards of a won fight (spec 13.4): Pay and Snacks on "loot", cards on "card_rewards".
func _roll_rewards(tier: StringName) -> void:
	var config := _dict(db.run_config.get("rewards", {}))
	rewards = RunRewards.new()
	rewards.tier = tier
	var pay_range := _range(_dict(config.get("pay", {})).get(String(tier), []))
	var base := rng.range_int(&"loot", pay_range.x, pay_range.y)
	rewards.pay = base + percent_of(base, pay_bonus_percent())

	var weights := _dict(_dict(config.get("rarity_weights", {})).get(String(tier), {}))
	var choices := int(config.get("card_choices", 0))
	for i: int in heroes.size():
		var offers: Array[StringName] = []
		if not heroes[i].is_out():
			offers = roll_cards(i, weights, choices)
		rewards.card_offers.append(offers)
		rewards.card_done.append(heroes[i].is_out())

	var snack_chance := int(config.get("snack_chance_percent", 0))
	for i: int in heroes.size():
		var snack_id: StringName = &""
		if not heroes[i].is_out() and has_free_slot(i) and rng.range_int(&"loot", 0, 99) < snack_chance:
			snack_id = random_snack(&"loot")
		rewards.snacks.append(snack_id)
		rewards.snack_claimed.append(false)

	if tier == PERK_REWARD_TIER:
		rewards.perk = random_unowned_perk(&"loot")
	_emit(&"rewards_rolled", rewards.to_dict())


## Rolls the Supply Room stock (spec 13.5): cards on "card_rewards", everything else on "loot".
func _roll_shop() -> void:
	var config := _dict(db.run_config.get("shop", {}))
	var rewards_config := _dict(db.run_config.get("rewards", {}))
	shop = ShopStock.new()
	var weights := _dict(_dict(rewards_config.get("rarity_weights", {})).get(String(SHOP_WEIGHT_TIER), {}))
	var card_prices := _dict(config.get("card_prices", {}))
	for i: int in living_hero_indices():
		for card_id: StringName in roll_cards(i, weights, int(config.get("cards", 0))):
			var item := ShopStock.Item.new()
			item.id = card_id
			item.hero = i
			var price_range := _range(card_prices.get(String(db.card_def(card_id).rarity), []))
			item.price = rng.range_int(&"loot", price_range.x, price_range.y)
			shop.cards.append(item)

	var variance := int(config.get("item_price_variance_percent", 0))
	var perk_pool := _unowned_perks()
	for i: int in int(config.get("perks", 0)):
		var picked := rng.pick_index(&"loot", perk_pool.size())
		if picked < 0:
			break
		var perk_item := ShopStock.Item.new()
		perk_item.id = perk_pool[picked]
		perk_pool.remove_at(picked)
		perk_item.price = _vary_price(db.perks[perk_item.id].price, variance)
		shop.perks.append(perk_item)

	var snack_pool := _all_snacks()
	for i: int in int(config.get("snacks", 0)):
		var picked := rng.pick_index(&"loot", snack_pool.size())
		if picked < 0:
			break
		var snack_item := ShopStock.Item.new()
		snack_item.id = snack_pool[picked]
		snack_pool.remove_at(picked)
		snack_item.price = _vary_price(db.snacks[snack_item.id].price, variance)
		shop.snacks.append(snack_item)

	shop.removal_price = int(config.get("removal_price", 0)) + removal_uses * int(config.get("removal_price_step", 0))
	_emit(&"shop_rolled", shop.to_dict())


## Picks an event of this act not seen this run (stream "events"). With none left the room is empty.
func _start_gossip() -> void:
	var pool: Array[StringName] = []
	for event_def: EventDef in db.events.values():
		if event_def.act == act and not seen_events.has(event_def.id):
			pool.append(event_def.id)
	if pool.is_empty():
		# Every event of this act has been seen: allow repeats rather than an empty room (spec 13.6).
		for event_def: EventDef in db.events.values():
			if event_def.act == act:
				pool.append(event_def.id)
	if pool.is_empty():
		_emit(&"event_skipped", {"reason": "no_events_for_act"})
		return
	current_event = pool[rng.pick_index(&"events", pool.size())]
	seen_events.append(current_event)
	_emit(&"event_started", {"event": String(current_event)})
	_set_phase(Phase.GOSSIP)


# ================================================================ helpers

func _check_tea_break_hero(hero_index: int) -> StringName:
	if phase != Phase.TEA_BREAK:
		return ERR_WRONG_PHASE
	if not _is_living_hero(hero_index):
		return ERR_BAD_HERO
	if tea_break_done.has(hero_index):
		return ERR_ALREADY_DONE
	return OK


func _end_tea_break_if_done() -> void:
	for i: int in living_hero_indices():
		if not tea_break_done.has(i):
			return
	tea_break_done.clear()
	_set_phase(Phase.MAP)


func _is_living_hero(hero_index: int) -> bool:
	return hero_index >= 0 and hero_index < heroes.size() and not heroes[hero_index].is_out()


func _is_boss_node() -> bool:
	var map_node := act_map.node(current_node)
	return current_node == act_map.boss_node_id or (map_node != null and map_node.type == &"boss")


## Encounter tier of a fight node type, or &"" when the node is not a fight.
static func _fight_tier(node_type: StringName) -> StringName:
	match node_type:
		&"job":
			return &"normal"
		&"hard_job":
			return &"hard"
		&"boss":
			return &"boss"
	return &""


func _unowned_perks() -> Array[StringName]:
	var out: Array[StringName] = []
	for perk_id: StringName in db.perks:
		if not perks.has(perk_id):
			out.append(perk_id)
	return out


func _all_snacks() -> Array[StringName]:
	var out: Array[StringName] = []
	for snack_id: StringName in db.snacks:
		out.append(snack_id)
	return out


func _of_rarity(cards: Array[CardDef], rarity: StringName) -> Array[CardDef]:
	var out: Array[CardDef] = []
	for card: CardDef in cards:
		if card.rarity == rarity:
			out.append(card)
	return out


## A data price moved by up to variance percent either way (stream "loot").
func _vary_price(price: int, variance: int) -> int:
	var spread := percent_of(price, variance)
	return rng.range_int(&"loot", price - spread, price + spread)


func _win() -> void:
	_set_phase(Phase.WON)
	_emit(&"run_won", {"pay": pay, "node": current_node})


func _lose() -> void:
	_set_phase(Phase.LOST)
	_emit(&"run_lost", {"node": current_node})


func _set_phase(new_phase: Phase) -> void:
	if phase == new_phase:
		return
	phase = new_phase
	_emit(&"phase_changed", {"phase": int(new_phase), "name": str(Phase.find_key(new_phase))})


func _emit(type: StringName, data: Dictionary) -> void:
	_events.append(RunEvent.new(type, data))


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


## A [min, max] pair from config JSON. Missing or malformed gives (0, 0).
static func _range(value: Variant) -> Vector2i:
	if value is Array and (value as Array).size() >= 2:
		return Vector2i(int(value[0]), int(value[1]))
	return Vector2i.ZERO


static func _strings(names: Array[StringName]) -> Array[String]:
	var out: Array[String] = []
	for item: StringName in names:
		out.append(String(item))
	return out

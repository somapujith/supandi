extends GutTest
## Turn flow and commands (spec 5 and 6): command errors, energy, Cool Head, drawing,
## end of turn, keywords, win and loss, and the card-count invariant.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
## Test-fixture enemies (tests/fixtures/data): dummy has 999 Trouble, glass_dummy 10,
## poke_dummy makes 5 Pressure every turn.
const DUMMY_TROUBLE := 999
const POKE := 5


# ================================================================ helpers

## A card's rules as loaded. Tuning numbers are read from the data, so rebalancing it does not break the tests.
func _def(card_id: String) -> CardDef:
	return Fixture.db().card_def(StringName(card_id))


func _amount(card_id: String, effect_index: int = 0) -> int:
	return int(_def(card_id).effects[effect_index]["amount"])


func _energy_per_turn() -> int:
	return Fixture.db().config_int("energy_per_turn")


func _hand_size() -> int:
	return Fixture.db().config_int("hand_size")


func _max_hand_size() -> int:
	return Fixture.db().config_int("max_hand_size")


func _sorry_max() -> int:
	return Fixture.db().config_int("sorry_meter_max")


func _helper_job_security() -> int:
	var helper: HeroDef = Fixture.db().heroes[&"helper"]
	return helper.job_security


## A deck of this many copies of one card.
func _deck_of(card_id: String, size: int) -> Array:
	var deck: Array = []
	for i: int in size:
		deck.append(card_id)
	return deck


func _uids(pile: Array[CardInstance]) -> Array[int]:
	var out: Array[int] = []
	for card: CardInstance in pile:
		out.append(card.uid)
	return out


## Everything a command could change, as plain values.
func _snapshot(combat: CombatEngine) -> Dictionary:
	var heroes: Array[Dictionary] = []
	for hero: HeroState in combat.heroes:
		heroes.append({
			"hp": hero.hp, "energy": hero.energy, "cool_head": hero.cool_head, "sorry": hero.sorry,
			"ended_turn": hero.ended_turn, "statuses": hero.statuses.duplicate(),
			"hand": _uids(hero.hand), "draw": _uids(hero.draw_pile), "discard": _uids(hero.discard_pile),
			"exhaust": _uids(hero.exhaust_pile), "powers": _uids(hero.powers_played),
			"cards_created": hero.cards_created, "schemes": hero.schemes.size(),
		})
	var enemies: Array[Dictionary] = []
	for enemy: EnemyState in combat.enemies:
		enemies.append({
			"hp": enemy.hp, "cool_head": enemy.cool_head, "statuses": enemy.statuses.duplicate(),
			"demand": enemy.demand.move.id if enemy.demand != null else &"",
			"cancelled": enemy.demand.cancelled if enemy.demand != null else false,
		})
	return {"phase": combat.phase, "turn": combat.turn_number, "heroes": heroes, "enemies": enemies}


## A rejected command returns the expected error, changes no state and emits no events.
## Call combat.take_events() before taking the snapshot.
func _assert_rejected(combat: CombatEngine, before: Dictionary, got: StringName, expected: StringName, text: String) -> void:
	assert_eq(got, expected, text)
	assert_eq(_snapshot(combat), before, text + ": state unchanged")
	assert_eq(combat.take_events().size(), 0, text + ": no events")


func _total_cards(hero: HeroState) -> int:
	return hero.draw_pile.size() + hero.hand.size() + hero.discard_pile.size() \
		+ hero.exhaust_pile.size() + hero.powers_played.size()


# ================================================================ command errors

func test_commands_before_start_are_wrong_phase() -> void:
	var combat := CombatEngine.new(Fixture.db(), RngService.new(11))
	assert_eq(combat.phase, CombatEngine.Phase.SETUP)
	assert_eq(combat.play_card(0, 1, 0), CombatEngine.ERR_WRONG_PHASE)
	assert_eq(combat.end_turn(0), CombatEngine.ERR_WRONG_PHASE)
	assert_eq(combat.say_sorry(0, 0), CombatEngine.ERR_WRONG_PHASE)
	assert_eq(combat.phase, CombatEngine.Phase.SETUP)
	assert_eq(combat.take_events().size(), 0)


func test_commands_during_enemy_phase_are_wrong_phase() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 12)
	var hero := combat.heroes[0]
	hero.sorry = _sorry_max()
	var card := hero.hand[0]
	combat.phase = CombatEngine.Phase.ENEMY_TURN
	combat.take_events()
	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, card.uid, 0), CombatEngine.ERR_WRONG_PHASE, "play_card")
	_assert_rejected(combat, before, combat.end_turn(0), CombatEngine.ERR_WRONG_PHASE, "end_turn")
	_assert_rejected(combat, before, combat.say_sorry(0, 0), CombatEngine.ERR_WRONG_PHASE, "say_sorry")


func test_bad_hero_index_is_rejected() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 13)
	var card := combat.heroes[0].hand[0]
	combat.take_events()
	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(1, card.uid, 0), CombatEngine.ERR_BAD_HERO, "index past the end")
	_assert_rejected(combat, before, combat.play_card(-1, card.uid, 0), CombatEngine.ERR_BAD_HERO, "negative index")
	_assert_rejected(combat, before, combat.end_turn(1), CombatEngine.ERR_BAD_HERO, "end_turn bad index")
	_assert_rejected(combat, before, combat.say_sorry(-1, 0), CombatEngine.ERR_BAD_HERO, "say_sorry bad index")


func test_out_hero_cannot_act() -> void:
	var combat := Fixture.engine(["helper", "helper"], ["dummy"], 14)
	var out_hero := combat.heroes[1]
	out_hero.hp = 0
	var card := out_hero.hand[0]
	combat.take_events()
	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(1, card.uid, 0), CombatEngine.ERR_BAD_HERO, "play_card by out hero")
	_assert_rejected(combat, before, combat.end_turn(1), CombatEngine.ERR_BAD_HERO, "end_turn by out hero")


func test_card_not_in_hand_is_rejected() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 15)
	var hero := combat.heroes[0]
	var in_draw_pile := hero.draw_pile[0]
	combat.take_events()
	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, in_draw_pile.uid, 0), CombatEngine.ERR_NOT_IN_HAND, "card in draw pile")
	_assert_rejected(combat, before, combat.play_card(0, 9999, 0), CombatEngine.ERR_NOT_IN_HAND, "unknown uid")


func test_unplayable_card_is_rejected() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 16)
	var big_mess := Fixture.give(combat, "mess")
	combat.take_events()
	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, big_mess.uid, 0), CombatEngine.ERR_UNPLAYABLE, "Big Mess with a target")
	_assert_rejected(combat, before, combat.play_card(0, big_mess.uid), CombatEngine.ERR_UNPLAYABLE, "Big Mess without a target")
	assert_true(combat.heroes[0].hand.has(big_mess), "Big Mess stays in hand")


func test_not_enough_energy_is_rejected() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 17)
	var hero := combat.heroes[0]
	var attack := Fixture.give(combat, "helper_get_to_it")
	var big_game := Fixture.give(combat, "hunter_big_game")
	hero.energy = big_game.def.cost - 1
	combat.take_events()
	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, big_game.uid, 0), CombatEngine.ERR_NO_ENERGY, "one Energy short of Big Game")
	hero.energy = attack.def.cost - 1
	before = _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, attack.uid, 0), CombatEngine.ERR_NO_ENERGY, "one Energy short of Get To It")
	assert_eq(hero.energy, attack.def.cost - 1)
	assert_true(hero.hand.has(attack))


func test_missing_or_dead_target_is_rejected() -> void:
	var combat := Fixture.engine(["helper"], ["glass_dummy", "dummy"], 18)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var first := Fixture.give(combat, "helper_get_to_it")
	var second := Fixture.give(combat, "helper_get_to_it")
	var third := Fixture.give(combat, "helper_get_to_it")
	# More Trouble than one Get To It and no more than two, and Energy for all three, whatever the tuning.
	var get_to_it := _amount("helper_get_to_it")
	combat.enemies[0].hp = clampi(combat.enemies[0].hp, get_to_it + 1, 2 * get_to_it)
	hero.energy = 3 * first.def.cost
	combat.take_events()
	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, first.uid), CombatEngine.ERR_BAD_TARGET, "no target")
	_assert_rejected(combat, before, combat.play_card(0, first.uid, -1), CombatEngine.ERR_BAD_TARGET, "target -1")
	_assert_rejected(combat, before, combat.play_card(0, first.uid, 2), CombatEngine.ERR_BAD_TARGET, "target past the end")

	assert_eq(combat.play_card(0, first.uid, 0), CombatEngine.OK)
	assert_eq(combat.play_card(0, second.uid, 0), CombatEngine.OK)
	assert_false(combat.enemies[0].is_alive(), "glass dummy is sorted")
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN, "the other enemy is still in")
	combat.take_events()
	before = _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, third.uid, 0), CombatEngine.ERR_BAD_TARGET, "sorted target")
	assert_eq(hero.energy, third.def.cost)
	assert_eq(combat.play_card(0, third.uid, 1), CombatEngine.OK, "a living target still works")


func test_commands_after_end_turn_are_rejected() -> void:
	var combat := Fixture.engine(["helper", "helper"], ["dummy"], 19)
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN, "hero 1 has not ended yet")
	assert_true(combat.heroes[0].ended_turn)
	var card := Fixture.give(combat, "helper_get_to_it", 0)
	combat.heroes[0].energy = _energy_per_turn()
	combat.heroes[0].sorry = _sorry_max()
	combat.take_events()
	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, card.uid, 0), CombatEngine.ERR_TURN_ENDED, "play_card")
	_assert_rejected(combat, before, combat.end_turn(0), CombatEngine.ERR_TURN_ENDED, "end_turn twice")
	_assert_rejected(combat, before, combat.say_sorry(0, 0), CombatEngine.ERR_TURN_ENDED, "say_sorry")
	var other_card := Fixture.give(combat, "helper_get_to_it", 1)
	assert_eq(combat.play_card(1, other_card.uid, 0), CombatEngine.OK, "the other hero can still act")


# ================================================================ turn start

func test_energy_is_set_to_energy_per_turn_each_turn() -> void:
	var energy := _energy_per_turn()
	var combat := Fixture.engine(["helper"], ["dummy"], 21)
	var hero := combat.heroes[0]
	assert_eq(hero.energy, energy)
	var card := Fixture.give(combat, "helper_get_to_it")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(hero.energy, energy - card.def.cost)
	combat.end_turn(0)
	assert_eq(hero.energy, energy, "spent Energy refills")
	hero.energy = 0
	combat.end_turn(0)
	assert_eq(hero.energy, energy, "empty Energy refills")
	hero.energy = energy + 4
	combat.end_turn(0)
	assert_eq(hero.energy, energy, "Energy is set to energy_per_turn, not added to")


func test_hero_cool_head_drops_to_zero_at_hero_turn_start() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 22)
	var hero := combat.heroes[0]
	var brace := Fixture.give(combat, "helper_brace")
	assert_eq(combat.play_card(0, brace.uid), CombatEngine.OK)
	assert_eq(hero.cool_head, _amount("helper_brace"))
	combat.end_turn(0)
	assert_eq(combat.turn_number, 2)
	assert_eq(hero.cool_head, 0, "unused Cool Head is gone next turn")


func test_enemy_cool_head_lasts_through_hero_turn() -> void:
	# Rival Clerk always opens with Gossip: Rattled on the hero and Cool Head on itself.
	var clerk_def: EnemyDef = Fixture.db().enemies[&"rival_clerk"]
	var gossip_cool_head: int = 0
	for effect: Dictionary in clerk_def.moves[&"gossip"].effects:
		if EffectData.op_of(effect) == &"cool_head":
			gossip_cool_head = int(effect["amount"])
	var get_to_it := _amount("helper_get_to_it")
	var combat := Fixture.engine(["helper"], ["rival_clerk"], 23)
	var clerk := combat.enemies[0]
	assert_eq(clerk.demand.move.id, &"gossip")
	combat.end_turn(0)
	assert_eq(combat.turn_number, 2)
	assert_eq(clerk.cool_head, gossip_cool_head, "Cool Head gained in its turn is still there in the hero turn")
	var trouble := clerk.hp
	var card := Fixture.give(combat, "helper_get_to_it")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(clerk.cool_head, maxi(0, gossip_cool_head - get_to_it), "the Progress is absorbed first")
	assert_eq(clerk.hp, trouble - maxi(0, get_to_it - gossip_cool_head))


func test_enemy_cool_head_drops_to_zero_at_start_of_its_turn() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 24)
	var enemy := combat.enemies[0]
	enemy.cool_head = _amount("helper_get_to_it") + 1
	var card := Fixture.give(combat, "helper_get_to_it")
	assert_eq(combat.play_card(0, card.uid, 0), CombatEngine.OK)
	assert_eq(enemy.cool_head, 1, "enemy Cool Head is not reset during the hero turn")
	assert_eq(enemy.hp, DUMMY_TROUBLE)
	combat.end_turn(0)
	assert_eq(enemy.cool_head, 0, "reset when the enemy turn starts")


func test_cool_head_absorbs_pressure_before_job_security() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 25)
	var hero := combat.heroes[0]
	var brace := Fixture.give(combat, "helper_brace")
	var blocked := mini(_amount("helper_brace"), POKE)
	assert_eq(combat.play_card(0, brace.uid), CombatEngine.OK)
	combat.take_events()
	combat.end_turn(0)
	var hp := _helper_job_security() - (POKE - blocked)
	assert_eq(hero.hp, hp, "Brace's Cool Head blocks the 5 Pressure")
	var hits := Fixture.of_type(combat.take_events(), "hit")
	assert_eq(hits.size(), 1)
	assert_eq(int(hits[0].data["amount"]), POKE)
	assert_eq(int(hits[0].data["blocked"]), blocked)
	assert_eq(int(hits[0].data["lost"]), POKE - blocked)

	hero.cool_head = 3
	combat.end_turn(0)
	hp -= 2
	assert_eq(hero.hp, hp, "3 Cool Head blocks 3 of 5")
	hits = Fixture.of_type(combat.take_events(), "hit")
	assert_eq(hits.size(), 1)
	assert_eq(int(hits[0].data["blocked"]), 3)
	assert_eq(int(hits[0].data["lost"]), 2)

	combat.end_turn(0)
	assert_eq(hero.hp, hp - POKE, "no Cool Head: all 5 Pressure lands")


# ================================================================ drawing

func test_empty_draw_pile_reshuffles_discard_at_turn_start() -> void:
	# A deck of exactly two hands, so turn 2 empties the draw pile and turn 3 must reshuffle.
	var hand_size := _hand_size()
	var combat := Fixture.engine(["helper"], ["dummy"], 31, {0: _deck_of("helper_brace", 2 * hand_size)})
	var hero := combat.heroes[0]
	assert_eq(hero.draw_pile.size(), hand_size)
	combat.end_turn(0)
	assert_eq(Fixture.of_type(combat.take_events(), "discard_reshuffled").size(), 0, "turn 2 draws the last cards")
	assert_eq(hero.hand.size(), hand_size)
	assert_eq(hero.draw_pile.size(), 0)
	assert_eq(hero.discard_pile.size(), hand_size)
	combat.end_turn(0)
	var reshuffles := Fixture.of_type(combat.take_events(), "discard_reshuffled")
	assert_eq(reshuffles.size(), 1)
	assert_eq(int(reshuffles[0].data["count"]), 2 * hand_size)
	assert_eq(hero.hand.size(), hand_size)
	assert_eq(hero.draw_pile.size(), hand_size)
	assert_eq(hero.discard_pile.size(), 0)


func test_draw_uses_draw_pile_first_then_reshuffles() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 32)
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var deck_size := hero.draw_pile.size() + hero.discard_pile.size()
	while hero.draw_pile.size() > 2:
		hero.discard_pile.append(hero.draw_pile.pop_back())
	assert_eq(hero.draw_pile.size(), 2)
	assert_eq(hero.discard_pile.size(), deck_size - 2)
	var top := hero.draw_pile[1]
	var next := hero.draw_pile[0]
	combat.take_events()
	assert_eq(combat.draw_cards(hero, 4), 4)
	assert_eq(hero.hand.size(), 4)
	assert_eq(hero.hand[0], top, "top of the draw pile comes first")
	assert_eq(hero.hand[1], next)
	assert_eq(hero.draw_pile.size(), deck_size - 4)
	assert_eq(hero.discard_pile.size(), 0)
	assert_eq(Fixture.of_type(combat.take_events(), "discard_reshuffled").size(), 1)


func test_draw_stops_when_both_piles_are_empty() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 33, {0: ["helper_brace", "helper_brace", "helper_brace"]})
	var hero := combat.heroes[0]
	assert_eq(hero.hand.size(), 3)
	assert_eq(combat.draw_cards(hero, 2), 0)
	assert_eq(hero.hand.size(), 3)


func test_hand_cap_sends_extra_draws_to_discard() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 34)
	var hero := combat.heroes[0]
	var max_hand := _max_hand_size()
	Fixture.clear_hand(combat)
	for i: int in max_hand - 1:
		Fixture.give(combat, "helper_brace")
	assert_eq(hero.hand.size(), max_hand - 1)
	assert_eq(hero.discard_pile.size(), _hand_size(), "the cleared hand")
	var draw_before := hero.draw_pile.size()
	combat.take_events()
	combat.draw_cards(hero, 3)
	assert_eq(hero.hand.size(), max_hand, "hand stops at max_hand_size")
	assert_eq(hero.draw_pile.size(), draw_before - 3)
	assert_eq(hero.discard_pile.size(), _hand_size() + 2, "2 extra cards went to the discard pile")
	var discards := Fixture.of_type(combat.take_events(), "card_discarded")
	assert_eq(discards.size(), 2)
	for event: CombatEvent in discards:
		assert_eq(str(event.data.get("reason", "")), "hand_full")


func test_hand_cap_applies_to_turn_start_draw() -> void:
	# Retain cards: the hand fills to max_hand_size over the first turns, then a whole draw overflows.
	var hand_size := _hand_size()
	var max_hand := _max_hand_size()
	var fill_turns := ceili(float(max_hand) / float(hand_size))
	var drawn_when_full := fill_turns * hand_size
	var combat := Fixture.engine(["hunter"], ["dummy"], 35, {0: _deck_of("hunter_camouflage", drawn_when_full + hand_size)})
	var hero := combat.heroes[0]
	assert_eq(hero.hand.size(), hand_size)
	for turn: int in fill_turns - 1:
		combat.end_turn(0)
	assert_eq(hero.hand.size(), max_hand)
	assert_eq(hero.draw_pile.size(), hand_size)
	combat.end_turn(0)
	assert_eq(hero.hand.size(), max_hand)
	assert_eq(hero.draw_pile.size(), 0)
	assert_eq(hero.discard_pile.size(), drawn_when_full - max_hand + hand_size)


# ================================================================ end of turn and keywords

func test_end_turn_discards_normal_keeps_retain_exhausts_ethereal() -> void:
	# A deck of exactly two hands, so next turn's draw will not reshuffle.
	var combat := Fixture.engine(["hunter"], ["dummy"], 41, {0: _deck_of("hunter_fire", 2 * _hand_size())})
	var hero := combat.heroes[0]
	Fixture.clear_hand(combat)
	var normal := Fixture.give(combat, "hunter_fire")
	var retain := Fixture.give(combat, "hunter_camouflage")
	var ethereal := Fixture.give(combat, "mess")
	assert_eq(hero.draw_pile.size(), _hand_size(), "next turn's draw will not reshuffle")
	combat.end_turn(0)
	assert_true(hero.discard_pile.has(normal), "normal card discarded")
	assert_false(hero.hand.has(normal))
	assert_true(hero.hand.has(retain), "Retain card stays in hand")
	assert_false(hero.discard_pile.has(retain))
	assert_true(hero.exhaust_pile.has(ethereal), "Ethereal card exhausted")
	assert_false(hero.hand.has(ethereal))
	assert_false(hero.discard_pile.has(ethereal))
	assert_eq(hero.hand.size(), 1 + _hand_size(), "Retain card plus the turn's draw")


func test_exhaust_card_goes_to_exhaust_pile_when_played() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 42)
	var hero := combat.heroes[0]
	var mishap := Fixture.give(combat, "mishap")
	assert_eq(combat.play_card(0, mishap.uid), CombatEngine.OK)
	assert_eq(hero.energy, _energy_per_turn() - mishap.def.cost, "a Mishap costs its Energy")
	assert_true(hero.exhaust_pile.has(mishap))
	assert_false(hero.discard_pile.has(mishap))
	assert_false(hero.hand.has(mishap))


func test_power_card_goes_to_powers_played() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 43)
	var hero := combat.heroes[0]
	var power := Fixture.give(combat, "helper_eager_to_please")
	assert_eq(combat.play_card(0, power.uid), CombatEngine.OK)
	assert_true(hero.powers_played.has(power))
	assert_false(hero.discard_pile.has(power))
	assert_false(hero.exhaust_pile.has(power))
	assert_eq(hero.stacks(&"eager_to_please"), _amount("helper_eager_to_please"))
	for turn: int in 3:
		combat.end_turn(0)
	assert_true(hero.powers_played.has(power), "the Power stays out of the deck")
	assert_false(hero.hand.has(power))
	assert_false(hero.draw_pile.has(power))
	assert_false(hero.discard_pile.has(power))


func test_played_normal_card_goes_to_discard() -> void:
	var combat := Fixture.engine(["helper"], ["dummy"], 44)
	var hero := combat.heroes[0]
	var card := Fixture.give(combat, "helper_brace")
	assert_eq(combat.play_card(0, card.uid), CombatEngine.OK)
	assert_true(hero.discard_pile.has(card))
	assert_false(hero.hand.has(card))


# ================================================================ win and loss

func test_win_when_every_enemy_has_no_trouble() -> void:
	var combat := Fixture.engine(["helper"], ["glass_dummy", "glass_dummy"], 51)
	var hero := combat.heroes[0]
	var first := Fixture.give(combat, "hunter_big_game")
	var second := Fixture.give(combat, "hunter_big_game")
	var spare := Fixture.give(combat, "helper_get_to_it")
	hero.energy = first.def.cost + second.def.cost
	# At most one Big Game of Trouble each, so each is sorted by one whatever the tuning.
	for enemy: EnemyState in combat.enemies:
		enemy.hp = mini(enemy.hp, _amount("hunter_big_game"))
	hero.sorry = _sorry_max()
	combat.take_events()
	assert_eq(combat.play_card(0, first.uid, 0), CombatEngine.OK)
	assert_eq(combat.enemies[0].hp, 0)
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN, "one enemy is still in")
	assert_eq(Fixture.of_type(combat.take_events(), "combat_won").size(), 0)
	assert_eq(combat.play_card(0, second.uid, 1), CombatEngine.OK)
	assert_eq(combat.enemies[1].hp, 0)
	assert_eq(combat.phase, CombatEngine.Phase.WON)
	assert_true(combat.is_over())
	assert_eq(Fixture.of_type(combat.take_events(), "combat_won").size(), 1)

	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, spare.uid, 0), CombatEngine.ERR_WRONG_PHASE, "play_card after win")
	_assert_rejected(combat, before, combat.end_turn(0), CombatEngine.ERR_WRONG_PHASE, "end_turn after win")
	_assert_rejected(combat, before, combat.say_sorry(0, 0), CombatEngine.ERR_WRONG_PHASE, "say_sorry after win")


func test_loss_when_hero_job_security_reaches_zero() -> void:
	var combat := Fixture.engine(["helper"], ["poke_dummy"], 52)
	var hero := combat.heroes[0]
	hero.hp = POKE
	combat.take_events()
	assert_eq(combat.end_turn(0), CombatEngine.OK)
	assert_eq(hero.hp, 0)
	assert_eq(combat.phase, CombatEngine.Phase.LOST)
	assert_true(combat.is_over())
	var events := combat.take_events()
	assert_eq(Fixture.of_type(events, "combat_lost").size(), 1)
	assert_eq(Fixture.of_type(events, "hero_turn_started").size(), 0, "no new turn after a loss")
	assert_eq(combat.turn_number, 1)
	var card := Fixture.give(combat, "helper_get_to_it")
	combat.take_events()
	var before := _snapshot(combat)
	_assert_rejected(combat, before, combat.play_card(0, card.uid, 0), CombatEngine.ERR_WRONG_PHASE, "play_card after loss")
	_assert_rejected(combat, before, combat.end_turn(0), CombatEngine.ERR_WRONG_PHASE, "end_turn after loss")


func test_loss_needs_every_hero_out() -> void:
	var combat := Fixture.engine(["helper", "helper"], ["poke_dummy"], 53)
	combat.heroes[0].hp = POKE
	combat.heroes[1].hp = POKE
	combat.end_turn(0)
	combat.end_turn(1)
	assert_eq(combat.living_heroes().size(), 1, "the Poke sorted one hero")
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN, "the other hero keeps going")
	assert_eq(combat.turn_number, 2)
	var survivor := combat.living_heroes()[0]
	var fallen: int = 1 - survivor.index
	assert_eq(combat.end_turn(fallen), CombatEngine.ERR_BAD_HERO, "an out hero cannot act")
	assert_eq(combat.end_turn(survivor.index), CombatEngine.OK)
	assert_eq(survivor.hp, 0)
	assert_eq(combat.phase, CombatEngine.Phase.LOST)


# ================================================================ card count invariant

func test_card_count_invariant_holds_over_several_turns() -> void:
	var deck: Array = [
		"helper_get_to_it", "helper_get_to_it", "helper_brace", "helper_brace",
		"helper_do_exactly_as_told", "helper_tidy_up", "helper_take_it_literally", "helper_fetch",
		"helper_eager_to_please", "helper_grand_apology", "helper_overdo_it", "helper_learn_from_mistakes",
	]
	var combat := Fixture.engine(["helper"], ["mess_dummy"], 61, {0: deck})
	var hero := combat.heroes[0]
	var start_size: int = deck.size()
	assert_eq(_total_cards(hero), start_size + hero.cards_created, "at the start")
	for turn: int in 6:
		var plays: int = 0
		while plays < 30:
			var playable := combat.playable_cards(0)
			if playable.is_empty():
				break
			assert_eq(combat.play_card(0, playable[0].uid, 0), CombatEngine.OK)
			plays += 1
			assert_eq(_total_cards(hero), start_size + hero.cards_created, "after a play on turn %d" % (turn + 1))
		if hero.sorry >= _sorry_max():
			assert_eq(combat.say_sorry(0, 0), CombatEngine.OK)
			assert_eq(_total_cards(hero), start_size + hero.cards_created, "after Say Sorry on turn %d" % (turn + 1))
		assert_eq(combat.end_turn(0), CombatEngine.OK)
		assert_eq(_total_cards(hero), start_size + hero.cards_created, "after turn %d" % (turn + 1))
	assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN)
	assert_gt(hero.cards_created, 0, "Mishaps were created")
	assert_gt(hero.exhaust_pile.size(), 0, "cards were exhausted")
	assert_eq(hero.powers_played.size(), 1, "the Power left the deck")

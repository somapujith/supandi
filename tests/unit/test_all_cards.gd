extends GutTest
## Every card in ContentDb, base and upgraded, plays cleanly on its own in a plain Job:
## the right result, no runaway triggers, the right pile, the right Energy, and its delayed
## effects (Schemes and Powers) resolve on later turns without errors.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")
const ENEMIES := ["dummy", "dummy"]
const SEED := 7
## Enough Energy for any card (the content validator caps costs at 3).
const START_ENERGY := 3


## One card played alone at the start of a Job.
class PlayedCard:
	var entry: String = ""
	var combat: CombatEngine
	var card: CardInstance
	var result: StringName = &""
	var events: Array[CombatEvent] = []


## Every card entry: each base id, plus its "+" form when it has an upgrade. Sorted for stable output.
func _all_entries() -> Array[String]:
	var out: Array[String] = []
	for card_def: CardDef in Fixture.db().cards.values():
		out.append(String(card_def.id))
		if card_def.can_upgrade():
			out.append(String(card_def.id) + "+")
	out.sort()
	return out


## The hero who plays the card. Neutral cards (Mishaps) are played by the Helper.
func _hero_for(card_def: CardDef) -> String:
	return "helper" if card_def.hero == &"neutral" else String(card_def.hero)


## Builds a Job for the card's hero against two dummies, empties the hand, gives only this card,
## sets Energy to 3 and plays it (at enemy 0 when it needs a target).
func _play_alone(entry: String) -> PlayedCard:
	var played := PlayedCard.new()
	played.entry = entry
	var card_def := Fixture.db().card_def(StringName(entry))
	played.combat = Fixture.engine([_hero_for(card_def)], ENEMIES, SEED)
	Fixture.clear_hand(played.combat)
	played.card = Fixture.give(played.combat, entry)
	played.combat.heroes[0].energy = START_ENERGY
	played.combat.take_events()
	var target_index: int = 0 if played.card.def.needs_target else -1
	played.result = played.combat.play_card(0, played.card.uid, target_index)
	played.events = played.combat.take_events()
	return played


func _expected_result(card_def: CardDef) -> StringName:
	return CombatEngine.ERR_UNPLAYABLE if card_def.cost < 0 else CombatEngine.OK


## Energy the card itself gives back when played (top-level gain_energy, such as Backroom Deal).
func _energy_gained(card_def: CardDef) -> int:
	var total: int = 0
	for effect: Dictionary in card_def.effects:
		if EffectData.op_of(effect) == &"gain_energy":
			total += int(effect.get("amount", 0))
	return total


## The pile a card should be in after it is played (or tried).
func _expected_pile(card_def: CardDef) -> String:
	if not card_def.is_playable():
		return "hand"
	if card_def.type == &"power":
		return "powers"
	if card_def.has_keyword(&"exhaust"):
		return "exhaust"
	return "discard"


## Every pile the card is in, by name. A card in exactly one pile gives one name.
func _piles_holding(hero: HeroState, card: CardInstance) -> Array[String]:
	var out: Array[String] = []
	var piles := {
		"hand": hero.hand, "draw": hero.draw_pile, "discard": hero.discard_pile,
		"exhaust": hero.exhaust_pile, "powers": hero.powers_played,
	}
	for pile_name: String in piles:
		var pile: Array[CardInstance] = piles[pile_name]
		for held: CardInstance in pile:
			if held == card:
				out.append(pile_name)
	return out


## Turns after the play that let every delayed effect go off: the longest Scheme any card makes
## (read from the data, so retuning a Scheme's timer does not break the test).
func _later_turns() -> int:
	var longest: int = 1
	for entry: String in _all_entries():
		longest = maxi(longest, _longest_scheme(Fixture.db().card_def(StringName(entry)).effects))
	return longest


func _longest_scheme(effects: Array[Dictionary]) -> int:
	var longest: int = 0
	for effect: Dictionary in effects:
		if EffectData.op_of(effect) == &"scheme":
			longest = maxi(longest, int(effect.get("turns", 0)))
		for key: String in EffectData.NESTED_KEYS:
			if effect.has(key):
				longest = maxi(longest, _longest_scheme(EffectData.to_effects(effect[key])))
	return longest


func _count(events: Array[CombatEvent], type: String) -> int:
	return Fixture.of_type(events, type).size()


## No card is lost or duplicated: the starting deck plus every card created this Job.
func _card_count_is_kept(hero: HeroState) -> bool:
	return hero.card_count() == hero.def.deck.size() + hero.cards_created


# ================================================================ tests

func test_card_list_covers_every_hero_and_upgrade() -> void:
	var entries := _all_entries()
	var db := Fixture.db()
	assert_eq(entries.size(), db.cards.size() + db.cards.values().filter(
		func(card_def: CardDef) -> bool: return card_def.can_upgrade()).size(), "one entry per form")
	for hero_id: StringName in db.heroes:
		var found: int = 0
		for entry: String in entries:
			if db.card_def(StringName(entry)).hero == hero_id:
				found += 1
		assert_gt(found, 0, "hero %s has cards" % hero_id)
	for entry: String in entries:
		var card_def := db.card_def(StringName(entry))
		assert_not_null(card_def, "%s resolves to a card" % entry)
		if card_def != null:
			assert_eq(card_def.is_upgraded, entry.ends_with("+"), "%s: upgraded form only for '+'" % entry)


func test_every_card_plays_with_the_right_result_and_no_runaway_triggers() -> void:
	for entry: String in _all_entries():
		var played := _play_alone(entry)
		var card_def := played.card.def
		assert_eq(played.result, _expected_result(card_def), "%s: play_card result" % entry)
		assert_eq(_count(played.events, "trigger_depth_exceeded"), 0, "%s: trigger depth exceeded" % entry)
		assert_false(played.combat.is_over(), "%s: the Job is still on" % entry)
		assert_eq(played.combat.phase, CombatEngine.Phase.HERO_TURN, "%s: still the hero turn" % entry)
		var times_played := 1 if card_def.is_playable() else 0
		assert_eq(_count(played.events, "card_played"), times_played, "%s: card_played events" % entry)


func test_every_card_ends_up_in_exactly_one_pile() -> void:
	for entry: String in _all_entries():
		var played := _play_alone(entry)
		var hero := played.combat.heroes[0]
		var piles := _piles_holding(hero, played.card)
		assert_eq(piles.size(), 1, "%s: in exactly one pile, found in %s" % [entry, piles])
		if piles.size() == 1:
			assert_eq(piles[0], _expected_pile(played.card.def), "%s: which pile" % entry)
		assert_true(_card_count_is_kept(hero),
			"%s: %d cards held, expected %d" % [entry, hero.card_count(), hero.def.deck.size() + hero.cards_created])


func test_every_card_spends_its_energy_cost() -> void:
	for entry: String in _all_entries():
		var played := _play_alone(entry)
		var card_def := played.card.def
		var expected := START_ENERGY
		if card_def.is_playable():
			expected = START_ENERGY - card_def.cost + _energy_gained(card_def)
		assert_eq(played.combat.heroes[0].energy, expected,
			"%s: Energy after play (cost %d)" % [entry, card_def.cost])


func test_every_card_resolves_delayed_effects_over_later_turns() -> void:
	var later_turns := _later_turns()
	for entry: String in _all_entries():
		var played := _play_alone(entry)
		var combat := played.combat
		var hero := combat.heroes[0]
		var events: Array[CombatEvent] = played.events.duplicate()
		for turn: int in later_turns:
			assert_eq(combat.end_turn(0), CombatEngine.OK, "%s: end_turn %d" % [entry, turn + 1])
			events.append_array(combat.take_events())
		assert_eq(_count(events, "trigger_depth_exceeded"), 0, "%s: trigger depth exceeded later" % entry)
		assert_eq(combat.phase, CombatEngine.Phase.HERO_TURN, "%s: a new hero turn started" % entry)
		assert_eq(combat.turn_number, 1 + later_turns, "%s: turn number" % entry)
		assert_true(hero.is_alive(), "%s: hero still in the Job" % entry)
		assert_true(_card_count_is_kept(hero),
			"%s: %d cards held after later turns, expected %d" % [entry, hero.card_count(), hero.def.deck.size() + hero.cards_created])
		# Every Scheme the card made has gone off.
		var resolved: Array[int] = []
		for event: CombatEvent in Fixture.of_type(events, "scheme_resolved"):
			resolved.append(int(event.data["scheme"]))
		for event: CombatEvent in Fixture.of_type(played.events, "scheme_created"):
			var scheme_id := int(event.data["scheme"])
			assert_has(resolved, scheme_id, "%s: Scheme %d went off" % [entry, scheme_id])
		# A Power stays in effect for the rest of the Job.
		if played.card.def.type == &"power" and played.result == CombatEngine.OK:
			for effect: Dictionary in played.card.def.effects:
				if EffectData.op_of(effect) == &"apply_status" and str(effect.get("target", "self")) == "self":
					var status_id := StringName(str(effect["status"]))
					assert_gt(hero.stacks(status_id), 0, "%s: %s still active" % [entry, status_id])

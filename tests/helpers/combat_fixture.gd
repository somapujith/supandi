extends RefCounted
## Shared setup for combat tests. Load with:
##   const Fixture := preload("res://tests/helpers/combat_fixture.gd")
## Content comes from res://data plus test-only enemies in res://tests/fixtures/data:
##   dummy (999 Trouble, does nothing), poke_dummy (999 Trouble, 5 Pressure every turn),
##   glass_dummy (10 Trouble, does nothing), mess_dummy (999 Trouble, adds 1 Mishap to discard every turn).

const ROOTS := ["res://data", "res://tests/fixtures/data"]

static var _db: ContentDb


static func db() -> ContentDb:
	if _db == null:
		_db = ContentDb.load_roots(PackedStringArray(ROOTS))
	return _db


## A started Job. Each hero gets their starter deck unless decks has an entry for their index
## (an Array of card ids). The first hero turn has begun when this returns.
static func engine(hero_ids: Array, enemy_ids: Array, seed_value: int = 1, decks: Dictionary = {}) -> CombatEngine:
	var combat := CombatEngine.new(db(), RngService.new(seed_value))
	var loadouts: Array[HeroLoadout] = []
	for i: int in hero_ids.size():
		var loadout := HeroLoadout.starter(db(), StringName(str(hero_ids[i])))
		if decks.has(i):
			loadout.deck.clear()
			for card_id: Variant in decks[i]:
				loadout.deck.append(StringName(str(card_id)))
		loadouts.append(loadout)
	var enemies: Array[StringName] = []
	for enemy_id: Variant in enemy_ids:
		enemies.append(StringName(str(enemy_id)))
	combat.start(loadouts, enemies)
	return combat


## Empties the hero's hand into the discard pile, so a test controls exactly what is in hand.
static func clear_hand(combat: CombatEngine, hero_index: int = 0) -> void:
	var hero := combat.heroes[hero_index]
	hero.discard_pile.append_array(hero.hand)
	hero.hand.clear()


## Puts a fresh copy of a card into the hero's hand and returns it.
static func give(combat: CombatEngine, card_id: String, hero_index: int = 0) -> CardInstance:
	return combat.create_card(combat.heroes[hero_index], StringName(card_id), &"hand")


## Events of one type from a list (for example the result of take_events()).
static func of_type(events: Array[CombatEvent], type: String) -> Array[CombatEvent]:
	var out: Array[CombatEvent] = []
	for event: CombatEvent in events:
		if event.type == StringName(type):
			out.append(event)
	return out

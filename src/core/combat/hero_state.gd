class_name HeroState
extends Combatant
## One hero during a Job: Energy, Sorry Meter, piles and Schemes.

var def: HeroDef
var energy: int = 0
var sorry: int = 0
var ended_turn: bool = false
## The top of the draw pile is the end of the array.
var draw_pile: Array[CardInstance] = []
var hand: Array[CardInstance] = []
var discard_pile: Array[CardInstance] = []
var exhaust_pile: Array[CardInstance] = []
## Power cards played this Job. They stay out of the deck until the Job ends.
var powers_played: Array[CardInstance] = []
var schemes: Array[Scheme] = []
## Snack ids still in the hero's slots. Read back by the run after the Job.
var snacks: Array[StringName] = []
## Cards created during the Job (Mishaps and others), for the card-count invariant.
var cards_created: int = 0


func is_hero() -> bool:
	return true


func find_in_hand(card_uid: int) -> CardInstance:
	for card: CardInstance in hand:
		if card.uid == card_uid:
			return card
	return null


func card_count() -> int:
	return draw_pile.size() + hand.size() + discard_pile.size() + exhaust_pile.size() + powers_played.size()


func mishaps_in_hand() -> int:
	return _count_mishaps(hand)


## Mishaps in hand, draw pile and discard pile.
func mishaps_in_piles() -> int:
	return _count_mishaps(hand) + _count_mishaps(draw_pile) + _count_mishaps(discard_pile)


func _count_mishaps(pile: Array[CardInstance]) -> int:
	var count: int = 0
	for card: CardInstance in pile:
		if card.is_mishap():
			count += 1
	return count

class_name EffectContext
extends RefCounted
## Who is acting and on whom while an effect list runs.

## The card player, the acting enemy, or the owner of a triggered status.
var actor: Combatant
## The chosen enemy for a hero card, the Demand's hero for an enemy move, or the event subject for a trigger.
var target: Combatant
## The card being played, if any.
var card: CardInstance
## Stacks of the status whose trigger is running ("$stacks").
var stacks: int = 0
## Amount spent by the enclosing spend_status ("$spent").
var spent: int = 0


func _init(acting: Combatant = null, aimed_at: Combatant = null) -> void:
	actor = acting
	target = aimed_at


func copy() -> EffectContext:
	var other := EffectContext.new(actor, target)
	other.card = card
	other.stacks = stacks
	other.spent = spent
	return other

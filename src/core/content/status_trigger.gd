class_name StatusTrigger
extends RefCounted
## Effects a status runs when a combat event fires (spec 9).

const EVENTS: Array[StringName] = [
	&"combat_start", &"turn_start", &"turn_end", &"demand_start", &"mishap_created",
	&"sorry_gained", &"said_sorry", &"hurt", &"scheme_resolved", &"card_played", &"defeated",
]
const SCOPES: Array[StringName] = [&"self", &"any"]

var on: StringName
## "self": only the status owner's own events. "any": every combatant's events.
var scope: StringName = &"self"
## The trigger is skipped while the owner has this status.
var unless_status: StringName = &""
var effects: Array[Dictionary] = []


static func from_dict(data: Dictionary) -> StatusTrigger:
	var trigger := StatusTrigger.new()
	trigger.on = StringName(str(data.get("on", "")))
	trigger.scope = StringName(str(data.get("scope", "self")))
	trigger.unless_status = StringName(str(data.get("unless_status", "")))
	trigger.effects = EffectData.to_effects(data.get("effects", []))
	return trigger

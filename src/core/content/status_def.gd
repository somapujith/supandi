class_name StatusDef
extends RefCounted
## A status, trait, Power or enemy passive, loaded from data/statuses.json (spec 9).

## round_end: lose 1 stack when the round ends (after the enemy turn); stacks gained during the enemy turn skip that tick.
## clear_turn_end: removed at the end of the owner's own turn.
const DECAYS: Array[StringName] = [&"none", &"round_end", &"clear_turn_end"]
const KINDS: Array[StringName] = [&"buff", &"debuff", &"resource", &"power", &"trait", &"passive", &"perk"]

var id: StringName
var name: String = ""
var kind: StringName
var decay: StringName = &"none"
var text: String = ""
## Flat bonus to each hit, per stack.
var progress_bonus_per_stack: int = 0
## Flat bonus to each Cool Head gain, per stack.
var cool_head_bonus_per_stack: int = 0
## Extra Energy at the start of each turn, per stack (spec 14).
var energy_per_turn_bonus: int = 0
## Multipliers that apply while the status has at least one stack.
var outgoing_mult: float = 1.0
var incoming_mult: float = 1.0
var cool_head_mult: float = 1.0
var triggers: Array[StatusTrigger] = []


static func from_dict(data: Dictionary) -> StatusDef:
	var status := StatusDef.new()
	status.id = StringName(str(data.get("id", "")))
	status.name = str(data.get("name", ""))
	status.kind = StringName(str(data.get("kind", "")))
	status.decay = StringName(str(data.get("decay", "none")))
	status.text = str(data.get("text", ""))
	status.progress_bonus_per_stack = int(data.get("progress_bonus_per_stack", 0))
	status.cool_head_bonus_per_stack = int(data.get("cool_head_bonus_per_stack", 0))
	status.energy_per_turn_bonus = int(data.get("energy_per_turn_bonus", 0))
	status.outgoing_mult = float(data.get("outgoing_mult", 1.0))
	status.incoming_mult = float(data.get("incoming_mult", 1.0))
	status.cool_head_mult = float(data.get("cool_head_mult", 1.0))
	var raw_triggers: Variant = data.get("triggers", [])
	if raw_triggers is Array:
		for raw: Variant in raw_triggers:
			if raw is Dictionary:
				status.triggers.append(StatusTrigger.from_dict(raw))
	return status

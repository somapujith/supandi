class_name EventDef
extends RefCounted
## An Office Gossip event, loaded from data/events.json (spec 13.6).

## Run-level ops an event option may use.
const RUN_OPS: Array[StringName] = [
	&"gain_pay", &"lose_pay", &"heal", &"lose_job_security", &"gain_max_job_security",
	&"add_card", &"upgrade_random", &"remove_mishaps", &"add_deck_mishap", &"gain_perk", &"gain_snack",
]

var id: StringName
var act: int = 1
var name: String = ""
var text: String = ""
var options: Array[EventOption] = []


static func from_dict(data: Dictionary) -> EventDef:
	var event := EventDef.new()
	event.id = StringName(str(data.get("id", "")))
	event.act = int(data.get("act", 1))
	event.name = str(data.get("name", ""))
	event.text = str(data.get("text", ""))
	var raw_options: Variant = data.get("options", [])
	if raw_options is Array:
		for raw: Variant in raw_options:
			if raw is Dictionary:
				event.options.append(EventOption.from_dict(raw))
	return event

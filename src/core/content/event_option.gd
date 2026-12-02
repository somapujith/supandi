class_name EventOption
extends RefCounted
## One choice in an Office Gossip event.

var text: String = ""
## Pay the team must have to pick this option. 0 means no requirement.
var min_pay: int = 0
## Run-level effects (EventDef.RUN_OPS).
var effects: Array[Dictionary] = []


static func from_dict(data: Dictionary) -> EventOption:
	var option := EventOption.new()
	option.text = str(data.get("text", ""))
	var requires: Variant = data.get("requires", {})
	if requires is Dictionary:
		option.min_pay = int((requires as Dictionary).get("min_pay", 0))
	option.effects = EffectData.to_effects(data.get("effects", []))
	return option

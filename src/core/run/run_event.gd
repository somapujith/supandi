class_name RunEvent
extends RefCounted
## One change in a run. The UI animates from these in order (spec 16.5), like CombatEvent in a Job.

var type: StringName
var data: Dictionary


func _init(event_type: StringName, event_data: Dictionary) -> void:
	type = event_type
	data = event_data


func _to_string() -> String:
	return "%s %s" % [type, JSON.stringify(data)]

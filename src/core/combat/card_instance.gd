class_name CardInstance
extends RefCounted
## One physical card in a hero's piles during a Job. The uid is unique within the Job.

var uid: int = 0
var def: CardDef


func _init(card_uid: int, card_def: CardDef) -> void:
	uid = card_uid
	def = card_def


func is_mishap() -> bool:
	return def.type == &"mishap"


func _to_string() -> String:
	return "%s#%d" % [def.id, uid]

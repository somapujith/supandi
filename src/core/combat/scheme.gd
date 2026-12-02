class_name Scheme
extends RefCounted
## A delayed effect owned by a hero (spec 10.3). It goes off when turns_left reaches 0.

var id: int = 0
var turns_left: int = 1
## Already baked (no amount tokens) and already Literal-doubled if the card was Literal.
var effects: Array[Dictionary] = []
## Enemy chosen when the Scheme was made, or -1. A sorted target is replaced at random.
var target_enemy: int = -1
var source_name: String = ""

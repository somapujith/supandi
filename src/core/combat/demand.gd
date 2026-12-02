class_name Demand
extends RefCounted
## An enemy's announced next action (its intent).

var move: EnemyMove
## Index of the hero it is aimed at.
var target_hero: int = 0
## True after Say Sorry or a cancel effect: the enemy skips it.
var cancelled: bool = false


func _init(enemy_move: EnemyMove, hero_index: int) -> void:
	move = enemy_move
	target_hero = hero_index

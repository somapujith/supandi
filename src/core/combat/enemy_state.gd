class_name EnemyState
extends Combatant
## One enemy during a Job. hp is its Trouble.

var def: EnemyDef
## The Demand it will act on this enemy turn. Null once the enemy is sorted.
var demand: Demand
var move_history: Array[StringName] = []

class_name RngService
extends RefCounted
## Seeded random streams. Game logic draws all randomness from here (spec 16.4).
## Each stream is independent: drawing from one never shifts another.

const STREAMS: Array[StringName] = [
	&"shuffle", &"enemy_ai", &"encounters", &"combat_misc",
	&"map", &"card_rewards", &"loot", &"events",
]

var master_seed: int = 0
var _streams: Dictionary[StringName, RandomNumberGenerator] = {}


func _init(seed_value: int = 0) -> void:
	master_seed = seed_value
	for stream_name: StringName in STREAMS:
		var generator := RandomNumberGenerator.new()
		generator.seed = hash("%d:%s" % [seed_value, stream_name])
		_streams[stream_name] = generator


func has_stream(stream_name: StringName) -> bool:
	return _streams.has(stream_name)


## Uniform integer in [from, to], both inclusive.
func range_int(stream_name: StringName, from: int, to: int) -> int:
	return _stream(stream_name).randi_range(from, to)


## Uniform index in [0, size - 1]. Returns -1 when size is 0.
func pick_index(stream_name: StringName, size: int) -> int:
	if size <= 0:
		return -1
	return _stream(stream_name).randi_range(0, size - 1)


## Index picked with probability proportional to its weight. Weights of 0 or less are never picked.
## Returns -1 when no weight is positive.
func weighted_index(stream_name: StringName, weights: Array[int]) -> int:
	var total: int = 0
	for weight: int in weights:
		total += maxi(weight, 0)
	if total <= 0:
		return -1
	var roll: int = _stream(stream_name).randi_range(0, total - 1)
	for i: int in weights.size():
		roll -= maxi(weights[i], 0)
		if roll < 0:
			return i
	return weights.size() - 1


## Fisher-Yates shuffle in place.
func shuffle(stream_name: StringName, items: Array) -> void:
	var generator: RandomNumberGenerator = _stream(stream_name)
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = generator.randi_range(0, i)
		var held: Variant = items[i]
		items[i] = items[j]
		items[j] = held


## Snapshot of every stream, for save games.
func get_state() -> Dictionary:
	var states: Dictionary = {}
	for stream_name: StringName in _streams:
		states[String(stream_name)] = _streams[stream_name].state
	return {"master_seed": master_seed, "streams": states}


func set_state(saved: Dictionary) -> void:
	master_seed = int(saved.get("master_seed", master_seed))
	var states: Dictionary = saved.get("streams", {})
	for key: Variant in states:
		var stream_name := StringName(str(key))
		if _streams.has(stream_name):
			_streams[stream_name].state = int(states[key])


func _stream(stream_name: StringName) -> RandomNumberGenerator:
	assert(_streams.has(stream_name), "Unknown RNG stream: %s" % stream_name)
	return _streams[stream_name]

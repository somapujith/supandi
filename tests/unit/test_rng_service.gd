extends GutTest
## RngService: seeded, independent and restorable random streams (spec 16.4).

const DRAWS := 30
const UPPER := 1_000_000


## The next count values from one stream, each in [0, UPPER].
func _draws(rng: RngService, stream_name: StringName, count: int = DRAWS) -> Array[int]:
	var out: Array[int] = []
	for i: int in count:
		out.append(rng.range_int(stream_name, 0, UPPER))
	return out


# ---------------------------------------------------------------- seeding

func test_every_stream_named_in_the_spec_exists() -> void:
	var rng := RngService.new(1)
	for stream_name: StringName in [&"shuffle", &"enemy_ai", &"encounters", &"combat_misc",
			&"map", &"card_rewards", &"loot", &"events"]:
		assert_true(rng.has_stream(stream_name), "stream %s exists" % stream_name)
	assert_false(rng.has_stream(&"no_such_stream"))


func test_master_seed_is_kept() -> void:
	assert_eq(RngService.new(4242).master_seed, 4242)


func test_same_seed_gives_same_sequence_on_every_stream() -> void:
	var first := RngService.new(12345)
	var second := RngService.new(12345)
	for stream_name: StringName in RngService.STREAMS:
		assert_eq(_draws(first, stream_name), _draws(second, stream_name), "stream %s" % stream_name)


func test_different_seeds_give_different_sequences() -> void:
	var first := RngService.new(1)
	var second := RngService.new(2)
	for stream_name: StringName in RngService.STREAMS:
		assert_ne(_draws(first, stream_name), _draws(second, stream_name), "stream %s" % stream_name)


func test_streams_of_one_seed_are_seeded_differently() -> void:
	var seen: Dictionary[String, StringName] = {}
	for stream_name: StringName in RngService.STREAMS:
		var key := str(_draws(RngService.new(777), stream_name, 10))
		assert_false(seen.has(key), "%s repeats the sequence of %s" % [stream_name, seen.get(key, &"")])
		seen[key] = stream_name


# ---------------------------------------------------------------- independence

func test_drawing_from_one_stream_does_not_shift_another() -> void:
	var touched := RngService.new(99)
	var untouched := RngService.new(99)
	_draws(touched, &"shuffle", 50)
	var deck: Array = range(40)
	touched.shuffle(&"shuffle", deck)
	touched.pick_index(&"shuffle", 9)
	var weights: Array[int] = [1, 2, 3]
	touched.weighted_index(&"shuffle", weights)
	assert_eq(_draws(touched, &"enemy_ai"), _draws(untouched, &"enemy_ai"), "enemy_ai is unaffected by shuffle draws")


func test_every_stream_is_independent_of_every_other() -> void:
	for busy: StringName in RngService.STREAMS:
		var touched := RngService.new(31337)
		var untouched := RngService.new(31337)
		_draws(touched, busy, 25)
		for other: StringName in RngService.STREAMS:
			if other == busy:
				continue
			assert_eq(_draws(touched, other, 5), _draws(untouched, other, 5),
				"drawing from %s leaves %s unchanged" % [busy, other])


# ---------------------------------------------------------------- range_int and pick_index

func test_range_int_is_inclusive_on_both_ends() -> void:
	var rng := RngService.new(8)
	var seen: Dictionary[int, bool] = {}
	var out_of_range: Array[int] = []
	for i: int in 300:
		var value := rng.range_int(&"combat_misc", 3, 5)
		seen[value] = true
		if value < 3 or value > 5:
			out_of_range.append(value)
	assert_eq(out_of_range.size(), 0, "values outside 3-5: %s" % [out_of_range])
	assert_true(seen.has(3) and seen.has(4) and seen.has(5), "both ends are reachable: %s" % [seen.keys()])


func test_pick_index_with_size_zero_returns_minus_one() -> void:
	var rng := RngService.new(8)
	assert_eq(rng.pick_index(&"combat_misc", 0), -1)
	assert_eq(rng.pick_index(&"combat_misc", -3), -1, "negative size also gives -1")


func test_pick_index_with_size_zero_does_not_draw() -> void:
	var rng := RngService.new(8)
	var reference := RngService.new(8)
	rng.pick_index(&"combat_misc", 0)
	assert_eq(_draws(rng, &"combat_misc", 5), _draws(reference, &"combat_misc", 5))


func test_pick_index_stays_in_range_and_reaches_every_index() -> void:
	var rng := RngService.new(8)
	assert_eq(rng.pick_index(&"loot", 1), 0, "size 1 always gives 0")
	var counts: Array[int] = [0, 0, 0, 0, 0, 0]
	var out_of_range: Array[int] = []
	for i: int in 600:
		var picked := rng.pick_index(&"loot", 6)
		if picked < 0 or picked >= 6:
			out_of_range.append(picked)
		else:
			counts[picked] += 1
	assert_eq(out_of_range.size(), 0, "indexes outside 0-5: %s" % [out_of_range])
	for i: int in counts.size():
		assert_gt(counts[i], 0, "index %d is picked sometimes" % i)


# ---------------------------------------------------------------- weighted_index

func test_weighted_index_never_picks_zero_or_negative_weights() -> void:
	var rng := RngService.new(3)
	var weights: Array[int] = [0, 5, 0, 3, -4, 0]
	var counts: Dictionary[int, int] = {}
	for i: int in 1000:
		var picked := rng.weighted_index(&"enemy_ai", weights)
		counts[picked] = int(counts.get(picked, 0)) + 1
	var bad: Array[int] = []
	for picked: int in counts:
		if picked != 1 and picked != 3:
			bad.append(picked)
	assert_eq(bad.size(), 0, "picked indexes with weight <= 0: %s (counts %s)" % [bad, counts])
	assert_between(int(counts.get(1, 0)), 550, 700, "weight 5 of 8 is picked about 62.5% of the time")
	assert_between(int(counts.get(3, 0)), 300, 450, "weight 3 of 8 is picked about 37.5% of the time")


func test_weighted_index_with_one_positive_weight_always_picks_it() -> void:
	var rng := RngService.new(3)
	var weights: Array[int] = [0, 0, 7, 0]
	var other_picks: int = 0
	for i: int in 100:
		if rng.weighted_index(&"enemy_ai", weights) != 2:
			other_picks += 1
	assert_eq(other_picks, 0)


func test_weighted_index_returns_minus_one_when_no_weight_is_positive() -> void:
	var rng := RngService.new(3)
	var zeros: Array[int] = [0, 0, 0]
	var not_positive: Array[int] = [0, -2, -1]
	var empty: Array[int] = []
	assert_eq(rng.weighted_index(&"enemy_ai", zeros), -1, "all zero")
	assert_eq(rng.weighted_index(&"enemy_ai", not_positive), -1, "zero and negative")
	assert_eq(rng.weighted_index(&"enemy_ai", empty), -1, "no weights")


# ---------------------------------------------------------------- shuffle

func test_shuffle_is_deterministic_and_keeps_every_element() -> void:
	var original: Array = range(20)
	var first: Array = original.duplicate()
	var second: Array = original.duplicate()
	RngService.new(5).shuffle(&"shuffle", first)
	RngService.new(5).shuffle(&"shuffle", second)
	assert_eq(first, second, "same seed, same order")
	assert_ne(first, original, "the order changes")
	var sorted: Array = first.duplicate()
	sorted.sort()
	assert_eq(sorted, original, "every element is kept exactly once")


func test_shuffle_keeps_duplicate_counts() -> void:
	var deck: Array = [&"get_to_it", &"get_to_it", &"get_to_it", &"brace", &"brace", &"tidy_up"]
	var shuffled: Array = deck.duplicate()
	RngService.new(17).shuffle(&"shuffle", shuffled)
	assert_eq(shuffled.size(), deck.size())
	for card_id: StringName in [&"get_to_it", &"brace", &"tidy_up"]:
		assert_eq(shuffled.count(card_id), deck.count(card_id), "%s count kept" % card_id)


func test_shuffle_with_a_different_seed_gives_a_different_order() -> void:
	var first: Array = range(20)
	var second: Array = range(20)
	RngService.new(5).shuffle(&"shuffle", first)
	RngService.new(6).shuffle(&"shuffle", second)
	assert_ne(first, second)


func test_shuffle_of_empty_and_single_item_arrays() -> void:
	var rng := RngService.new(5)
	var empty: Array = []
	var single: Array = [&"only"]
	rng.shuffle(&"shuffle", empty)
	rng.shuffle(&"shuffle", single)
	assert_eq(empty.size(), 0)
	assert_eq(single.size(), 1)
	assert_eq(single[0], &"only")


# ---------------------------------------------------------------- save and restore

func test_get_state_has_every_stream_and_the_seed() -> void:
	var saved := RngService.new(2024).get_state()
	assert_eq(int(saved["master_seed"]), 2024)
	var streams: Dictionary = saved["streams"]
	assert_eq(streams.size(), RngService.STREAMS.size())
	for stream_name: StringName in RngService.STREAMS:
		assert_true(streams.has(String(stream_name)), "state has %s" % stream_name)


func test_set_state_restores_every_stream_exactly() -> void:
	var rng := RngService.new(2024)
	for i: int in RngService.STREAMS.size():
		_draws(rng, RngService.STREAMS[i], i * 3 + 1)
	var saved := rng.get_state()
	var expected: Dictionary[StringName, Array] = {}
	for stream_name: StringName in RngService.STREAMS:
		expected[stream_name] = _draws(rng, stream_name)
	rng.set_state(saved)
	for stream_name: StringName in RngService.STREAMS:
		assert_eq(_draws(rng, stream_name), expected[stream_name], "stream %s restored" % stream_name)


func test_set_state_on_a_fresh_service_continues_the_saved_sequences() -> void:
	var original := RngService.new(555)
	_draws(original, &"shuffle", 11)
	_draws(original, &"map", 4)
	var saved := original.get_state()
	var restored := RngService.new(1)
	restored.set_state(saved)
	assert_eq(restored.master_seed, 555)
	for stream_name: StringName in RngService.STREAMS:
		assert_eq(_draws(restored, stream_name), _draws(original, stream_name), "stream %s continues" % stream_name)


func test_saved_state_is_a_snapshot() -> void:
	var rng := RngService.new(9)
	var saved := rng.get_state()
	var first := _draws(rng, &"loot")
	var saved_again := rng.get_state()
	assert_ne(saved_again, saved, "drawing moves the stream on, not the saved copy")
	rng.set_state(saved)
	assert_eq(_draws(rng, &"loot"), first)

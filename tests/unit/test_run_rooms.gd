extends GutTest
## RunEngine rooms: Tea Break (spec 13.3), Supply Room (13.5) and Office Gossip with every run op (13.6).
## Every test builds its own small ActMap, so none depends on MapGenerator.

const Fixture := preload("res://tests/helpers/combat_fixture.gd")

const SEEDS := 20


# ================================================================ Tea Break

func test_rest_recovers_its_percent_rounded_down() -> void:
	var percent := int(Fixture.db().run_config["tea_break_heal_percent"])
	var helper_max := _job_security(&"helper")
	var run := _run(["tea_break"])
	run.heroes[0].job_security = 40
	assert_eq(run.choose_node(0), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.TEA_BREAK)
	run.take_events()
	assert_eq(run.rest(0), RunEngine.OK)
	assert_eq(run.heroes[0].job_security, mini(helper_max, 40 + _percent_of(helper_max, percent)),
		"%d%% of %d" % [percent, helper_max])
	assert_eq(run.phase, RunEngine.Phase.MAP, "the only hero chose")
	var types := _types(run.take_events())
	assert_has(types, &"rested")
	assert_has(types, &"job_security_changed")
	assert_eq(run.rest(0), RunEngine.ERR_WRONG_PHASE)

	var hunter := _run(["tea_break"], 1, ["hunter"])
	hunter.heroes[0].job_security = 10
	hunter.choose_node(0)
	hunter.rest(0)
	var hunter_max := _job_security(&"hunter")
	assert_eq(hunter.heroes[0].job_security, mini(hunter_max, 10 + _percent_of(hunter_max, percent)),
		"%d%% of %d, rounded down" % [percent, hunter_max])


func test_rest_is_capped_at_max() -> void:
	var run := _run(["tea_break"])
	run.heroes[0].job_security = _job_security(&"helper") - 1
	run.choose_node(0)
	assert_eq(run.rest(0), RunEngine.OK)
	assert_eq(run.heroes[0].job_security, _job_security(&"helper"))


func test_upgrade_card_at_tea_break() -> void:
	var deck_size := _deck_size(&"helper")
	var run := _run(["tea_break"])
	assert_eq(run.upgrade_card(0, 0), RunEngine.ERR_WRONG_PHASE)
	run.heroes[0].deck.append(&"mishap")
	run.heroes[0].deck[1] = &"helper_get_to_it+"
	var brace_index := run.heroes[0].deck.find(&"helper_brace")
	run.choose_node(0)
	assert_eq(run.upgrade_card(1, 0), RunEngine.ERR_BAD_HERO)
	assert_eq(run.upgrade_card(0, 99), RunEngine.ERR_BAD_INDEX)
	assert_eq(run.upgrade_card(0, -1), RunEngine.ERR_BAD_INDEX)
	assert_eq(run.upgrade_card(0, 1), RunEngine.ERR_REQUIREMENT, "already upgraded")
	assert_eq(run.upgrade_card(0, deck_size), RunEngine.ERR_REQUIREMENT, "a Mishap cannot be upgraded")
	assert_eq(run.phase, RunEngine.Phase.TEA_BREAK, "nothing changed on error")
	run.take_events()
	assert_eq(run.upgrade_card(0, brace_index), RunEngine.OK)
	assert_eq(run.heroes[0].deck[brace_index], &"helper_brace+")
	assert_eq(run.heroes[0].deck.size(), deck_size + 1)
	var upgraded := _of_type(run.take_events(), &"card_upgraded")
	assert_eq(upgraded.size(), 1)
	assert_eq(upgraded[0].data["card"], "helper_brace+")
	assert_eq(run.phase, RunEngine.Phase.MAP)


func test_tea_break_waits_for_every_living_hero() -> void:
	var run := _run(["tea_break"], 1, ["helper", "hunter", "crow"])
	run.heroes[2].job_security = 0
	run.choose_node(0)
	assert_eq(run.rest(2), RunEngine.ERR_BAD_HERO, "a hero who is out does not choose")
	assert_eq(run.rest(0), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.TEA_BREAK, "the Hunter has not chosen yet")
	assert_eq(run.rest(0), RunEngine.ERR_ALREADY_DONE)
	assert_eq(run.upgrade_card(0, 0), RunEngine.ERR_ALREADY_DONE, "one choice per hero")
	var hunter_first := run.heroes[1].deck[0]
	assert_eq(run.upgrade_card(1, 0), RunEngine.OK)
	assert_eq(run.heroes[1].deck[0], StringName(String(hunter_first) + "+"))
	assert_eq(run.phase, RunEngine.Phase.MAP)
	assert_true(run.tea_break_done.is_empty())


# ================================================================ Supply Room: stock

func test_shop_stock_and_prices() -> void:
	var db := Fixture.db()
	var shop_config := _shop_config()
	var prices: Dictionary = shop_config["card_prices"]
	for seed_value: int in range(1, SEEDS + 1):
		var run := _run(["supply_room"], seed_value)
		run.perks = [&"lucky_mug", &"tea_flask"] as Array[StringName]
		run.take_events()
		assert_eq(run.choose_node(0), RunEngine.OK)
		assert_eq(run.phase, RunEngine.Phase.SUPPLY_ROOM)
		assert_eq(_of_type(run.take_events(), &"shop_rolled").size(), 1)
		var shop := run.shop
		assert_eq(shop.cards.size(), int(shop_config["cards"]))
		var unique: Dictionary = {}
		for item: ShopStock.Item in shop.cards:
			var card := db.card_def(item.id)
			unique[item.id] = true
			assert_eq(card.hero, &"helper")
			assert_eq(item.hero, 0)
			assert_does_not_have([&"starter", &"special"], card.rarity)
			var price_range: Array = prices[String(card.rarity)]
			assert_between(item.price, int(price_range[0]), int(price_range[1]), "%s card price" % card.rarity)
			assert_false(item.sold)
		assert_eq(unique.size(), int(shop_config["cards"]), "different cards")
		assert_eq(shop.perks.size(), int(shop_config["perks"]))
		assert_eq(_distinct_ids(shop.perks), shop.perks.size(), "different Perks")
		for item: ShopStock.Item in shop.perks:
			assert_does_not_have(run.perks, item.id, "never a Perk the team owns")
			_assert_price_near(item.price, db.perks[item.id].price)
		assert_eq(shop.snacks.size(), int(shop_config["snacks"]))
		assert_eq(_distinct_ids(shop.snacks), shop.snacks.size(), "different Snacks")
		for item: ShopStock.Item in shop.snacks:
			_assert_price_near(item.price, db.snacks[item.id].price)
		assert_eq(shop.removal_price, int(shop_config["removal_price"]))
		assert_false(shop.removal_used)


func test_shop_rolls_cards_for_each_living_hero() -> void:
	var run := _run(["supply_room"], 4, ["helper", "minister", "crow"])
	run.heroes[2].job_security = 0
	run.choose_node(0)
	assert_eq(run.shop.cards.size(), 2 * int(_shop_config()["cards"]), "the shop's cards for each of the 2 living heroes")
	for item: ShopStock.Item in run.shop.cards:
		assert_eq(Fixture.db().card_def(item.id).hero, run.heroes[item.hero].hero_id)
		assert_ne(item.hero, 2)


# ================================================================ Supply Room: buying

func test_buy_card() -> void:
	var run := _run(["supply_room"])
	assert_eq(run.buy_card(0, 0), RunEngine.ERR_WRONG_PHASE)
	run.choose_node(0)
	var item := run.shop.cards[0]
	var deck_size := _deck_size(&"helper")
	assert_eq(run.buy_card(run.shop.cards.size(), 0), RunEngine.ERR_BAD_INDEX)
	assert_eq(run.buy_card(-1, 0), RunEngine.ERR_BAD_INDEX)
	assert_eq(run.buy_card(0, 1), RunEngine.ERR_BAD_HERO)
	run.pay = item.price - 1
	assert_eq(run.buy_card(0, 0), RunEngine.ERR_NOT_ENOUGH_PAY)
	assert_false(item.sold, "nothing changed on error")
	assert_eq(run.heroes[0].deck.size(), deck_size)
	assert_eq(run.pay, item.price - 1)
	run.pay = 500
	run.take_events()
	assert_eq(run.buy_card(0, 0), RunEngine.OK)
	assert_eq(run.pay, 500 - item.price)
	assert_true(item.sold)
	assert_eq(run.heroes[0].deck[deck_size], item.id)
	var types := _types(run.take_events())
	assert_has(types, &"pay_changed")
	assert_has(types, &"card_added")
	assert_eq(run.buy_card(0, 0), RunEngine.ERR_ALREADY_DONE, "each item once")


func test_buy_card_only_for_the_hero_whose_card_it_is() -> void:
	var run := _run(["supply_room"], 2, ["helper", "hunter"])
	run.pay = 1000
	run.choose_node(0)
	var helper_index := -1
	for i: int in run.shop.cards.size():
		if run.shop.cards[i].hero == 0:
			helper_index = i
			break
	assert_eq(run.buy_card(helper_index, 1), RunEngine.ERR_BAD_HERO, "the Hunter cannot buy a Helper card")
	assert_eq(run.buy_card(helper_index, 0), RunEngine.OK)


func test_buy_perk() -> void:
	var run := _run(["supply_room"])
	assert_eq(run.buy_perk(0), RunEngine.ERR_WRONG_PHASE)
	run.choose_node(0)
	var index := run.shop.perks.size() - 1
	var item := run.shop.perks[index]
	assert_eq(run.buy_perk(run.shop.perks.size()), RunEngine.ERR_BAD_INDEX)
	run.pay = item.price - 1
	assert_eq(run.buy_perk(index), RunEngine.ERR_NOT_ENOUGH_PAY)
	assert_true(run.perks.is_empty())
	run.pay = 1000
	run.take_events()
	assert_eq(run.buy_perk(index), RunEngine.OK)
	assert_eq(run.perks, [item.id] as Array[StringName])
	assert_eq(run.pay, 1000 - item.price)
	assert_has(_types(run.take_events()), &"perk_gained")
	assert_eq(run.buy_perk(index), RunEngine.ERR_ALREADY_DONE)


func test_buy_snack() -> void:
	var run := _run(["supply_room"])
	assert_eq(run.buy_snack(0, 0), RunEngine.ERR_WRONG_PHASE)
	run.choose_node(0)
	var item := run.shop.snacks[0]
	assert_eq(run.buy_snack(run.shop.snacks.size(), 0), RunEngine.ERR_BAD_INDEX)
	assert_eq(run.buy_snack(0, 1), RunEngine.ERR_BAD_HERO)
	run.heroes[0].snacks = _full_snack_slots()
	assert_eq(run.buy_snack(0, 0), RunEngine.ERR_NO_SLOT)
	run.heroes[0].snacks.clear()
	run.pay = item.price - 1
	assert_eq(run.buy_snack(0, 0), RunEngine.ERR_NOT_ENOUGH_PAY)
	run.pay = 1000
	assert_eq(run.buy_snack(0, 0), RunEngine.OK)
	assert_eq(run.heroes[0].snacks, [item.id] as Array[StringName])
	assert_eq(run.pay, 1000 - item.price)
	assert_eq(run.buy_snack(0, 0), RunEngine.ERR_ALREADY_DONE)


func test_remove_card_and_the_removal_price_rises() -> void:
	var removal_price := int(_shop_config()["removal_price"])
	var deck_size := _deck_size(&"helper")
	var run := _run(["supply_room", "supply_room"])
	var tidy_up := run.heroes[0].deck.find(&"helper_tidy_up")
	assert_eq(run.remove_card(0, 0), RunEngine.ERR_WRONG_PHASE)
	run.choose_node(0)
	assert_eq(run.remove_card(1, 0), RunEngine.ERR_BAD_HERO)
	assert_eq(run.remove_card(0, deck_size), RunEngine.ERR_BAD_INDEX)
	run.pay = removal_price - 1
	assert_eq(run.remove_card(0, tidy_up), RunEngine.ERR_NOT_ENOUGH_PAY)
	assert_eq(run.removal_uses, 0)
	run.pay = removal_price + 225
	run.take_events()
	assert_eq(run.remove_card(0, tidy_up), RunEngine.OK)
	assert_eq(run.pay, 225)
	assert_eq(run.heroes[0].deck.size(), deck_size - 1)
	assert_does_not_have(run.heroes[0].deck, &"helper_tidy_up")
	assert_eq(run.removal_uses, 1)
	var removed := _of_type(run.take_events(), &"card_removed")
	assert_eq(removed.size(), 1)
	assert_eq(removed[0].data["card"], "helper_tidy_up")
	assert_eq(run.remove_card(0, 0), RunEngine.ERR_ALREADY_DONE, "one removal per Supply Room")
	assert_eq(run.leave_shop(), RunEngine.OK)
	run.choose_node(1)
	assert_eq(run.shop.removal_price, removal_price + int(_shop_config()["removal_price_step"]), "the base price plus one step after one use")


func test_leave_shop() -> void:
	var run := _run(["supply_room", "job"])
	assert_eq(run.leave_shop(), RunEngine.ERR_WRONG_PHASE)
	run.choose_node(0)
	assert_eq(run.leave_shop(), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.MAP)
	assert_null(run.shop)
	assert_eq(run.leave_shop(), RunEngine.ERR_WRONG_PHASE)


# ================================================================ Office Gossip

func test_gossip_picks_unseen_events_of_the_act() -> void:
	var act_one := 0
	for event_def: EventDef in Fixture.db().events.values():
		if event_def.act == 1:
			act_one += 1
	var types: Array = []
	for i: int in act_one + 1:
		types.append("gossip")
	var run := _run(types, 8)
	for node_id: int in act_one:
		run.take_events()
		assert_eq(run.choose_node(node_id), RunEngine.OK)
		assert_eq(run.phase, RunEngine.Phase.GOSSIP)
		assert_eq(Fixture.db().events[run.current_event].act, 1)
		assert_eq(_of_type(run.take_events(), &"event_started").size(), 1)
		assert_eq(run.choose_option(_first_choosable_option(run)), RunEngine.OK)
	assert_eq(run.seen_events.size(), act_one)
	var unique: Dictionary = {}
	for event_id: StringName in run.seen_events:
		unique[event_id] = true
	assert_eq(unique.size(), act_one, "never the same event twice")
	run.take_events()
	assert_eq(run.choose_node(act_one), RunEngine.OK)
	assert_eq(run.phase, RunEngine.Phase.GOSSIP, "every event seen: events may repeat")
	assert_true(unique.has(run.current_event), "the repeat is one of the act's events")
	assert_has(_types(run.take_events()), &"event_started")


func test_choose_option_errors_and_min_pay() -> void:
	var vending: EventDef = Fixture.db().events[&"vending_machine"]
	var paid := vending.options[0]
	var min_pay := paid.min_pay
	var run := _gossip_run(&"vending_machine")
	assert_eq(run.choose_option(vending.options.size()), RunEngine.ERR_BAD_INDEX)
	assert_eq(run.choose_option(-1), RunEngine.ERR_BAD_INDEX)
	assert_false(run.can_choose_option(vending.options.size()))
	run.pay = min_pay - 1
	assert_false(run.can_choose_option(0), "needs %d Pay" % min_pay)
	assert_true(run.can_choose_option(1))
	assert_eq(run.choose_option(0), RunEngine.ERR_REQUIREMENT)
	assert_eq(run.phase, RunEngine.Phase.GOSSIP, "nothing changed on error")
	assert_eq(run.pay, min_pay - 1)
	run.pay = min_pay
	assert_true(run.can_choose_option(0))
	run.take_events()
	assert_eq(run.choose_option(0), RunEngine.OK)
	assert_eq(run.pay, maxi(0, min_pay - _option_amount(paid, &"lose_pay")))
	assert_eq(run.heroes[0].snacks.size(), mini(_option_amount(paid, &"gain_snack"), _snack_slots()))
	assert_eq(run.phase, RunEngine.Phase.MAP)
	assert_eq(run.current_event, &"")
	var types := _types(run.take_events())
	assert_eq(types[0], &"option_chosen")
	assert_has(types, &"snack_gained")
	assert_false(run.can_choose_option(0), "not in Gossip any more")
	assert_eq(run.choose_option(0), RunEngine.ERR_WRONG_PHASE)


func test_every_event_option_in_data_runs() -> void:
	for event_def: EventDef in Fixture.db().events.values():
		for option_index: int in event_def.options.size():
			var run := _gossip_run(event_def.id)
			run.pay = 1000
			# So every op has something to change: a Mishap to remove, Job Security to recover.
			run.heroes[0].deck.append(&"mishap")
			run.heroes[0].job_security = 50
			run.take_events()
			assert_eq(run.choose_option(option_index), RunEngine.OK, "%s option %d" % [event_def.id, option_index])
			assert_eq(run.phase, RunEngine.Phase.MAP)
			var events := run.take_events()
			assert_eq(events[0].type, &"option_chosen")
			if not event_def.options[option_index].effects.is_empty():
				assert_gt(events.size(), 2, "%s option %d changed something" % [event_def.id, option_index])


func test_option_that_knocks_out_every_hero_loses_the_run() -> void:
	var fire_drill: EventDef = Fixture.db().events[&"fire_drill"]
	var run := _gossip_run(&"fire_drill")
	run.heroes[0].job_security = mini(10, _option_amount(fire_drill.options[1], &"lose_job_security"))
	run.take_events()
	assert_eq(run.choose_option(1), RunEngine.OK)
	assert_eq(run.heroes[0].job_security, 0)
	assert_eq(run.phase, RunEngine.Phase.LOST)
	var types := _types(run.take_events())
	assert_has(types, &"hero_out")
	assert_has(types, &"run_lost")


# ================================================================ run ops (RunEffects)

func test_op_gain_and_lose_pay() -> void:
	var start := int(Fixture.db().run_config["starting_pay"])
	var run := _run(["job"])
	_apply(run, {"op": "gain_pay", "amount": 40})
	assert_eq(run.pay, start + 40)
	_apply(run, {"op": "lose_pay", "amount": 30})
	assert_eq(run.pay, start + 10)
	_apply(run, {"op": "lose_pay", "amount": start + 500})
	assert_eq(run.pay, 0, "Pay never goes below 0")
	var changed := _of_type(run.take_events(), &"pay_changed")
	assert_eq(changed.size(), 3)
	assert_eq(changed[2].data["delta"], -(start + 10))


func test_op_heal_amount_and_percent() -> void:
	var helper_max := _job_security(&"helper")
	var run := _run(["job"])
	run.heroes[0].job_security = 40
	_apply(run, {"op": "heal", "amount": 5})
	assert_eq(run.heroes[0].job_security, 45)
	_apply(run, {"op": "heal", "percent": 25})
	assert_eq(run.heroes[0].job_security, mini(helper_max, 45 + _percent_of(helper_max, 25)), "25% of max")
	_apply(run, {"op": "heal", "amount": helper_max})
	assert_eq(run.heroes[0].job_security, helper_max, "capped at max")
	var hunter_max := _job_security(&"hunter")
	var hunter := _run(["job"], 1, ["hunter"])
	hunter.heroes[0].job_security = 10
	_apply(hunter, {"op": "heal", "percent": 25})
	assert_eq(hunter.heroes[0].job_security, mini(hunter_max, 10 + _percent_of(hunter_max, 25)), "25% of max, rounded down")


func test_op_lose_job_security_and_gain_max() -> void:
	var helper_max := _job_security(&"helper")
	var run := _run(["job"])
	_apply(run, {"op": "lose_job_security", "amount": 6})
	assert_eq(run.heroes[0].job_security, helper_max - 6)
	_apply(run, {"op": "gain_max_job_security", "amount": 5})
	assert_eq(run.heroes[0].max_job_security, helper_max + 5)
	assert_eq(run.heroes[0].job_security, helper_max - 6 + 5, "raising max also raises Job Security")
	var changed := _of_type(run.take_events(), &"job_security_changed")
	assert_eq(changed.size(), 2)
	assert_eq(changed[1].data["max_job_security"], helper_max + 5)


func test_op_add_card() -> void:
	var deck_size := _deck_size(&"helper")
	var run := _run(["job"])
	_apply(run, {"op": "add_card", "card": "helper_fetch"})
	assert_eq(run.heroes[0].deck[deck_size], &"helper_fetch")
	for seed_value: int in range(1, 11):
		var rare := _run(["job"], seed_value)
		_apply(rare, {"op": "add_card", "rarity": "rare"})
		var card := Fixture.db().card_def(rare.heroes[0].deck[deck_size])
		assert_eq(card.rarity, &"rare")
		assert_eq(card.hero, &"helper")
	assert_has(_types(run.take_events()), &"card_added")


func test_op_upgrade_random() -> void:
	for seed_value: int in range(1, 11):
		var run := _run(["job"], seed_value)
		_apply(run, {"op": "upgrade_random", "amount": 2})
		assert_eq(_upgraded_count(run.heroes[0].deck), 2, "two different cards upgraded")
		assert_eq(run.heroes[0].deck.size(), _deck_size(&"helper"))
		assert_eq(_of_type(run.take_events(), &"card_upgraded").size(), 2)
	var few := _run(["job"])
	few.heroes[0].deck = [&"helper_brace", &"helper_brace+", &"mishap"] as Array[StringName]
	_apply(few, {"op": "upgrade_random", "amount": 2})
	assert_eq(few.heroes[0].deck, [&"helper_brace+", &"helper_brace+", &"mishap"] as Array[StringName],
			"only one card could be upgraded")


func test_op_add_deck_mishap_and_remove_mishaps() -> void:
	var deck_size := _deck_size(&"helper")
	var run := _run(["job"])
	_apply(run, {"op": "add_deck_mishap", "amount": 2})
	assert_eq(run.heroes[0].deck.size(), deck_size + 2)
	assert_eq(run.heroes[0].deck.count(&"mishap"), 2, "config mishap_card")
	_apply(run, {"op": "add_deck_mishap", "amount": 1, "card": "mess"})
	assert_eq(run.heroes[0].deck[deck_size + 2], &"mess")
	run.take_events()
	_apply(run, {"op": "remove_mishaps"})
	assert_eq(run.heroes[0].deck, Fixture.db().heroes[&"helper"].deck, "every Mishap-type card removed")
	assert_eq(_of_type(run.take_events(), &"card_removed").size(), 3)


func test_op_gain_perk() -> void:
	var run := _run(["job"])
	_apply(run, {"op": "gain_perk", "perk": "tea_flask"})
	assert_eq(run.perks, [&"tea_flask"] as Array[StringName])
	_apply(run, {"op": "gain_perk", "perk": "tea_flask"})
	assert_eq(run.perks.size(), 1, "an owned Perk is not added twice")
	run.perks = _all_perks_but(&"paperweight")
	_apply(run, {"op": "gain_perk"})
	assert_has(run.perks, &"paperweight", "random Perk: one the team does not own")
	var before := run.perks.size()
	_apply(run, {"op": "gain_perk"})
	assert_eq(run.perks.size(), before, "owns every Perk: nothing happens")


func test_op_gain_snack() -> void:
	var run := _run(["job"])
	_apply(run, {"op": "gain_snack", "amount": 2})
	assert_eq(run.heroes[0].snacks.size(), mini(2, _snack_slots()))
	for snack_id: StringName in run.heroes[0].snacks:
		assert_true(Fixture.db().snacks.has(snack_id))
	_apply(run, {"op": "gain_snack", "amount": 2})
	assert_eq(run.heroes[0].snacks.size(), mini(4, _snack_slots()), "only the free slots are filled")
	var given := _run(["job"])
	_apply(given, {"op": "gain_snack", "snack": "hot_tea"})
	assert_eq(given.heroes[0].snacks, [&"hot_tea"] as Array[StringName], "amount defaults to 1")
	assert_has(_types(given.take_events()), &"snack_gained")


func test_hero_ops_reach_every_living_hero() -> void:
	var run := _run(["job"], 1, ["helper", "hunter", "crow"])
	run.heroes[2].job_security = 0
	_apply(run, {"op": "add_card", "rarity": "common"})
	_apply(run, {"op": "lose_job_security", "amount": 5})
	var helper_deck := _deck_size(&"helper")
	var hunter_deck := _deck_size(&"hunter")
	assert_eq(run.heroes[0].deck.size(), helper_deck + 1)
	assert_eq(Fixture.db().card_def(run.heroes[0].deck[helper_deck]).hero, &"helper")
	assert_eq(run.heroes[1].deck.size(), hunter_deck + 1)
	assert_eq(Fixture.db().card_def(run.heroes[1].deck[hunter_deck]).hero, &"hunter")
	assert_eq(run.heroes[2].deck.size(), _deck_size(&"crow"), "a hero who is out is skipped")
	assert_eq(run.heroes[0].job_security, _job_security(&"helper") - 5)
	assert_eq(run.heroes[1].job_security, _job_security(&"hunter") - 5)
	assert_eq(run.heroes[2].job_security, 0)


# ================================================================ helpers

## Tuning read from the data, so rebalancing it does not break the tests.
func _shop_config() -> Dictionary:
	return Fixture.db().run_config["shop"]


func _snack_slots() -> int:
	return int(Fixture.db().run_config["snack_slots"])


func _job_security(hero_id: StringName) -> int:
	var hero: HeroDef = Fixture.db().heroes[hero_id]
	return hero.job_security


func _deck_size(hero_id: StringName) -> int:
	var hero: HeroDef = Fixture.db().heroes[hero_id]
	return hero.deck.size()


## value * percent / 100, rounded down (spec 13).
func _percent_of(value: int, percent: int) -> int:
	return floori(value * percent / 100.0)


## The amount of the first effect with this op in an event option.
func _option_amount(option: EventOption, op: StringName) -> int:
	for effect: Dictionary in option.effects:
		if EffectData.op_of(effect) == op:
			return int(effect.get("amount", 0))
	return 0


## A Snack list that fills every snack slot.
func _full_snack_slots() -> Array[StringName]:
	var out: Array[StringName] = []
	for i: int in _snack_slots():
		out.append(&"hot_tea")
	return out


func _distinct_ids(items: Array[ShopStock.Item]) -> int:
	var unique: Dictionary = {}
	for item: ShopStock.Item in items:
		unique[item.id] = true
	return unique.size()


func _run(types: Array, seed_value: int = 1, hero_ids: Array = ["helper"]) -> RunEngine:
	var ids: Array[StringName] = []
	for hero_id: Variant in hero_ids:
		ids.append(StringName(str(hero_id)))
	return RunEngine.new(Fixture.db(), seed_value, ids, _line_map(types))


## One node per floor, of the given types, each leading to the next.
func _line_map(types: Array) -> ActMap:
	var act_map := ActMap.new()
	for i: int in types.size():
		var map_node := MapNode.new()
		map_node.id = i
		map_node.floor_number = i + 1
		map_node.column = 3
		map_node.type = StringName(str(types[i]))
		if i + 1 < types.size():
			map_node.next.append(i + 1)
		act_map.nodes[i] = map_node
	return act_map


## A run inside an Office Gossip room showing the given event.
func _gossip_run(event_id: StringName) -> RunEngine:
	var run := _run(["gossip"])
	assert_eq(run.choose_node(0), RunEngine.OK)
	run.current_event = event_id
	return run


func _apply(run: RunEngine, effect: Dictionary) -> void:
	RunEffects.apply(run, [effect] as Array[Dictionary])


func _assert_price_near(price: int, base: int) -> void:
	var variance := int(_shop_config()["item_price_variance_percent"])
	var spread := _percent_of(base, variance)
	assert_between(price, base - spread, base + spread, "price within %d%% of %d" % [variance, base])


func _upgraded_count(deck: Array[StringName]) -> int:
	var count: int = 0
	for entry: StringName in deck:
		if String(entry).ends_with("+"):
			count += 1
	return count


func _all_perks_but(kept_out: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for perk_id: StringName in Fixture.db().perks:
		if perk_id != kept_out:
			out.append(perk_id)
	return out


func _first_choosable_option(run: RunEngine) -> int:
	for i: int in Fixture.db().events[run.current_event].options.size():
		if run.can_choose_option(i):
			return i
	return -1


func _types(events: Array[RunEvent]) -> Array[StringName]:
	var out: Array[StringName] = []
	for event: RunEvent in events:
		out.append(event.type)
	return out


func _of_type(events: Array[RunEvent], type: StringName) -> Array[RunEvent]:
	var out: Array[RunEvent] = []
	for event: RunEvent in events:
		if event.type == type:
			out.append(event)
	return out

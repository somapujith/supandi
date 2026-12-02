extends GutTest
## Content loads from data/ with no validation errors, and the validator catches bad data.


func test_default_content_is_valid() -> void:
	var db := ContentDb.load_default()
	var errors := db.validate()
	assert_eq(errors.size(), 0, "Validation errors:\n" + "\n".join(errors))


func test_default_content_has_every_hero_and_enemy() -> void:
	var db := ContentDb.load_default()
	for hero_id: StringName in [&"helper", &"hunter", &"minister", &"crow"]:
		assert_true(db.heroes.has(hero_id), "missing hero %s" % hero_id)
		assert_eq(db.heroes[hero_id].deck.size(), 10, "%s starts with 10 cards" % hero_id)
	assert_eq(db.encounters.size(), 8)


func test_every_card_text_and_upgrade_exist() -> void:
	var db := ContentDb.load_default()
	for card: CardDef in db.cards.values():
		if card.type == &"mishap":
			assert_false(card.can_upgrade(), "%s: mishaps do not upgrade" % card.id)
		else:
			assert_true(card.can_upgrade(), "%s has an upgrade" % card.id)


func test_upgraded_entry_uses_overrides() -> void:
	var db := ContentDb.load_default()
	var base := db.card_def(&"helper_get_to_it")
	var upgraded := db.card_def(&"helper_get_to_it+")
	assert_false(base.is_upgraded)
	assert_true(upgraded.is_upgraded)
	# The amounts come from the card's own JSON, so retuning it does not break the test.
	var upgrade_overrides: Dictionary = base.source["upgrade"]
	var upgraded_effect: Dictionary = (upgrade_overrides["effects"] as Array)[0]
	var base_effect: Dictionary = (base.source["effects"] as Array)[0]
	assert_eq(int(upgraded.effects[0]["amount"]), int(upgraded_effect["amount"]), "the upgrade's amount")
	assert_eq(int(base.effects[0]["amount"]), int(base_effect["amount"]), "base card is unchanged")
	assert_same(upgraded, db.card_def(&"helper_get_to_it+"), "upgraded form is cached")


func test_needs_target_is_derived_from_effects() -> void:
	var db := ContentDb.load_default()
	assert_true(db.card_def(&"helper_get_to_it").needs_target)
	assert_false(db.card_def(&"helper_brace").needs_target)
	assert_true(db.card_def(&"minister_cunning_plan").needs_target, "nested scheme target counts")
	assert_false(db.card_def(&"minister_long_con").needs_target)


func test_validator_reports_bad_ops_targets_and_refs() -> void:
	var db := ContentDb.load_default()
	db.cards[&"bad_card"] = CardDef.from_dict({
		"id": "bad_card", "name": "Bad", "hero": "helper", "type": "attack", "rarity": "common", "cost": 1,
		"text": "Bad.", "effects": [
			{"op": "explode", "amount": 1},
			{"op": "progress", "amount": 3, "target": "everyone"},
			{"op": "apply_status", "status": "no_such_status", "amount": 1},
		],
	})
	var joined := "\n".join(db.validate())
	assert_string_contains(joined, "card bad_card op explode: unknown op")
	assert_string_contains(joined, "unknown target 'everyone'")
	assert_string_contains(joined, "status 'no_such_status' does not exist")

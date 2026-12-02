class_name RunRooms
extends VBoxContainer
## Room presentation only. RunScreen owns commands, persistence and event consumption.

var db: ContentDb
var run: RunEngine
var _action: Callable


func configure(content: ContentDb, active_run: RunEngine, action: Callable) -> void:
	db = content
	run = active_run
	_action = action
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 16)
	UiStyle.clear(self)
	match run.phase:
		RunEngine.Phase.REWARDS: _build_rewards()
		RunEngine.Phase.TEA_BREAK: _build_tea_break()
		RunEngine.Phase.SUPPLY_ROOM: _build_shop()
		RunEngine.Phase.GOSSIP: _build_gossip()


func _do(command_name: StringName, arguments: Array = []) -> void:
	_action.call(command_name, arguments)


func _heading(title: String, subtitle: String) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PAPER, UiStyle.TEAL, 16))
	add_child(panel)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	panel.add_child(row)
	var copy: VBoxContainer = VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 10)
	row.add_child(copy)
	var heading: Label = UiStyle.label(title, 34, UiStyle.TEAL)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(heading)
	_paragraph(copy, subtitle, UiStyle.MUTED)
	var art: TextureRect = TextureRect.new()
	art.texture = load(background_path(run.phase)) as Texture2D
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = Vector2(320, 180)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(art)


static func background_path(phase: RunEngine.Phase) -> String:
	match phase:
		RunEngine.Phase.TEA_BREAK: return "res://assets/art/rooms/tea_break.png"
		RunEngine.Phase.SUPPLY_ROOM: return "res://assets/art/rooms/supply_room.png"
		RunEngine.Phase.GOSSIP: return "res://assets/art/rooms/gossip.png"
		RunEngine.Phase.REWARDS: return "res://assets/art/rooms/rewards.png"
		RunEngine.Phase.WON: return "res://assets/art/rooms/run_won.png"
		RunEngine.Phase.LOST: return "res://assets/art/rooms/run_lost.png"
	return "res://assets/art/rooms/map.png"


func _paragraph(parent: Node, text: String, color: Color = UiStyle.INK) -> Label:
	var label: Label = UiStyle.label(text, 18, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label


func _section(title: String) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PAPER, Color("c9bda8"), 14))
	add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	column.add_child(UiStyle.label(title, 23, UiStyle.TEAL))
	return column


func _flow(parent: Node) -> HFlowContainer:
	var result: HFlowContainer = HFlowContainer.new()
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_theme_constant_override("h_separation", 12)
	result.add_theme_constant_override("v_separation", 12)
	parent.add_child(result)
	return result


func _command_button(parent: Node, text: String, command_name: StringName, arguments: Array = [], reason: String = "") -> Button:
	var button: Button = UiStyle.button(text, _do.bind(command_name, arguments))
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = 44
	button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	# Flow children need an explicit wrap width before their height is measured.
	if parent is HFlowContainer:
		button.custom_minimum_size.x = 320
	parent.add_child(button)
	return button


func _card(parent: Node, entry: StringName, index: int, enabled: bool = false, reason: String = "") -> CardView:
	var view: CardView = CardView.new()
	parent.add_child(view)
	view.configure(CardInstance.new(index, db.card_def(entry)), enabled, reason)
	view.disabled = not enabled
	view.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return view


func _hero_name(index: int) -> String:
	return db.heroes[run.heroes[index].hero_id].name


func _preview_card(parent: Node, entry: StringName, index: int, reason: String = "") -> void:
	var view: CardView = _card(parent, entry, index, reason.is_empty(), reason)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.focus_mode = Control.FOCUS_NONE


func _build_rewards() -> void:
	var rewards: RunRewards = run.rewards
	_heading("Job done. Collect your rewards.", "Choose a card for each employee, collect your Pay, and take any items you want to keep.")
	var team: VBoxContainer = _section("TEAM REWARDS")
	var pay_reason: String = "Pay already collected." if rewards.pay_claimed else ""
	_command_button(team, "%d Pay · %s" % [rewards.pay, "Collected" if rewards.pay_claimed else "Collect"], &"claim_pay", [], pay_reason)
	if rewards.perk != &"":
		var perk: PerkDef = db.perks[rewards.perk]
		_paragraph(team, perk.name + " — " + perk.text)
		_command_button(team, "Collect Perk: " + perk.name, &"claim_perk", [], "Perk already collected." if rewards.perk_claimed or run.perks.has(rewards.perk) else "")
	for hero_index: int in run.heroes.size():
		if run.heroes[hero_index].is_out():
			continue
		var column: VBoxContainer = _section(_hero_name(hero_index))
		var cards_done: bool = rewards.card_done[hero_index]
		var offers: Array[StringName] = rewards.offers(hero_index)
		_paragraph(column, "Card choice complete." if cards_done else "Pick one card for your deck, or skip.", UiStyle.MUTED)
		var cards: HFlowContainer = _flow(column)
		for offer_index: int in offers.size():
			var view: CardView = _card(cards, offers[offer_index], offer_index, not cards_done, "Card choice complete." if cards_done else "")
			view.pressed.connect(_do.bind(&"pick_card", [hero_index, offer_index]))
		_command_button(column, "Skip card", &"skip_card", [hero_index], "Card choice complete." if cards_done else "")
		if rewards.snacks[hero_index] != &"":
			var snack: SnackDef = db.snacks[rewards.snacks[hero_index]]
			var snack_reason: String = ""
			if rewards.snack_claimed[hero_index]:
				snack_reason = "Snack already collected."
			elif not run.has_free_slot(hero_index):
				snack_reason = "No free Snack slot. Use a Snack in a future Job to make room."
			_paragraph(column, snack.name + " — " + snack.text)
			var snack_button: Button = _command_button(column, "Collect Snack: " + snack.name, &"claim_snack", [hero_index], snack_reason)
			snack_button.tooltip_text = snack.name + "\n" + snack.text + ("\n" + snack_reason if not snack_reason.is_empty() else "")
			if not snack_reason.is_empty():
				_paragraph(column, snack_reason, UiStyle.MUTED)
	_paragraph(self, "Anything unclaimed is lost when you leave.", UiStyle.CORAL)
	var leave: Button = _command_button(self, "Leave rewards  >", &"leave_rewards")
	leave.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.GOLD))


func _build_tea_break() -> void:
	_heading("Tea Break", "Each employee can rest or upgrade one card. Make your choice, then get back to the route.")
	for hero_index: int in run.heroes.size():
		var hero: RunHero = run.heroes[hero_index]
		var column: VBoxContainer = _section(_hero_name(hero_index))
		if hero.is_out():
			_paragraph(column, "Out of the run.", UiStyle.MUTED)
			continue
		if run.tea_break_done.has(hero_index):
			_paragraph(column, "Tea Break choice complete.", UiStyle.TEAL)
			continue
		var amount: int = RunEngine.percent_of(hero.max_job_security, int(db.run_config.get("tea_break_heal_percent", 0)))
		var choices: HFlowContainer = _flow(column)
		_command_button(choices, "Rest · heal %d Job Security" % amount, &"rest", [hero_index])
		var indices: Array[int] = run.upgradable_indices(hero_index)
		var picker: VBoxContainer = VBoxContainer.new()
		picker.add_theme_constant_override("separation", 12)
		column.add_child(picker)
		picker.visible = false
		var upgrade_button: Button = UiStyle.button("Upgrade · choose a card", _toggle_picker.bind(picker))
		upgrade_button.custom_minimum_size = Vector2(280, 44)
		upgrade_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		upgrade_button.disabled = indices.is_empty()
		upgrade_button.tooltip_text = "No cards can be upgraded." if indices.is_empty() else "Preview the current and upgraded cards before choosing."
		choices.add_child(upgrade_button)
		var upgrades: HFlowContainer = _flow(picker)
		for deck_index: int in indices:
			var entry: StringName = hero.deck[deck_index]
			var pair: VBoxContainer = VBoxContainer.new()
			pair.custom_minimum_size.x = 406
			pair.add_theme_constant_override("separation", 8)
			upgrades.add_child(pair)
			pair.add_child(UiStyle.label("CURRENT  →  UPGRADED", 15, UiStyle.MUTED))
			var before_after: HBoxContainer = HBoxContainer.new()
			before_after.add_theme_constant_override("separation", 12)
			pair.add_child(before_after)
			# The preview cards are inert; the explicit choice commits the upgrade.
			_preview_card(before_after, entry, deck_index)
			_preview_card(before_after, StringName(String(entry) + "+"), deck_index)
			_command_button(pair, "Upgrade " + db.card_def(entry).name, &"upgrade_card", [hero_index, deck_index])


func _toggle_picker(picker: Control) -> void:
	picker.visible = not picker.visible


func _stock_reason(item: ShopStock.Item, already_owned: bool = false) -> String:
	if item.sold:
		return "Already bought."
	if already_owned:
		return "The team already owns this Perk."
	if run.pay < item.price:
		return "Need %d Pay; the team has %d." % [item.price, run.pay]
	return ""


func _build_shop() -> void:
	_heading("Supply Room", "Spend the team's Pay on cards, Perks and Snacks, or remove a card from a deck.")
	var card_column: VBoxContainer = _section("CARDS")
	var cards: HFlowContainer = _flow(card_column)
	for stock_index: int in run.shop.cards.size():
		var item: ShopStock.Item = run.shop.cards[stock_index]
		var column: VBoxContainer = VBoxContainer.new()
		column.custom_minimum_size.x = 192
		column.add_theme_constant_override("separation", 8)
		cards.add_child(column)
		var reason: String = _stock_reason(item)
		_preview_card(column, item.id, stock_index, reason)
		var recipients: Array[int] = []
		for hero_index: int in run.living_hero_indices():
			if run.heroes[hero_index].hero_id == db.card_def(item.id).hero:
				recipients.append(hero_index)
		for hero_index: int in recipients:
			_command_button(column, "Buy · %d Pay\n%s" % [item.price, _hero_name(hero_index)], &"buy_card", [stock_index, hero_index], reason)
		if recipients.is_empty():
			_paragraph(column, "No eligible employee.", UiStyle.MUTED)
		if not reason.is_empty():
			_paragraph(column, reason, UiStyle.MUTED)
	var perks: VBoxContainer = _section("PERKS")
	for stock_index: int in run.shop.perks.size():
		var item: ShopStock.Item = run.shop.perks[stock_index]
		var perk: PerkDef = db.perks[item.id]
		var reason: String = _stock_reason(item, run.perks.has(item.id))
		_item_text(perks, perk.name, perk.text, reason)
		_command_button(perks, "Buy %s · %d Pay" % [perk.name, item.price], &"buy_perk", [stock_index], reason)
	var snacks: VBoxContainer = _section("SNACKS")
	for stock_index: int in run.shop.snacks.size():
		var item: ShopStock.Item = run.shop.snacks[stock_index]
		var snack: SnackDef = db.snacks[item.id]
		_item_text(snacks, snack.name, snack.text, _stock_reason(item))
		var recipients: HFlowContainer = _flow(snacks)
		for hero_index: int in run.living_hero_indices():
			var reason: String = _stock_reason(item)
			if reason.is_empty() and not run.has_free_slot(hero_index):
				reason = "No free Snack slot for " + _hero_name(hero_index) + "."
			var button: Button = _command_button(recipients, "Buy for %s · %d Pay" % [_hero_name(hero_index), item.price], &"buy_snack", [stock_index, hero_index], reason)
			button.tooltip_text = snack.name + "\n" + snack.text + ("\n" + reason if not reason.is_empty() else "")
	_build_removal()
	var leave: Button = _command_button(self, "Leave Supply Room  >", &"leave_shop")
	leave.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.GOLD))


func _item_text(parent: Node, title: String, description: String, reason: String) -> void:
	_paragraph(parent, title + " — " + description)
	if not reason.is_empty():
		_paragraph(parent, reason, UiStyle.MUTED)


func _build_removal() -> void:
	var section: VBoxContainer = _section("REMOVE A CARD · %d PAY" % run.shop.removal_price)
	var reason: String = ""
	if run.shop.removal_used:
		reason = "Card removal already used in this Supply Room."
	elif run.pay < run.shop.removal_price:
		reason = "Need %d Pay; the team has %d." % [run.shop.removal_price, run.pay]
	var picker: VBoxContainer = VBoxContainer.new()
	picker.visible = false
	var button: Button = UiStyle.button("Choose a card to remove", _toggle_picker.bind(picker))
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason
	section.add_child(button)
	if not reason.is_empty():
		_paragraph(section, reason, UiStyle.MUTED)
	section.add_child(picker)
	for hero_index: int in run.living_hero_indices():
		picker.add_child(UiStyle.label(_hero_name(hero_index), 20, UiStyle.TEAL))
		var cards: HFlowContainer = _flow(picker)
		for deck_index: int in run.heroes[hero_index].deck.size():
			var column: VBoxContainer = VBoxContainer.new()
			column.custom_minimum_size.x = 192
			cards.add_child(column)
			_preview_card(column, run.heroes[hero_index].deck[deck_index], deck_index, reason)
			_command_button(column, "Remove · %d Pay" % run.shop.removal_price, &"remove_card", [hero_index, deck_index], reason)


func _build_gossip() -> void:
	var event: EventDef = db.events[run.current_event]
	_heading("Office Gossip", "One story. Your choice.")
	var column: VBoxContainer = _section(event.name)
	_paragraph(column, event.text)
	for option_index: int in event.options.size():
		var option: EventOption = event.options[option_index]
		var enabled: bool = run.can_choose_option(option_index)
		var reason: String = "" if enabled else "Requires %d Pay; the team has %d." % [option.min_pay, run.pay]
		var text: String = option.text
		if option.min_pay > 0:
			text += "\nRequires %d Pay" % option.min_pay
		var button: Button = _command_button(column, text, &"choose_option", [option_index], reason)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if not enabled:
			_paragraph(column, reason, UiStyle.MUTED)

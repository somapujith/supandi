extends SceneTree
## UI-only Act 1 integration runner. Uses real generated maps and public UI commands.
## godot --headless --path . -s res://src/ui/debug/smoke_run.gd
## Isolated save path: never reads or replaces the player's Continue save.

const DEFAULT_SAVE_PATH: String = "user://sorry_boss_ui_smoke.json"
const COMMAND_CAP: int = 2500
const IDLE_FRAME_CAP: int = 3000

var _failures: PackedStringArray = []
var _commands: int = 0
var _run_commands: int = 0
var _wins: int = 0
var _losses: int = 0
var _snacks_used: int = 0
var _jobs: int = 0
var _room_counts: Dictionary[StringName, int] = {}
var _save_path: String = DEFAULT_SAVE_PATH
var _captures: bool = false
var _quick: bool = false
var _captured: Dictionary[StringName, bool] = {}
var _checkpoint_opened: bool = false
var _save_checks: int = 0


func _initialize() -> void:
	Engine.time_scale = 64.0
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--save-path="):
			_save_path = argument.trim_prefix("--save-path=")
		elif argument == "--captures":
			_captures = DisplayServer.get_name() != "headless"
		elif argument == "--quick":
			_quick = true
	_run.call_deferred()


func _run() -> void:
	var db: ContentDb = ContentDb.load_default()
	var seeds: Array[int] = [424242, 1701]
	var hero_ids: Array[StringName] = []
	for hero_id: StringName in db.heroes:
		hero_ids.append(hero_id)
	if _quick:
		seeds = [seeds[0]]
		hero_ids = [hero_ids[0]]
	if _captures:
		root.size = Vector2i(1440, 900)
		root.gui_embed_subwindows = true
		DirAccess.make_dir_recursive_absolute("res://src/ui/debug/captures")
		var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
		root.add_child(menu)
		await _capture(&"menu")
		menu.queue_free()
		await process_frame
	for seed_value: int in seeds:
		for hero_id: StringName in hero_ids:
			await _walk_run(db, seed_value, hero_id)
	RunSave.delete_save(_save_path)
	_check(_wins + _losses == seeds.size() * hero_ids.size(), "Every run reached a terminal outcome within its command cap")
	_check(_checkpoint_opened, "A saved combat checkpoint opened in a restored RunScreen")
	print("RUN UI SMOKE: %d wins, %d losses, %d Jobs, %d commands, %d Snacks used, %d save/load checks; rooms %s; %d failures" % [_wins, _losses, _jobs, _commands, _snacks_used, _save_checks, JSON.stringify(_room_counts), _failures.size()])
	for failure: String in _failures:
		push_error(failure)
	quit(0 if _failures.is_empty() else 1)


func _walk_run(db: ContentDb, seed_value: int, hero_id: StringName) -> void:
	var screen: RunScreen = RunScreen.new()
	screen.save_path = _save_path
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.start_new_run(db, seed_value, hero_id)
	root.add_child(screen)
	current_scene = screen
	await process_frame
	_run_commands = 0
	_check(screen.run.phase == RunEngine.Phase.MAP, "New Run opens the map")
	_check_save(screen)
	while not screen.run.is_over() and _run_commands < COMMAND_CAP:
		if screen.run.phase != RunEngine.Phase.COMBAT:
			await _capture(StringName(String(RunEngine.Phase.keys()[screen.run.phase]).to_lower()))
			await _capture_room_previews(screen)
		match screen.run.phase:
			RunEngine.Phase.MAP:
				var available: Array[MapNode] = screen.run.available_nodes()
				if available.is_empty():
					_check(false, "Map has a next available node")
					break
				var node: MapNode = available[0]
				_room_counts[node.type] = _room_counts.get(node.type, 0) + 1
				_send(screen, &"choose_node", [node.id])
				_check(RunSave.has_save(_save_path), "Entering a room saves the run")
			RunEngine.Phase.COMBAT:
				await _fight(screen)
			RunEngine.Phase.REWARDS:
				_claim_rewards(screen)
			RunEngine.Phase.TEA_BREAK:
				_take_tea(screen)
			RunEngine.Phase.SUPPLY_ROOM:
				_shop(screen)
			RunEngine.Phase.GOSSIP:
				var event_def: EventDef = db.events[screen.run.current_event]
				var option_chosen: bool = false
				for option_index: int in event_def.options.size():
					if screen.run.can_choose_option(option_index):
						_send(screen, &"choose_option", [option_index])
						option_chosen = true
						break
				if not option_chosen:
					_check(false, "Gossip has an available option")
					break
		await process_frame
	var floor_reached: int = 0
	if screen.run.current_node >= 0:
		floor_reached = screen.run.act_map.node(screen.run.current_node).floor_number
	if screen.run.phase == RunEngine.Phase.WON:
		_wins += 1
	elif screen.run.phase == RunEngine.Phase.LOST:
		_losses += 1
	else:
		_check(false, "Run exceeded command cap: %s / seed %d" % [hero_id, seed_value])
	if screen.run.is_over():
		_check(not RunSave.has_save(_save_path), "Terminal outcome deletes the run save")
		await _capture(StringName(String(RunEngine.Phase.keys()[screen.run.phase]).to_lower()))
	print("  %s seed %d: %s, floor %d, %d commands" % [hero_id, seed_value, RunEngine.Phase.keys()[screen.run.phase], floor_reached, _run_commands])
	screen.queue_free()
	await process_frame


func _fight(screen: RunScreen) -> void:
	var fight: JobCombat = screen.combat_screen
	if not is_instance_valid(fight):
		_check(false, "COMBAT renders the combat UI")
		_run_commands = COMMAND_CAP
		return
	if not await _idle(fight):
		_run_commands = COMMAND_CAP
		return
	await _capture(&"combat")
	if not fight.engine.heroes[0].snacks.is_empty():
		await _capture(&"combat_snacks")
	if not _checkpoint_opened:
		await _open_combat_checkpoint(screen)
	var saved_entry: String = FileAccess.get_file_as_string(_save_path)
	while not fight.engine.is_over() and _run_commands < COMMAND_CAP:
		var combat: CombatEngine = fight.engine
		var target: int = _weakest_enemy(combat)
		var acted: bool = false
		var hero: HeroState = combat.heroes[0]
		if hero.sorry >= screen.db.config_int("sorry_meter_max"):
			for enemy: EnemyState in combat.living_enemies():
				if not bool(combat.demand_preview(enemy.index).get("cancelled", false)):
					_check_result(fight.say_sorry(enemy.index), "Say Sorry")
					acted = true
					break
		if not acted and not hero.snacks.is_empty():
			var snack: SnackDef = screen.db.snacks[hero.snacks[0]]
			_check_result(fight.use_snack(0, target if snack.needs_target else -1), "Use Snack")
			_snacks_used += 1
			acted = true
		if not acted:
			var playable: Array[CardInstance] = combat.playable_cards(0)
			var card: CardInstance = _pick_card(playable)
			if card == null:
				_check_result(fight.end_turn(), "End Turn")
			else:
				_check_result(fight.play_card(card.uid, target if card.def.needs_target else -1), "Play card")
		if not await _idle(fight):
			_run_commands = COMMAND_CAP
			return
		if not fight.engine.heroes[0].snacks.is_empty():
			await _capture(&"combat_snacks")
	_check(FileAccess.get_file_as_string(_save_path) == saved_entry, "Combat turns do not write a run save")
	if fight.engine.is_over():
		_jobs += 1
		fight.continue_run()
		_commands += 1
		_run_commands += 1
		await process_frame
		_check(screen.run.phase != RunEngine.Phase.COMBAT, "Combat Continue finishes the Job and routes onward")
		_check_save(screen)


func _claim_rewards(screen: RunScreen) -> void:
	if not screen.run.rewards.pay_claimed:
		_send(screen, &"claim_pay")
	for hero_index: int in screen.run.heroes.size():
		if screen.run.heroes[hero_index].is_out():
			continue
		var offers: Array[StringName] = screen.run.rewards.offers(hero_index)
		if not screen.run.rewards.card_done[hero_index]:
			if offers.is_empty():
				_send(screen, &"skip_card", [hero_index])
			else:
				_send(screen, &"pick_card", [hero_index, 0])
		if screen.run.rewards.snacks[hero_index] != &"" and not screen.run.rewards.snack_claimed[hero_index] and screen.run.has_free_slot(hero_index):
			_send(screen, &"claim_snack", [hero_index])
	if screen.run.rewards.perk != &"" and not screen.run.rewards.perk_claimed:
		_send(screen, &"claim_perk")
	_send(screen, &"leave_rewards")


func _take_tea(screen: RunScreen) -> void:
	for hero_index: int in screen.run.heroes.size():
		if screen.run.phase != RunEngine.Phase.TEA_BREAK:
			break
		var hero: RunHero = screen.run.heroes[hero_index]
		if hero.is_out() or screen.run.tea_break_done.has(hero_index):
			continue
		var upgradable: Array[int] = screen.run.upgradable_indices(hero_index)
		if hero.job_security == hero.max_job_security and not upgradable.is_empty():
			_send(screen, &"upgrade_card", [hero_index, upgradable[0]])
		else:
			_send(screen, &"rest", [hero_index])


func _shop(screen: RunScreen) -> void:
	for index: int in screen.run.shop.perks.size():
		var item: ShopStock.Item = screen.run.shop.perks[index]
		if not item.sold and not screen.run.perks.has(item.id) and screen.run.pay >= item.price:
			_send(screen, &"buy_perk", [index])
			break
	for hero_index: int in screen.run.living_hero_indices():
		for index: int in screen.run.shop.snacks.size():
			var item: ShopStock.Item = screen.run.shop.snacks[index]
			if not item.sold and screen.run.pay >= item.price and screen.run.has_free_slot(hero_index):
				_send(screen, &"buy_snack", [index, hero_index])
				break
		for index: int in screen.run.shop.cards.size():
			var item: ShopStock.Item = screen.run.shop.cards[index]
			if not item.sold and screen.run.pay >= item.price and screen.db.card_def(item.id).hero == screen.run.heroes[hero_index].hero_id:
				_send(screen, &"buy_card", [index, hero_index])
				break
	_send(screen, &"leave_shop")


func _send(screen: RunScreen, command_name: StringName, args: Array = []) -> void:
	var result: StringName = screen.command(command_name, args)
	_check_result(result, String(command_name))
	if result == RunEngine.OK:
		_check_save(screen)


func _check_save(screen: RunScreen) -> void:
	if screen.run.is_over():
		_check(not RunSave.has_save(_save_path), "A completed run has no Continue save")
		return
	var loaded: RunEngine = RunSave.load_run(screen.db, _save_path)
	_check(loaded != null, "Accepted run command saves a loadable checkpoint")
	if loaded == null:
		return
	_save_checks += 1
	_check(loaded.phase == screen.run.phase, "Loaded checkpoint restores the phase")
	_check(loaded.current_node == screen.run.current_node, "Loaded checkpoint restores the room")
	_check(loaded.visited_nodes == screen.run.visited_nodes, "Loaded checkpoint restores the visited path in order")
	_check(loaded.current_event == screen.run.current_event, "Loaded checkpoint restores the gossip event")
	_check(loaded.pay == screen.run.pay and loaded.perks == screen.run.perks, "Loaded checkpoint restores Pay and Perks")
	_check(loaded.heroes.size() == screen.run.heroes.size(), "Loaded checkpoint restores the team")
	for hero_index: int in mini(loaded.heroes.size(), screen.run.heroes.size()):
		_check(loaded.heroes[hero_index].to_dict() == screen.run.heroes[hero_index].to_dict(), "Loaded checkpoint restores the hero deck, Job Security and Snacks")
	if screen.run.rewards != null:
		_check(loaded.rewards != null, "Loaded checkpoint restores rewards")
		if loaded.rewards != null:
			_check(loaded.rewards.to_dict() == screen.run.rewards.to_dict(), "Loaded checkpoint preserves reward claims")
	if screen.run.shop != null:
		_check(loaded.shop != null, "Loaded checkpoint restores Supply Room stock")
		if loaded.shop != null:
			_check(loaded.shop.to_dict() == screen.run.shop.to_dict(), "Loaded checkpoint preserves purchases")


func _open_combat_checkpoint(screen: RunScreen) -> void:
	var loaded: RunEngine = RunSave.load_run(screen.db, _save_path)
	_check(loaded != null and loaded.phase == RunEngine.Phase.COMBAT, "Saved combat entry can be loaded")
	if loaded == null or loaded.phase != RunEngine.Phase.COMBAT:
		return
	var restored: RunScreen = RunScreen.new()
	restored.save_path = _save_path
	restored.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	restored.configure(screen.db, loaded)
	screen.hide()
	root.add_child(restored)
	await process_frame
	if is_instance_valid(restored.combat_screen):
		await _idle(restored.combat_screen)
		_check(restored.combat_screen.engine == loaded.combat, "Restored RunScreen drives the loaded combat engine")
		_check(loaded.combat.turn_number == screen.run.combat.turn_number, "Combat checkpoint restarts at the opening turn")
		var original_hand: Array[StringName] = []
		var restored_hand: Array[StringName] = []
		for card: CardInstance in screen.run.combat.heroes[0].hand:
			original_hand.append(card.def.id)
		for card: CardInstance in loaded.combat.heroes[0].hand:
			restored_hand.append(card.def.id)
		_check(restored_hand == original_hand, "Restored combat reproduces the opening hand")
		_checkpoint_opened = true
	else:
		_check(false, "Restored combat checkpoint renders a combat screen")
	restored.queue_free()
	await process_frame
	screen.show()


func _capture(phase_name: StringName) -> void:
	if not _captures or _captured.has(phase_name):
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var path: String = "res://src/ui/debug/captures/run_%s.png" % phase_name
	var result: Error = root.get_texture().get_image().save_png(path)
	_check(result == OK, "Rendered capture saved: " + path)
	_captured[phase_name] = true


func _capture_room_previews(screen: RunScreen) -> void:
	if not _captures:
		return
	if screen.run.phase == RunEngine.Phase.MAP and not _captured.has(&"deck"):
		screen._hud.show_deck(0)
		await _capture(&"deck")
		for popup_node: Node in screen._hud.find_children("*", "PopupPanel", true, false):
			(popup_node as PopupPanel).hide()
		await process_frame
	elif screen.run.phase == RunEngine.Phase.TEA_BREAK and not _captured.has(&"upgrade_preview"):
		await _capture_picker(screen, "Upgrade", &"upgrade_preview")
	elif screen.run.phase == RunEngine.Phase.SUPPLY_ROOM and not _captured.has(&"removal_picker"):
		await _capture_picker(screen, "Choose a card to remove", &"removal_picker")


func _capture_picker(screen: RunScreen, button_prefix: String, capture_name: StringName) -> void:
	var button: Button = null
	for candidate: Node in screen.find_children("*", "Button", true, false):
		var candidate_button: Button = candidate as Button
		if not candidate_button.disabled and candidate_button.text.begins_with(button_prefix):
			button = candidate_button
			break
	if button == null:
		return
	var scroll: ScrollContainer = null
	var parent: Node = button.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			scroll = parent as ScrollContainer
			break
		parent = parent.get_parent()
	var previous_scroll: int = scroll.scroll_vertical if scroll != null else 0
	button.pressed.emit()
	await process_frame
	await process_frame
	if scroll != null:
		scroll.scroll_vertical += int(button.global_position.y - scroll.global_position.y) - 70
	await _capture(capture_name)
	button.pressed.emit()
	await process_frame
	if scroll != null:
		scroll.scroll_vertical = previous_scroll


func _check_result(result: StringName, context: String) -> void:
	_commands += 1
	_run_commands += 1
	_check(result == RunEngine.OK, "%s accepted (%s)" % [context, result])


func _idle(fight: JobCombat) -> bool:
	await process_frame
	var frames: int = 0
	while fight.busy and frames < IDLE_FRAME_CAP:
		await process_frame
		frames += 1
	_check(not fight.busy, "Combat event animation completed within frame cap")
	await process_frame
	return not fight.busy


func _weakest_enemy(combat: CombatEngine) -> int:
	var target: int = -1
	var weakest: int = 0
	for enemy: EnemyState in combat.living_enemies():
		if target < 0 or enemy.hp < weakest:
			target = enemy.index
			weakest = enemy.hp
	return target


func _pick_card(cards: Array[CardInstance]) -> CardInstance:
	for card: CardInstance in cards:
		if card.def.type == &"power" or card.def.cost == 0:
			return card
	for card: CardInstance in cards:
		if card.def.type == &"attack":
			return card
	return null if cards.is_empty() else cards[0]


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures.append(message)

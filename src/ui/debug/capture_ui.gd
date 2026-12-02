extends SceneTree
## Optional rendered evidence (not used by gameplay or the main scene).
## godot --path . --rendering-method gl_compatibility -s res://src/ui/debug/capture_ui.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1440, 900)
	var output: String = "res://src/ui/debug/captures"
	DirAccess.make_dir_recursive_absolute(output)
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	await _capture(output.path_join("menu.png"))
	menu.queue_free()
	await process_frame
	var db: ContentDb = ContentDb.load_default()
	var screen: JobCombat = (load("res://scenes/combat.tscn") as PackedScene).instantiate() as JobCombat
	screen.configure(db, &"helper", &"pigeons", 424242)
	root.add_child(screen)
	while screen.busy:
		await process_frame
	await _capture(output.path_join("combat.png"))
	for card: CardInstance in screen.engine.playable_cards(0):
		if card.def.needs_target:
			screen._card_clicked(card.uid)
			break
	await _capture(output.path_join("targeting.png"))
	screen._cancel_targeting()
	screen._show_pile(&"draw")
	await _capture(output.path_join("pile.png"))
	screen._close_modal()
	screen.queue_free()
	await process_frame
	print("UI CAPTURES: menu, combat, targeting, pile saved to ", output)
	quit()


func _capture(path: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var result: Error = root.get_texture().get_image().save_png(path)
	if result != OK:
		push_error("Capture failed: " + path)

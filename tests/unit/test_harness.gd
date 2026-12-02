extends GutTest
## Proves the headless test runner works on the pinned engine version.


func test_engine_is_godot_4_7_or_newer() -> void:
	var info: Dictionary = Engine.get_version_info()
	assert_eq(info["major"], 4, "Project targets Godot 4.x")
	assert_true(info["minor"] >= 7, "Project targets Godot 4.7 or newer")

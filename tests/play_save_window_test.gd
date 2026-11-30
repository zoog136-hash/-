extends SceneTree
## High-frequency play spending (potions, arrows, skill ammo, a consumed
## counter-magic shield) rides the quiet save window instead of reserving a
## full save for the next frame. Many uses inside one window cost one save;
## headless keeps the next-frame reservation.

class SaveWorld extends TwilightWorld:
	var save_attempts: int = 0
	var saved_gold: int = -1

	func background_save_pending() -> bool:
		return false

	func _finish_background_save(_wait: bool) -> void:
		pass

	func _save_game(_quiet: bool, _collection_override: Dictionary = {}, _movement_override: Dictionary = {}, _validate_only: bool = false, _background: bool = false) -> Error:
		save_attempts += 1
		saved_gold = gold
		deferred_save.cancel()
		return OK

var checks: int = 0
var failures: Array[String] = []

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		printerr("PLAY_SAVE_WINDOW_FAIL: ", message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := SaveWorld.new()
	world.deferred_save_enabled = true
	world.gold = 100
	for shot: int in 30:
		world.gold += 1
		world._request_play_save()
	check(not world.general_save_pending and world.deferred_save.pending(), "play spending opens the quiet window, no next-frame reservation")
	await process_frame
	check(world.save_attempts == 0, "no save on the next frame")
	world._tick_automatic_save(world.deferred_save.interval * 0.5)
	world._request_play_save()
	world._tick_automatic_save(world.deferred_save.interval * 0.5)
	check(world.general_save_pending, "the window elapses on schedule despite further spending")
	await process_frame
	check(world.save_attempts == 1 and world.saved_gold == 130, "one save carries every use of the window")
	world._request_play_save()
	world._save_game(true)
	check(not world.deferred_save.pending(), "a transactional save in between carries pending spending")
	world.deferred_save_enabled = false
	world._request_play_save()
	check(world.general_save_pending, "headless keeps the next-frame reservation")
	await process_frame
	var source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var stack: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	check(source.count("_request_play_save()") >= 5, "world potion, arrow, ammo and counter-magic spending use the play window")
	check(stack.contains("if potion_deferred:world._request_play_save()") and stack.contains("if deferred:world._request_play_save()"), "native potion and ammo spending use the play window")
	world.free()
	print("PLAY_SAVE_WINDOW_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

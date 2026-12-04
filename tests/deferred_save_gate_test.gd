extends SceneTree

const GATE = preload("res://scripts/deferred_save_gate.gd")

func _initialize() -> void:
	call_deferred("run")

func _gate_checks(failures: Array[String]) -> void:
	var gate = GATE.new(10.0)
	if gate.pending() or gate.tick(1.0): failures.append("idle gate fired")
	gate.request()
	gate.request()
	if not gate.pending(): failures.append("request did not open a window")
	if gate.tick(9.0): failures.append("gate fired before its window")
	gate.request()
	# A later request must not extend the window: unsaved data stays <= interval old.
	if not gate.tick(1.0): failures.append("gate did not fire at the window end")
	if gate.pending() or gate.tick(100.0): failures.append("gate fired twice for one window")
	if gate.fires != 1 or gate.requests != 3: failures.append("gate counters %d/%d" % [gate.fires, gate.requests])
	gate.request()
	gate.cancel()
	if gate.pending() or gate.tick(100.0): failures.append("cancel left a pending save")
	gate.request(true)
	gate.cancel()
	if not gate.pending(): failures.append("a queued owner cancelled unwritten state")
	gate.cancel(true)
	if gate.pending(): failures.append("a captured state left a pending save")
	var wall = GATE.new(5.0, true)
	wall.request(true)
	var deadline: int = wall._deadline_usec
	wall.request(true)
	if wall._deadline_usec != deadline or wall.tick(60.0): failures.append("the wall deadline followed simulation time or moved on a later request")
	wall._deadline_usec = Time.get_ticks_usec()
	if not wall.tick(0.0): failures.append("the wall deadline needs no simulation progress to fire")

func run() -> void:
	var failures: Array[String] = []
	_gate_checks(failures)
	if "--gate-only" in OS.get_cmdline_user_args():
		print("DEFERRED_SAVE_GATE_RESULT ", JSON.stringify({"failures":failures}))
		quit(0 if failures.is_empty() else 1)
		return
	var world: TwilightWorld = (load("res://Main.tscn") as PackedScene).instantiate() as TwilightWorld
	root.add_child(world)
	await process_frame
	await process_frame
	world.set_process(false)
	world.player.set_physics_process(false)
	for monster: Node in world.monsters_root.get_children():
		monster.set_process(false)
		monster.set_physics_process(false)
	var writer = world.equipment_collections
	if world.deferred_save_enabled: failures.append("headless suites must keep synchronous saves")
	# Exercise the on-device behaviour explicitly.
	world.deferred_save_enabled = true
	world.gameplay_save_coalescing_enabled = true
	if world._flush_save() != OK: failures.append("baseline durable save")
	var baseline_writes: int = writer.save_writes
	var baseline_hash: String = FileAccess.get_sha256(world.save_path())
	world.gold += 17
	for index: int in range(5):
		world._save_game(true)
		world.deferred_save.cancel()
	if writer.save_writes != baseline_writes: failures.append("deferred request wrote synchronously")
	if not world.deferred_save.pending(): failures.append("deferred request was not queued")
	world._tick_automatic_save(4.5)
	world.gold += 1
	world._save_game(true,{"gold":world.gold})
	if FileAccess.get_sha256(world.save_path()) != baseline_hash: failures.append("deferred save fired early")
	world._tick_automatic_save(0.5)
	await process_frame
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	if writer.save_writes != baseline_writes + 1 or int(disk.get("gold", -1)) != world.gold:
		failures.append("the fixed five-second window did not make one durable write")
	world._tick_automatic_save(10.0)
	await process_frame
	if writer.save_writes != baseline_writes + 1: failures.append("idle window wrote again")
	var before_failure: String = FileAccess.get_sha256(world.save_path())
	world.gold += 3
	world._request_deferred_save()
	writer.test_save_writer = func(_path: String,_data: Dictionary) -> Error: return ERR_CANT_CREATE
	world._tick_automatic_save(5.0)
	await process_frame
	if FileAccess.get_sha256(world.save_path()) != before_failure or not world.deferred_save.pending():
		failures.append("a failed flush lost the previous file or did not reserve a retry")
	writer.test_save_writer = Callable()
	world._tick_automatic_save(5.0)
	await process_frame
	disk = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	if int(disk.get("gold",-1)) != world.gold or writer.save_writes != baseline_writes + 2:
		failures.append("retry did not persist the accepted state once")
	# Backgrounding the app flushes the queue.
	world.gold += 9
	world._request_deferred_save()
	world._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	disk = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	if int(disk.get("gold", -1)) != world.gold or world.deferred_save.pending():
		failures.append("pause notification did not flush pending changes")
	world._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	if writer.save_writes != baseline_writes + 3: failures.append("a second clean pause rewrote the save")
	var clean_hash: String = FileAccess.get_sha256(world.save_path())
	world.source_save_blocked = true
	if world._flush_on_exit() == OK or FileAccess.get_sha256(world.save_path()) != clean_hash:
		failures.append("the clean exit skipped source save protection")
	world.source_save_blocked = false
	if FileAccess.file_exists(world.save_path() + ".tmp"): failures.append("atomic writer left a temporary save")
	print("DEFERRED_SAVE_GATE_RESULT ", JSON.stringify({"failures":failures, "writes":writer.save_writes}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

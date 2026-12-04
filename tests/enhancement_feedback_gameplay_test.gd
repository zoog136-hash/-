extends SceneTree

var errors: Array[String] = []
var checks: int = 0
func _initialize() -> void: call_deferred("_run")
func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		errors.append(detail)
		print("ENHANCEMENT_GAMEPLAY_FAIL: "+detail)

func _run() -> void:
	var world: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.set_process(false)
	world.set_physics_process(false)
	# Pending PNG monster spawns use the gameplay RNG. Pause that unrelated
	# subsystem while asserting that reveal skip/confirm never draw a roll.
	world.field_population.set_process(false)
	# test_project.py gives this process an isolated user directory.
	world.set("source_save_blocked",false)
	world.set("equipped_items",{})
	world.set("inventory",{"낡은 장검":2,"무기 마법 주문서 (각인)":5})
	world.set("item_instances",{})
	world.set("enhancement_levels",{})
	world.call("_sync_item_instances")
	var instances: Dictionary = world.get("item_instances")
	var ids: Array = instances.keys()
	ids.sort()
	check(ids.size() == 2,"two physically independent swords")
	if ids.size() != 2:
		world.queue_free()
		await process_frame
		quit(1)
		return
	var hud: Node = world.get_node("HUD")
	var reference: String = "낡은 장검@@@"+str(ids[0])
	world.call("_attempt_enhancement","무기 마법 주문서 (각인)",reference)
	var stage: Control = hud.get("enhancement_reveal")
	check(not hud.is_enhancement_presenting(),"guaranteed safe enhancement uses the existing compact feedback")
	check(int(instances[ids[0]].level) == 1 and int(instances[ids[1]].level) == 0,"only exact selected sword increases")
	check(int(world.get("inventory").get("무기 마법 주문서 (각인)")) == 4,"exactly one scroll consumed")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.call("save_path")))
	check(int(saved.get("item_instances",{}).get(ids[0],{}).get("level",-1)) == 1 and int(saved.get("inventory",{}).get("무기 마법 주문서 (각인)",-1)) == 4,"headless compatibility still saves the exact result")
	world.call("_attempt_enhancement","무기 마법 주문서 (각인)",reference)
	check(int(world.get("inventory").get("무기 마법 주문서 (각인)")) == 3 and int(instances[ids[0]].level) == 2,"the next safe attempt uses one scroll")
	world.call("_set_item_locked",reference,true)
	world.call("_attempt_enhancement","무기 마법 주문서 (각인)",reference)
	check(not hud.call("is_enhancement_presenting") and int(world.get("inventory").get("무기 마법 주문서 (각인)")) == 3,"denied locked target produces no animation and no cost")
	world.call("_set_item_locked",reference,false)
	# Select a deterministic real RNG roll in the existing destroy interval.
	instances[ids[0]].level = 8
	var probe := RandomNumberGenerator.new()
	var chosen_seed: int = -1
	for seed_value: int in range(100):
		probe.seed = seed_value
		if probe.randf_range(0,100) > 33.3:
			chosen_seed = seed_value
			break
	check(chosen_seed >= 0,"deterministic failure roll available")
	world.get("rng").seed = chosen_seed
	world.call("_attempt_enhancement","무기 마법 주문서 (각인)",reference)
	stage = hud.get("enhancement_reveal")
	if not is_instance_valid(stage):
		check(false,"at-risk enhancement opens its dedicated presentation")
		quit(1)
		return
	check(stage.result == "destroy" and stage.item_name == "낡은 장검","the actual loss identifies the exact item in the reveal")
	check(hud.blocks_keyboard_input() and hud.blocks_world_input(Vector2.ZERO),"modal blocks the world")
	var surviving: String = "낡은 장검@@@" + str(ids[1])
	var rng_state: int = world.rng.state
	hud.enhancement_requested.emit("무기 마법 주문서 (각인)", surviving)
	check(world.rng.state == rng_state and int(world.inventory.get("무기 마법 주문서 (각인)")) == 2,"repeated signal cannot spend or roll during the reveal")
	check(not instances.has(ids[0]) and instances.has(ids[1]) and int(world.get("inventory").get("낡은 장검")) == 1,"failure destroys only targeted physical sword")
	saved = JSON.parse_string(FileAccess.get_file_as_string(world.call("save_path")))
	check(not saved.get("item_instances",{}).has(ids[0]) and int(saved.get("inventory",{}).get("무기 마법 주문서 (각인)",-1)) == 2,"loss and scroll consumption persist before animation")
	stage.skip_to_result()
	stage.close_reveal()
	await process_frame
	check(not hud.is_enhancement_presenting() and world.rng.state == rng_state,"skip and confirm do not roll gameplay RNG")
	# Run the shipped save policy as well as the legacy synchronous test path.
	world.item_instances[ids[1]].level = 7
	for seed_value: int in range(100):
		probe.seed = seed_value
		if probe.randf_range(0,100) < 33.3:
			world.rng.seed = seed_value
			break
	check(world._save_game(true) == OK,"the selected +7 starting point is durable")
	world.deferred_save_enabled = true
	world.gameplay_save_coalescing_enabled = true
	world.background_save_enabled = true
	var old_hash: String = FileAccess.get_sha256(world.save_path())
	var writes: int = world.equipment_collections.save_writes
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	hud.enhancement_requested.emit("무기 마법 주문서 (각인)", surviving)
	stage = hud.get("enhancement_reveal")
	check(is_instance_valid(stage) and world.result_save_pending and not world.background_save_pending(),"enhancement opens its effect before taking a save snapshot")
	check(FileAccess.get_sha256(world.save_path()) == old_hash and int(world.inventory.get("무기 마법 주문서 (각인)")) == 1,"accepted enhancement spends one live scroll while the old save stays readable")
	if is_instance_valid(stage):
		stage.skip_to_result()
		stage.close_reveal()
	for index: int in range(4): await process_frame
	check(world.result_save_pending and world.deferred_save.pending() and FileAccess.get_sha256(world.save_path()) == old_hash,"failed background checkpoint leaves both previous bytes and a retry")
	var committed_rng: int = world.rng.state
	hud.enhancement_requested.emit("무기 마법 주문서 (각인)", surviving)
	check(world.rng.state == committed_rng and int(world.inventory.get("무기 마법 주문서 (각인)")) == 1,"closing a failed reveal cannot spend or reroll again")
	world.equipment_collections.test_save_writer = Callable()
	world._tick_automatic_save(5.0)
	for index: int in range(3): await process_frame
	world._finish_background_save(true)
	check(not world.result_save_pending and world.equipment_collections.save_writes == writes+1,"retry writes one result and releases the next action")
	world._load_game(true)
	check(int(world.inventory.get("무기 마법 주문서 (각인)")) == 1 and world._item_instance_level(str(ids[1]),"낡은 장검") == 8,"reload preserves the same result and cost")
	world.set("source_save_blocked",true)
	world.queue_free()
	await process_frame
	if errors.is_empty(): print("ENHANCEMENT_GAMEPLAY_OK checks=%d" % checks)
	quit(0 if errors.is_empty() else 1)

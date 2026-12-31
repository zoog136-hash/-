extends SceneTree
## 장비 가공 (축복 세공) on actual Main, with explicitly supplied ownership
## fixtures: the rules of the original pack installed, one transaction through the
## functions the original enchant window calls, a save that fails, the committed
## save read by a fresh Main and by a separate process.
## No window of the game offers 축복 세공 now (the old equipment523 form is no longer
## mounted), so nothing is touched here. Smelting is touched in its original window
## by native_smelt_inventory_main_test.
##   godot --headless --path . --script res://tests/equipment523_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const Smith = preload("res://scripts/equipment523/smith_smelt.gd")
const Common = preload("res://scripts/equipment523/common.gd")
const PackStore = preload("res://scripts/equipment523/pack_store.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const RELOAD: String = "--equipment523-reload-proof"
## The phone's game pack carries the processing rules; the original pack of CI
## does not. They are built from its tables by the tool the game pack is built
## with (the last three files are its parts).
const BUILDERS: Array[String] = ["res://tools/equipment/build_five_systems.py", "res://tools/equipment/build_five_effects.py",
	"res://tools/equipment/five_smith_smelt.py", "res://tools/equipment/five_alchemy.py", "res://tools/equipment/five_set_invoke.py"]
const BUILT: String = "user://equipment523-built-rules"
var checks: int = 0
var failures: Array[String] = []
var chosen_source: int = 0
var chosen_seed: int = 0
const TARGET: String = "equipment523-main-processed"
const OTHER: String = "equipment523-main-same-item-preserved"
const MATERIAL: String = "equipment523-main-material"
const PROOF: String = "user://equipment523-main-proof.json"

func _initialize() -> void:
	call_deferred("reload_proof" if RELOAD in OS.get_cmdline_user_args() else "run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("EQUIPMENT523_MAIN_FAIL: ",label)

func normalized(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))

func freeze(world: Node) -> void:
	world.set_process(false)
	world.set_physics_process(false)
	world.save_timer = -100000.0
	world.player.set_physics_process(false)
	world.player.auto_enabled = false
	world.monsters_root.process_mode = Node.PROCESS_MODE_DISABLED
	# Population queues run on independent Nodes and otherwise advance world RNG.
	for population: Variant in [world.field_population,world.legacy_population,world.original_population]:
		if is_instance_valid(population):
			population.set_process(false)
			population.set_physics_process(false)

func unchanged(world: Node, before: Variant, before_rng: int, before_disk: String) -> bool:
	var after: Variant = normalized([world.inventory,world.item_instances,world.gold,world.next_item_instance_id])
	var changed: Array[String] = []
	var fields: Array[String] = ["inventory","item_instances","gold","next_item_instance_id"]
	for index: int in range(fields.size()):
		if after[index] != before[index]: changed.append(fields[index])
	var rng_same: bool = world.rng.state == before_rng
	var disk_same: bool = FileAccess.get_sha256(world.save_path()) == before_disk
	if not changed.is_empty() or not rng_same or not disk_same:
		print("EQUIPMENT523_MAIN_DIAG "+JSON.stringify({"changed":changed,"rng_same":rng_same,"disk_same":disk_same,"before_rng":before_rng,"after_rng":world.rng.state}))
	return changed.is_empty() and rng_same and disk_same

func run() -> void:
	if PRESENCE.absent(self,"EQUIPMENT523_MAIN_RESULT","equipment processing on actual Main"): return
	if OS.get_environment(PackStore.GAME_PACK_ENV).is_empty(): build_rules()
	var bundled: String = OS.get_environment(PackStore.GAME_PACK_ENV)
	var scene: PackedScene = load("res://Main.tscn")
	check(scene != null,"actual Main loads")
	if scene == null:
		finish()
		return
	var world: Node = scene.instantiate()
	root.add_child(world)
	await process_frame
	check(QA.enter_game(world),"actual Main class confirmation")
	freeze(world)
	var service = world.equipment523
	check(not service.store.pack.is_empty(),"actual verified private mechanics pack loads")
	if service.store.pack.is_empty():
		world.queue_free()
		await process_frame
		finish()
		return
	check(service.store.sha256 == PackStore.GAME_PACK_RULES_SHA256 and service.store.effects_sha256 == PackStore.GAME_PACK_EFFECTS_SHA256,"the game pack's own rules and effects are in use")
	var source_sha: String = service.store.sha256
	var install_ownership: Variant = normalized([world.inventory,world.item_instances,world.gold])
	world._equipment523_open()
	await process_frame
	check(not is_instance_valid(world.hud.equipment523_view),"the old processing form stays closed")
	world.hud.equipment523_install_requested.emit(bundled.path_join("rules.json"),"0".repeat(64))
	check(not FileAccess.file_exists(PackStore.POINTER) and service.store.sha256 == source_sha,"a wrong SHA installs nothing and keeps the rules in use")
	world.hud.equipment523_install_requested.emit(bundled.path_join("rules.json"),source_sha)
	check(FileAccess.file_exists(PackStore.POINTER) and FileAccess.get_sha256(PackStore.ROOT+"/"+source_sha+"/rules.json") == source_sha,"the install request copies a verified private pack and persists its active pointer")
	world.hud.equipment523_install_requested.emit(bundled.path_join("effects.json"),PackStore.GAME_PACK_EFFECTS_SHA256)
	check(service.store.sha256 == source_sha and service.store.effects_sha256 == PackStore.GAME_PACK_EFFECTS_SHA256,"and its verified effects")
	check(normalized([world.inventory,world.item_instances,world.gold]) == install_ownership,"pack installation preserves inventory and wallet")
	var fixture: Dictionary = choose_fixture(world)
	check(not fixture.is_empty(),"at least one registered equipment family has a complete executable source pool")
	if fixture.is_empty():
		world.queue_free()
		await process_frame
		finish()
		return
	var record: Dictionary = fixture.record
	var material: Dictionary = fixture.material
	chosen_source = int(fixture.source_id)
	chosen_seed = int(fixture.seed)
	var name: String = str(record.name)
	var material_name: String = str(material.name)
	world.inventory[name] = int(world.inventory.get(name,0)) + 2
	world.inventory[material_name] = int(world.inventory.get(material_name,0)) + 5
	for id: String in [TARGET,OTHER]:
		world.item_instances[id] = {"name":name,"level":0,"element":"","element_level":0,"source_bless_code":2,"bless_state":"blessed","record":record.duplicate(true),"equipment523":{"unrelated_fixture":{"preserve":id}},"unrelated_fixture_option":17}
		world.item_instances[id].record.bless_state = "blessed"
		world.item_instances[id].record.blessed = true
		if world.item_instances[id].record.has("source_bless_raw"): world.item_instances[id].record.source_bless_raw = 2
	if material.has("source_reward_quantity"): material.source_reward_quantity = 5
	world.item_instances[MATERIAL] = {"name":material_name,"level":0,"record":material,"source_reward_quantity":5,"source_bless_code":1}
	world.gold = maxi(int(world.gold),10000000)
	world._equip_or_acquire_item(record,false,TARGET)
	check(world._is_instance_equipped(TARGET),"explicitly supplied target equips through production Main")
	world._update_hud()
	world.rng.seed = chosen_seed
	check(world._save_game(true) == OK,"real atomic baseline save with explicit ownership fixtures")
	var before_disk: String = FileAccess.get_sha256(world.save_path())
	var before: Variant = normalized([world.inventory,world.item_instances,world.gold,world.next_item_instance_id])
	var before_rng: int = world.rng.state
	var other_before: Variant = normalized(world.item_instances[OTHER])
	var before_stats: Dictionary = stats(world)
	var action: Dictionary = {"kind":"bless_reinforcement","target_id":TARGET,"material_ids":[MATERIAL]}
	var quoted: Dictionary = world.native_smelt523_quote(action)
	check(quoted.get("ok",false) and not quoted.get("costs",[]).is_empty(),"the exact target and material get a quote with its costs: %s"%str(quoted.get("error","")))
	check(unchanged(world,before,before_rng,before_disk),"a quote preserves ownership, wallet, RNG and save bytes")
	var strange: Dictionary = action.merged({"material_ids":[OTHER]},true)
	check(not world.native_smelt523_commit(strange).get("ok",false) and unchanged(world,before,before_rng,before_disk),"equipment is not taken as the material, nothing changes")
	world.equipment_collections.test_save_writer = func(_path: String,_data: Dictionary) -> Error: return ERR_CANT_CREATE
	check(world.native_smelt523_quote(action).get("ok",false) and not world.native_smelt523_commit(action).get("ok",false),"a save that cannot be written fails the transaction")
	check(unchanged(world,before,before_rng,before_disk),"production atomic writer failure preserves live state, RNG and exact durable bytes")
	world.equipment_collections.test_save_writer = Callable()
	check(world.native_smelt523_quote(action).get("ok",false),"it can be asked again")
	var done: Dictionary = world.native_smelt523_commit(action)
	check(done.get("ok",false),"the transaction is committed: %s"%str(done.get("error","")))
	check(int(world.gold) == int(before[2])-int(quoted.get("gold_cost",0)),"the quoted Adena is paid")
	check(world.item_instances[TARGET].equipment523.has("bless_reinforcement"),"the commit stores the new namespace on one physical item")
	check(world.item_instances[TARGET].get("equipment523_last_processing",{}).get("consumer_data_sha256") == source_sha,"actual processed item records its verified consumer data digest")
	check(normalized(world.item_instances[OTHER]) == other_before,"another physical instance of the same item retains every option")
	check(world.item_instances[TARGET].equipment523.unrelated_fixture.preserve == TARGET and world.item_instances[TARGET].unrelated_fixture_option == 17,"unrelated target namespaces and options survive")
	check(int(world.inventory.get(material_name,0)) == int(before[0].get(material_name,0))-1 and int(world.item_instances[MATERIAL].source_reward_quantity) == 4,"exact selected material stack loses one unit")
	check(world.rng.state != before_rng,"successful transaction alone advances live RNG")
	world._invalidate_equipment_static()
	var applied: Array = service.records(world)
	check(not applied.is_empty(),"processed physical item contributes actual equipment records")
	var numeric_path: bool = false
	for effect: Dictionary in applied:
		for key: Variant in effect:
			if key in ["equipment523_bonus_id","name","equipment523_synthetic"] or not effect[key] is float and not effect[key] is int: continue
			if float(effect[key]) != 0 and float(world._equipped_numeric_sum(str(key))) != 0: numeric_path = true
	check(numeric_path,"production equipped numeric consumers read processed effects")
	check(stats(world) != before_stats,"actual Main character or combat statistics change")
	var saved_namespace: Variant = normalized(world.item_instances[TARGET].equipment523)
	var saved_processing: Variant = normalized(world.item_instances[TARGET].equipment523_last_processing)
	var saved_stats: Dictionary = stats(world)
	var final_path: String = world.save_path()
	var final_sha: String = FileAccess.get_sha256(final_path)
	check(final_sha != before_disk,"successful transaction persists different save bytes")
	world.queue_free()
	await process_frame
	world = scene.instantiate()
	root.add_child(world)
	await process_frame
	check(QA.enter_game(world),"fresh Main starts with the committed save")
	freeze(world)
	check(normalized(world.item_instances.get(TARGET,{}).get("equipment523",{})) == saved_namespace,"fresh Main restores physical processing state")
	check(normalized(world.item_instances.get(TARGET,{}).get("equipment523_last_processing",{})) == saved_processing,"fresh Main preserves this consumer's processing provenance")
	check(normalized(world.item_instances.get(OTHER,{})) == other_before,"fresh Main preserves the untouched same-item instance")
	check(stats(world) == saved_stats,"fresh Main restores actual processed statistics")
	check(FileAccess.get_sha256(final_path) == final_sha,"fresh load does not rewrite the durable save")
	var proof: Dictionary = {"pack_sha256":world.equipment523.store.sha256,"save_path":final_path,"save_sha256":final_sha,"namespace":saved_namespace,
		"other":other_before,"stats":saved_stats,"source_item_id":chosen_source,"fixture_rng_seed":chosen_seed,"processing":saved_processing}
	var proof_file: FileAccess = FileAccess.open(PROOF,FileAccess.WRITE)
	check(proof_file != null,"isolated reload proof file opens")
	if proof_file != null:
		proof_file.store_string(JSON.stringify(proof,"",true,true))
		proof_file.flush()
		check(proof_file.get_error() == OK,"isolated proof persists for a separate process")
		proof_file.close()
	world.queue_free()
	await process_frame
	separate_process()
	finish()

## pack_store.gd takes these files only with the SHA it pins.
func build_rules() -> void:
	var folder: String = ProjectSettings.globalize_path(BUILT)
	DirAccess.make_dir_recursive_absolute(folder)
	var tables: String = OS.get_environment("TWILIGHT_PATCH523_CONTENT")
	var output: Array = []
	var code: int = OS.execute("python3",[ProjectSettings.globalize_path(BUILDERS[0]),"--source-zip",tables,"--output",folder.path_join("rules.json")],output,true)
	if code == 0: code = OS.execute("python3",[ProjectSettings.globalize_path(BUILDERS[1]),"--base-cache",folder.path_join("rules.json"),"--source-zip",tables,"--output",folder.path_join("effects.json")],output,true)
	check(code == 0,"the processing rules are built from the original tables: "+"".join(output).right(400))
	OS.set_environment(PackStore.GAME_PACK_ENV,folder)

## The same profile read by a new process, as after an app restart.
func separate_process() -> void:
	var arguments: PackedStringArray = ["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://tests/equipment523_main_test.gd","--",RELOAD]
	arguments.append_array(OS.get_cmdline_user_args())
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(),arguments,output,true)
	var lines: PackedStringArray = "".join(output).split("\n")
	var shown: Array = Array(lines).filter(func(line: String) -> bool: return line.contains("EQUIPMENT523_MAIN_") or line.contains("SCRIPT ERROR"))
	for line: String in shown: print("RELOAD "+line)
	check(code == 0 and shown.any(func(line: String) -> bool: return line.contains("FRESH_PROCESS_ACTIVE_PACK_CACHE_AND_SAVE")),"a separate process restores the same save: exit %d"%code)

func reload_proof() -> void:
	check(FileAccess.file_exists(PROOF),"separate-process proof from the first run exists")
	var proof: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROOF)) if FileAccess.file_exists(PROOF) else null
	if not proof is Dictionary:
		check(false,"separate-process proof is valid JSON")
		finish("FRESH_PROCESS_ACTIVE_PACK_CACHE_AND_SAVE")
		return
	for arg: String in OS.get_cmdline_user_args():
		check(not arg.begins_with("--equipment523-rules=") and not arg.begins_with("--equipment523-sha256="),"fresh process uses the installed pointer rather than mechanics CLI flags")
	var scene: PackedScene = load("res://Main.tscn")
	check(scene != null,"fresh process loads actual Main")
	if scene == null:
		finish("FRESH_PROCESS_ACTIVE_PACK_CACHE_AND_SAVE")
		return
	var world: Node = scene.instantiate()
	root.add_child(world)
	await process_frame
	check(QA.enter_game(world),"fresh process confirms the loaded character")
	freeze(world)
	chosen_source = int(proof.get("source_item_id",0))
	chosen_seed = int(proof.get("fixture_rng_seed",0))
	check(world.equipment523.store.sha256 == proof.get("pack_sha256") and not world.equipment523.store.pack.is_empty(),"fresh process loads the verified installed mechanics cache")
	check(normalized(world.item_instances.get(TARGET,{}).get("equipment523",{})) == proof.get("namespace"),"fresh process restores exact processing state")
	check(normalized(world.item_instances.get(TARGET,{}).get("equipment523_last_processing",{})) == proof.get("processing"),"fresh process restores the exact current-consumer data proof")
	check(normalized(world.item_instances.get(OTHER,{})) == proof.get("other"),"fresh process preserves the other identical item")
	check(same_stats(world,proof.get("stats",{})),"fresh process restores actual processed statistics")
	check(int(world.item_instances.get(MATERIAL,{}).get("source_reward_quantity",0)) == 4,"fresh process preserves the remaining selected material stack")
	check(FileAccess.get_sha256(str(proof.get("save_path",""))) == proof.get("save_sha256"),"fresh process load preserves exact durable save bytes")
	world.queue_free()
	await process_frame
	finish("FRESH_PROCESS_ACTIVE_PACK_CACHE_AND_SAVE")

func choose_fixture(world: Node) -> Dictionary:
	var service = world.equipment523
	var pack: Dictionary = service.store.pack
	var material: Dictionary = service._output_record(world,3581)
	if material.is_empty(): return {}
	var material_info: Dictionary = {"source_id":3581,"instance_id":MATERIAL,"name":str(material.name),"bless_code":1,"quantity":5,"amount":5,"equipped":false,"locked":false,"record":material}
	for record: Dictionary in world.catalog_db.get("아이템",[]):
		var source_id: int = service._source(record)
		if source_id <= 0 or str(world._enhancement_kind_for_record(record)).is_empty(): continue
		if str(record.get("slot","")) == "weapon" and not world._weapon_allowed_for_job(record,world.job_class): continue
		var target: Dictionary = {"source_id":source_id,"instance_id":TARGET,"name":str(record.name),"level":0,"bless_code":2,"element_type":0,"element_level":0,"state":{},"record":record,"locked":false,"equipped":false}
		var action: Dictionary = {"kind":"bless_reinforcement","target_id":TARGET,"material_ids":[MATERIAL]}
		var q: Dictionary = Smith.quote(pack,action,{"target":target,"materials":[material_info],"policy":service.policy,"now_unix":int(Time.get_unix_time_from_system())})
		if not q.get("ok",false): continue
		for seed: int in range(11,40):
			var rng := RandomNumberGenerator.new()
			rng.seed = seed
			var rolled: Dictionary = Smith.roll(pack,q,rng)
			if rolled.get("ok",false) and changes_stats(rolled.get("effects",[])): return {"source_id":source_id,"record":record.duplicate(true),"material":material.duplicate(true),"seed":seed}
	return {}

func changes_stats(effects: Array) -> bool:
	for effect: Dictionary in effects:
		for key: String in ["strFlat","dexFlat","conFlat","intFlat","wisFlat","chaFlat","def","hpFlat","hpPct","mpFlat","mpPct","meleeDamage","rangedDamage","meleeHit","rangedHit","magicDamage","magicHit","sp","mr","attackSpeed","damage_reduction","stun_resistance","stun_accuracy","xp"]:
			if float(effect.get(key,0)) != 0: return true
	return false

func same_stats(world: Node, expected: Dictionary) -> bool:
	# The JSON proof stores PackedStringArray as Array; compare its saved form.
	var actual: Dictionary = JSON.parse_string(JSON.stringify(stats(world),"",true,true))
	expected = JSON.parse_string(JSON.stringify(expected,"",true,true))
	if actual == expected: return true
	var differences: Array[Dictionary] = []
	for key: Variant in actual:
		if actual[key] != expected.get(key):
			differences.append({"key":key,"actual":actual[key],"expected":expected.get(key),"actual_type":typeof(actual[key]),"expected_type":typeof(expected.get(key))})
	print("EQUIPMENT523_MAIN_STAT_DIAG "+JSON.stringify({"differences":differences},"",true,true))
	return false

func stats(world: Node) -> Dictionary:
	var snapshot: Dictionary = world._character_stats_snapshot()
	for key: String in ["inventory_weight","current_weight","encumbrance_multiplier","consumable_state","base_attributes"]: snapshot.erase(key)
	snapshot["max_hp"] = world._effective_max_hp()
	snapshot["max_mp"] = world._effective_max_mp()
	snapshot["experience_multiplier"] = world._experience_multiplier()
	return snapshot

func finish(scope: String = "ACTUAL_MAIN_SAVE_NODE_AND_PROCESS_RELOAD_WITH_EXPLICIT_OWNERSHIP_FIXTURES") -> void:
	print("EQUIPMENT523_MAIN_RESULT "+JSON.stringify({"checks":checks,"failures":failures,"source_item_id":chosen_source,"fixture_rng_seed":chosen_seed,"scope":scope}))
	quit(0 if failures.is_empty() else 1)

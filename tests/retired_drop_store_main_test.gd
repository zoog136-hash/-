extends SceneTree
## The 523 drop-ZIP install path is retired (2026-12-10): drops and items are
## read from the original 523 definition tables only
## (patch523_monster_drops.data(), input_kind current523_original_reference_rows).
## A device that still holds the old user:// drop store must boot the actual
## Main without reading, trusting or deleting it, and neither the settings nor
## the equipment information screen offers a drop or craft-item ZIP installer.
const QA = preload("res://tests/qa_class_selection.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const CRAFT = preload("res://scripts/crafting/patch523_craft_catalog.gd")
const STORE := "user://lineagem_patch523_drops"
const VERSION := "9cff91f07850257accd3886b5696fd341c4f8e0cd73a2d632a076749c2d5c299"
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RETIRED_DROP_STORE_FAIL: ", label)

func _initialize() -> void: run.call_deferred()

func _write(path: String, bytes: PackedByteArray) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	return FileAccess.get_sha256(path)

func _names(script: Script) -> Array:
	return script.get_script_method_list().map(func(m: Dictionary) -> String: return str(m.name))

func run() -> void:
	# A leftover store in the shape the retired installer wrote: a version
	# folder with a membership BIN and an item shard, plus a half-written file.
	var folder: String = STORE.path_join(VERSION)
	DirAccess.make_dir_recursive_absolute(folder.path_join("items"))
	var stale: Dictionary = {"schema":3,"kind":"patch523_monster_drop_membership","source_snapshot":"patch523","full_item_catalog":true,
		"drops":{"382":[{"ItemClassID":1,"Bless":1,"RequiredQuestID":0}]},"npcs":{},"item_definitions":{"1":{"native_record":{"sourceId":"m523:item:1","name":"retired"}}},
		"native_item_ids":["1"],"native_reward_item_ids":[]}
	var files: Dictionary = {
		folder.path_join("monster_drops.bin"): JSON.stringify(stale).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP),
		folder.path_join("items/0000.bin"): "retired shard".to_utf8_buffer(),
		folder.path_join("monster_drops.bin.pending"): PackedByteArray([1, 2, 3, 4]),
	}
	var hashes: Dictionary = {}
	for path: String in files: hashes[path] = _write(path, files[path])
	var world: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	check(QA.enter_game(world), "actual Main boots with a leftover drop store")
	await process_frame
	var drop_methods: Array = _names(DROPS)
	check(not drop_methods.has("install_zip") and not drop_methods.has("installed_path") and not drop_methods.has("decode") and not (DROPS as Script).get_script_constant_map().has("STORE"), "the drop owner has no ZIP installer, store path or BIN decoder")
	var craft_methods: Array = _names(CRAFT)
	check(not craft_methods.has("install_zip") and not craft_methods.has("install_full_zip") and not craft_methods.has("read") and not (CRAFT as Script).get_script_constant_map().has("STORE") and not (CRAFT as Script).get_script_constant_map().has("FULL_STORE"), "the craft catalog has no ZIP installer or store reader")
	check(not world.has_method("install_patch523_craft_catalog_zip"), "Main has no craft-item ZIP installer")
	check(not FileAccess.file_exists("res://scripts/warehouse/inventory_registered523.gd"), "the drop-store payload reader stays removed")
	var data: Dictionary = DROPS.data()
	check(data.is_empty() or data.get("input_kind") == "current523_original_reference_rows", "drop data comes from the original definition tables only, never the leftover store")
	for record: Variant in world.catalog_db.get("아이템", []):
		if record is Dictionary and str(record.get("name", "")) == "retired":
			check(false, "an item from the leftover store was registered")
			break
	for path: String in files:
		check(FileAccess.file_exists(path) and FileAccess.get_sha256(path) == hashes[path], "the leftover file is kept unchanged (never read into the game, never deleted): " + path.get_file())
	world.hud.open_settings_info(true)
	await process_frame
	var settings: Node = world.hud.find_child("Patch523DropSettings", true, false)
	check(settings != null and not settings.has_method("_selected") and settings.get("picker") == null, "the drop settings stay, without a ZIP picker")
	check(world.hud.find_child("InstallPatch523DropPack", true, false) == null, "settings have no drop-ZIP install button")
	world.hud.open_patch523_equipment_info()
	await process_frame
	var info: Node = world.hud.workspace.find_child("Patch523EquipmentInfo", true, false) if world.hud.workspace != null else null
	check(info != null, "the equipment information screen still opens")
	if info != null:
		check(info.find_child("Patch523InstallCraftCatalog", true, false) == null and info.find_child("Patch523CraftCatalogDialog", true, false) == null, "the information screen has no craft-item ZIP installer or file picker")
		check(info.find_child("Patch523CraftCatalogStatus", true, false) != null, "the craft catalog status row stays")
	for path: String in files:
		check(FileAccess.get_sha256(path) == hashes[path], "the leftover file is still unchanged after the screens open: " + path.get_file())
	world.queue_free()
	await process_frame
	print("RETIRED_DROP_STORE_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "original_data_loaded":not DROPS.data().is_empty()}))
	quit(0 if failures.is_empty() else 1)

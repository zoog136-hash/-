extends SceneTree
## Floor picture audit of what a field's monsters can actually drop, in the
## real Main with the original pack. Every monster kind of the field's spawn
## regions gives its original drop candidates (patch523/base508 membership,
## the same candidates() a kill rolls from); each candidate item is dropped
## through the real path (ground_metadata -> _spawn_ground_drop) and its floor
## view is classified:
##   original_static      ItemClass.SpriteID static floor picture
##   original_action      ItemClass.SpriteID declared action 3 body
##   approx_*             original approximation (still / same category)
##   inventory_icon       no floor body: the original inventory icon is drawn
##   blank                nothing is drawn
##   godot --path <repo> --script res://tools/audit_ground_drop_images523.gd -- \
##     --source523-pack=<pack> [--map=aden_world] [--out=<report.json>]
const QA = preload("res://tests/qa_class_selection.gd")
const LOOT_DROP = preload("res://scripts/loot_drop.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const BATCH := 24
var world: Node

func _initialize() -> void: _run.call_deferred()

func arg(name: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="): return a.split("=", true, 1)[1]
	return fallback

func _entries(identity: Dictionary, catalog: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var groups: Dictionary = {}
	var base508: bool = false
	if LOOT_DROP.PATCH523_DROPS.native(identity): groups = LOOT_DROP.PATCH523_DROPS.candidates(identity, catalog, false)
	elif LOOT_DROP.BASE508_DROPS.native(identity):
		groups = LOOT_DROP.BASE508_DROPS.candidates(identity, catalog, {})
		base508 = true
	for group: Dictionary in groups.values():
		if group.get("retired_label", false): continue
		var keys: Array = group.variants.keys()
		keys.sort()
		var variant: Dictionary = group.variants[keys[0]]
		var item: Dictionary = (LOOT_DROP.BASE508_DROPS.NATIVE_FIELDS.full(group.item) if base508 else variant.get("variant_record", group.item)).duplicate(true)
		var proof: Dictionary = variant.duplicate(false)
		proof.erase("variant_record")
		item["source_m_item_id"] = group.item_class_id
		item["bless_state"] = proof.get("bless_state", "")
		item["source_m_drop_proof"] = proof
		out.append({"item_name":str(item.name), "quantity":1, "item_record":item, "source_m_drop_proof":proof, "kind":str(group.kind), "base508":base508})
	return out

func _classify(view: Button) -> Dictionary:
	var status: Dictionary = view.get("source_ground_status") if view.get("source_ground_status") is Dictionary else {}
	var kind: String = "blank"
	if status.get("ok", false):
		var basis: String = str(status.get("basis", ""))
		if str(status.get("status", "")) == "selected_body_action": kind = "original_action"
		elif basis == "ItemClass.SpriteID": kind = "original_static"
		else: kind = basis
	else:
		var sprite: Variant = view.get("fallback_sprite")
		var scene: Variant = view.get("fallback_icon_scene")
		if (sprite is Sprite2D and is_instance_valid(sprite) and (sprite as Sprite2D).visible and (sprite as Sprite2D).texture != null) \
				or (scene is TextureRect and is_instance_valid(scene) and (scene as TextureRect).visible and (scene as TextureRect).texture != null):
			kind = "inventory_icon"
		var visual: Variant = view.get("visual")
		if kind == "blank" and visual != null and is_instance_valid(visual) and visual.get("texture") != null: kind = "legacy_icon"
	return {"kind":kind, "status":str(status.get("status", "")), "reason":str(status.get("reason", "")),
		"sprite_id":status.get("sprite_id", -1), "own_sprite_id":status.get("own_sprite_id", status.get("source_reference", {}).get("row", {}).get("SpriteID", -1)),
		"manifest":str(status.get("manifest_path", "")).get_file()}

func _run() -> void:
	root.size = Vector2i(1280, 720)
	world = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	if not QA.enter_game(world):
		print("GROUND_DROP_AUDIT_FAIL enter")
		quit(1)
		return
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	var map_id: String = arg("map", "aden_world")
	if world.active_map_id != map_id:
		world._set_map(map_id, false)
		for i: int in range(120): await process_frame
	world.field_population.set_process(false)
	world._clear_monsters()
	var pop: Node = world.field_population
	var kinds: Dictionary = {}
	for slot: Dictionary in pop.slots:
		for name: Variant in slot.region.get("monster_types", []): kinds[str(name)] = true
	var service: Variant = world.get("patch523_npc_spells")
	var catalog: Variant = service.get("catalog") if service != null else null
	var items: Dictionary = {}
	var monsters_without_rows: Array[String] = []
	for name: String in kinds:
		var record: Dictionary = pop.records.get(name, {})
		if record.is_empty(): continue
		# Main projects each actor record once before it spawns (monster.gd);
		# that projection admits the NPC whose drop rows are then read.
		if catalog != null and catalog.has_method("project_actor_record"): record = catalog.project_actor_record(record)
		var identity: Dictionary = LOOT_DROP.SOURCE3_REVIEWED.identity(record)
		var current: Dictionary = LOOT_DROP.PATCH523_DROPS.identity(record, catalog)
		if not current.is_empty(): identity = current
		var entries: Array[Dictionary] = _entries(identity, world.loot_catalog)
		if OS.get_environment("AUDIT_DEBUG") == "1" and entries.is_empty() and monsters_without_rows.size() < 3:
			print("AUDIT_DEBUG ", name, " identity=", JSON.stringify(identity).left(300), " p523=", LOOT_DROP.PATCH523_DROPS.native(identity), " b508=", LOOT_DROP.BASE508_DROPS.native(identity), " diag=", JSON.stringify(LOOT_DROP.PATCH523_DROPS.diagnostics).left(400), " rec_keys=", JSON.stringify(record.keys()).left(400))
		if entries.is_empty(): monsters_without_rows.append(name)
		for entry: Dictionary in entries:
			var key: String = str(entry.item_name)
			if not items.has(key): items[key] = {"entry":entry, "monsters":[]}
			if items[key].monsters.size() < 3: items[key].monsters.append(name)
	if arg("catalog", "0") == "1":
		# Every catalog item a bag can hold can also be dropped on the floor
		# from the inventory (request_inventory_ground_drop), monster drop or not.
		for key: Variant in world.loot_catalog.get("by_name", {}):
			var record: Variant = world.loot_catalog.by_name[key]
			if not record is Dictionary or items.has(str(key)): continue
			items[str(key)] = {"entry":{"item_name":str(key), "quantity":1, "item_record":record, "kind":"catalog"}, "monsters":[]}
	print("GROUND_DROP_AUDIT_STEP map=", world.active_map_id, " monster_kinds=", kinds.size(), " items=", items.size())
	var rows: Array = []
	var keys: Array = items.keys()
	keys.sort()
	var at: Vector2 = world.player.global_position
	world.player.set_physics_process(false)
	for start: int in range(0, keys.size(), BATCH):
		# The ground owner's map id (a 523 land id) is not active_map_id.
		world.ground_loot.clear_map(world.ground_loot.current_map)
		world._clear_drops()
		var views: Array = []
		for i: int in range(start, mini(start + BATCH, keys.size())):
			var entry: Dictionary = items[keys[i]].entry
			var metadata: Dictionary = {}
			if entry.get("kind") == "catalog": metadata = {"item_record":entry.item_record}
			else:
				metadata = LOOT_DROP.PATCH523_DROPS.ground_metadata(entry)
				if entry.get("base508", false) or metadata.is_empty(): metadata = LOOT_DROP.BASE508_DROPS.ground_metadata(entry, false)
			# From the player's own (walkable) point: the ground owner picks the
			# next free floor spot around it, as for a kill.
			views.append([keys[i], world._spawn_ground_drop(str(entry.item_name), at, 1, "", metadata)])
		for f: int in range(20): await process_frame
		var shots: String = arg("shots", "")
		if not shots.is_empty() and DisplayServer.get_name() != "headless":
			# The batch on screen (real renderer), for a visual check of the rows.
			world.player.camera.global_position = at + Vector2(0, -20)
			world.player.camera.force_update_scroll()
			for f: int in range(4): await process_frame
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(shots)
			root.get_texture().get_image().save_png(shots.path_join("batch_%03d.png" % (start / BATCH)))
		for pair: Array in views:
			var view: Variant = pair[1]
			var row: Dictionary = {"item_name":pair[0], "monsters":items[pair[0]].monsters, "kind":"spawn_failed"}
			if not (view is Button and is_instance_valid(view)) and OS.get_environment("AUDIT_DEBUG") == "1":
				print("AUDIT_SPAWN_FAIL ", pair[0], " walkable=", world._is_walkable_world(at), " spot=", world.ground_loot._find_spot(at), " records=", world.ground_loot.records.size(), " map=", world.ground_loot.current_map, "/", world.active_map_id)
			var record: Dictionary = items[pair[0]].entry.get("item_record", {})
			row["item_class_id"] = int(record.get("source_item_class_id", record.get("source_m_item_id", IDENTITY.item_class_id(record, str(pair[0])))))
			row["drop_kind"] = str(items[pair[0]].entry.get("kind", ""))
			if view is Button and is_instance_valid(view): row.merge(_classify(view), true)
			rows.append(row)
	var summary: Dictionary = {}
	for row: Dictionary in rows: summary[row.kind] = int(summary.get(row.kind, 0)) + 1
	var report: Dictionary = {"map":world.active_map_id, "monster_kinds":kinds.size(), "monsters_without_drop_rows":monsters_without_rows, "items":rows.size(), "summary":summary, "rows":rows}
	var out: String = arg("out", "")
	if not out.is_empty():
		var file := FileAccess.open(out, FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "\t"))
	print("GROUND_DROP_AUDIT_RESULT ", JSON.stringify({"map":report.map, "monster_kinds":report.monster_kinds, "items":report.items, "summary":summary}))
	world.queue_free()
	await process_frame
	quit(0)

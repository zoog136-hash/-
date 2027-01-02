extends SceneTree
## A saved account character is opened twice from the same save: once by the
## synchronous load (Main instantiated directly) and once by the split load
## under the paused Loading overlay, the way the phone boots. Both must save the
## same and reopen in the same Land and place. Saved keys are compared by
## SHA-256; a key that differs (and every VOLATILE key) is compared leaf by
## leaf, and only leaves that two synchronous loads of the same file also
## change (time stamps, elapsed game time, character_account.revision, the
## account's write counter) may differ. One saved state per run, --state=:
##   gludin    글루딘 (map teleport), a Land 4 town away from the Giran village
##   other     클라우디아 마을 (Land 7783)
##   dungeon   기란 감옥 1층 (Land 47742) through the Giran prison teleporter,
##             saved before its boss appears. The boss comes with a 0.4 s sweep
##             of the population, so every load waits for it before it saves
##   special   the 특수 던전 (Land 22701, dungeon523_enter_land_loading)
##   hotspot   an Aden 폭젠 site (current523 spawn summary hotspots)
##   dead      dead on a Land 4 spot away from the village, revival still open
##   blocked   이계의 균열 (Land 47111, BlockLoginEnter): the saved spot may not
##             reopen, so both loads must start in the Giran village
## Original pack required; without it the run reports a skip.
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const TELEPORT = preload("res://scripts/maps/current523_map_teleport.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const VILLAGE = preload("res://scripts/maps/current523_start_village.gd")
const VOLATILE: Array[String] = ["saved_at", "saved_unix", "save_time", "last_saved", "timestamp",
	"ainhasad_state", "original_monster_world", "patch523_transaction_rng", "source_item_regen_elapsed", "unconfirmed523"]
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const PRISON_TELEPORTER: int = 4892
const PRISON_LAND: int = 47742
## The boss of 기란 감옥 1층, as its life is saved (boss_director.gd key()).
const PRISON_BOSS: String = "m523_land_47742:m523:boss:70072"
const BOSS_WAIT_MSEC: int = 20000
const STATES: Array[String] = ["gludin", "other", "dungeon", "special", "hotspot", "dead", "blocked"]
var world: Node
var store: RefCounted
var character: String = ""
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var raw: Dictionary = {}
var started_at: float = Time.get_unix_time_from_system()

class Loading extends Node:
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		add_to_group("twilight_loading")

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WORLD_LOAD_SPLIT_STATES_FAIL ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func arg(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--" + name + "="): return value.trim_prefix("--" + name + "=")
	return fallback

func finish(state: String, ran: bool) -> void:
	ACCOUNT.session.clear()
	print("WORLD_LOAD_SPLIT_STATES_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "state":state, "evidence":evidence}, ran, "sync and split loads of a saved state on actual Main")))
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	var state: String = arg("state", "gludin")
	if not check(state in STATES, "known state " + state): finish(state, false); return
	if not PRESENCE.definitions(): finish(state, false); return
	root.size = Vector2i(2000, 897)
	if not check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "isolated user directory"): finish(state, false); return
	var classes: RefCounted = CLASSES.new()
	store = ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok", false), "account opens"): finish(state, false); return
	var made: Dictionary = store.create_character("분할기사", 1, 1, classes)
	if not check(made.get("ok", false), "character created"): finish(state, false); return
	character = str(made.id)
	if not await boot(false): finish(state, true); return
	world.level = 85
	world.exp_need = world.EXP_PROGRESSION.table_requirement(85)
	world.gold = 100000000
	world.inventory["다이아"] = 100000
	world._update_hud()
	if not await prepare(state): finish(state, true); return
	evidence["saved"] = here()
	check(world._save_game(true) == OK, "the state is saved")
	evidence["saved_file"] = saved_spot()
	if state == "dungeon": check(boss_record(JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))).is_empty(), "dungeon: the state is saved before its boss appeared")
	await leave()
	# The synchronous load, then the split load of what it saved.
	if not await boot(false): finish(state, true); return
	if state == "dungeon" and not await boss_appears("sync"): finish(state, true); return
	evidence["sync"] = here()
	var sync_digest: Dictionary = digest("sync")
	await leave()
	# A second synchronous load of what the first one saved: what differs
	# between two synchronous loads is elapsed-time state, not the split.
	if not await boot(false): finish(state, true); return
	if state == "dungeon" and not await boss_appears("sync2"): finish(state, true); return
	digest("sync2")
	await leave()
	if not await boot(true): finish(state, true); return
	if state == "dungeon" and not await boss_appears("split"): finish(state, true); return
	evidence["split"] = here()
	var split_digest: Dictionary = digest("split")
	await leave()
	if state == "dungeon":
		for label: String in ["sync", "sync2", "split"]: check_boss(label)
	var differing: Array = []
	for key: String in sync_digest:
		if split_digest.get(key) != sync_digest[key]: differing.append(key)
	for key: String in split_digest:
		if not sync_digest.has(key): differing.append(key)
	evidence["fields"] = {"compared":sync_digest.size(), "differing":differing, "excluded":VOLATILE}
	for key: String in differing + VOLATILE:
		var a: Variant = raw.get("sync", {}).get(key) if raw.get("sync") is Dictionary else null
		var b: Variant = raw.get("split", {}).get(key) if raw.get("split") is Dictionary else null
		var c: Variant = raw.get("sync2", {}).get(key) if raw.get("sync2") is Dictionary else null
		var split_paths: Array = []
		paths(a, b, key, split_paths)
		var sync_paths: Array = []
		paths(a, c, key, sync_paths)
		# Every load, by either one, draws the boss's home again, and two draws may
		# agree by chance: check_boss() checks each home instead of comparing them.
		if state == "dungeon": split_paths = split_paths.filter(func(entry: Array) -> bool: return not str(entry[0]).begins_with("original_monster_world.bosses.%s.home[" % PRISON_BOSS))
		var only_split: Array = split_paths.filter(func(entry: Array) -> bool: return not sync_paths.any(func(other: Array) -> bool: return other[0] == entry[0]))
		print("WORLD_LOAD_SPLIT_STATES_SUBKEYS_RESULT ", JSON.stringify({"state":state, "key":key, "sync_vs_split":split_paths.slice(0, 40), "sync_vs_sync":sync_paths.slice(0, 40).map(func(entry: Array) -> String: return entry[0]), "only_in_split":only_split.slice(0, 40)}))
		check(only_split.is_empty(), "%s: the split load saves %s the same as the synchronous load, except where two synchronous loads differ too (elapsed time, the account write counter): %s" % [state, key, JSON.stringify(only_split.slice(0, 10))])
	print("WORLD_LOAD_SPLIT_STATES_FIELDS_RESULT ", JSON.stringify({"state":state, "destination":evidence.get("destination", {}), "hotspot":evidence.get("hotspot", null), "compared":sync_digest.size(), "differing":differing, "excluded":VOLATILE, "saved":evidence.get("saved"), "sync":evidence.get("sync"), "split":evidence.get("split"), "revisions":["sync","sync2","split"].map(func(label: String) -> Variant: return raw.get(label, {}).get("character_account", {}).get("revision") if raw.get(label) is Dictionary else null)}))
	check(not sync_digest.is_empty(), "%s: the save is read back" % state)
	check(evidence.sync.land == evidence.split.land and Vector2(evidence.sync.source[0], evidence.sync.source[1]).distance_to(Vector2(evidence.split.source[0], evidence.split.source[1])) < 2.0,
		"%s: both loads reopen in the same Land and place: %s / %s" % [state, JSON.stringify(evidence.sync), JSON.stringify(evidence.split)])
	if state == "blocked":
		check(evidence.split.land == VILLAGE.LAND_ID and VILLAGE.in_village(Vector2i(int(evidence.split.source[0]), int(evidence.split.source[1]))), "blocked: a spot that may not reopen starts in the Giran village: %s" % JSON.stringify(evidence.split))
	else:
		check(evidence.split.land == evidence.saved.land and Vector2(evidence.saved.source[0], evidence.saved.source[1]).distance_to(Vector2(evidence.split.source[0], evidence.split.source[1])) < 2.0,
			"%s: the split load reopens where it was saved: %s / %s" % [state, JSON.stringify(evidence.saved), JSON.stringify(evidence.split)])
	if state == "hotspot" and evidence.get("hotspot") is Dictionary:
		var r: Array = evidence.hotspot.rect
		check(Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]).grow(1.0).has_point(Vector2(evidence.split.source[0], evidence.split.source[1])), "hotspot: the split load reopens inside the 폭젠 region: %s" % JSON.stringify([evidence.hotspot, evidence.split]))
	if state == "blocked": check(evidence.get("destination", {}).get("land") == 47111, "blocked: saved in 이계의 균열 (Land 47111)")
	if state == "dead": check(evidence.split.dead and evidence.sync.dead, "dead: still dead after both loads, waiting for the revival")
	finish(state, true)

## Opens Main for the selected account character: directly (synchronous load)
## or under the paused Loading overlay (split load).
func boot(overlay: bool) -> bool:
	if not check(store.open().get("ok", false) and store.select_character(character).get("ok", false), "character selected"): return false
	var loading: Loading = null
	if overlay:
		loading = Loading.new()
		root.add_child(loading)
		await process_frame
		paused = true
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	var waited: int = 0
	while overlay and not bool(world.get("_boot_loading_finished")) and waited < 20000:
		await process_frame
		waited += 1
	paused = false
	if loading != null: loading.queue_free()
	if overlay: check(bool(world.get("_boot_overlay_active")), "the split load ran under the paused Loading overlay")
	world.set_process(false)
	world.player.set_physics_process(false)
	world.save_timer = -100000
	await QA.wait_for_aden_source(self, world)
	await frames()
	return check(world.current523_aden_source_active(), "the original map opens")

func leave() -> void:
	world._finish_background_save(true)
	world.queue_free()
	await frames(6)

func boss_record(save: Variant) -> Dictionary:
	if not save is Dictionary: return {}
	var bosses: Variant = (save as Dictionary).get("original_monster_world", {}).get("bosses", {})
	return bosses.get(PRISON_BOSS, {}) if bosses is Dictionary else {}

func prison_boss(population: Node) -> Node:
	for slot: Dictionary in population.slots:
		if str(slot.region.get("mode", "")) == "boss" and is_instance_valid(slot.monster) and population.boss_director.key(str(population.field.data.map_id), slot.region) == PRISON_BOSS: return slot.monster
	return null

## Waits until the dungeon's boss stands on the map, then holds the population
## and the boss still so that it is saved as it appeared. False after
## BOSS_WAIT_MSEC without it.
func boss_appears(label: String) -> bool:
	var population: Node = world.field_population
	var started: int = Time.get_ticks_msec()
	var waited: int = 0
	var boss: Node = null
	# Physics steps come before the next look at the slots. A boss that appeared
	# on the screen sees the player and walks in them (x 5952.0 was saved as
	# 5953.17), so it is held at the end of the frame that added it.
	var hold: Callable = func(_node: Node) -> void:
		(func() -> void:
			var added: Node = prison_boss(population)
			if added != null: added.set_physics_process(false)).call_deferred()
	node_added.connect(hold)
	while boss == null and Time.get_ticks_msec() - started < BOSS_WAIT_MSEC:
		boss = prison_boss(population)
		if boss == null:
			await process_frame
			waited += 1
	node_added.disconnect(hold)
	if not check(boss != null, "dungeon %s: the boss appears within %d s of the load" % [label, BOSS_WAIT_MSEC / 1000]): return false
	population.set_process(false)
	boss.set_physics_process(false)
	var home: Vector2 = boss.home_position
	evidence["boss_" + label] = {"frames":waited, "msec":Time.get_ticks_msec() - started, "hp":boss.hp, "max_hp":boss.max_hp, "dead":boss.dead, "home":[home.x, home.y], "home_walkable":population.field.walkable(home)}
	return true

## A boss that had not appeared when the game was saved comes alive at full HP,
## without a cooldown, and is saved so by every load.
func check_boss(label: String) -> void:
	var live: Dictionary = evidence["boss_" + label]
	var saved: Dictionary = boss_record(raw.get(label))
	check(not live.dead and int(live.hp) == int(live.max_hp) and int(live.max_hp) > 0, "dungeon %s: the boss is alive at full HP: %s" % [label, JSON.stringify(live)])
	check(str(saved.get("phase", "")) == "alive" and int(saved.get("hp", -1)) == int(live.max_hp), "dungeon %s: the boss is saved alive at that HP: %s" % [label, JSON.stringify(saved)])
	var ready_at: float = float(saved.get("ready_at", 0.0))
	check(ready_at >= started_at and ready_at <= Time.get_unix_time_from_system(), "dungeon %s: the boss has no cooldown left: %s" % [label, JSON.stringify(saved)])
	check(live.home_walkable and JSON.stringify(saved.get("home", [])) == JSON.stringify(live.home), "dungeon %s: the boss's home is a walkable spot and is saved: %s / %s" % [label, JSON.stringify(live), JSON.stringify(saved)])

## Leaf paths whose values differ between `a` and `b`, as [path, a, b]
## (values shortened).
func paths(a: Variant, b: Variant, path: String, out: Array) -> void:
	if a is Dictionary and b is Dictionary:
		for key: Variant in a:
			paths(a[key], b.get(key), path + "." + str(key), out)
		for key: Variant in b:
			if not a.has(key): out.append([path + "." + str(key), null, JSON.stringify(b[key]).left(120)])
		return
	if a is Array and b is Array and a.size() == b.size():
		for i: int in a.size(): paths(a[i], b[i], path + "[" + str(i) + "]", out)
		return
	if a != b: out.append([path, JSON.stringify(a).left(120), JSON.stringify(b).left(120)])

func land() -> int: return int(world._aden_play_controller().current_source_land().get("land_id", -1))

func here() -> Dictionary:
	var pc: RefCounted = world._aden_play_controller()
	var field: Variant = pc.get("_source_field")
	var source: Array = field.coordinates.source_components(world.player.global_position) if field != null else []
	return {"land":land(), "source":source, "dead":world.death_recovery.blocked()}

func saved_spot() -> Variant:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	if not value is Dictionary: return null
	return {"cursor":value.get("character_source_cursor"), "original_position":value.get("original_position")}

func digest(label: String = "") -> Dictionary:
	world._save_game(true)
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	if not label.is_empty(): raw[label] = value
	var out: Dictionary = {}
	if not value is Dictionary: return out
	for key: String in value:
		if key in VOLATILE: continue
		out[key] = JSON.stringify(value[key], "", true).sha256_text().left(16)
	return out

func destination(match_name: String, skip: Array = []) -> Dictionary:
	for row: Dictionary in TELEPORT.destinations():
		if str(row.get("name", "")).contains(match_name) and not int(row.land_id) in skip: return row
	return {}

func destination_in(land_id: int) -> Dictionary:
	for row: Dictionary in TELEPORT.destinations():
		if int(row.land_id) == land_id: return row
	return {}

func teleport(row: Dictionary, label: String) -> bool:
	if not check(not row.is_empty(), "a %s destination" % label): return false
	evidence["destination"] = {"name":str(row.get("name", "")), "land":int(row.land_id), "type_id":int(row.get("type_id", 0)), "land_name":str(DEF.row("Land", int(row.land_id)).get("Name", ""))}
	var moved: Dictionary = await world._current523_map_teleport_impl(str(row.id), true)
	return check(moved.get("ok", false) and land() == int(row.land_id), "the map teleport enters %s (%s): %s" % [label, str(row.get("name", "")), str(moved.get("reason", ""))])

func prepare(state: String) -> bool:
	match state:
		"gludin":
			var row: Dictionary = destination("글루딘")
			if not await teleport(row, "글루딘"): return false
			evidence["gludin_land"] = int(row.land_id)
			return true
		"other": return await teleport(destination("클라우디아"), "클라우디아")
		"dungeon":
			# 기란 감옥 1층 (Land 47742), the way players reach it: the Giran
			# prison teleporter (EarthObjectClass 4892, 100000 아데나), its
			# trip question accepted (tests/npc_own_destination_main_test.gd).
			var npc_row: Dictionary = {}
			for npc: Dictionary in TOWN.INPUTS.project_regions(4).get(4, []):
				var id: int = int(npc.get("source523_earth_object_class_id", -1))
				if id != PRISON_TELEPORTER or not TOWN.has_own_destination(npc) or TOWN.is_placed_portal(npc): continue
				npc_row = npc; break
			if not check(not npc_row.is_empty(), "the Giran prison teleporter stands on Land 4"): return false
			var at: Array = npc_row.source_position
			var waive: Array = world.MAP523_ARRIVAL_WAIVE + world.DUNGEON523_ENTRY_WAIVE + ["OkPVPRevengeTeleport", "NoHellKillCount"]
			var near: Dictionary = world.content523_enter_land(4, [int(at[0]) - 3, int(at[1]) - 3, int(at[0]) + 3, int(at[1]) + 3], waive)
			await frames()
			if not check(near.get("ok", false), "beside the prison teleporter: %s" % str(near.get("reason", ""))): return false
			var npc: Dictionary = TOWN.record(world, str(npc_row.id))
			if not check(not npc.is_empty() and TOWN.nearby(world, npc), "the prison teleporter is within reach"): return false
			world.level = 95
			world.portal_cooldown = 0.0
			await world._open_town_npc_function(npc)
			var dialog: Control = world.hud.get_node_or_null("Root/TwilightConfirmation")
			if is_instance_valid(dialog): dialog._accept()
			for frame: int in 900:
				if land() == PRISON_LAND: break
				await process_frame
			# Its boss is not here yet: hold the population, so that the state is
			# always saved without it.
			if land() == PRISON_LAND: world.field_population.set_process(false)
			await frames()
			evidence["destination"] = {"name":str(npc_row.get("name", "")), "land":land(), "land_name":str(DEF.row("Land", land()).get("Name", ""))}
			return check(land() == PRISON_LAND and str(evidence.destination.land_name).contains("기란감옥 1층"), "the prison teleporter takes the character into the dungeon Land 47742: %s" % JSON.stringify(evidence.destination))
		"blocked": return await teleport(destination_in(47111), "이계의 균열")
		"special":
			var land_id: int = 22701
			var bounds: Array = []
			for link: Dictionary in DEF.rows("LandTeleportTerritories"):
				var territory: Dictionary = DEF.row("Territories", int(link.get("TerritoryID", 0)))
				if int(territory.get("LandID", -1)) == land_id: bounds = [int(territory.StartX), int(territory.StartY), int(territory.EndX), int(territory.EndY)]; break
			var moved: Dictionary = await world.dungeon523_enter_land_loading(land_id, bounds, {"gold":world.gold})
			return check(moved.get("ok", false) and land() == land_id, "the 특수 던전 is entered: %s" % str(moved.get("reason", "")))
		"hotspot":
			var field: Object = world.field_map
			var regions: Array = field.get_meta("current523_spawn_summary", {}).get("hotspots", [])
			if not check(not regions.is_empty(), "Aden 폭젠 sites"): return false
			for area: Array in regions:
				for slot: Dictionary in world.field_population.slots:
					if int(slot.region.get("source_territory_id", 0)) != int(area[0]) or slot.region.mode != "normal": continue
					var rect: Rect2i = slot.region.source_rect
					var location: Dictionary = field.nearest_clear_point(field.coordinates.to_world(Vector2(rect.get_center())), 12, func(p: Vector2) -> bool: return not field.is_safe(p) and field.source_spawn_active(slot.region, p))
					if location.get("ok", false) and await world.prepare_map_point(location.position):
						world.player.clear_click_path()
						world.player.global_position = location.position
						world.refresh_map_after_jump()
						await frames()
						evidence["hotspot"] = {"territory":int(area[0]), "rect":[rect.position.x, rect.position.y, rect.end.x, rect.end.y]}
						var cell: Vector2 = Vector2(field.coordinates.source_components(world.player.global_position)[0], field.coordinates.source_components(world.player.global_position)[1])
						return check(Rect2(rect).grow(1.0).has_point(cell) and field.source_spawn_active(slot.region, world.player.global_position), "the saved spot is inside the 폭젠 region %d" % int(area[0]))
					break
			return check(false, "a standable 폭젠 site")
		"dead":
			var village: Array = VILLAGE.source_position()
			var pc: RefCounted = world._aden_play_controller()
			var field: Variant = pc.get("_source_field")
			var spot: Vector2 = Vector2.INF
			for dx: int in range(120, 160):
				var p: Vector2 = field.coordinates.components_to_world([float(village[0]) + dx, float(village[1])])
				if p.is_finite() and field.walkable(p) and field.point_clear(p): spot = p; break
			if not check(spot.is_finite(), "a standable Land 4 spot away from the village"): return false
			world.player.global_position = spot
			await frames()
			world.hp = 1
			world._on_player_poison_tick(2)
			await frames()
			return check(world.hp == 0 and world.death_recovery.blocked(), "the character is dead")
	return false

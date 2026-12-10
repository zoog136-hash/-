extends SceneTree
## Boot loading screen without the small loading-scope cache (523.1433 phones
## closed ~2.6 s into boot when open_loading_fx fell back to the full ~108 MB
## original UI bake). Without the pack: the scope name/key formula is pinned
## against source_pack.gd and refusals are graceful. With the installed
## original UI pack: the actual Main HUD writes the scope in the world from
## its own verified full bake, and the next scoped open then succeeds.
const SCOPE = preload("res://scripts/ui/original_ui/source_loading_scope.gd")
const PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const PRODUCERS = preload("res://scripts/resources/current523_bake_producers.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("SOURCE_LOADING_SCOPE_FAIL ", label)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	# C-3 (2026-12-09): the scope key is the bake producer
	# "original_ui_loading_scope" over the full bake key, not the bytes of
	# source_pack.gd. Static check: only scope-producing code is an input.
	var source: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_pack.gd")
	check(source.contains("var scope_name := LOADING_SCOPE.name_for(expected_sha256)"), "open_loading_fx names the scope through the producer")
	check(source.contains("var scope_key := loading_scope_key(expected_sha256)"), "open_loading_fx keys the scope through loading_scope_key")
	check(source.contains("return BAKE.producer_key(LOADING_SCOPE.name_for(manifest_sha), LOADING_SCOPE.PRODUCER, LOADING_SCOPE.SCHEMA, bake_key)"), "loading_scope_key follows the bake producer key rule")
	check(source.contains("var bake_key := bake_key_for(manifest_sha) if bake_enabled else \"\""), "scope key uses the same full-bake key")
	check(source.contains("return LOADING_SCOPE.produce(pack_root, baked, _files_intact)"), "the scope is produced only by the producer")
	for path: String in ["res://scripts/ui/original_ui/source_pack.gd", "res://scripts/ui/original_ui/source_loading_scope.gd", "res://scripts/boot/loading_screen.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		check(not text.contains('code_key(["res://scripts/ui/original_ui/source_pack.gd"]') and not text.contains("loading_scope.v1") and not text.contains('"original_ui_loading_"'), "no second scope key/name formula in " + path)
	var producer_path: String = "res://scripts/ui/original_ui/source_loading_scope_producer.gd"
	var producer: String = FileAccess.get_file_as_string(producer_path)
	check(not producer.is_empty() and not producer.contains("preload(") and not producer.contains("load(") and not producer.contains("res://") and not producer.contains("class_name"), "the scope producer reaches no other script or data file")
	var entry: Dictionary = PRODUCERS.PRODUCERS.get(SCOPE.PRODUCER.PRODUCER, {})
	check(entry.get("roots", []) == [producer_path] and entry.get("files", []) == [producer_path], "the producer manifest declares exactly the producer file " + JSON.stringify(entry))
	var code: Dictionary = BAKE.producer_code(entry)
	check(code.get("reason") == "narrow:verified" and not str(code.get("code", "")).is_empty(), "the scope key is narrow, not the global key " + JSON.stringify(code))
	var sha: String = "0123456789abcdef".repeat(4)
	check(SCOPE.name_for(sha) == "original_ui_loading_0123456789abcdef", "scope name for a pin")
	check(SCOPE.key_for(sha) == BAKE.producer_key(SCOPE.name_for(sha), "original_ui_loading_scope", "loading_scope.v2", PACK.bake_key_for(sha)), "scope key for a pin")
	check(SCOPE.key_for(sha) != BAKE.key([PACK.bake_key_for(sha), BAKE.code_key(["res://scripts/ui/original_ui/source_pack.gd"]), "loading_scope.v1"]), "scope key no longer depends on source_pack.gd")
	check(not SCOPE.present(sha), "an unknown pin has no scope")
	check(SCOPE.rebuild_from(null).get("reason") == "not_a_source_pack", "rebuild refuses a missing pack")
	check(SCOPE.rebuild_from(PACK.new()).get("reason") == "pack_not_open", "rebuild refuses an unopened pack")
	var loading: String = FileAccess.get_file_as_string("res://scripts/boot/loading_screen.gd")
	var guard: int = loading.find("SOURCE_LOADING_SCOPE.usable(sha, root)")
	check(guard > 0 and guard < loading.find("UI_SELECTION.selected_pack(true"), "loading screen checks the scope before any original UI open")
	# 2026-12-09: the original indicator is on again, scope-only. The off
	# switch still returns before any original UI pack access, and nothing on
	# the loading path may open the full original UI bake.
	var LOADER: Script = load("res://scripts/boot/loading_screen.gd")
	check(LOADER.get_script_constant_map().get("ORIGINAL_LOADING_FX", false) == true, "original loading indicator is on (scope only)")
	var off: int = loading.find("if not ORIGINAL_LOADING_FX:")
	check(off > 0 and off < loading.find("UI_PACK.baked(sha)") and off < guard, "the switch returns before any original UI pack access")
	check(not loading.contains("UI_SELECTION.selected_pack()") and not loading.contains(".open(root") and not loading.contains("open_loading_fx("), "the loading screen has no full original UI open fallback")
	var selection: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_selection.gd")
	check(selection.contains("pack.open_loading_fx(root,sha,false) if loading_fx_only"), "the loading selection refuses the full-bake fallback")
	var main_checked: bool = await _main_rebuild()
	print("SOURCE_LOADING_SCOPE_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures}, main_checked, "loading scope rebuild on actual Main with the original UI pack")))
	quit(0 if failures.is_empty() else 1)

func _main_rebuild() -> bool:
	var world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	QA.enter_game(world)
	for index: int in range(10): await process_frame
	var hud: Node = world.hud
	var controller: Variant = hud.get("original_main_ui_controller")
	var pack: Variant = controller.get("_pack") if is_instance_valid(controller) else null
	if pack == null or str(pack.get("manifest_sha256")).length() != 64:
		world.queue_free(); await process_frame
		return false
	var sha: String = str(pack.manifest_sha256)
	BAKE.clear(SCOPE.name_for(sha))
	check(not SCOPE.present(sha), "scope removed: the next boot would skip the original indicator")
	# The HUD armed its own rebuild when it bound (this fresh profile had no
	# scope); arm one more after the removal. Only a world rebuild writes it.
	hud.call("_schedule_loading_scope_rebuild", pack)
	var waited: float = 0.0
	while not SCOPE.present(sha) and waited < float(hud.get("LOADING_SCOPE_REBUILD_DELAY_SECONDS")) + 10.0:
		await create_timer(0.5).timeout
		waited += 0.5
	check(SCOPE.present(sha), "world writes the scope for the next boot " + JSON.stringify(hud.get("loading_scope_rebuild")))
	# The same world rebuild writes the account lobby's scope when the pack
	# carries the original character screens (ui51, source_lobby_scope.gd).
	var lobby_scope: Script = preload("res://scripts/ui/original_ui/source_lobby_scope.gd")
	if pack.manifest.get("scenes", {}).has("UI/CharacterSelectScene.csb"):
		check(lobby_scope.present(sha) and lobby_scope.open(str(pack.root), sha).get("ok", false), "world writes the lobby scope for the next start " + JSON.stringify(hud.get("lobby_scope_rebuild")))
	BAKE.clear(SCOPE.name_for(sha))
	var direct: Dictionary = SCOPE.rebuild_from(pack)
	check(bool(direct.get("written", false)) and int(direct.get("scenes", 0)) >= 1, "rebuild writes from the HUD's verified full bake " + JSON.stringify(direct))
	var fresh = PACK.new()
	var opened: Dictionary = fresh.open_loading_fx(str(pack.root), sha)
	check(bool(opened.get("ok", false)) and int(opened.get("scene_count", 0)) >= 1, "next scoped open succeeds from the rebuilt scope")
	check(SCOPE.rebuild_from(pack).get("reason") == "present", "an existing scope is not rewritten")
	check(SCOPE.usable(sha, str(pack.root)).get("via") == "current_key", "current scope is usable without the full bake")
	# A scope stored by an earlier build (another key) is still usable when it
	# verifies; the next scoped open re-stores it under the current key.
	var stale_scope: Dictionary = PACK._loading_scope(str(pack.root), pack.get("_records"))
	BAKE.clear(SCOPE.name_for(sha))
	check(SCOPE.usable(sha, str(pack.root)).get("reason") == "missing", "no stored scope: the loading screen skips the original indicator")
	PACK._store_loading_scope(SCOPE.name_for(sha), BAKE.key(["earlier-build-scope-key"]), stale_scope)
	check(not SCOPE.present(sha) and SCOPE.usable(sha, str(pack.root)).get("via") == "stored_key", "an earlier build's verified scope stays usable")
	var reused: Dictionary = PACK.new().open_loading_fx(str(pack.root), sha)
	check(bool(reused.get("ok", false)) and SCOPE.present(sha), "the scoped open re-stores it under the current key")
	# Without any scope the loading-screen open refuses instead of reading the
	# full bake (the full-bake path would re-store the scope; it stays absent).
	BAKE.clear(SCOPE.name_for(sha))
	var refused: Dictionary = PACK.new().open_loading_fx(str(pack.root), sha, false)
	check(refused.get("error") == "original_ui_loading_scope_missing" and not SCOPE.present(sha), "no scope: the loading open refuses without the full bake " + JSON.stringify(refused))
	var selected_refusal: Dictionary = preload("res://scripts/ui/original_ui/source_main_selection.gd").selected_pack(true)
	check(not selected_refusal.get("ok", true) and not SCOPE.present(sha), "no scope: the loading selection refuses without the full bake " + JSON.stringify(selected_refusal))
	check(SCOPE.rebuild_from(pack).get("written", false), "the world rebuild restores it")
	world.queue_free(); await process_frame
	return true

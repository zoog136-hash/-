extends SceneTree
## Boot memory harness on the player's own route (diagnostics only, nothing
## is changed): the real Loading.tscn to the 캐릭터 선택 roster (which
## prepares Main: main_scene_prepare -> main_scene_resource), the title tap,
## the production lobby's create / select / 입장 buttons, then
## Loading.open(Main) up to Main's readiness (main_scene_load, world_ready and
## its world_* stages). Per stage it prints, from that run's
## boot_progress.log begin/end lines, the engine's static memory (static_kb),
## VmRSS where /proc is readable (vmrss_kb) and the object count, plus
## BOOT_LOG.summary()'s VmRSS growth rows and bake cache hits / misses.
## Run it twice with the same user data directory for the warm-cache numbers
## the phone sees after its first start (the second run reads the first
## run's bakes; cache_misses shows which were rebuilt).
## It needs an empty profile (a first start: no single-character save the
## lobby would offer to migrate), so ci_core runs it in ISOLATED_CHECKS.
## Caveat: on a desktop this runs the editor binary, which keeps editor-only
## script data (e.g. documentation) that the phone's release template does
## not, and its GL / editor overhead differs; compare runs of this harness
## with each other, not with phone values.
const PRESENCE=preload("res://tests/pack_presence.gd")
const BOOT_LOG=preload("res://scripts/boot/boot_progress_log.gd")
## Stages reported (others are summed in BOOT_LOG's growth rows).
const STAGES: Array[String]=["main_scene_prepare","main_scene_resource","main_scene_load","main_scene_change","world_ready",
	"world_load_data","world_set_map","world_quests","world_npc_spells","item_register","world_patch523_equipment"]
const ROUTE_TIMEOUT_MSEC: int=1200000
const LOBBY_TIMEOUT_MSEC: int=30000
const LOG_CAP_BYTES: int=16777216
var checks: int=0
var failures: Array[String]=[]
var pass_done: bool=false
var pass_ok: bool=false

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("BOOT_LOADING_MEMORY_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func _finished(ok: bool) -> void:
	pass_done=true
	pass_ok=ok

func wait_pass(loader: Node) -> bool:
	pass_done=false
	pass_ok=false
	loader.finished.connect(_finished)
	var started: int=Time.get_ticks_msec()
	while not pass_done:
		if Time.get_ticks_msec()-started>ROUTE_TIMEOUT_MSEC:return false
		await process_frame
	return pass_ok

## What the lobby shows when it is not ready (its own snapshot flags, the
## status text and the buttons it offers), for the failure message.
static func lobby_state(lobby: Node) -> Dictionary:
	if lobby==null:return {"scene":"none"}
	var snapshot: Variant=lobby.get("snapshot")
	var buttons: Array=[]
	for button: Node in lobby.find_children("*","Button",true,false):
		if (button as Button).is_visible_in_tree():buttons.append(str(button.name))
	var status: Variant=lobby.get("status")
	return {"script":str(lobby.get_script().resource_path) if lobby.get_script()!=null else "",
		"snapshot":{"ok":snapshot.get("ok") if snapshot is Dictionary else null,"legacy":snapshot.get("legacy") if snapshot is Dictionary else null,
			"upgrade":snapshot.get("upgrade") if snapshot is Dictionary else null,"characters":(snapshot.get("characters",[]) as Array).size() if snapshot is Dictionary else -1},
		"profile_problem":str(lobby.get("_profile_problem")),"status":str(status.text).left(120) if status is Label else "","buttons":buttons.slice(0,12)}

## key=value fields of one boot_progress.log line.
static func fields_of(line: String) -> Dictionary:
	var out: Dictionary={}
	for item: String in line.split(" ",false):
		var pair: PackedStringArray=item.split("=",false,1)
		if pair.size()==2:out[pair[0]]=pair[1]
	return out

## Stage -> {static_kb: [begin, end, delta], vmrss_kb: [...], objects: [...], ms}
## for this run's first begin/end pair of each reported stage. A long cold
## run continues in a fresh file once the log reaches its cap; the earlier
## part is kept as OVER_NAME, so both are read, this run's lines only.
static func stage_memory() -> Dictionary:
	var rows: Dictionary={}
	var opened: Dictionary={}
	var lines: PackedStringArray=[]
	for name: String in [BOOT_LOG.OVER_NAME,BOOT_LOG.FILE_NAME]:
		var path: String=BOOT_LOG._dir.path_join(name)
		if FileAccess.file_exists(path):lines.append_array(FileAccess.get_file_as_string(path).split("\n",false))
	for line: String in lines:
		var f: Dictionary=fields_of(line)
		if str(f.get("run",""))!=BOOT_LOG._run:continue
		var stage: String=str(f.get("stage",""))
		if stage not in STAGES or rows.has(stage):continue
		if f.get("ev")=="begin" and not opened.has(stage):opened[stage]=f
		elif f.get("ev")=="end" and opened.has(stage):
			var begin: Dictionary=opened[stage]
			var row: Dictionary={"ms":int(f.get("ms","-1"))}
			for key: String in ["static_kb","vmrss_kb","objects"]:
				if begin.has(key) and f.has(key) and str(begin[key]).is_valid_int() and str(f[key]).is_valid_int():
					row[key]=[int(begin[key]),int(f[key]),int(f[key])-int(begin[key])]
			rows[stage]=row
	return rows

func finish(ran: bool, extra: Dictionary) -> void:
	var result: Dictionary={"checks":checks,"failures":failures}
	result.merge(extra)
	result=PRESENCE.skipped(result,ran,"the production roster route to Main with the original definitions")
	print("BOOT_LOADING_MEMORY_RESULT ",JSON.stringify(result))
	await process_frame
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	if not PRESENCE.definitions():
		await finish(false,{})
		return
	# A cold route writes ~0.6 MB of boot log, past two 256 kB files, so the
	# first stages were gone by the end (local cold runs: main_scene_prepare,
	# main_scene_load, world_ready missing). Only this process's log cap is
	# raised; the route itself is unchanged.
	BOOT_LOG._cap=maxi(BOOT_LOG._cap,LOG_CAP_BYTES)
	var started: int=Time.get_ticks_msec()
	var loader: Control=(load("res://scenes/boot/Loading.tscn") as PackedScene).instantiate()
	loader.destination="res://scenes/boot/Characters.tscn"
	loader.title_in_headless=true
	root.add_child(loader)
	current_scene=loader
	if not check(await wait_pass(loader),"the roster loading (with main_scene_prepare) finishes"):
		await finish(true,{})
		return
	while is_instance_valid(loader) and not loader.is_awaiting_title():await process_frame
	if not check(is_instance_valid(loader) and loader.is_awaiting_title(),"the title is shown"):
		await finish(true,{})
		return
	var tap:=InputEventKey.new()
	tap.pressed=true
	tap.keycode=KEY_ENTER
	loader._input(tap)
	while get_first_node_in_group("twilight_loading")!=null:await process_frame
	# The lobby builds its roster in its own _ready; wait for it (bounded) and
	# say what it shows when it never becomes ready (e.g. a leftover
	# single-character save: legacy=true and the MigrateLegacy button).
	var lobby: Node=current_scene
	var lobby_started: int=Time.get_ticks_msec()
	while (lobby==null or not lobby.has_method("_roster_ready") or not lobby._roster_ready()) and Time.get_ticks_msec()-lobby_started<LOBBY_TIMEOUT_MSEC:
		await process_frame
		lobby=current_scene
	if not check(lobby!=null and lobby.has_method("_roster_ready") and lobby._roster_ready(),"the production lobby is ready"):
		await finish(true,{"lobby":lobby_state(lobby)})
		return
	var characters: Array=lobby.snapshot.get("characters",[])
	var id: String=""
	if characters.is_empty():
		var created: Dictionary=lobby.store.create_character("메모리측정기사",1,1,lobby.catalog)
		if not check(created.get("ok",false),"the lobby creates a character"):
			await finish(true,{})
			return
		id=str(created.id)
		lobby._show_roster()
	else:id=str(characters[0].id)
	var select: Button=lobby.find_child("Character_"+id,true,false)
	var enter: Button=lobby.find_child("EnterCharacter",true,false)
	if not check(select!=null and enter!=null,"the lobby's own select and 입장 buttons"):
		await finish(true,{})
		return
	select.pressed.emit()
	enter.pressed.emit()
	while get_first_node_in_group("twilight_loading")==null and Time.get_ticks_msec()-started<ROUTE_TIMEOUT_MSEC:await process_frame
	loader=get_first_node_in_group("twilight_loading")
	if not check(loader!=null and loader.destination=="res://Main.tscn","입장 opens Loading.open(Main)"):
		await finish(true,{})
		return
	check(await wait_pass(loader),"the Main loading finishes")
	var world: Node=current_scene
	var readiness: Dictionary=world.loading_readiness() if world!=null and world.has_method("loading_readiness") else {}
	check(readiness.get("ready",false) and not readiness.get("failed",true),"Main reports ready")
	for i: int in range(30):await process_frame
	var stages: Dictionary=stage_memory()
	for stage: String in ["main_scene_prepare","main_scene_load","world_ready"]:
		check(stages.has(stage) and (stages[stage] as Dictionary).has("static_kb"),"%s has begin/end memory" % stage)
	var summary: Dictionary=BOOT_LOG.summary()
	await finish(true,{"route_ms":Time.get_ticks_msec()-started,"stages":stages,"memory":summary.get("memory",{}),
		"rss_growth":summary.get("rss_growth",[]),"rss_detail":summary.get("rss_detail",[]),"tables_check":summary.get("tables_check",[]),"cache_hits":summary.get("cache_hits",0),"cache_misses":summary.get("cache_misses",0),
		"missed":summary.get("missed",[]),"engine":str(Engine.get_version_info().get("string","")),"editor_binary":OS.has_feature("editor")})

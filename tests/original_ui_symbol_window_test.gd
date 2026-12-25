extends SceneTree
## The original 523 문양 window (source_main_symbol_window.gd) over the
## existing world.growth runtime. Without arguments (no original files): the
## seven gods match the growth emblems, every action goes quote ->
## HUD confirmation -> execute, a refused quote only shows its message, and
## the HUD opens the window first for 문양. Real input: -- --pack=<private
## original main UI pack directory>: Symbol_All mounts with the selected
## god's parts, odds, attempts and option rows.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_symbol_window.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const SOURCE523=preload("res://scripts/growth/symbol_source523.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeGrowth extends RefCounted:
	var config: Dictionary={"emblems":[]}
	var state: Dictionary={"points":1234,"emblems":{}}
	var rerolls: Dictionary={"x":1}
	var source523=SOURCE523.new()
	var executed: Array=[]
	var quoted_absolute: Array=[]
	var development: bool=false
	var refuse: Dictionary={}
	func _init() -> void:
		for id: String in ["eva","paagrio","maphr","sayha","grankain","einhasad","shilen"]:config.emblems.append({"id":id,"name":id})
	func progress(id: String) -> Dictionary:
		return state.emblems.get(id,{"stage":0,"attempts":0,"spent":0}).duplicate(true)
	func probabilities(_id: String) -> Array:
		return [62.5,33.0,4.5]
	func symbol_stage_limit() -> int:
		return 30
	func quote(action: String, id: String="", count: int=1) -> Dictionary:
		if action in ["absolute","absolute_chance"]: quoted_absolute.append(count)
		if refuse.has(action):return {"ok":false,"message":str(refuse[action])}
		return {"ok":true,"message":"%s %s %d" % [action,id,count],"points":100*count,"revision":7}
	func execute(action: String, id: String, count: int, revision: int, day: int=-1) -> Dictionary:
		executed.append([action,id,count,revision,day])
		return {"ok":true,"message":"done"}

class FakeWorld extends Node:
	var growth: RefCounted

class FakeHud extends Node:
	var messages: Array[String]=[]
	var confirmations: Array=[]
	var hold_confirmation: bool=false
	var pending_confirmation: Callable
	func show_message(text: String) -> void:
		messages.append(text)
	func confirm_action(title: String, body: String, action: String, callback: Callable, _maximum: int=0) -> Control:
		confirmations.append([title,body,action])
		if hold_confirmation:pending_confirmation=callback
		else:callback.call(1)
		return null

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _host() -> Dictionary:
	var world:=FakeWorld.new()
	world.growth=FakeGrowth.new()
	var hud:=FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	return {"world":world,"hud":hud}

func _run() -> void:
	var config: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://data/growth/lineage_growth.json"))
	var ids: Array=[]
	for row: Dictionary in config.get("emblems",[]):ids.append(str(row.id))
	check(ids.size()==7 and ids.all(func(id: String) -> bool: return WINDOW.GODS.has(id)),"the seven original gods match the growth emblems: "+str(ids))
	var host: Dictionary=_host()
	var window=WINDOW.new()
	window._hud=weakref(host.hud)
	var growth: FakeGrowth=host.world.growth
	var asked: Dictionary=window._ask("enhance","eva",5)
	check(asked.get("ok",false) and host.hud.confirmations.size()==1 and growth.executed==[["enhance","eva",5,7,-1]],"an action confirms and executes through world.growth: "+str(growth.executed))
	growth.refuse={"reroll":"확률 변경 불가"}
	asked=window._ask("reroll","eva",1)
	check(not asked.get("ok",true) and host.hud.messages.has("확률 변경 불가") and growth.executed.size()==1,"a refused quote only shows its message")
	window.selected="eva"
	window._select("einhasad")
	check(window.selected=="einhasad" and growth.rerolls.is_empty(),"changing the god restores base odds (rerolls cleared)")
	var ranges: Dictionary=WINDOW.ProbabilityPopup.stage_ranges([{"DeltaEnchant":1,"MinProbability":0,"MaxProbability":0},{"DeltaEnchant":2,"MinProbability":5000,"MaxProbability":10000}])
	check(ranges=={2:[5000,10000]},"a stage without a +3 row lists only its +2 range: "+str(ranges))
	_state_specs(window,growth)
	var renewal: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(renewal.contains("_open_original_feature(\"emblems\")"),"문양 opens the original window first")
	var feature_paths: Dictionary=preload("res://scripts/ui/original_ui/source_main_hud.gd").FEATURE_WINDOW_PATHS
	check(load(feature_paths.get("emblems"))==WINDOW,"the main HUD controller owns the window")
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	host.world.queue_free()
	print("ORIGINAL_UI_SYMBOL_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

## What the shown state binds, without a pack.
func _state_specs(window, growth: FakeGrowth) -> void:
	window.selected="maphr"
	for stage: int in [29,30]:
		growth.state.emblems["maphr"]={"stage":stage,"attempts":9,"spent":10}
		var spec: Dictionary=window._spec()
		var done: bool=stage==30
		check(spec["Nd_Clear"].visible==done and spec["Nd_Button/Btn_Reset"].visible==(not done) and not spec["Nd_Button/Btn_Reset/Disabled/Label_Complete"].visible,
			"stage %d shows either 강화 초기화 or one 문양 강화 완료" % stage)
	check(window._spec()["Nd_Button/Btn_Upgrade/Disabled/Label"].text=="문양 강화","the disabled 문양 강화 button keeps its name")
	window.selected="paagrio"
	var rows: Array=window._option_rows(growth,30,[1]).filter(func(row: Dictionary) -> bool:return int(row.get("grade",0))>0)
	var second: Array=rows.filter(func(row: Dictionary) -> bool:return row.grade==2)
	check(rows.size()==9 and second.size()==3,"each original 절대 옵션 has its own row: %d" % rows.size())
	for row: Dictionary in rows:
		var open: bool=row.grade==1
		check(row.spec["Panel_List/Nd_On_MaxOption"].visible==open and row.spec["Panel_List/Nd_Off"].visible==(not open) \
			and row.spec["Panel_List/Nd_Lock"].visible==(not open) and not row.spec["Panel_List/Nd_On"].visible,"a 절대 옵션 row is either opened or locked: "+str(row.grade))
	check(second[0].spec["Panel_List/Btn_Open"].visible and second[0].spec["Panel_List/Btn_Open_Key"].displaystate and not second[1].spec["Panel_List/Btn_Open"].visible \
		and not second[2].spec["Panel_List/Btn_Open_Key"].visible,"only the priced row of a grade has the point and key buttons")
	growth.state.emblems.clear()
	growth.quoted_absolute.clear()
	window.selected="einhasad"

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	var host: Dictionary=_host()
	var growth: FakeGrowth=host.world.growth
	growth.state.emblems["eva"]={"stage":7,"attempts":4,"spent":10}
	var parent:=Node2D.new()
	root.add_child(parent)
	var window=WINDOW.new()
	check(window.configure(pack,host.hud).get("ok",false),"window configures")
	var opened: Dictionary=window.open(parent,"eva")
	var filled: Dictionary=opened.get("filled",{})
	check(opened.get("handled",false),"Symbol_All mounts: "+str(opened))
	check(int(filled.get("stage",-1))==7 and int(filled.get("attempts",-1))==4,"stage and attempts follow the runtime: "+str(filled))
	check(int(filled.get("clips",0))==WINDOW.PARTS+1,"every enchant part and the grade play their original clip: "+str(filled.get("clips")))
	check(int(filled.get("rows",0))>5,"option rows are listed: "+str(filled.get("rows")))
	check(growth.quoted_absolute.is_empty(),"opening below max stage does not quote disabled absolute buttons")
	var options: Array = window._option_rows(growth,30,[1,2])
	check(growth.quoted_absolute==[3,3] and options.size()==int(filled.get("rows")), "only the next unopened grade has live costs without losing any rows")
	growth.quoted_absolute.clear()
	window._option_rows(growth,30,[1,2,3,4,5])
	check(growth.quoted_absolute.is_empty(), "a completed symbol never quotes hidden absolute buttons")

	var mounted: Node2D=window._scene
	var grade: Node2D=window._play(mounted,window._out,WINDOW.GRADE_PART,"Grade_6",false)
	check(grade!=null and grade.playback_status().clip=="Grade_6","the settled grade opens on its authored clip")
	var eighth: String="Symbol_Tap_Eva/Nd_Symbol/Nd_Parts/Enchant_8"
	var part: Node2D=window._play(mounted,window._out,eighth,"Off",false)
	check(part!=null and part.playback_status().clip=="Off","an inactive part starts on its authored Off clip")
	if part!=null:
		var rising: Node2D=window._play(mounted,window._out,eighth,"On",false)
		check(rising==part and rising.playback_status().clip=="On","enhancement enters the authored On clip in place")
		var running: Node2D=window._play(mounted,window._out,eighth,"On_Loop",true)
		check(running==part and running.playback_status().loop,"the upgraded part keeps its original loop on the same node")
		check(window._play(mounted,window._out,eighth,"Off",false)==part,"the same part can return to Off on reset")
	var list_key: String=window._list(mounted,window._out,WINDOW.OPTION_LIST).key
	window._scroll_to(list_key,-100.0)
	var scroll: float=window._scrolls[list_key].value
	var rows: Dictionary=window._option_views.duplicate()
	check(rows.size()<int(filled.rows),"only visible option rows and neighbors are mounted")
	growth.state.emblems["eva"]={"stage":2,"attempts":1,"spent":20}
	growth.state.points=1214
	growth.refuse["enhance"]="fixture exhausted"
	var lowered: Dictionary=window._refresh_progress()
	check(lowered.filled.stage==2 and lowered.filled.attempts==1 and lowered.filled.clips==WINDOW.PARTS,
		"resetting updates parts, grade and attempts")
	check(window._scene==mounted and window._option_views==rows and window._scrolls[list_key].value==scroll,
		"the original page and each scrolled row stay mounted")
	var upgrade: Dictionary=window._locate(mounted,window._out,"Nd_Button/Btn_Upgrade")
	var button: Node=upgrade.player.source_nodes[upgrade.offset].get_meta("source_button")
	check(button.current_state=="disabled","the existing action reflects the new rejected quote")
	growth.state.emblems["eva"]={"stage":3,"attempts":2,"spent":40}
	growth.refuse.clear()
	check(window._refresh_progress().filled.clips==WINDOW.PARTS+1 and window._scene==mounted
		and button.current_state=="normal","crossing into a new grade and restoring the button keep the page")
	check(grade!=null and grade.playback_status().clip=="Grade_3","changing grade plays the new authored clip on the same layer")
	growth.state.emblems["eva"]={"stage":30,"attempts":15,"spent":40}
	window._refresh_progress()
	var reset: Dictionary=window._locate(mounted,window._out,"Nd_Button/Btn_Reset")
	var clear: Dictionary=window._locate(mounted,window._out,"Nd_Clear")
	check(window._scene==mounted and not reset.player.source_nodes[reset.offset].is_visible_in_tree() and clear.player.source_nodes[clear.offset].is_visible_in_tree(),
		"a finished symbol replaces 강화 초기화 with 문양 강화 완료 in place")
	growth.state.emblems["eva"]={"stage":3,"attempts":2,"spent":40}
	window._refresh_progress()
	check(reset.player.source_nodes[reset.offset].is_visible_in_tree() and not clear.player.source_nodes[clear.offset].is_visible_in_tree(),"강화 초기화 returns on an unfinished symbol")
	check(window._help().get("original_help",false) and window._help_box._texts==WINDOW.HELP_TEXTS,"the help shows the current client's lines")
	window._help_box.close()
	window._scroll_to(list_key,float(window._scrolls[list_key].min))
	var last: Dictionary=window._option_views.get(int(filled.rows)-1,{})
	check(not last.is_empty() and window._locate(last.scene,last.out,"Panel_List/Nd_On_MaxOption/Label_Buff").get("ok",false),
		"scrolling to the end mounts the final authored absolute option")
	host.hud.hold_confirmation=true
	window._ask("enhance","eva",1)
	var old_confirm: Callable=host.hud.pending_confirmation
	host.hud.pending_confirmation=Callable()
	window.close()
	check(not window.is_open() and not mounted.is_visible_in_tree()
		and mounted.process_mode==Node.PROCESS_MODE_DISABLED,"the parked page takes no input and advances no animation")
	growth.state.emblems["eva"]={"stage":4,"attempts":3,"spent":50}
	growth.refuse["enhance"]="quote changed while closed"
	var reopened: Dictionary=window.open(parent,"eva")
	check(reopened.get("handled",false) and window._scene==mounted and mounted.is_visible_in_tree(),
		"the same authored page opens again before the lease expires")
	check(reopened.filled.stage==4 and reopened.filled.attempts==3 and window._scrolls[list_key].value==0.0
		and button.current_state=="disabled","reopen uses current progress and quote and resets the list to the first row")
	var executed: int=growth.executed.size()
	if old_confirm.is_valid():old_confirm.call(1)
	check(old_confirm.is_valid() and growth.executed.size()==executed,"a confirmation from the closed presentation cannot run on the reused page")
	host.hud.hold_confirmation=false
	window.close()
	window._expire_parked_scene(window._open_generation)
	check(window._parked_scene==null and is_instance_valid(mounted) and not mounted.is_queued_for_deletion(),
		"expiry retires the page immediately and releases it in batches")
	check(window.open(parent,"eva").get("handled",false) and window._scene!=mounted,"opening after expiry mounts a new revision")
	for _step: int in 40:await process_frame
	check(not is_instance_valid(mounted) and window.is_open(),"the retired page is freed without affecting the newly opened one")
	for id: String in WINDOW.GODS:
		var shown: Dictionary=window._select(id)
		check(id=="eva" or shown.get("handled",false),"god page mounts: "+id+" "+str(shown.get("code",shown.get("error",""))))
	window.close()
	window.discard_parked_scene()
	await process_frame
	parent.queue_free()
	host.world.queue_free()

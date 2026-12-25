extends SceneTree
## 숙련 on the actual Main with the original pack, by touches: each cost shows
## its currency's own picture, a level's values and a colour's bonus fill the
## detail panel, a press changes the open window in place, and a paid change
## plays the row's roulette over the result that was already saved. The back key
## or a touch ends only the roulette. Needs an empty profile.
const QA=preload("res://tests/qa_class_selection.gd")
const NATIVE=preload("res://tests/qa_native_grant.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_mastery_window.gd")
const MARKER="MASTERY_WINDOW_ORIGINAL_RESULT"
const WEAPON=2
var checks: int=0
var failures: Array[String]=[]
var world: Node
var window: RefCounted

func _initialize() -> void:
	if PRESENCE.absent(self,MARKER,"the original 숙련 window on actual Main"):return
	_run.call_deferred()

func check(ok: bool, what: String) -> bool:
	checks+=1
	if not ok:
		failures.append(what)
		printerr("MASTERY_WINDOW_FAIL ",what)
	return ok

func frames(count: int) -> void:
	for i: int in count:await process_frame

func touch(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=at
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame
	await frames(3)

## The screen place of a button of `scene`: its centre, or the left end of a
## level's options (their lock buttons reach over the centre).
func at(scene: Node2D, out: Dictionary, suffix: String) -> Vector2:
	var located: Dictionary=window._locate(scene,out,suffix)
	if not check(located.get("ok",false),"button "+suffix):return Vector2.ZERO
	var area: Control=located.player.source_nodes[located.offset].get_meta("source_button")._input_area
	return area.get_global_transform_with_canvas()*(area.size*(Vector2(0.1,0.5) if suffix=="Panel_1/Btn_Normal" else Vector2(0.5,0.5)))

func press(scene: Node2D, out: Dictionary, suffix: String) -> void:
	await touch(at(scene,out,suffix))

static func texts(node: Node) -> Array:
	return node.find_children("*","Node2D",true,false).filter(func(n: Node) -> bool:return n.has_meta("source_text") and n.is_visible_in_tree()) \
		.map(func(n: Node) -> String:return str(n.get_meta("source_text").original_options.text))

func _run() -> void:
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-100000
	if check(not FileAccess.file_exists(world.save_path()) and QA.enter_game(world),"empty profile"):
		await frames(20)
		world.field_population.set_process(false)
		world._clear_monsters()
		await exercise()
	print(MARKER," ",JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func exercise() -> void:
	var runtime: RefCounted=world.weapon_mastery
	if not check(runtime.enabled,"mastery tables"):return
	check(not NATIVE.grant(world,117544,5000).is_empty() and not NATIVE.grant(world,184652,20).is_empty(),"powder and tickets: "+NATIVE.last_error)
	world.inventory[world.CURRENCY_DROP.DIAMOND]=100000
	runtime.state.weapons[str(WEAPON)]={"points":str(int(runtime.core.levels[WEAPON][2].CumulativePoint)),"options":[],"colors":{},"locks":{}}
	for level: int in [1,2]:check(runtime.execute("acquire",WEAPON,0,level,runtime.quote("acquire",WEAPON,0,level).before).ok,"level %d owned" % level)
	# The sentences the window writes are the original tables' own.
	for entry: Array in [WINDOW.OPTION_TITLE,WINDOW.MATCHING_TITLE,WINDOW.MATCHING_TIP]:
		check(str(SOURCE.row(entry[0],entry[1]).get("Description","")).strip_edges()==entry[2],"original sentence %d" % entry[1])
	for grade: Dictionary in runtime.core.tables.MasteryGradeView:
		check(str(SOURCE.row("DescData_Korean",int(grade.DescID)).get("Description",""))==WINDOW.GRADE_NAMES[int(grade.GradeID)],"original colour name %d" % int(grade.GradeID))
	world.hud.open_weapon_mastery()
	window=world.hud.original_main_ui_controller.feature_window("weapon_mastery")
	if not check(window!=null and window.is_open() and window._extra!=null,"숙련 window with its row members"):return
	await frames(5)
	var scene: Node2D=window._scene
	for row: Dictionary in window._weapons:
		if row.weapon==WEAPON:await press(row.scene,row.out,"Panel/Btn_Normal")
	check(window.selected==WEAPON and window._scene==scene and window.last_result.get("in_place",false),"choosing a weapon keeps the window")
	var rows: Array=window._lists[WINDOW.OPTIONS].rows
	check(rows.size()==2 and window.picked==3,"two owned levels, 옵션 획득's level is picked: %d %d" % [rows.size(),window.picked])
	# The values of level 2.
	await press(rows[1].scene,rows[1].out,"Panel_1/Btn_Normal")
	for slot: int in [1,2]:
		var wanted: Array=[]
		for group: int in runtime.core.options:
			var option: Dictionary=runtime.core.options[group].get(WEAPON,{})
			if int(option.get("level",0))==2 and int(option.Slot)==slot:wanted.append([runtime.bonus_text(runtime.core.bonuses[int(option.BonusID)]),WINDOW.odds_text(int(option.Probability))])
		var shown: Array=window._lists[WINDOW.VALUE_LISTS[slot]].rows.map(func(row: Dictionary) -> Array:return texts(row.scene))
		wanted.sort();shown.sort()
		check(not wanted.is_empty() and shown==wanted,"every value of slot %d with its odds: %s %s" % [slot,shown,wanted])
	check(rows[1].spec["Panel_1/Btn_Pressed"].visible and window._scene==scene,"the pressed level is marked in place")
	# The bonus of each colour.
	await press(rows[0].scene,rows[0].out,"Mastery_List_Bonus/Panel_1/Btn_Normal")
	var bonuses: Array=window._lists[WINDOW.MATCHING_LIST].rows
	check(window.matching and bonuses.size()==4 and texts(bonuses[0].scene)==["그린 매칭",runtime.bonus_text(runtime.core.matching_bonus(WEAPON,2))],"the colours' bonuses: "+str(bonuses.map(func(row: Dictionary) -> Array:return texts(row.scene))))
	await press(scene,window._out,"Nd_SkillFull_Option/Btn_HelpBox")
	check(window.help and window._scene==scene,"help opens in place")
	await press(scene,window._out,"Nd_SkillFull_Option/Btn_Back")
	check(not window.help,"Btn_Back returns")
	# 옵션 획득 is free: the roulette starts without a question.
	await press(scene,window._out,"Btn_OptionGet")
	check(runtime.core.record(runtime.state,WEAPON).colors.has("3") and window._roll!=null and window.probability_scene()!=null,"level 3 is saved and its roulette runs")
	check(window._scene==scene and rows.size()==3 and not rows[2].scene.visible,"the new row waits behind its reels")
	check(world.hud.message_label.text!="Lv.3 숙련 옵션 획득 완료","no message over the roulette")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(5)
	check(window._roll==null and window.is_open() and rows[2].scene.visible,"the back key ends only the roulette")
	# A lock changes the price and its picture.
	check(int(window._cost_icons["Btn_Change02/Normal/"])==1,"no lock: Adena")
	await press(rows[0].scene,rows[0].out,"Nd_Lock_Btn01/Btn_UnLock")
	check(bool(runtime.state.weapons[str(WEAPON)].locks["1"][0]) and window._scene==scene,"the lock is saved, the window stays")
	for pair: Array in [["Btn_Change01/Normal/",1814],["Btn_Change02/Normal/",4],["Btn_Mastery_Get/Normal/Nd_Cost/",1682]]:
		var icon: Dictionary=window._locate(scene,window._out,pair[0]+"Icon")
		var node: Node2D=icon.player.source_nodes[icon.offset]
		var original: Dictionary=WINDOW.SourceImages.resolve_asset(int(SOURCE.row("Currency",pair[1]).AssetID))
		check(int(window._cost_icons[pair[0]])==pair[1] and node.is_visible_in_tree() and node.get_meta("source523_original_asset").provenance.member.path==original.provenance.member.path,"%s shows currency %d" % pair)
	# A paid change, asked first; the locked field does not spin.
	var before: Dictionary=runtime.core.record(runtime.state,WEAPON)
	var tickets: int=runtime.balance(1814)
	await press(scene,window._out,"Btn_Change01")
	var dialog: Node=world.hud.find_child("TwilightConfirmation",true,false)
	if not check(dialog!=null and window._roll==null and runtime.balance(1814)==tickets,"a paid change asks first"):return
	var shown: Array=texts(rows[1].scene)
	dialog._accept()
	check(window._roll!=null and window._roll._rows[1].waiting and texts(rows[1].scene)==shown and window._roll._rows[0].get("spin")!=null,"the first row spins at once; the next keeps what it showed until its turn")
	await frames(3)
	var after: Dictionary=runtime.core.record(runtime.state,WEAPON)
	check(runtime.balance(1814)==tickets-1 and after.colors["1"][0]==before.colors["1"][0],"one ticket is spent, the locked colour stays")
	if not check(window._roll!=null and window._roll._rows.size()==3 and window._roll._rows[0].fields==[1,2,3],"three rows spin, without the locked field"):return
	var saved: String=FileAccess.get_sha256(world.save_path())
	var spin: Node2D=window._roll._rows[1].spin
	check(texts(spin).has(rows[1].spec["Nd_Contents/Label_Stat_Num"].text),"the reel carries the saved result")
	var clips: Array[String]=[]
	for i: int in 4000:
		if window._roll==null:break
		var clip: String=str(window._roll._playing[0].playback_status().clip)
		if clips.is_empty() or clips[-1]!=clip:clips.append(clip)
		await process_frame
	check(clips==["Fx_Roulette_Start","Fx_Roulette_Stop2","Fx_Roulette_End1"] and window._roll==null and window.probability_scene()==null,"the clips play once and end by themselves: "+str(clips))
	check(rows.all(func(row: Dictionary) -> bool:return row.scene.visible) and FileAccess.get_sha256(world.save_path())==saved,"the rows stand; the show saved nothing")
	# A touch ends it, and nothing under that touch opens.
	await press(scene,window._out,"Btn_Change01")
	world.hud.find_child("TwilightConfirmation",true,false)._accept()
	await frames(2)
	var picked: int=window.picked
	check(window._roll!=null,"the second change spins")
	# A change of the state meanwhile is shown when it ends.
	runtime.state.weapons[str(WEAPON)].locks["2"][1]=true
	window.refresh()
	check(window._roll!=null and not rows[1].spec["Nd_Lock_Btn02/Btn_Lock"].visible,"a refresh leaves the roulette alone")
	await touch(at(rows[1].scene,rows[1].out,"Panel_1/Btn_Normal"))
	check(window._roll==null and window.picked==picked and window.is_open(),"a touch shows the result at once and opens nothing")
	check(rows[1].spec["Nd_Lock_Btn02/Btn_Lock"].visible,"the change made meanwhile is shown then")
	runtime.state.weapons[str(WEAPON)].locks["2"][1]=false
	window.refresh()
	# Ended while rows still wait for their reels, by a touch or by closing:
	# every row then shows what was saved.
	for close: bool in [false,true]:
		await preload("res://tests/support/touch_calm.gd").wait(self)
		await press(scene,window._out,"Btn_Change01")
		world.hud.find_child("TwilightConfirmation",true,false)._accept()
		check(window._roll!=null and window._roll._rows.any(func(row: Dictionary) -> bool:return row.get("waiting",false)),"rows still wait")
		var held: Array=window._lists[WINDOW.OPTIONS].rows.duplicate()
		if close:window.close()
		else:await touch(at(rows[1].scene,rows[1].out,"Panel_1/Btn_Normal"))
		if close:
			check(window._roll==null and held.all(func(row: Dictionary) -> bool:return not row.has("waiting")),"closing ends it")
			check(window.open(world.hud.original_main_ui_controller._coordinates).get("handled",false),"the window opens again")
			window._select(WEAPON)
			scene=window._scene
			rows=window._lists[WINDOW.OPTIONS].rows
		var wanted: Array=window._option_rows(runtime)
		check(window._roll==null and rows.size()==wanted.size() and range(rows.size()).all(func(index: int) -> bool:
			return rows[index].scene.visible and rows[index].colors==wanted[index].colors and WINDOW.FIELDS.all(func(field: Array) -> bool:
				var label: Dictionary=WINDOW._locate(rows[index].scene,rows[index].out,"Nd_Contents/"+str(field[0]))
				return str(label.player.source_nodes[label.offset].get_meta("source_text").original_options.text)==str(wanted[index].spec["Nd_Contents/"+str(field[0])].text))),"every row shows the saved result")
		await frames(3)
	# Closing during a roll leaves nothing behind.
	await press(scene,window._out,"Btn_Change01")
	world.hud.find_child("TwilightConfirmation",true,false)._accept()
	await frames(2)
	var cover: Node2D=window.probability_scene()
	check(cover!=null,"the third change spins")
	window.close()
	await frames(3)
	check(not is_instance_valid(cover) and window._roll==null and not window.is_open(),"closing the window ends the roulette")

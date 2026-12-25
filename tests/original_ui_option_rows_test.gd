extends SceneTree
## Every row of the original 523 설정 window (source_main_option_window,
## Option_All) answers a real touch. Without arguments: the row scan contract
## and the stored values (source_option_prefs). With -- --pack=<private
## original UI pack directory>: each tab is opened by touching its original
## tab button; on every page each switch, pair, checkbox item and choice is
## touched through its original button's own touch area and must change its
## stored value (or open its popup, whose choice is then touched); every action
## button must answer; the original sliders are mounted and store their value;
## the 조작 left menu switches its pages by touch; the help popups open and
## close by touch.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_option_window.gd")
const Prefs=preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const WARNINGS=preload("res://scripts/ui/original_ui/source_option_warnings.gd")
const PROBE=preload("res://scripts/boot/frame_hitch_probe.gd")
const WORLD=preload("res://scripts/world.gd")
var checks: int=0
var failures: Array[String]=[]
var touched: int=0

class FakeWorld extends Node:
	var character_display_name: String="시험기사"
	var job_class: String="기사"
	var consumable: Dictionary={}
	var quickslots: Array=[{"kind":"item","id":"a","auto":true},{},{"kind":"skill","id":"b"}]
	var edits: Array=[]
	var lobby: int=0
	var player: Node
	func get_consumable_auto_settings() -> Dictionary:
		return consumable.duplicate(true)
	func set_consumable_auto_settings(value: Dictionary) -> void:
		consumable=value.duplicate(true)
	func return_to_character_lobby() -> bool:
		lobby+=1
		return true
	func edit(action: String, index: int, target: int) -> void:
		edits.append([action,index,target])
	# 출력 · NPC 이름 출력 hands its value to World.set_npc_names_visible
	# (scripts/world.gd, 4dc450ab); without it the row refuses and keeps on.
	var npc_names: Array[bool]=[]
	# 퀵슬롯 귀환 주문서 자동 변경 is World's own per-character setting.
	var regional_return: bool=false
	func get_regional_return_enabled() -> bool:return regional_return
	func set_regional_return_enabled(enabled: bool) -> void:regional_return=enabled
	func set_npc_names_visible(enabled: bool) -> void:
		npc_names.append(enabled)

class FakePlayer extends Node:
	var max_hp: int=400
	var max_mp: int=120

class FakeHud extends Node:
	signal consumable_auto_settings_changed(settings: Dictionary)
	signal quickslot_edit_requested(action: String, source_index: int, target: int)
	var shown: Array[String]=[]
	var joystick: Control
	func show_message(text: String) -> void:
		shown.append(text)

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_OPTION_ROWS_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _host() -> Dictionary:
	var world:=FakeWorld.new()
	var hud:=FakeHud.new()
	world.player=FakePlayer.new()
	world.add_child(world.player)
	world.add_child(hud)
	hud.joystick=Control.new()
	hud.add_child(hud.joystick)
	world.set("hud",null)
	hud.consumable_auto_settings_changed.connect(world.set_consumable_auto_settings)
	hud.quickslot_edit_requested.connect(world.edit)
	root.add_child(world)
	return {"world":world,"hud":hud}

class ReviewHud extends FakeHud:
	var dialog: Control
	func confirm_source_action(_title: String, _message_text: String, _action: String, apply: Callable, original_only: bool) -> Control:
		if not original_only:return null
		var review:=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd").new()
		review._callback=apply
		review._pages.append("fixture")
		add_child(review)
		dialog=review
		return review

func _touch_binding(action: Callable) -> void:
	var button:=preload("res://scripts/ui/original_ui/source_button.gd").new()
	root.add_child(button)
	button.bind_activation(action,Vector2(80,40),true)
	var touch:=InputEventScreenTouch.new()
	touch.index=3
	touch.position=button._input_area.get_global_transform_with_canvas()*Vector2(40,20)
	touch.pressed=true
	check(button.handle_native_touch(touch,touch.position).handled,"press")
	touch.pressed=false
	check(button.handle_native_touch(touch,touch.position).activated,"release")
	button.free()

func _reset_review() -> void:
	var host:=FakeWorld.new()
	var hud:=ReviewHud.new()
	root.add_child(host)
	host.add_child(hud)
	hud.quickslot_edit_requested.connect(host.edit)
	var settings:=WINDOW.new()
	settings._hud=weakref(hud)
	settings._scene=Node2D.new()
	hud.add_child(settings._scene)
	var original: Array=host.quickslots.duplicate(true)
	for key: String in WINDOW.RESET_ACTIONS:
		var request: Callable=Callable(settings,"action").bind(key)
		_touch_binding(request)
		if not is_instance_valid(hud.dialog):
			check(false,"review opened")
			break
		_touch_binding(Callable(hud.dialog,"_cancel"))
		check(host.edits.is_empty(),"cancel "+key)
		_touch_binding(request)
		host.quickslots[1]={"kind":"item","id":"new"}
		_touch_binding(Callable(hud.dialog,"_accept"))
		check(host.edits.is_empty(),"stale slots preserved "+key)
		host.quickslots=original.duplicate(true)
		_touch_binding(request)
		_touch_binding(Callable(hud.dialog,"_accept"))
		var expected: Array={"clear":[["clear",0,-1],["clear",2,-1]],"auto_off":[["auto_off",0,-1]],"pages":[["page",0,0],["page",1,0]]}[WINDOW.RESET_ACTIONS[key]]
		check(host.edits==expected,"accepted "+key)
		host.edits.clear()
	host.free()

## A touch panel authored in a page's ListView (a settings row) hands its
## drag to that list; one outside a list keeps consuming it.
func _row_panels_drag() -> void:
	var panel: Dictionary={"_offset":2,"classname":"Panel","options":{"widgetOptions":{"name":"Panel_Row","touchEnabled":1}},"children":[]}
	var list: Dictionary={"_offset":1,"classname":"ListView","options":{"widgetOptions":{"name":"ListView","touchEnabled":1}},"children":[panel]}
	var settings:=WINDOW.new()
	var scope: Array[int]=[]
	var bindings: Dictionary={}
	settings._walk(list,"page.csb","Page",[],{},scope,bindings,[],{},"")
	var input: Variant=bindings.get(2,{}).get("input")
	check(input is Callable and input.get_bound_arguments()==["Page/ListView"] and not bindings[2].has("role"),"a settings row hands its drag to its list")
	bindings.clear()
	settings._walk(panel,"page.csb","Page",[],{},scope,bindings,[],{},"")
	check(bindings.get(2,{}).get("role")=="consume","a panel outside a list keeps its touch")

func _run() -> void:
	_reset_review()
	_row_panels_drag()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.OPTION_PATH))
	Prefs.reload_saved()
	check(Prefs.active_fps()==60 and Prefs.search_radius_cells()==60 and Prefs.power_save_msec()==0,"defaults keep the TWILIGHT frame cap, search radius and power use")
	check(Prefs.store(Prefs.FPS_KEY,"Low") and Prefs.active_fps()==30,"게임 프레임 조절 낮음 caps the frames at 30")
	check(Prefs.store(Prefs.SEARCH_KEY,"90") and Prefs.search_radius_cells()==90 and Prefs.store(Prefs.SEARCH_KEY,"off") and Prefs.search_radius_cells()==0,"탐색 범위 90 셀 / Off")
	check(Prefs.store(Prefs.POWER_SAVE_KEY,"5m") and Prefs.power_save_msec()==300000,"자동 절전모드 5분")
	check(Prefs.store(Prefs.DAMAGE_KEY,"off") and not Prefs.damage_numbers() and Prefs.miss_numbers(),"대미지 이펙트 출력 Off")
	Prefs.reload_saved()
	check(Prefs.active_fps()==30 and not Prefs.damage_numbers(),"stored rows survive a reload")
	# The game reads the rows: frame cap, combat numbers, effect gain, warnings.
	check(PROBE.frame_cap(1000,false,0,Prefs.active_fps())==30,"the frame probe takes the stored frame cap")
	check(WORLD._is_damage_number("123") and WORLD._is_damage_number("CRIT 300") and WORLD._is_damage_number("-45") and not WORLD._is_damage_number("특수 공격"),"대미지 표시 hides amounts, not skill labels")
	check(Prefs.store("sound/Content_0/EffectSound#slider",50) and absf(Prefs.effect_gain_db()-linear_to_db(0.5))<0.01,"효과음 50 lowers the effect voices by half")
	WARNINGS.reset()
	check(Prefs.store(Prefs.WARN_HP_KEY+"#slider",50) and WARNINGS.hp(80,100,1000).is_empty() and not WARNINGS.hp(40,100,2000).is_empty(),"체력 알림 fires when HP falls below its percent")
	check(WARNINGS.hp(30,100,3000).is_empty(),"체력 알림 does not repeat while HP stays low")
	check(WARNINGS.hp(90,100,20000).is_empty() and not WARNINGS.hp(20,100,40000).is_empty(),"체력 알림 re-arms after HP recovers")
	check(Prefs.store(Prefs.WARN_HP_KEY,"off") and WARNINGS.hp(90,100,60000).is_empty() and not WARNINGS.hp(20,100,80000).is_empty() and not bool(WARNINGS.last_warning.vibrate),"진동 Off keeps the message without vibration")
	check(not WARNINGS.weight(90,100,1000).is_empty() and WARNINGS.weight(10,100,2000).is_empty(),"무게 알림 fires above its percent")
	check(not WARNINGS.potions(3,1000).is_empty(),"체력 회복제 알림 fires at its count")
	WARNINGS.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.OPTION_PATH))
	Prefs.reload_saved()
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	print("ORIGINAL_UI_OPTION_ROWS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"touched":touched,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

## Touches the original button at `suffix` through its own touch area.
func _tap(window: Object, suffix: String) -> bool:
	var target: Dictionary=window._locate(window._scene,window._out,suffix)
	if not target.get("ok",false):return false
	var node: Node=target.player.source_nodes.get(target.offset)
	if not is_instance_valid(node) or not node.is_visible_in_tree() or not node.has_meta("source_button"):return false
	var button: Object=node.get_meta("source_button")
	var area: Control=button.get("_input_area")
	if not is_instance_valid(area) or not area.is_visible_in_tree():return false
	var point: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	for pressed: bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.pressed=pressed
		touch.position=point
		root.push_input(touch,true)
		await process_frame
	await process_frame
	touched+=1
	return true

## Scrolls the list holding `suffix` so its row is inside the list's view.
func _reveal(window: Object, suffix: String) -> void:
	for key: String in window._scrolls:
		var list: String=key.substr(key.rfind("/")+1)
		if not suffix.contains("/"+list+"/"):continue
		var state: Dictionary=window._scrolls[key]
		var target: Dictionary=window._locate(window._scene,window._out,suffix)
		if not target.get("ok",false):return
		var node: Node2D=target.player.source_nodes.get(target.offset)
		var located: Dictionary=window._locate(window._scene,window._out,list)
		var list_node: Node2D=located.player.source_nodes.get(located.offset)
		var clip: Control=list_node.find_child("SourceClipRect",true,false)
		if clip==null or not node.has_meta("source_button"):return
		var area: Control=node.get_meta("source_button").get("_input_area")
		var view: Rect2=clip.get_global_rect()
		var at: Vector2=area.get_global_rect().get_center()
		if view.grow(-8.0).has_point(at):return
		var scale: float=absf((state.content as Node2D).get_global_transform().get_scale().y)
		window._scroll_to(key,float(state.value)+(view.get_center().y-at.y)/maxf(scale,0.001))
		await process_frame
		return

func _visible_button(window: Object, prefix: String, names: Array) -> String:
	for name: String in names:
		var suffix: String=prefix+name
		var target: Dictionary=window._locate(window._scene,window._out,suffix)
		if not target.get("ok",false):continue
		var node: Node=target.player.source_nodes.get(target.offset)
		if is_instance_valid(node) and node.is_visible_in_tree():return suffix
	return ""

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	var host: Dictionary=_host()
	var parent:=Node2D.new()
	root.add_child(parent)
	var window=WINDOW.new()
	check(window.configure(pack,host.hud).get("ok",false),"window configures")
	var opened: Dictionary=window.open(parent,"sound")
	check(opened.get("handled",false),"Option_All opens: "+str(opened).left(300))
	await process_frame
	for name: String in ["game","control","sound","output","notice","info"]:
		var tab_button: String="Nd_TabMenu/"+str(WINDOW.TABS[name][1])
		if window.tab!=name:check(await _tap(window,tab_button) and window.tab==name,"the "+name+" tab opens by touch")
		if window.tab!=name:continue
		if name=="info":
			await _info(window,host)
			continue
		if name=="control":
			for entry: Array in WINDOW.HUNT_PAGES:
				if window.hunt_page!=entry[0]:
					var row: String=_menu_button(window,str(entry[0]))
					if not row.is_empty():await _tap_menu()
					check(not row.is_empty() and window.hunt_page==entry[0],"the 조작 menu opens "+str(entry[1])+" by touch")
				await _rows(window,host,name)
		else:await _rows(window,host,name)
		await _drag_from_row_text(window,name)
	window.close()
	await process_frame
	parent.queue_free()
	host.world.queue_free()
	await process_frame

## A finger that lands on a row's text scrolls the page's lists.
func _drag_from_row_text(window: Object, name: String) -> void:
	for key: String in window._scrolls.keys():
		var state: Dictionary=window._scrolls[key]
		if not state.has("base") or float(state.min)>=-1.0:continue
		window._scroll_to(key,0.0)
		var list: String=key.substr(key.rfind("/")+1)
		var row: Node2D=null
		for entry: String in window._out:
			if entry.contains("/"+list+"/") and entry.ends_with("/Label"):
				var target: Dictionary=window._locate(window._scene,window._out,entry.trim_prefix("/"))
				if target.get("ok",false) and (target.player.source_nodes.get(target.offset) as Node2D).is_visible_in_tree():
					row=target.player.source_nodes[target.offset]
					break
		check(row!=null,"a row text of "+name+"/"+list)
		if row==null:continue
		var at: Vector2=row.get_global_transform_with_canvas().origin
		await _finger(at,true)
		for step: int in 4:
			var move:=InputEventScreenDrag.new()
			move.position=at+Vector2(0.0,-20.0*float(step+1))
			move.relative=Vector2(0.0,-20.0)
			root.push_input(move,true)
			await process_frame
		await _finger(at+Vector2(0.0,-80.0),false)
		check(float(state.value)<-20.0,"a drag from the row text scrolls "+name+"/"+list+": "+str(state.value))

func _finger(at: Vector2, pressed: bool) -> void:
	var touch:=InputEventScreenTouch.new()
	touch.pressed=pressed
	touch.position=at
	root.push_input(touch,true)
	await process_frame

## The Trade_List_Button row of the 조작 menu for `page`.
func _menu_button(window: Object, page: String) -> String:
	var index: int=-1
	for i: int in range(WINDOW.HUNT_PAGES.size()):
		if WINDOW.HUNT_PAGES[i][0]==page:index=i
	var located: Dictionary=window._locate(window._scene,window._out,"Option_Tab_Hunt/ListView_Button")
	if not located.get("ok",false):return ""
	var list: Node2D=located.player.source_nodes.get(located.offset)
	var content: Node2D=list.get_meta("source_list_content")
	if index<0 or index>=content.get_child_count():return ""
	var row: Node=content.get_child(index)
	for button: Node in row.find_children("*","",true,false):
		if button.has_meta("source_button") and button.is_visible_in_tree():
			var area: Control=button.get_meta("source_button").get("_input_area")
			var point: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
			_menu_point=point
			return "#menu"
	return ""

var _menu_point: Vector2

func _rows(window: Object, host: Dictionary, name: String) -> void:
	var page: String=str(WINDOW.TABS[name][2])+"/"
	var list: String=window._hunt_list() if name=="control" else ""
	for found: Dictionary in window.controls(name):
		if not list.is_empty() and not str(found.path).begins_with(list):continue
		if name=="control" and not str(found.path).begins_with("ListView_"):continue
		var at: String=page+str(found.path)+"/"
		var key: String=str(found.key)
		match str(found.kind):
			"toggle","pair","item":
				var before: String=window.row_value(key,found.get("default",""))
				var names: Array=[]
				match str(found.kind):
					"toggle":names=["Btn_Normal","Btn_Disabled"]
					"item":names=[str(found.base)+"_Off",str(found.base)+"_On"]
					"pair":
						for choice: String in found.choices:
							if WINDOW._value_name(choice)!=before:names.append("Btn_"+choice+"_Off")
				var button: String=_visible_button(window,at,names)
				check(not button.is_empty(),"a touchable button of "+key)
				if button.is_empty():continue
				await _reveal(window,button)
				check(await _tap(window,button),"touch reaches "+button)
				var after: String=window.row_value(key,found.get("default",""))
				if WINDOW.UNSUPPORTED.has(window._canonical(key)):
					check(after==before and host.hud.shown[-1].contains("지원하지"),"a row without its effect says so: "+key)
					continue
				if key in [Prefs.QUEST_FIRST_KEY,WINDOW.QUEST_RANK_KEY]:
					check(after=="off" and host.hud.shown[-1].contains("퀘스트"),"퀘스트 몬스터 row answers why it stays Off: "+key)
					continue
				check(after!=before,"touching "+button+" changes "+key+": "+before+" -> "+after)
				if key==WINDOW.NPC_NAMES_KEY:
					var applied: Array=host.world.npc_names
					check(not applied.is_empty() and applied.back()==(after=="on"),"NPC 이름 출력 reaches World.set_npc_names_visible: "+str(applied))
			"choice":
				var before: String=window.row_value(key,found.get("default",""))
				var names: Array=[]
				for choice: String in found.choices:names.append("Btn_"+choice)
				var button: String=_visible_button(window,at,names)
				if key==WINDOW.UI_SCALE_KEY:
					check(await _tap(window,page+"Content_1/UIScale/Btn_Block") and host.hud.shown[-1].contains("UI 크기"),"UI 크기 answers with its block")
					continue
				check(not button.is_empty(),"the selected choice of "+key+" is shown")
				if button.is_empty():continue
				await _reveal(window,button)
				check(await _tap(window,button),"touch reaches "+button)
				if WINDOW.UNSUPPORTED.has(window._canonical(key)):
					check(window._popup=="" and window.row_value(key,found.get("default",""))==before and host.hud.shown[-1].contains("지원하지"),"a choice nothing reads opens no popup and says so: "+key)
				elif WINDOW.POPUPS.has(key):
					check(window._popup==key,"the choice opens its popup: "+key)
					var popup: String=page+str(WINDOW.POPUPS[key])+"/"
					var pick: String=""
					for choice: String in found.choices:
						if WINDOW._value_name(choice)!=before and pick.is_empty():pick=_visible_button(window,popup,["Btn_"+choice+"_Off"])
					check(not pick.is_empty() and await _tap(window,pick),"a popup choice is touchable for "+key)
					check(window._popup=="" and window.row_value(key,found.get("default",""))!=before,"the popup choice changes "+key)
				else:check(window.row_value(key,found.get("default",""))!=before,"touching the choice changes "+key)
			"action":
				var button: String=at+str(found.button)
				var shown: int=host.hud.shown.size()
				var help: bool=WINDOW.HELP_BUTTONS.has(key)
				# A row switched Off is covered by its Img_Disabled (touch
				# panel): switch it On first, as the player would.
				var row: String=key.substr(0,key.rfind("/"))
				if help and window.row_value(row,"on")=="off":
					var on: String=_visible_button(window,page+row.substr(row.find("/")+1)+"/",["Btn_Active_Off"])
					if not on.is_empty():
						await _reveal(window,on)
						await _tap(window,on)
				await _reveal(window,button)
				check(await _tap(window,button),"touch reaches action "+button)
				if help:
					check(window._help==WINDOW.HELP_BUTTONS[key],"the help button opens its popup: "+key)
					check(bool(window.last_result.get("filled",{}).get("help_raised",false)),"the open help popup draws above the list rows: "+key)
					var confirm: String=_visible_button(window,str(window._help)+"/",["Nd_Popup/Btn_Confirm","Nd_Popup_Help_Auto/Btn_Confirm","Nd_Popup_Help_Potion/Btn_Confirm"])
					check(not confirm.is_empty() and await _tap(window,confirm) and window._help=="","the help popup closes by its 확인")
				elif key.ends_with("Btn_Sound"):pass
				else:check(host.hud.shown.size()>shown,"action answers: "+key)
				if WINDOW.RESET_ACTIONS.has(key):
					var edits: int=host.world.edits.size()
					check(await _tap(window,button) and host.world.edits.size()>edits,"a second touch runs the quickslot reset: "+key)
			"slider":
				var slider: Node2D=window.slider(key)
				check(is_instance_valid(slider) and slider.is_visible_in_tree(),"the original slider is drawn: "+key)
				if not is_instance_valid(slider):continue
				slider.tap_fraction(0.25)
				await process_frame
				if WINDOW.UNSUPPORTED.has(window._canonical(key)):
					check(window.slider_percent(key)==0 and host.hud.shown[-1].contains("지원하지"),"a sound the game does not have says so: "+key)
					continue
				check(window.slider_percent(key)==(25 if key!=WINDOW.POTION_KEY else 25),"the slider stores its value: "+key+" "+str(window.slider_percent(key)))

func _info(window: Object, host: Dictionary) -> void:
	var p: String="Option_Tab_Info/RightContents/"
	var shown: int=host.hud.shown.size()
	check(await _tap(window,p+"Btn_Credit") and host.hud.shown.size()>shown,"정보 answers: Btn_Credit")
	# Option_Tab_Info authors Logo over Coupon and Google (결제) over Contact
	# (접속 종료) in the same slots: one row per slot, the functional one.
	for row: String in ["Logo/Image_1","Google/Btn_Google","Google/Text_Title"]:
		check(_visible_button(window,p,[row]).is_empty(),"정보 leaves out the row under another: "+row)
	for row: String in ["Coupon/Btn_Confirm","Coupon/Text_Title","Contact/Btn_Select","Contact/Text_Title"]:
		check(not _visible_button(window,p,[row]).is_empty(),"정보 keeps its row: "+row)

## The menu rows are found by position (no fixed suffix).
func _tap_menu() -> void:
	for pressed: bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.pressed=pressed
		touch.position=_menu_point
		root.push_input(touch,true)
		await process_frame
	await process_frame

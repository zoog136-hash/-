extends SceneTree
## The original 523 설정 window (source_main_option_window, Option_All) over
## the TWILIGHT settings. Without arguments (no original files): the volume
## steps, the HUD routing (original first, 세부 설정 = the TWILIGHT screen) and
## fail-closed configuration. Real input: -- --pack=<private original main UI
## pack directory>: Option_All mounts the 환경 tab (master volume steps and is
## saved), the 정보 tab (name, version, coupon, 캐릭터 선택, 세부 설정) and
## mounts every other tab (original_ui_option_rows_test taps each row); the 조작 tab's 물약 자동 사용 row
## (On / Off and the ratio step through the existing consumable setting) and
## the 출력 tab's 오브젝트 간소화 출력 (saved, then the file is restored).
const WINDOW=preload("res://scripts/ui/original_ui/source_main_option_window.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const SOURCE_HUD=preload("res://scripts/ui/original_ui/source_main_hud.gd")
const TOUCH=preload("res://scripts/ui/original_ui/source_button_router.gd")
var checks: int=0
var failures: Array[String]=[]

class FakePack extends RefCounted:
	var manifest: Dictionary={"scenes":{}}

class CouponFieldPack extends FakePack:
	var manifest_sha256: String = ""

	func _init() -> void:
		manifest.scenes[WINDOW.ROOT] = {}

	func scene(_member: String) -> Dictionary:
		var field := _node(5, "TextField", "TextField", [])
		field.options.merge({"fontResource": {}, "fontSize": 16, "placeHolder": ""})
		var coupon := _node(4, "Coupon", "Node", [field])
		var right := _node(3, "RightContents", "Node", [coupon])
		var info := _node(2, "Option_Tab_Info", "Node", [right])
		return {"nodeTree": _node(1, "Option_All", "Node", [info])}

	func font(_reference: Dictionary) -> FontFile:
		return ThemeDB.fallback_font as FontFile

	static func _node(offset: int, name: String, kind: String, children: Array) -> Dictionary:
		var widget := {"name": name, "actionTag": 0, "rotationSkew": [0, 0], "zOrder": 0,
			"visible": true, "alpha": 255, "position": [0, 0], "scale": [1, 1], "anchorPoint": [0, 0],
			"color": [255, 255, 255, 255], "size": [200, 28], "flipX": false, "flipY": false,
			"ignoreSize": false, "touchEnabled": kind == "TextField"}
		return {"_offset": offset, "classname": kind, "children": children, "options": {"widgetOptions": widget}}

class FakeWorld extends Node:
	var character_display_name: String="시험기사"
	var job_class: String="기사"
	var npc_name_changes: Array[bool]=[]
	func set_npc_names_visible(enabled: bool) -> void:
		npc_name_changes.append(enabled)
	var codes: Array[String]=[]
	var lobby: int=0
	var consumable: Dictionary={}
	func get_consumable_auto_settings() -> Dictionary:
		return consumable.duplicate(true)
	func set_consumable_auto_settings(value: Dictionary) -> void:
		consumable=value.duplicate(true)
	func redeem_promo_code(code: String) -> Dictionary:
		codes.append(code)
		return {"ok":code=="GOOD","reason":"사용할 수 없는 코드","diamond_gain":10,"gold_gain":0}
	func return_to_character_lobby() -> bool:
		lobby+=1
		return true

class FakeHud extends Node:
	signal consumable_auto_settings_changed(settings: Dictionary)
	var shown: Array[String]=[]
	var details: Array=[]
	func show_message(text: String) -> void:
		shown.append(text)
	func open_settings_info(expand_all: bool=false, original: bool=true) -> void:
		details.append([expand_all,original])

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_OPTION_WINDOW_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _host() -> Dictionary:
	var world:=FakeWorld.new()
	var hud:=FakeHud.new()
	world.add_child(hud)
	hud.consumable_auto_settings_changed.connect(world.set_consumable_auto_settings)
	root.add_child(world)
	return {"world":world,"hud":hud}

func _run() -> void:
	check(WINDOW.volume_step(100.0)==10 and WINDOW.volume_step(0.0)==0 and WINDOW.volume_step(44.0)==4,"volume steps of ten")
	check(WINDOW.SETTINGS_PATH==preload("res://scripts/ui/renewal_settings.gd").SETTINGS_PATH,"the TWILIGHT settings file")
	check(WINDOW.next_potion_percent(70)==80 and WINDOW.next_potion_percent(90)==10 and WINDOW.next_potion_percent(75)==80 and WINDOW.next_potion_percent(5)==10,"the potion ratio steps by 10 and wraps after 90")
	check(WINDOW.CONNECTED.has("control") and WINDOW.CONNECTED.has("output") and WINDOW.CONNECTED.has("game") and WINDOW.CONNECTED.has("notice") and WINDOW.CONNECTED.has("sound") and WINDOW.CONNECTED.has("info"),"every tab (기본, 조작, 환경, 출력, 알림, 정보) is connected")
	var host: Dictionary=_host()
	var configured: Dictionary=WINDOW.new().configure(FakePack.new(),host.hud)
	check(not configured.get("ok",true) and configured.get("code")=="source_window_member_missing","fails closed without Option_All")
	var hud_text: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains("if original and not expand_all and _open_original_feature(\"options\"):return"),"설정 opens the original window first")
	check(hud_text.contains("if _open_original_feature(\"options\",[\"info\"]):return"),"쿠폰 코드 opens the original 정보 tab (its coupon field) first")
	var feature_paths: Dictionary=preload("res://scripts/ui/original_ui/source_main_hud.gd").FEATURE_WINDOW_PATHS
	check(load(feature_paths.get("options"))==WINDOW,"the window is a feature window")
	var window=WINDOW.new()
	window._hud=weakref(host.hud)
	check(window._details_requested().get("routed","")=="settings_details" and host.hud.details==[[false,false]],"세부 설정 opens the TWILIGHT settings")
	check(not window._coupon_requested().get("ok",true) and host.hud.shown[-1]=="쿠폰 번호를 입력해 주세요","an empty coupon is refused")
	check(window._lobby_requested().get("ok",false) and host.world.lobby==1,"캐릭터 선택 returns to the lobby")
	var potion: Dictionary=window.potion_settings()
	check(bool(potion.hp_enabled) and int(potion.hp_percent)==70,"the potion row reads the existing consumable defaults")
	window._potion_enabled(false)
	check(host.world.consumable.get("hp_enabled")==false and int(host.world.consumable.get("hp_percent",0))==70,"Off switches the existing HP auto-use off through the HUD signal")
	window._potion_percent_pressed()
	check(int(host.world.consumable.get("hp_percent",0))==80,"the ratio step is stored through the same signal")
	host.world.queue_free()
	await _coupon_field_mount()
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	print("ORIGINAL_UI_OPTION_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

## Keep the live-mount regression active in Core without the private UI pack.
func _coupon_field_mount() -> void:
	var host := _host()
	var parent := Node2D.new()
	root.add_child(parent)
	var window = WINDOW.new()
	window.configure(CouponFieldPack.new(), host.hud)
	var opened: Dictionary = window.open(parent, "info")
	var editor: LineEdit = window._coupon_editor
	check(opened.get("ok", false) and is_instance_valid(editor) and editor.is_visible_in_tree(),
		"the info window attaches a visible coupon editor after its scene enters the tree: " + str(opened))
	parent.queue_free()
	host.world.queue_free()
	await process_frame
	check(not is_instance_valid(editor), "destroying the settings host frees the mounted editor")

## True when the open window bound an original node whose key ends with `suffix`.
static func _has_key(window: Object, suffix: String) -> bool:
	var keys: Variant=window.get("_out")
	if not keys is Dictionary:return false
	for key: String in keys:
		if key.ends_with("/"+suffix):return true
	return false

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
	var opened: Dictionary=window.open(parent)
	check(opened.get("handled",false) and str(opened.filled.tab)=="sound","Option_All mounts the 환경 tab: "+str(opened).left(300))
	check(bool(opened.get("filled",{}).get("volume_area",false)),"the 배경음 row has a touch area (its Bg is not an original touch node)")
	var before: int=WINDOW.volume_step(WINDOW.volume())
	var stepped: Dictionary=window._volume_pressed()
	check(stepped.get("handled",false) and WINDOW.volume_step(WINDOW.volume())==(before+1)%11,"the volume row steps and saves: "+str(stepped.get("volume")))
	var notice: Dictionary=window._tab_requested("notice")
	check(notice.get("handled",false) and window.tab=="notice" and _has_key(window,"Nd_Hp/Btn_Sound"),"the 알림 tab mounts its warning rows: "+str(notice).left(200))
	var settings_before: String=FileAccess.get_file_as_string(WINDOW.SETTINGS_PATH) if FileAccess.file_exists(WINDOW.SETTINGS_PATH) else ""
	var control: Dictionary=window._tab_requested("control")
	check(control.get("handled",false) and window.tab=="control","the 조작 tab mounts: "+str(control).left(300))
	check(_has_key(window,"ListView_AutoControl/Panel_1/Btn_Active_On") and _has_key(window,"ListView_AutoControl/Panel_PotionPvp") and not _has_key(window,"ListView_Search/Panel_1"),"조작 shows the 자동 사냥 제어 page (물약 자동 사용 and the rows after it), not the other pages")
	window._potion_enabled(true)
	var stepped_potion: Dictionary=window._potion_percent_pressed()
	check(stepped_potion.get("handled",false) and bool(host.world.consumable.get("hp_enabled",false)) and int(stepped_potion.potion.hp_percent)==80,"On + the selected On step the existing HP auto-use: "+str(stepped_potion.get("potion")))
	var output: Dictionary=window._tab_requested("output")
	check(output.get("handled",false) and window.tab=="output" and _has_key(window,"Panel_SimpleNPC/Btn_CheckBox/Btn_Normal") and _has_key(window,"ListView_2/Panel_Damage"),"the 출력 tab mounts 오브젝트 간소화 and its other rows: "+str(output).left(200))
	var npc_path := "Panel_Npc/Btn_CheckBox/"
	check(_has_key(window,npc_path+"Btn_Normal") and WINDOW.npc_names(),"the authored NPC name checkbox starts on")
	check(_tap_source(window,npc_path+"Btn_Normal") and not WINDOW.npc_names() and host.world.npc_name_changes==[false],
		"touching the authored checked button hides names and saves the setting")
	check(_tap_source(window,npc_path+"Btn_Disabled") and WINDOW.npc_names() and host.world.npc_name_changes==[false,true],
		"the original unchecked button restores names and saves the setting")
	var simple: Dictionary=window._simple_objects_pressed(true)
	check(simple.get("handled",false) and WINDOW.simple_objects(),"오브젝트 간소화 On saves 간소화 + 동시 이펙트 수 줄이기")
	window._simple_objects_pressed(false)
	check(not WINDOW.simple_objects(),"오브젝트 간소화 Off restores 전체")
	if settings_before.is_empty():DirAccess.remove_absolute(ProjectSettings.globalize_path(WINDOW.SETTINGS_PATH))
	else:
		var restore:=FileAccess.open(WINDOW.SETTINGS_PATH,FileAccess.WRITE)
		restore.store_string(settings_before)
		restore.close()
	var info: Dictionary=window._tab_requested("info")
	check(info.get("handled",false) and window.tab=="info","the 정보 tab mounts: "+str(info).left(300))
	window._editor().text="BAD"
	var coupon: Dictionary=window._coupon_requested()
	check(host.world.codes==["BAD"] and coupon.get("handled",false) and host.hud.shown[-1]=="사용할 수 없는 코드","확 인 redeems the coupon field")
	window.close()
	await process_frame
	parent.queue_free()
	host.world.queue_free()

func _tap_source(window: RefCounted, suffix: String) -> bool:
	var location: Dictionary = window._locate(window._scene,window._out,suffix)
	if not location.get("ok",false): return false
	var node: Node2D = location.player.source_nodes.get(location.offset)
	if not is_instance_valid(node) or not node.has_meta("source_button"): return false
	var area: Control = node.get_meta("source_button").get("_input_area")
	var point: Vector2 = area.get_global_transform_with_canvas()*(area.size*0.5)
	var buttons: Array = []
	SOURCE_HUD._collect_native_buttons(window._scene,buttons)
	var router = TOUCH.new()
	var result: Dictionary={}
	for pressed: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.pressed=pressed
		event.position=point
		result=router.route(event,point,buttons)
	return result.get("activated",false)

extends SceneTree
## The original 523 polymorph window (source_main_change_window.gd).
## Without arguments (no original files): every TWILIGHT card grade has an
## original Change_Card_A prefab, each card picture node is declared as an
## external original slot, a pack without the members fails closed, owned
## cards are listed highest grade first, option lines split into the row's
## two labels, and the HUD opens the window first for 변신/마법인형 while
## the apply path stays catalog_equip_requested.
## Real input: -- --pack=<private original main UI pack directory>: the window
## mounts from the original CSBs with the catalog's owned cards.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_change_window.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const CARDS=preload("res://scripts/card_draw_fusion.gd")
const SOURCE_CARDS=preload("res://scripts/lineagem_base508.gd")
const SOURCE_HUD=preload("res://scripts/ui/original_ui/source_main_hud.gd")
const ROUTER=preload("res://scripts/ui/original_ui/source_button_router.gd")
var checks: int=0
var failures: Array[String]=[]

class VirtualWindow extends "res://scripts/ui/original_ui/source_main_change_window.gd":
	var mounted_ids: Array[String]=[]
	func _card(record: Dictionary) -> Dictionary:
		var scene:=Node2D.new()
		var id: String=Cards.card_id(record)
		mounted_ids.append(id)
		scene.set_meta("source_change_card",{"picture":true,"id":id})
		return {"ok":true,"scene":scene,"picture":true}

class FakePack extends RefCounted:
	var manifest: Dictionary={"scenes":{}}

class FakeWorld extends Node:
	var catalog_db: Dictionary={}

class FakeHud extends Node:
	signal catalog_equip_requested(category: String, record: Dictionary)
	signal option_awakening_open_requested(category: String, target_id: String)
	var catalog_data: Dictionary={}
	var card_collection_state: Dictionary={}
	var character_state: Dictionary={}
	var collections: Array = []
	func open_normal_card_collections(category: String, identity: String = "") -> void:
		collections.append([category,identity])

class NativeController extends Node:
	var handles: bool=true
	var categories: Array[String]=[]
	func try_open_change_window(category: String) -> Dictionary:
		categories.append(category)
		return {"ok":handles,"handled":handles}

# Exercise the production routing without loading a private original pack or
# constructing a second browser. Existing UI suites cover that browser itself.
class RoutingHud extends "res://scripts/ui/renewal_hud.gd":
	var browser_categories: Array[String]=[]
	var reorders: int=0
	var selections: int=0
	var controls_refreshes: int=0
	var marker_refreshes: int=0
	func _ready() -> void:pass
	func _process(_delta: float) -> void:pass
	func _reset_catalog_drag() -> void:pass
	func _sync_screen_focus() -> void:pass
	func _open_window(section: String, _title: String, _description: String) -> void:
		active_section=section
		catalog_panel.hide()
		workspace.show()
	func _open_catalog_browser(category: String) -> void:
		catalog_browser_active=true
		browser_categories.append(category)
		catalog_panel.show()
	func _refresh_catalog_owned_order() -> void:reorders+=1
	func _refresh_card_controls() -> void:
		controls_refreshes+=1
		super._refresh_card_controls()
	func _refresh_option_awakening_markers() -> void:
		marker_refreshes+=1
		super._refresh_option_awakening_markers()
	func _on_catalog_item_selected(_index: int) -> void:selections+=1

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_grades_and_slots()
	_fails_closed()
	_owned_order()
	_filters()
	_option_split()
	_catalog_routing()
	_hidden_browser_state()
	_hud_hooks()
	await _virtual_rows()
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	print("ORIGINAL_UI_CHANGE_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

func _virtual_rows() -> void:
	var window:=VirtualWindow.new()
	window._scene=Node2D.new()
	window._content=Node2D.new()
	window._scene.add_child(window._content)
	root.add_child(window._scene)
	window._card_geometry={"row_height":150.0,"slots":[Vector2(5,25),Vector2(110,25),Vector2(215,25)],"row_x":20.0}
	for index: int in range(150):window._cards.append({"name":"Card %d"%index,"sourceId":"test:%d"%index})
	window._scroll_min=-6879.0
	window._selected=CARDS.card_id(window._cards[0])
	check(window._refresh_visible_cards()==12 and window.mounted_ids.size()==12,"150-card catalog builds just the first 4 rows")
	var first: Node2D=window._card_scenes[0]
	var kept: Node2D=window._card_scenes[6]
	var wheel:=InputEventMouseButton.new()
	wheel.pressed=true;wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
	window._list_input(wheel)
	window._list_input(wheel)
	check(window.mounted_ids.size()==12,"scroll batches its mounts until outside the input callback")
	await process_frame
	check(window._card_scenes.get(6)==kept and window._card_scenes.get(0)==first,"overlapping rows reuse existing nodes")
	check(window._card_scenes.has(17) and not window._card_scenes.has(22),"scroll mounts newly revealed rows only")
	window._scroll=window._scroll_min
	window._refresh_visible_cards()
	check(window._card_scenes.has(149) and not window._card_scenes.has(0),"last card remains reachable without retaining top rows")
	check(window._selected==CARDS.card_id(window._cards[0]),"scroll does not change selection")
	var touch:=InputEventScreenTouch.new()
	touch.pressed=true
	window._list_input(touch)
	var captured: Node2D=window._card_scenes[149]
	var drag:=InputEventScreenDrag.new()
	drag.relative=Vector2(0,10000)
	window._list_input(drag)
	await process_frame
	check(window._card_scenes.get(149)==captured and window._card_scenes.has(0),"retain the down row while a forwarded drag crosses the list")
	touch.pressed=false
	window._list_input(touch)
	await process_frame
	check(not window._card_scenes.has(149),"release evicts the pinned offscreen row")
	window._scroll=0.0
	window._refresh_visible_cards()
	check(window._card_scenes.has(0) and window._card_scenes.size()==12 and window._card_scenes[0]!=first,"top rows re-enter within the same bounded mount")
	window._list_input(wheel)
	window.close()
	await process_frame
	check(not window.is_open() and window._card_scenes.is_empty(),"a pending scroll cannot reopen a closed catalog")
	check(WINDOW.visible_card_range(2,0.0,150.0)==Vector2i(0,2),"a short catalog mounts both cards")

func _grades_and_slots() -> void:
	for grade: String in CARDS.GRADES:
		check(WINDOW.GRADE_MEMBERS.has(grade),"grade has an original card prefab: "+grade)
	var external: Dictionary=SOURCE_PACK.CODE_EXTERNAL_TEXTURE_NODES
	for member: String in WINDOW.CARD_NODES:
		check(int(WINDOW.CARD_NODES[member].sample) in external.get(member,[]),"card picture node declared external: "+member)
		check(member in WINDOW.GRADE_MEMBERS.values(),"prefab is used by a grade: "+member)
	check(WINDOW.SAMPLE in external.get(WINDOW.DETAIL,[]),"detail illustration node declared external")
	# Transcend frames (Transcend.csb) are 508-only; only the detail view's own
	# 성급 강화 button (Btn_Transcend) mounts, for a star-enchant card.
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_change_window.gd")
	check(not source.contains("Transcend.csb") and WINDOW.TRANSCEND==14884 and not WINDOW.TRANSCEND_PARTS.has(14944),"no transcend frame is mounted; the 성급 강화 button leaves its particle out")

func _fails_closed() -> void:
	var window=WINDOW.new()
	var hud:=FakeHud.new()
	var result: Dictionary=window.configure(FakePack.new(),hud)
	check(not result.get("ok",true) and result.get("code")=="source_change_window_member_missing","missing members fail closed: "+str(result))
	check(not window.is_open(),"nothing is open")
	hud.free()

func _owned_order() -> void:
	var window=WINDOW.new()
	var hud:=FakeHud.new()
	var low: Dictionary={"name":"A","grade":"고급","sourceId":"m508:1:1"}
	var high: Dictionary={"name":"B","grade":"영웅","sourceId":"m508:1:2"}
	var missing: Dictionary={"name":"C","grade":"전설","sourceId":"m508:1:3"}
	hud.catalog_data={"변신":[low,high,missing]}
	hud.card_collection_state={"owned":{"변신":{CARDS.card_id(low):true,CARDS.card_id(high):true}}}
	window._hud=weakref(hud)
	window._category="변신"
	var cards: Array[Dictionary]=window._owned_cards()
	check(cards.size()==2,"only owned cards are listed: "+str(cards.size()))
	check(cards.size()==2 and cards[0].name=="B" and cards[1].name=="A","highest grade first")
	hud.character_state={"equipped":{"변신":high}}
	check(window._equipped_id()==CARDS.card_id(high),"equipped card identity follows the catalog")
	# Applying emits the existing catalog equip signal with the card record.
	var emitted: Array=[]
	hud.catalog_equip_requested.connect(func(category: String, record: Dictionary) -> void: emitted.append([category,record]))
	window._cards=cards
	window._selected=CARDS.card_id(low)
	var applied: Dictionary=window._apply_selected()
	check(applied.get("existing_equip_requested",false) and emitted.size()==1 and emitted[0][0]=="변신" and emitted[0][1].name=="A","apply uses catalog_equip_requested: "+str(applied))
	window._selected=CARDS.card_id(high)
	check(window._apply_selected().get("already_applied",false) and emitted.size()==1,"the applied card is not re-applied")
	hud.free()

static func _card_record(name: String, grade: String, id: int, attack: int) -> Dictionary:
	return {"name":name,"grade":grade,"sourceId":"m523:1:%d" % id,"source_original_card":{"ID":id,"AttackTypeID":attack}}

func _filters() -> void:
	var window=WINDOW.new()
	var hud:=FakeHud.new()
	var a: Dictionary=_card_record("데스나이트","전설",1,51)
	var b: Dictionary=_card_record("다크엘프","영웅",2,31)
	var c: Dictionary=_card_record("데몬","영웅",3,21)
	var d: Dictionary=_card_record("미보유","영웅",4,51)
	hud.catalog_data={"변신":[a,b,c,d]}
	hud.card_collection_state={"owned":{"변신":{CARDS.card_id(a):true,CARDS.card_id(b):true,CARDS.card_id(c):true}}}
	window._hud=weakref(hud)
	window._category="변신"
	var owned: Array[Dictionary]=window._owned_cards()
	check(window._filtered(owned).size()==3 and not window._filtering(),"no filter lists every owned card")
	window._grade="영웅"
	check(window._filtered(owned).map(func(r: Dictionary) -> String: return r.name)==["다크엘프","데몬"],"grade filter keeps that grade")
	window._grade="전체"
	window._type=51
	check(window._filtered(owned).size()==1 and window._filtered(owned)[0].name=="데스나이트","type filter uses BuffCard.AttackTypeID")
	var counts: Dictionary=window._grade_counts(owned)
	check(counts["전체"]==[1,2] and counts["영웅"]==[0,1] and counts["전설"]==[1,1],"grade counts follow the type filter (owned / catalog): "+str(counts))
	window._type=0
	window._query="데"
	check(window._filtered(owned).size()==2 and window._filtering(),"search keeps names containing the query")
	check(WINDOW.attack_type({"name":"x"})==0,"a record without the original row has no type")
	# 각 성 asks the existing option awakening of the selected card.
	var asked: Array=[]
	hud.option_awakening_open_requested.connect(func(category: String, id: String) -> void: asked.append([category,id]))
	window._cards=owned
	window._selected=CARDS.card_id(b)
	var awakened: Dictionary=window._awaken_requested()
	check(awakened.get("existing_option_awakening_requested",false) and asked==[["변신",CARDS.card_id(b)]],"awaken emits option_awakening_open_requested: "+str(asked))
	for category: String in WINDOW.TYPE_SETS:
		var ids: Array=[]
		for button: Array in WINDOW.TYPE_SETS[category].buttons:ids.append(int(button[3]))
		check(ids.has(0) and ids.has(51) and ids.has(21) and ids.has(31) and ids.has(1),"type popup covers the deck's attack types: "+category)
	hud.free()

func _option_split() -> void:
	check(_split("SP +1")==["SP","+1"],"value suffix goes to the value label")
	check(_split("최대 공격 거리 제한 +1")==["최대 공격 거리 제한","+1"],"multi-word option")
	check(_split("대미지 리덕션")==["대미지 리덕션",""],"no value keeps one label")

static func _split(line: String) -> Array:
	var cut: int=line.rfind(" ")
	if cut>0 and line.substr(cut+1).left(1) in ["+","-"]:return [line.left(cut),line.substr(cut+1)]
	return [line,""]

func _routing_hud() -> RoutingHud:
	# Retain the actual HUD scene's @onready targets while replacing only its
	# browser construction/transition work with counters.
	var instance: Node=preload("res://scenes/ui/HUD.tscn").instantiate()
	instance.set_script(RoutingHud)
	var hud: RoutingHud=instance as RoutingHud
	var ui_root: Control=hud.get_node("Root")
	hud.workspace=PanelContainer.new()
	ui_root.add_child(hud.workspace)
	hud.catalog_panel=PanelContainer.new()
	ui_root.add_child(hud.catalog_panel)
	hud.catalog_list=ItemList.new()
	hud.catalog_panel.add_child(hud.catalog_list)
	hud.catalog_search=LineEdit.new()
	hud.catalog_panel.add_child(hud.catalog_search)
	root.add_child(hud)
	return hud

func _catalog_routing() -> void:
	var hud:=_routing_hud()
	var native:=NativeController.new()
	hud.add_child(native)
	hud.original_main_ui_controller=native
	for category: String in ["변신","마법인형"]:
		hud.open_catalog(category)
		check(hud.browser_categories.is_empty(),"handled "+category+" creates no hidden browser")
		check(hud.active_section==category and hud.catalog_category==category and not hud.workspace.visible,"native category stays active while workspace is hidden")
	check(native.categories==["변신","마법인형"],"each native window is attempted once")
	native.handles=false
	hud.open_catalog("변신")
	check(hud.browser_categories==["변신"] and hud.workspace.visible,"unsupported original state opens the current browser once")
	hud.original_main_ui_controller=null
	hud.open_catalog("마법인형")
	check(hud.browser_categories==["변신","마법인형"],"an unselected original pack retains the current browser")
	hud.original_main_ui_controller=native
	var native_attempts: int=native.categories.size()
	hud.open_catalog("아이템")
	check(native.categories.size()==native_attempts and hud.browser_categories==["변신","마법인형","아이템"],"the item browser does not attempt a card window")
	native.handles=true
	hud.open_catalog("성물")
	check(native.categories.size()==native_attempts+1 and native.categories[-1]=="성물" and hud.browser_categories==["변신","마법인형","아이템"],"성물 opens the original Change_WinTotal (성 물) first")
	hud.free()

func _hidden_browser_state() -> void:
	var hud:=_routing_hud()
	hud.active_section="성물"
	hud.catalog_category="성물"
	hud.catalog_panel.hide()
	hud.workspace.hide()
	var record: Dictionary={"name":"old relic","grade":"일반","sourceId":"m508:98:1"}
	hud.catalog_results=[record]
	hud.catalog_list.add_item("A")
	hud.catalog_list.select(0)
	hud.catalog_list.set_item_metadata(0,"old relic metadata")
	var old_icon:=PlaceholderTexture2D.new()
	hud.catalog_list.set_item_icon(0,old_icon)
	var native:=NativeController.new()
	hud.add_child(native)
	hud.original_main_ui_controller=native
	hud.open_catalog("변신")
	hud.set_card_collection_state({"owned":{"변신":{CARDS.card_id(record):true}}})
	check(hud.reorders==0 and hud.selections==0,"a hidden browser does not rebuild stale card rows")
	check(hud.controls_refreshes==0 and hud.marker_refreshes==0,"native ownership updates skip both hidden browser refreshes")
	check(hud.catalog_list.get_item_metadata(0)=="old relic metadata" and hud.catalog_list.get_item_icon(0)==old_icon,"native category ownership cannot decorate old relic rows")
	hud._refresh_option_awakening_markers()
	check(hud.catalog_list.get_item_metadata(0)=="old relic metadata" and hud.catalog_list.get_item_icon(0)==old_icon,"the marker's own hidden guard also protects other update callers")
	hud.marker_refreshes=0
	hud.original_main_ui_controller=null
	var saved: Dictionary={"query":"saved query","grade":"희귀","page":2,"id":"saved card","scroll":73.0}
	hud.catalog_view_state["변신"]=saved.duplicate(true)
	hud._close_workspace()
	check(hud.catalog_view_state["변신"]==saved,"closing a native window preserves the saved browser selection and scroll")
	hud.active_section="변신"
	hud.catalog_browser_active=true
	hud.catalog_panel.show()
	hud.set_card_collection_state({"owned":{"변신":{}}})
	check(hud.reorders==1 and hud.selections==1,"the visible browser still refreshes ownership and selection")
	check(hud.controls_refreshes==1 and hud.marker_refreshes==1 and hud.catalog_list.get_item_metadata(0)==CARDS.card_id(record),"the visible browser still executes its real controls and marker updates")
	hud.catalog_search.text="current query"
	hud.catalog_grade_filter="일반"
	hud.selected_catalog_record=record
	hud._hide_aux_panels()
	check(hud.catalog_view_state["변신"].query=="current query" and hud.catalog_view_state["변신"].id==record.sourceId,"closing the current browser still records its own view")
	hud.free()

func _hud_hooks() -> void:
	var renewal: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(renewal.contains("_open_original_change_window(category)") and renewal.contains("try_open_change_window"),"open_catalog opens the original window first")
	check(renewal.contains("close_change_window()"),"closing the workspace closes the window")
	var main_hud: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_hud.gd")
	check(main_hud.contains("func try_open_change_window") and main_hud.contains("_configure_workspace_window(CHANGE_WINDOW_SCRIPT)"),"main HUD controller owns the window")
	var window: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_change_window.gd")
	check(window.contains("\"catalog_equip_requested\""),"window applies through the existing equip signal")

func _tap_button(window: RefCounted, offset: int, player: Node2D=null) -> Dictionary:
	if player==null:player=window._detail
	var node: Node2D=player.source_nodes.get(offset)
	if not is_instance_valid(node) or not node.has_meta("source_button"):return {}
	var area: Control=node.get_meta("source_button").get("_input_area")
	var point: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	var buttons: Array=[]
	SOURCE_HUD._collect_native_buttons(window._scene,buttons)
	var router=ROUTER.new()
	var result: Dictionary={}
	for pressed: bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.pressed=pressed
		touch.position=point
		result=router.route(touch,point,buttons)
	return result.get("result",{}) if result.get("activated",false) else {}

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	var notice: Dictionary=preload("res://scripts/ui/original_ui/source_main_collection_notice.gd").mount(pack,root,"컬렉션 등록 완료","AC -3")
	check(notice.get("ok",false) and notice.get("clip")=="Fx_Confirm_On","the source pack mounts its original centered collection notice: "+str(notice).left(240))
	if notice.get("ok",false):
		check(notice.scene.position==Vector2(600,-337.5),"the original system-message parent is centered")
		notice.scene.queue_free()
	var host:=FakeWorld.new()
	var hud:=FakeHud.new()
	host.add_child(hud)
	root.add_child(host)
	var configured: Dictionary=WINDOW.new().configure(pack,hud)
	check(configured.get("ok",false),"window configures from the original pack: "+str(configured))
	var window=WINDOW.new()
	window.configure(pack,hud)
	var parent:=Node2D.new()
	root.add_child(parent)
	var opened: Dictionary=window.open(parent,"변신")
	check(opened.get("handled",false) and opened.get("cards")==0,"window mounts with no owned cards: "+str(opened))
	check(opened.get("grade_rows")==WINDOW.SIDEBAR.size(),"the grade list has its original rows: "+str(opened.get("grade_rows")))
	window.close()
	var a: Dictionary=_card_record("데스나이트","전설",1,51)
	var b: Dictionary=_card_record("다크엘프","영웅",2,31)
	hud.catalog_data={"변신":[a,b],"마법인형":[_card_record("서큐버스","영웅",9,21)]}
	hud.card_collection_state={"owned":{"변신":{CARDS.card_id(a):true,CARDS.card_id(b):true},"마법인형":{CARDS.card_id(hud.catalog_data["마법인형"][0]):true}}}
	opened=window.open(parent,"변신")
	check(opened.get("handled",false) and opened.get("cards")==2 and opened.get("owned")==2,"owned cards are listed: "+str(opened))
	check(window._type_label(0)=="모든 유형" and window._type_label(51)=="근거리" and window._type_label(1)=="만능","type labels are the popup's own texts")
	check(not window._detail.project_player([WINDOW.TYPE_PROJECT]).ok
		and not window._detail.project_player([WINDOW.KEYPAD_PROJECT]).ok,"opening the original list leaves both popups unbuilt")
	var popup: Dictionary=_tap_button(window,WINDOW.SORT)
	check(popup.get("type_popup",false) and window._detail.source_nodes.get(WINDOW.TYPE_PROJECT).visible,"모든 유형 shows the type popup")
	var type_player: Dictionary=window._detail.project_player([WINDOW.TYPE_PROJECT])
	window._close_popups()
	check(_tap_button(window,WINDOW.SORT).get("type_popup",false)
		and window._detail.project_player([WINDOW.TYPE_PROJECT])==type_player,"reopening the type popup reuses the original player")
	var typed: Dictionary={}
	for button: Array in WINDOW.TYPE_SETS["변신"].buttons:
		if int(button[3])==31:typed=_tap_button(window,int(button[0]),type_player.get("player"))
	check(typed.get("cards")==1 and typed.get("type")==31 and not window._detail.source_nodes.get(WINDOW.TYPE_PROJECT).visible,"a type button filters and closes the popup: "+str(typed))
	var graded: Dictionary=window._select_grade("전설")
	check(graded.get("cards")==0 and graded.get("grade")=="전설","the grade list filters: "+str(graded))
	var reset: Dictionary=window._reset_filters()
	check(reset.get("cards")==2 and reset.get("grade")=="전체" and reset.get("type")==0,"초기화 clears the filters: "+str(reset))
	var keypad: Dictionary=_tap_button(window,WINDOW.SEARCH)
	check(keypad.get("keypad",false) and window._detail.source_nodes.get(WINDOW.KEYPAD_PROJECT).visible,"the search bar opens the original keypad: "+str(keypad))
	check(window._editor.visible and not window._detail.project_player([WINDOW.TYPE_PROJECT]).ok,"search mounts only the keypad and attaches the editor")
	window._editor.text="다크"
	window._editor.text_submitted.emit(window._editor.text)
	var searched: Dictionary=window.last_result
	check(searched.get("cards")==1 and searched.get("query")=="다크" and is_instance_valid(window._editor) and not window._editor.visible,"검색 applies the query and hides the keypad: "+str(searched))
	opened=window.open(parent,"마법인형")
	check(opened.get("handled",false) and opened.get("cards")==1 and opened.get("query")=="","the doll list has its own filters: "+str(opened))
	check(window._toggle_type_popup().get("type_popup",false),"the doll type popup opens")
	var relic: Dictionary=_card_record("성물 시험","희귀",98001,0)
	hud.catalog_data["성물"]=[relic]
	hud.card_collection_state.owned["성물"]={CARDS.card_id(relic):true}
	opened=window.open(parent,"성물")
	check(opened.get("handled",false) and opened.get("category")=="성물" and opened.get("cards")==1,"성물 lists its owned card in Change_WinTotal: "+str(opened).left(300))
	check(window._type_label(0)=="" and not window._toggle_type_popup().get("type_popup",false),"성물 has no 모든 유형 popup")
	check(not str(window._selected).is_empty(), "selected original-window relic is present before opening collections")
	check(_tap_button(window,WINDOW.COLLECTION_OFF,window._scene).get("existing_collection",false)
		and hud.collections == [["성물",""]], "the authored relic collection tab shows the whole deck")
	opened=window.open(parent,"변신")
	check(opened.get("handled",false) and not str(window._selected).is_empty(), "selected transformation is present before opening collections")
	check(_tap_button(window,WINDOW.COLLECTION_OFF,window._scene).get("existing_collection",false)
		and hud.collections == [["성물",""],["변신",""]], "the authored transformation collection tab opens without an implicit member filter")
	opened=window.open(parent,"변신")
	var chosen: String=str(window._selected)
	check(_tap_button(window,WINDOW.COLLECTION_BUTTON).get("focus","")==chosen and hud.collections[-1]==["변신",chosen],"컬렉션 보기 of a card opens the collections it is in: "+str(hud.collections))
	opened=window.open(parent,"변신")
	hud.card_collection_state.owned["변신"].erase(chosen)
	window._stage()
	check(window._detail._bindings[WINDOW.APPLY].get("displaystate")==false,"즉시 변신 is unlit for a card that is not owned")
	check(window._apply_selected().get("code","")=="change_card_not_owned","and pressing it asks for no equip")
	hud.card_collection_state.owned["변신"][chosen]=true
	var original: Dictionary=SOURCE_CARDS.cards().get("catalog",{})
	if not original.is_empty():
		for example: Array in [["마법인형",13763,6],["성물",21518,5]]:
			var choices: Array=original[example[0]].filter(func(record: Dictionary) -> bool: return int(record.source_card_id)==int(example[1]))
			check(choices.size()==1,"original card selected for option rows")
			if choices.size()!=1:continue
			var card: Dictionary=choices[0]
			hud.catalog_data[example[0]]=choices
			hud.card_collection_state.owned[example[0]]={CARDS.card_id(card):true}
			opened=window.open(parent,example[0])
			check(opened.get("detail",{}).get("options",0)==example[2],"authored detail renders every reported option row for "+str(card.name))
	window.close()
	await process_frame
	parent.queue_free()
	host.queue_free()

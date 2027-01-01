extends SceneTree
## The original 523 feature windows built on source_main_window_kit.gd
## (card collection, card fusion, 작위, 토템, 몬스터 도감, 하프 엘릭서).
## Synthetic only (no original files): every registered window names its
## original members and fails closed without them; the kit binds a synthetic
## original tree (texts static, buttons and touch nodes connected, lists
## declared, excluded subtrees out of scope, spec merged by name path);
## rows are placed from their root panel and lists scroll within bounds; the
## HUD opens each original window first, hides the workspace when it is
## handled, and keeps the TWILIGHT view otherwise.
const KIT=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const HUD_CONTROLLER=preload("res://scripts/ui/original_ui/source_main_hud.gd")
const FUSION=preload("res://scripts/ui/original_ui/source_main_card_fusion_window.gd")
const COLLECTION=preload("res://scripts/ui/original_ui/source_main_card_collection_window.gd")
const ELIXIR=preload("res://scripts/ui/original_ui/source_main_half_elixir_window.gd")
const OPTION_AWAKENING=preload("res://scripts/ui/original_ui/source_main_option_awakening_window.gd")
const BUTTON=preload("res://scripts/ui/original_ui/source_button.gd")
const SCENE=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const CARDS=preload("res://scripts/card_draw_fusion.gd")
const RESULT_PACK=preload("res://scripts/ui/original_ui/source_awakening_result_pack.gd")
## The installed original UI selection (--source523-pack sets it). Through it
## awakening_result legitimately admits its scene from the verified complete UI.
const UI_SELECTION_ENV: Array[String]=["TWILIGHT_SOURCE523_UI_ICONS","TWILIGHT_SOURCE523_UI_ICONS_SHA256"]
var checks: int=0
var failures: Array[String]=[]

class FakePack extends RefCounted:
	var manifest: Dictionary={"scenes":{},"externally_bound_texture_nodes":{}}
	var trees: Dictionary={}
	func scene(member: String) -> Dictionary:
		return trees.get(member,{})

class FakeHud extends Node:
	var catalog_data: Dictionary={}
	var card_collection_state: Dictionary={}

class NativeController extends Node:
	var handles: bool=true
	var opened: Array=[]
	var closed_all: int=0
	func try_open_feature_window(key: String, args: Array=[]) -> Dictionary:
		opened.append([key,args])
		return {"ok":handles,"handled":handles}
	func close_feature_windows(_except: String="") -> void:
		closed_all+=1

class RoutingHud extends "res://scripts/ui/renewal_hud.gd":
	func _ready() -> void:pass
	func _process(_delta: float) -> void:pass
	func _sync_screen_focus() -> void:pass
	func _open_window(section: String, _title: String, _description: String) -> void:
		active_section=section
		workspace.show()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	ProjectSettings.set_setting("twilight/monsterbook/progression_enabled", true)
	_registry()
	_binding()
	_placement()
	_fusion_rules()
	_collection_filter()
	_routing()
	_fail_soft()
	print("ORIGINAL_UI_FEATURE_WINDOWS_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _node(offset: int, kind: String, name: String, options: Dictionary={}, children: Array=[]) -> Dictionary:
	var widget: Dictionary={"name":name,"position":[0,0],"size":[100,40],"anchorPoint":[0,0],"rotationSkew":[0,0]}
	widget.merge(options,true)
	return {"_offset":offset,"classname":kind,"options":{"widgetOptions":widget},"children":children}

func _registry() -> void:
	var hud:=FakeHud.new()
	root.add_child(hud)
	check(not ResourceLoader.has_cached(HUD_CONTROLLER.FEATURE_WINDOW_PATHS["card_dispatch"]),
		"loading the HUD leaves the card dispatch window cold")
	check(not HUD_CONTROLLER.FEATURE_WINDOW_PATHS.has("trial_dungeon")
		and not ResourceLoader.has_cached("res://scripts/ui/original_ui/source_main_trial_dungeon_window.gd"),
		"the dormant trial dungeon stays cold and unregistered")
	check(not ResourceLoader.has_cached("res://scripts/ui/renewal_settings.gd"),
		"loading the HUD leaves the settings panel cold")
	_installed_awakening_result(hud)
	# Every window fails closed when neither the given pack nor an installed
	# original UI selection has its members: clear that selection for the loop.
	var selection: Dictionary={}
	for variable: String in UI_SELECTION_ENV:
		selection[variable]=OS.get_environment(variable)
		OS.unset_environment(variable)
	for key: String in HUD_CONTROLLER.FEATURE_WINDOW_PATHS:
		var script := load(HUD_CONTROLLER.FEATURE_WINDOW_PATHS[key]) as Script
		check(script != null and script.can_instantiate(),key+" loads on request")
		if script == null or not script.can_instantiate(): continue
		var window: RefCounted=script.new()
		check(window is KIT,key+" extends the window kit")
		var members: Array[String]=window.required_members()
		check(not members.is_empty() and members.all(func(member: String) -> bool:return member.begins_with("UI/") and member.ends_with(".csb")),key+" names original CSB members")
		var result: Dictionary=window.configure(FakePack.new(),hud)
		check(not result.get("ok",true) and result.get("code")=="source_window_member_missing" and not result.get("handled",true),key+" fails closed without its members")
		check(not window.is_open(),key+" is closed before opening")
	for variable: String in selection:
		if not str(selection[variable]).is_empty():OS.set_environment(variable,selection[variable])
	check(HUD_CONTROLLER.FEATURE_WINDOW_PATHS.keys()==["card_collection","card_fusion","option_awakening","awakening_result","card_awakening","titles","half_elixir","stat_points","monsterbook","totems","card_dispatch","doll_explore","holy_altar","item_book","emblems","guardians","guardian_enchant","weapon_mastery","schedule","clan_raid","attendance","post","pass","pvp_book","ranking","mystery_card","guardian_find","buff_info","gender_change","oman_tower","currency_info","skill_cards","memory_places","card_change","fusion_result","forge","reward_select","offline_reward","craft_result","quick_change","quick_summon","box_probability","trade","options","card_gacha_result","gacha_craft","combat_log","elf_defense","siege"],"the registered feature windows")
	check(not HUD_CONTROLLER.FEATURE_WINDOW_PATHS.has("tj_coupons") and not HUD_CONTROLLER.FEATURE_WINDOW_PATHS.has("fail_history"),"the removed TJ coupon and fail history windows are not registered")
	_option_awakening_admission(hud)
	hud.free()

## With an installed original UI selection (pack mode) the awakening result
## window takes its scene from the verified installed result pack even when the
## given main pack lacks it; nothing else is admitted that way.
func _installed_awakening_result(hud: Node) -> void:
	var installed: RefCounted=RESULT_PACK.resolve(null)
	if installed==null:return
	check(installed.manifest.get("scenes",{}).has(RESULT_PACK.MEMBER) and installed.manifest.get("files",{}).get(RESULT_PACK.MEMBER,{}).get("sha256")==RESULT_PACK.SOURCE_SHA,
		"the installed result pack carries the exact pinned awakening scene")
	var window: RefCounted=(load(HUD_CONTROLLER.FEATURE_WINDOW_PATHS["awakening_result"]) as Script).new()
	var result: Dictionary=window.configure(FakePack.new(),hud)
	check(result.get("ok",false) and result.get("configured",false) and window.get("_pack")!=null and window.get("_pack").manifest.get("scenes",{}).has(RESULT_PACK.MEMBER) and not window.is_open(),
		"awakening_result admits its members from the verified installed UI, closed until opened")

func _option_awakening_admission(hud: Node) -> void:
	var window:=OPTION_AWAKENING.new()
	var pack:=FakePack.new()
	for member: String in window.required_members():pack.manifest.scenes[member]={}
	pack.manifest.files={window.ROOT:{"sha256":window.ROOT_SHA},window.OPTION:{"sha256":window.OPTION_SHA}}
	pack.manifest.scenes.erase(window.OPTION)
	var missing: Dictionary=window.configure(pack,hud)
	check(missing=={"ok":false,"handled":false,"code":"source_window_member_missing","member":window.OPTION},
		"root alone cannot admit option awakening without its exact authored page")
	pack.manifest.scenes[window.OPTION]={}
	for member: String in [window.ROOT,window.OPTION]:
		var correct: String=pack.manifest.files[member].sha256
		pack.manifest.files[member].sha256="a".repeat(64)
		var mismatched: Dictionary=window.configure(pack,hud)
		check(not mismatched.get("ok",true) and not mismatched.get("handled",true)
			and mismatched.get("code")=="source_option_awakening_identity_mismatch" and window.hud()==null and not window.is_open(),
			"authored but wrong option-awakening member fails before binding: "+member)
		pack.manifest.files[member].sha256=correct
	check(window.configure(pack,hud).get("configured",false) and window.hud()==hud and not window.is_open(),
		"the complete exact manifest admits the distinct option window without prematurely mounting it")

func _binding() -> void:
	var pack:=FakePack.new()
	var row:=_node(40,"Panel","Row",{"touchEnabled":true},[_node(41,"Text","Label")])
	var tree: Dictionary={"nodeTree":_node(1,"Node","Node",{},[
		_node(10,"SingleNode","Nd_Top",{},[_node(11,"Button","Btn_Close",{"touchEnabled":true}),_node(12,"Text","Label_Title")]),
		_node(20,"ListView","ListView",{"touchEnabled":true},[row]),
		_node(30,"ImageView","Bg",{"touchEnabled":true}),
		_node(50,"SingleNode","Nd_Hidden",{},[_node(51,"Button","Btn_Gone",{"touchEnabled":true})]),
		_node(60,"LoadingBar","Gauge"),
		_node(70,"CheckBox","CB",{"touchEnabled":true})])}
	pack.trees["UI/Test/Test_All.csb"]=tree
	var kit:=KIT.new()
	kit._pack=pack
	var out: Dictionary={}
	var bound: Dictionary=kit._bind("UI/Test/Test_All.csb","",[],{"Nd_Top/Label_Title":{"role":"source_text","text":"제목"},"Nd_Hidden":{"exclude":true},"Gauge":{"percent":50.0}},out)
	var b: Dictionary=bound.bindings
	check(b[11].role=="button" and b[11].activate is Callable,"buttons get an inert original activation")
	check(b[12].role=="source_text" and b[12].text=="제목","spec merges by name path")
	check(b[20].role=="source_list" and b[20].row_offsets==[40] and b[20].input is Callable,"touch lists declare their authored rows and scroll input")
	check(b[30].role=="consume","touch images consume their touch")
	check(b[60].role=="source_percent" and is_equal_approx(float(b[60].percent),50.0),"gauges take the spec percent")
	check(b[70].role=="checkbox" and b[70].displaystate==false,"unbound checkboxes stay disabled")
	check(50 not in bound.scope and 51 not in bound.scope and not b.has(51),"excluded subtrees leave the node scope")
	check(out.has("/Nd_Top/Btn_Close") and int(out["/Nd_Top/Btn_Close"].offset)==11 and str(out["/Nd_Top/Btn_Close"].member)=="UI/Test/Test_All.csb","out keys map name paths to offsets")
	var listed: Dictionary=kit._bind("UI/Test/Test_All.csb","",[],{},{},"/ListView")
	check(listed.bindings[30].has("input") and not listed.bindings[30].has("role"),"row panels of a list forward drags to that list")

func _placement() -> void:
	var pack:=FakePack.new()
	pack.trees["UI/Test/Row.csb"]={"nodeTree":_node(1,"Node","Node",{},[_node(2,"Panel","Panel",{"position":[0,0],"size":[200,50],"anchorPoint":[0.5,0.5]})])}
	var kit:=KIT.new()
	kit._pack=pack
	var geometry: Dictionary=kit._row_geometry("UI/Test/Row.csb")
	check(geometry.size==Vector2(200,50) and geometry.origin==Vector2(-100,-25),"row geometry is the root panel rect")
	var content:=Node2D.new()
	var scene:=Node2D.new()
	KIT._place(content,scene,geometry,Vector2(10,300))
	check(scene.position==Vector2(110,-325),"rows are placed by their lower-left corner (Cocos y up)")
	kit._scrolls["/L"]={"content":content,"min":-200.0,"value":0.0}
	kit._scroll_to("/L",-500.0)
	check(is_equal_approx(content.position.y,-200.0),"scrolling stops at the last row")
	kit._scroll_to("/L",40.0)
	check(is_equal_approx(content.position.y,0.0),"scrolling stops at the first row")
	content.free()

func _fusion_rules() -> void:
	var hud:=FakeHud.new()
	root.add_child(hud)
	var records: Array=[]
	for index: int in range(3):records.append({"name":"고급 %d" % index,"grade":"고급","sourceId":"m523:1:%d" % (100+index)})
	records.append({"name":"제한","grade":"고급","sourceId":"m523:1:200","source_merge_out_disabled":true})
	hud.catalog_data={"변신":records}
	var spare: Dictionary={}
	var owned: Dictionary={}
	for record: Dictionary in records:
		spare[CARDS.card_id(record)]=2
		owned[CARDS.card_id(record)]=true
	hud.card_collection_state={"owned":{"변신":owned},"spare":{"변신":spare}}
	var window=FUSION.new()
	window._hud=weakref(hud)
	window.category="변신"
	check(window._available("고급")==8,"every duplicate is material, the one that never comes out of a fusion too")
	window.grade="고급"
	window._collect()
	check(window._materials.is_empty() and not window._can_fuse(),"a fresh material page waits for a selection")
	var chosen: String=CARDS.card_id(records[2])
	window._card_pressed(true,"고급",chosen)
	window._collect()
	check(window._materials.size()==1 and window._materials[0].id==chosen and not window._can_fuse(),"tapping one owned card registers only that duplicate")
	window._registered_pressed(true,chosen)
	window._collect()
	check(window._materials.is_empty(),"tapping the registered duplicate removes one copy")
	window._auto_register()
	window._collect()
	var used: int=window._materials.size()
	check(used==2*int(CARDS.FUSION_MATERIALS["고급"]) and window._can_fuse(),"the eight duplicates are registered as two fusions")
	window.grade="유일"
	check(not window._can_fuse(),"the top grade cannot be fused")
	hud.free()

class FilterWindow extends COLLECTION:
	var marked: Array[String]=[]
	func bookmarks() -> Array[String]:
		return marked
	func _owned(id: String, member_category: String="") -> bool:
		return member_category=="성물" and id=="acquired"

func _collection_filter() -> void:
	var window=FilterWindow.new()
	window._rows=[{"grade":"영웅","completed":true,"met_count":2},{"grade":"영웅","completed":false,"met_count":1},{"grade":"희귀","completed":false,"met_count":0}]
	window.grade="전체"
	var counts: Array=[]
	for state: int in COLLECTION.STATES.size():
		window.state=state
		counts.append(window._filtered().size())
	check(COLLECTION.STATES==["전체","진행 중","완성","미완성","즐겨찾기"],"original filter order")
	check(counts==[3,1,1,2,0],"all, started, completed, incomplete and empty favorites")
	var pending: Dictionary=window._rows[2]
	pending.id="unawakened"
	pending.requirements=[{"id":"acquired","category":"변신","awakened":true}]
	window.state=1
	check(not window._filtered().has(pending),"other deck ownership does not start a collection")
	pending.requirements[0].category="성물"
	check(window._filtered().has(pending) and pending.met_count==0 and not pending.completed,"owned without awakening is progress only")
	window.marked.append("unawakened")
	window.state=4
	check(window._filtered()==[pending],"favorites show only starred rows")
	window.state=0
	window.grade="영웅"
	check(window._filtered().size()==2,"grade sidebar filters rows")

func _routing() -> void:
	var instance: Node=preload("res://scenes/ui/HUD.tscn").instantiate()
	instance.set_script(RoutingHud)
	var hud: RoutingHud=instance as RoutingHud
	hud.workspace=PanelContainer.new()
	hud.get_node("Root").add_child(hud.workspace)
	root.add_child(hud)
	var native:=NativeController.new()
	hud.add_child(native)
	hud.original_main_ui_controller=native
	hud.open_normal_card_collections("변신","card-1")
	check(native.opened[-1]==["card_collection",["변신","card-1"]] and not hud.workspace.visible and hud.active_section=="card_collections","card collections open the original window")
	hud.open_card_fusion("마법인형")
	check(native.opened[-1]==["card_fusion",["마법인형"]] and not hud.workspace.visible,"card fusion opens the original window")
	hud.open_titles523()
	check(native.opened[-1]==["titles",[]] and not hud.workspace.visible,"titles open the original window")
	var opened_before: int = native.opened.size()
	hud.open_totems()
	check(native.opened.size()==opened_before and hud.active_section!="totems","totems are removed (user decision 2026-12-08): no window opens")
	hud.open_monsterbook523()
	check(native.opened[-1]==["monsterbook",[]] and not hud.workspace.visible,"the monster book opens the original window")
	hud.open_half_elixir()
	check(native.opened[-1]==["half_elixir",[]] and not hud.workspace.visible,"half elixir opens the original window")
	hud.open_card_dispatch()
	check(native.opened[-1]==["card_dispatch",[]] and not hud.workspace.visible and hud.active_section=="card_dispatch","변신 파견 opens the original window")
	check(hud.open_item_book() and native.opened[-1]==["item_book",[]] and not hud.workspace.visible and hud.active_section=="item_book","the item book opens the original window")
	var attempts: int=native.opened.size()
	native.handles=false
	check(not hud._open_original_feature("titles") and native.opened.size()==attempts+1,"an unhandled window reports false (TWILIGHT view kept)")
	hud.original_main_ui_controller=null
	check(not hud._open_original_feature("titles"),"no original controller keeps the TWILIGHT view")
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(source.contains("original_main_ui_controller.close_feature_windows()"),"closing the workspace closes the feature windows")
	hud.free()

## Regressions from the 523 probe: absent list nodes leave the window open,
## float pack numbers count as original integers, and 하프 엘릭서 refuses
## actions without a context instead of reading a missing source.
func _fail_soft() -> void:
	var missing: Dictionary=COLLECTION._optional({"ok":false,"error":"source_window_node_missing","suffix":"A/ListView"})
	check(missing.ok and int(missing.rows)==0 and (missing.scenes as Array).is_empty() and missing.missing=="A/ListView","an absent ListView fills as an empty list")
	var other: Dictionary=COLLECTION._optional({"ok":false,"error":"source_window_list_content_missing"})
	check(not other.ok,"other list failures still fail")
	check(COLLECTION.P=="Change_CollectionView/" and FUSION.P=="Change_DetailView_Mix/Nd_Card_Change/","page paths include the original Nd_Card_Change level")
	check(BUTTON._whole_zero(0) and BUTTON._whole_zero(0.0) and not BUTTON._whole_zero(255.0) and not BUTTON._whole_zero(0.5) and not BUTTON._whole_zero(null),"zero alpha reads from int or float pack numbers")
	check(SCENE._whole(-1396015326.0) and SCENE._whole(3) and not SCENE._whole(1.5) and not SCENE._whole("0"),"whole-number pack fields accept floats")
	check(SCENE._loading_bar_colour_note({"classname":"LoadingBar"},{"customProperty":" Red:#D80900 Sky:#29D6FF gray:#7F7F7F"}),"a LoadingBar colour note is metadata")
	check(not SCENE._loading_bar_colour_note({"classname":"Text"},{"customProperty":"Red:#D80900"}) and not SCENE._loading_bar_colour_note({"classname":"LoadingBar"},{"customProperty":"{\"soundid\":\"x\"}"}),"other custom properties keep their checks")
	var elixir=ELIXIR.new()
	check(not elixir._context_ready(),"no world means no 하프 엘릭서 context")
	for action: String in ["_extend","_reset","_charge"]:
		var refused: Dictionary=elixir.call(action)
		check(not refused.ok and refused.get("code")=="source_half_elixir_context_required",action+" is refused without a context")
	check(elixir._charge_id()=="","no charge item without a context")
	check(not elixir._stage().get("ok",true),"refresh without a context does not build the window")

extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
## The original 523 대장간 window (ForgeScene / Forge_All) over the existing
## 대장간 연마 feature (#579, scripts/honing/honing523_service.gd: original
## ItemHoning* tables + TWILIGHT 근사). Rules, costs, rolls and saves stay in
## the service; every action is quote -> HUD confirmation -> attempt.
## - 연마 tab (Forge_Panel_Item / Forge_Panel_Item_Sharpen): the chosen weapon
##   (Forge_List_Item_Sharpen with its own original item picture and name),
##   the original material rows (Forge_List_Slot: item picture, owned /
##   needed) and the 연마 button (Nd_Btn_Sharpen) with the original success
##   chance (Nd_Notice Btn_Probability).
## - 연마 재료 (Forge_Inventory): the weapons the service lists (+7 이상 신화
##   무기), four per Inventory_Slot_Set line (A안), +N on each; a tap chooses.
## - Btn_Help opens the original HelpBox_Forge.
## - 제작 tab (Btn_Craft): the original 대장간 제작 recipes (ItemCraftView
##   MainCategoryID 68, 33 crafts) in Forge_Panel_Item_Craft: the list, then
##   대상 아이템 / count / 재료 of the tapped one and 제작하기. The quote, the
##   confirmation, the craft and its result window are the 제작 window's.
##   Without its two row scenes (read from the installed complete manifest)
##   the tab opens the 제작 window on the same recipes.
## - 연마 재료 / 제작 재료: the weapons and the held materials (the ones the
##   chosen weapon or recipe takes are marked), "listed / bag entries" under it.
## - The finished 연마 plays Forge_Result's own Fx_Success / Fx_Fail clip unless
##   연출 스킵 is on (this session only). 미확인: how the client joins its
##   Fx_Start / Fx_Ready clips to the hammering blacksmith.
## Left empty: 상세 (Btn_Detail), 창고 수수료 (no craft takes stored materials)
## and the blacksmith (Nd_Spine: Spine_Npc_Ibelvin is not in the game's pack).
const HONING=preload("res://scripts/honing/honing523_service.gd")
const REFINE=preload("res://scripts/refine523/bless_refine523_service.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
## The 창고 window's Scroller moves the grid. Its script is not loaded with this
## one: a worker reads it after the first frame, or the first touch does.
const STORAGE="res://scripts/ui/original_ui/source_main_storage_window.gd"
## The 제작 window's rules (recipe rows, substitutes, titles). Its script is the
## largest one here, so it is not loaded with this one: a worker reads it after
## the window's first frame, or the first 제작 press does (_late).
const PRODUCTION="res://scripts/ui/original_ui/source_main_production_window.gd"
const Craft=preload("res://scripts/ui/renewal_crafting.gd")
const WindowTexts=preload("res://scripts/ui/original_ui/source_main_compose_probability_window.gd")
const ROOT="UI/Forge/Forge_All.csb"
const CRAFT_ROW="UI/Forge/Forge_List_Item_Craft.csb"
const CRAFT_MATERIAL="UI/Forge/Forge_List_Item_Craft_Material.csb"
const RESULT="UI/Forge/Forge_Result.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={CRAFT_ROW:[100228244,11770,"4937d2075899b095abbfa2e82180a56c1da7848db3fd4b6e1f5b230b7fe23c3b"],
	CRAFT_MATERIAL:[100240061,55716,"9496f2fa3ef9e587cf8c0bd70c2d17282a069e34408788908ce248de5cefdc90"]}
## [original table, ID, the same sentence when the tables are absent]
const TEXT_ASK: Array=["UITextData_Korean",60608,"연마를 진행 하시겠습니까?\n성공 시, 수식어 '{0}'와 {1} 효과를 획득합니다."]
const TEXT_LOSS: Array=["UITextData_Korean",60618,"실패 시, 재료 아이템이 소실됩니다."]
const TEXT_CHANCE: Array=["UITextData_Korean",60628,"연마 성공 확률은 {0}% 입니다."]
const TEXT_SUCCESS: Array=["UITextData_Korean",60698,"연마에 성공하였습니다."]
const TEXT_FAILURE: Array=["UITextData_Korean",60708,"연마에 실패하였습니다."]
const INVENTORY="UI/Forge/Forge_Inventory.csb"
const PANEL="UI/Forge/Forge_Panel_Item.csb"
const SHARPEN="UI/Forge/Forge_Panel_Item_Sharpen.csb"
const TARGET="UI/Forge/Forge_List_Item_Sharpen.csb"
const MATERIAL="UI/Forge/Forge_List_Slot.csb"
const SET="UI/FloatingUi/Inventory_Slot_Set.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const HELP="UI/CsbFile/Help/HelpBox_Forge.csb"
const SET_SLOTS: Array[String]=["Slot_1","Slot_2","Slot_3","Slot_4"]
## The authored Inventory_Slot_Set line of Forge_Inventory's ScrollView.
const FIRST_LINE=Vector2(153.5222,-458.2034)
## The Scroller's own line pitch (source_main_storage_window ROW_PITCH).
const LINE_PITCH: float=76.0
const P_INV="Forge_Inventory/Nd_Inventory/"
const P_PANEL="Forge_Panel_Item/"
const P_SHARPEN="Forge_Panel_Item_Sharpen/"
const P_CRAFT="Forge_Panel_Item_Craft/"
## Six Inventory_Slot_Set lines cover the ScrollView's 422 high view.
const LINES: int=6
## Common_Slot nodes left out (badges and states no rule here sets).
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
var selected: String=""
var bag_tab: String="all"
const BAG_TABS={"all":"Btn_All","equip":"Btn_Equipment","consume":"Btn_Consume","etc":"Btn_Etc"}
var _weapons: Array=[]
var _all_weapons: Array=[]
## Null until the grid is touched; _grid is what it is bound to: [content, lines].
var _scroller: RefCounted
var _grid: Array=[]
## "sharpen" or "craft"; the 제작 tab's list tab, chosen recipe and count.
var page: String="sharpen"
var craft_tab: String="all"
var recipe: String=""
var amount: int=1
var skip_result: bool=false
const CRAFT_TABS={"all":"Btn_All","equip":"Btn_Equipment","etc":"Btn_Etc"}
var _entries: Array=[]
var _result: Node2D
var _shown: Dictionary={}
var _lines: Array=[]
var _model: RefCounted
## Script path -> true while a worker reads it, then the script.
var _scripts: Dictionary={}
## Empty grid lines still to build: {root, content, next, wait, trees}.
var _pending: Dictionary={}
var _line_count: int=0
## List suffix -> {rows, scenes, outs} of the mounted material rows.
var _rows: Dictionary={}

## The 제작 page's own rows are read when 제작 is pressed first.
func _craft_pack() -> bool:
	if _pack==null:return false
	if not _pack.manifest.get("scenes",{}).has(CRAFT_ROW):
		var wider: RefCounted=load("res://scripts/ui/original_ui/source_extended_scene_pack.gd").over(_pack,SPANS)
		if wider!=null:_pack=wider
	return _pack.manifest.get("scenes",{}).has(CRAFT_ROW)

func _ask(path: String) -> void:
	if not _scripts.has(path) and ResourceLoader.load_threaded_request(path)==OK:_scripts[path]=true

func _late(path: String) -> Variant:
	var known: Variant=_scripts.get(path)
	if known is Script:return known
	var script: Script=ResourceLoader.load_threaded_get(path) as Script if known!=null else null
	if script==null:script=load(PRODUCTION) if path==PRODUCTION else load(STORAGE)
	_scripts[path]=script
	return _scripts[path]

func _rules() -> Variant:
	return _late(PRODUCTION)

func _grid_input(event: InputEvent) -> void:
	if _scroller==null:
		_scroller=_late(STORAGE).Scroller.new()
		if not _grid.is_empty() and is_instance_valid(_grid[0]):_scroller.bind(_grid[0],FIRST_LINE.y,_grid[1])
	_scroller.input(event)

func _grid_dragged() -> bool:
	return _scroller!=null and _scroller.moved>12.0

func _keep_grid() -> void:
	if _scroller!=null:_scroller.keep()

func close() -> void:
	_result=null
	_lines=[]
	_grid=[]
	_line_count=0
	_pending={}
	_rows={}
	super.close()

func required_members() -> Array[String]:
	return [ROOT,INVENTORY,PANEL,SHARPEN,TARGET,MATERIAL,SET,SLOT]

func _root_member() -> String:
	return ROOT

## The binder only reads the records, so the renderer takes them from it.
func _share_stage_records() -> bool:
	return true

func open(parent: Node) -> Dictionary:
	selected=""
	bag_tab="all"
	page="sharpen"
	craft_tab="all"
	recipe=""
	amount=1
	_model=null
	_scroller=null
	return open_window(parent)

## --- Model (the service; tests override these) --------------------------------

func candidates() -> Array:
	var owner: Object=world()
	return HONING.candidates(owner) if owner!=null else []

func quote(uid: String) -> Dictionary:
	var owner: Object=world()
	return HONING.quote(owner,uid) if owner!=null else {"ok":false,"reason":"게임을 찾을 수 없습니다"}

func attempt(uid: String) -> Dictionary:
	var owner: Object=world()
	return HONING.attempt(owner,uid) if owner!=null else {"ok":false,"reason":"게임을 찾을 수 없습니다"}

func owned(item_class_id: int) -> int:
	var owner: Object=world()
	return int(REFINE.stacks_of(owner,item_class_id).get("total",0)) if owner!=null else 0

## The weapon's original ItemClassID (its physical record).
func item_class(uid: String) -> int:
	var owner: Object=world()
	var instances: Variant=owner.get("item_instances") if owner!=null else null
	var physical: Variant=instances.get(uid,{}) if instances is Dictionary else {}
	return int(physical.get("record",{}).get("source_item_class_id",0)) if physical is Dictionary else 0

static func item_name(item_class_id: int) -> String:
	return HONING.item_name(item_class_id).get_slice(" · 원본#",0)

## "+N" of a candidate label ("+9 진명황의 집행검").
static func enchant_text(label: String) -> String:
	return label.get_slice(" ",0) if label.begins_with("+") else ""

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	_all_weapons=candidates()
	# Every 연마 candidate is a weapon (장비); 기타 lists the held materials.
	_weapons=_all_weapons if bag_tab in ["all","equip"] else []
	var known: bool=false
	for row: Dictionary in _all_weapons:
		if str(row.uid)==selected:known=true
	if not known:selected=""
	var current: Dictionary=_current()
	var offer: Dictionary=quote(selected) if not selected.is_empty() else {}
	var craft: bool=page=="craft"
	_entries=_listed(offer)
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Fx_Img_BG_Particle"]={"exclude":true}
	spec["Nd_Help/Btn_Help"]={"activate":Callable(self,"_help")}
	for name: String in ["Nd_Btn_Detail","Nd_StorageFee","Forge_Result"]:spec[name]={"exclude":true}
	# A page change builds the window again, so the other page's parts are left out.
	spec["Nd_Skip"]={"exclude":craft}
	spec["Nd_Skip/Btn_Off"]={"visible":not skip_result,"activate":Callable(self,"_toggle_skip")}
	spec["Nd_Skip/Btn_On"]={"visible":skip_result,"activate":Callable(self,"_toggle_skip")}
	var makes: Dictionary=_craft_quote() if craft and not recipe.is_empty() else {}
	spec["Nd_Btn_Craft"]={"exclude":not craft,"visible":true}
	spec["Nd_Btn_Craft/Btn_Craft"]={"activate":Callable(self,"_make")}
	spec["Nd_Btn_Craft/Btn_Craft/Normal"]={"visible":bool(makes.get("ok",false))}
	spec["Nd_Btn_Craft/Btn_Craft/Disabled"]={"visible":not bool(makes.get("ok",false))}
	spec["Nd_Notice"]={"exclude":craft,"visible":true}
	spec["Nd_Btn_Sharpen"]={"exclude":craft,"visible":true}
	var can: bool=bool(offer.get("ok",false))
	spec["Nd_Btn_Sharpen/Btn_Sharpen"]={"activate":Callable(self,"_hone"),"displaystate":can}
	spec["Nd_Btn_Sharpen/Btn_Sharpen/Normal"]={"visible":can}
	spec["Nd_Btn_Sharpen/Btn_Sharpen/Disabled"]={"visible":not can}
	spec["Nd_Notice/Btn_Probability"]={"visible":not selected.is_empty(),"activate":Callable(self,"_probability")}
	for pair: Array in [["Sharpen",not craft],["Craft",craft]]:
		spec[P_PANEL+"Nd_Tab/Btn_"+pair[0]+"_On"]={"visible":pair[1]}
		spec[P_PANEL+"Nd_Tab/Btn_"+pair[0]+"_Off"]={"visible":not pair[1],"activate":Callable(self,"_craft_missing") if pair[0]=="Craft" else Callable(self,"_show_page").bind("sharpen")}
	# The page that is not shown is not built.
	spec[P_PANEL+"Forge_Panel_Item_Sharpen"]={"exclude":craft}
	spec[P_PANEL+"Forge_Panel_Item_Craft"]={"exclude":not craft,"visible":true}
	if craft:_craft_spec(spec)
	# The chosen weapon.
	var t: String=P_SHARPEN+"Nd_TargetItem/"
	spec[P_SHARPEN+"Nd_Notice"]={"visible":selected.is_empty()}
	spec[t+"Label"]={"role":"source_text","text":str(current.get("label","")).get_slice(" · 원본#",0),"visible":not selected.is_empty()}
	var s: String=t+"Forge_List_Item_Sharpen/"
	for name: String in ["Fx_Root","Nd_Slot/Fx_Light","Nd_Slot/Fx_Inventory_Slot"]:spec[s+name]={"exclude":true}
	_slot_spec(spec,s+"Nd_Slot/Common_Slot/")
	spec[s+"Nd_Slot/Common_Slot/Btn"]={"activate":Callable(self,"_clear")}
	spec[s+"Nd_Slot/Common_Slot/Text_Amount"]={"role":"source_text","text":enchant_text(str(current.get("label",""))),"visible":not selected.is_empty()}
	spec[s+"Nd_Slot/Common_Slot/Sp_Select"]={"visible":false}
	# 연마 재료: the weapons, rows added in _fill.
	for fx: String in ["ToolTip"]:spec[P_INV+fx]={"exclude":true}
	spec[P_INV+"ScrollView/Inventory_Slot_Set"]={"exclude":true}
	spec[P_INV+"ScrollView"]={"role":"source_scroll","input":Callable(self,"_grid_input")}
	spec[P_INV+"Label_Title"]={"role":"source_text","text":"제작 재료" if craft else "연마 재료"}
	spec[P_INV+"Nd_Number/Label_Count"]={"role":"source_text","text":"%d/%d" % [_entries.filter(func(entry: Dictionary) -> bool:return not entry.is_empty()).size(),_bag_count()]}
	for tab: String in BAG_TABS:
		spec[P_INV+"Tab/"+BAG_TABS[tab]+"_On"]={"visible":tab==bag_tab}
		spec[P_INV+"Tab/"+BAG_TABS[tab]+"_Off"]={"visible":tab!=bag_tab,"activate":Callable(self,"_set_bag_tab").bind(tab)}
	_shown=spec
	return spec

func _bag_count() -> int:
	var owner: Object=world()
	var bag: Variant=owner.get("inventory") if owner!=null else null
	return (bag as Dictionary).size() if bag is Dictionary else 0

## The right grid: weapons and held materials of 연마, or the held materials of
## the chosen recipe. `mark` is the original selection frame.
func _listed(offer: Dictionary) -> Array:
	var rows: Array=[]
	if page=="craft":
		if recipe.is_empty() or bag_tab in ["equip","consume"]:return rows
		for row: Dictionary in _craft_materials(_craft_quote()):
			if int(row.held)>0:rows.append({"key":"m%d" % int(row.id),"id":int(row.id),"record":row.record,"name":row.name,"text":_short(int(row.held)),"mark":false,"weapon":-1})
		return rows
	for at: int in _weapons.size():
		var uid: String=str(_weapons[at].uid)
		rows.append({"key":uid,"id":item_class(uid),"name":str(_weapons[at].label),"text":enchant_text(str(_weapons[at].label)),"mark":uid==selected,"weapon":at})
	if bag_tab in ["all","etc"]:
		var taken: Array=offer.get("rule",{}).get("costs",[]).map(func(cost: Dictionary) -> int:return int(cost.item_class_id))
		for id: int in materials():
			if owned(id)>0:rows.append({"key":"m%d" % id,"id":id,"name":item_name(id),"text":_short(owned(id)),"mark":id in taken,"weapon":-1})
	return rows

## Every material an original 연마 takes (ItemHoningCost).
func materials() -> Array[int]:
	var ids: Array[int]=[]
	for row: Dictionary in HONING.SOURCE.rows("ItemHoningCost"):
		if not int(row.ItemClassID) in ids:ids.append(int(row.ItemClassID))
	return ids

static func _short(count: int) -> String:
	if count>=100000000:return "%d억" % (count/100000000)
	return "%d만" % (count/10000) if count>=10000 else _number(count)

## --- 제작 tab ---------------------------------------------------------------------

func recipes() -> Array[String]:
	var owner: Object=world()
	if owner==null or owner.get("crafting")==null:return []
	return _rules().source_tab_ids(owner,_rules().FORGE_TAB)

func _recipe() -> Dictionary:
	return Craft.recipe_of(world(),recipe) if not recipe.is_empty() else {}

func _craft_quote() -> Dictionary:
	return world()._craft_quote(recipe,amount) if world()!=null and world().has_method("_craft_quote") else {}

## [{id, record, name, level, held, need}] of the chosen recipe (아데나 last), as
## the 제작 window lists them; `level` is the enchant a piece of equipment needs. A quote names only the amount it takes, so a
## stack shows the bag's count; equipment shows what the recipe accepts.
func _craft_materials(offer: Dictionary) -> Array:
	var rows: Array=[]
	if recipe.is_empty():return rows
	for status: Dictionary in _production()._material_rows(world(),offer):
		var id: int=int(str(status.get("source_id","0"))) if str(status.get("source_id","")).is_valid_int() else 0
		if str(status.item)=="아데나":id=26
		var held: int=int(status.available)
		var physical: bool=bool(status.get("material",{}).get("physical",false))
		if not physical:held=maxi(held,int(world().inventory.get(str(status.item),0)))
		rows.append({"id":id,"record":status.get("record",{}),"name":str(status.item).get_slice(" · 원본#",0),"level":int(status.material.get("level",0)) if physical else 0,"held":held,"need":int(status.required),"slot":str(status.get("slot",""))})
	return rows

static func _material_label(row: Dictionary) -> String:
	return ("+%d " % int(row.level) if int(row.get("level",0))>0 else "")+str(row.name)

## The 제작 window's own rules for one recipe (material rows, substitutes),
## without its scene.
func _production() -> RefCounted:
	if _model==null:_model=_rules().new()
	_model._world=weakref(world())
	_model._hud=_hud
	_model._selected=recipe
	_model._count=amount
	return _model

func _most() -> int:
	return 1 if _recipe().has("outcomes") else 20

func _craft_spec(spec: Dictionary) -> void:
	var chosen: bool=not recipe.is_empty()
	var c: String=P_CRAFT+"Nd_Craft/"
	spec[P_CRAFT+"ToolTip"]={"exclude":true}
	spec[P_CRAFT+"Nd_List"]={"exclude":chosen,"visible":true}
	spec[P_CRAFT+"Nd_Craft"]={"exclude":not chosen,"visible":true}
	for tab: String in CRAFT_TABS:
		spec[P_CRAFT+"Nd_List/Tab/"+CRAFT_TABS[tab]+"_On"]={"visible":tab==craft_tab}
		spec[P_CRAFT+"Nd_List/Tab/"+CRAFT_TABS[tab]+"_Off"]={"visible":tab!=craft_tab,"activate":Callable(self,"_set_craft_tab").bind(tab)}
	var result: Dictionary=_recipe().get("result",{})
	_slot_spec(spec,c+"Nd_TargetItem/Common_Slot/")
	spec[c+"Nd_TargetItem/Common_Slot/Sp_Select"]={"visible":false}
	spec[c+"Nd_TargetItem/Common_Slot/Text_Amount"]={"visible":false}
	spec[c+"Nd_TargetItem/Common_Slot/Btn"]={"activate":Callable(self,"_open_item_info").bind(int(str(result.get("source_id","0"))))}
	spec[c+"Nd_TargetItem/Label"]={"role":"source_text","text":_recipe_title(recipe) if chosen else ""}
	spec[c+"Nd_TargetItem/Nd_Amount/Label"]={"role":"source_text","text":str(amount)}
	spec[c+"Nd_TargetItem/Nd_Amount/Btn_Up"]={"visible":amount<_most(),"activate":Callable(self,"_set_amount").bind(1)}
	spec[c+"Nd_TargetItem/Nd_Amount/Btn_Down"]={"visible":amount>1,"activate":Callable(self,"_set_amount").bind(-1)}
	spec[c+"Btn_Back"]={"activate":Callable(self,"_choose_recipe").bind("")}
	spec[c+"Btn_Return"]={"activate":Callable(self,"_choose_recipe").bind("")}
	for pair: Array in [["Btn_Count_Reset",-amount,amount>1],["Btn_Count_10",10,amount<_most()]]:
		spec[c+"Nd_Count/"+pair[0]]={"activate":Callable(self,"_set_amount").bind(-1000 if pair[0]=="Btn_Count_Reset" else 10)}
		spec[c+"Nd_Count/"+pair[0]+"/Normal"]={"visible":pair[2]}
		spec[c+"Nd_Count/"+pair[0]+"/Disabled"]={"visible":not pair[2]}

func _recipe_title(id: String) -> String:
	var entry: Dictionary=world().crafting.recipes.get(id,{})
	return _rules()._title(entry,entry.get("result",{}),id)

func _recipe_picture(id: String) -> Dictionary:
	var result: Dictionary=world().crafting.recipes.get(id,{}).get("result",{})
	return _item_picture(int(str(result.get("source_id","0"))),_recipe_title(id))

func _fill_craft(root: Node2D, out: Dictionary) -> Dictionary:
	if page!="craft":return {"ok":true,"recipes":0}
	# Without 결과 상세 보기 beside it 제작하기 stands in the middle (HelpBox_Forge 4).
	var button: Dictionary=_locate(root,out,"Nd_Btn_Craft")
	if button.get("ok",false):(button.player.source_nodes[button.offset] as Node2D).position.x=0.0
	if recipe.is_empty():
		var ids: Array[String]=recipes().filter(func(id: String) -> bool:
			var kind: String=str(world().crafting.recipes[id].get("category",""))
			return craft_tab=="all" or (craft_tab=="equip")==(kind in ["무기","방어구","장신구","장비"]))
		var list: Dictionary=_list(root,out,P_CRAFT+"Nd_List/ListView")
		if not list.get("ok",false):return list
		return _virtual_list(root,out,P_CRAFT+"Nd_List/ListView",ids,_row_geometry(CRAFT_ROW).size,_build_recipe_row)
	# The scene is authored transparent; its clip Tooltip_On shows Nd_Craft.
	var panel: Dictionary=_locate(root,out,P_CRAFT+"Nd_Craft")
	if panel.get("ok",false):panel.player.seek_frame(20.0)
	var icon: Dictionary=_locate(root,out,P_CRAFT+"Nd_Craft/Nd_TargetItem/Common_Slot/Sp_IconSample")
	if icon.get("ok",false):_show_item_icon(icon.player,icon.offset,_recipe_picture(recipe))
	return _fill_craft_materials(root,out)

func _build_recipe_row(id: String, list_key: String) -> Dictionary:
	var spec: Dictionary={"Panel":{"input":Callable(self,"_recipe_input").bind(id,list_key)},"Nd_Normal/Label":{"role":"source_text","text":_recipe_title(id)},
		"Nd_Normal/Button":{"activate":Callable(self,"_open_item_info").bind(int(str(world().crafting.recipes[id].get("result",{}).get("source_id","0"))))}}
	_slot_spec(spec,"Nd_Normal/Slot/")
	for name: String in ["Sp_Select","Text_Amount"]:spec["Nd_Normal/Slot/"+name]={"visible":false}
	spec["Nd_Normal/Slot/Btn"]={"activate":Callable(self,"_choose_recipe").bind(id)}
	var out: Dictionary={}
	var trees: Variant=_stage_trees
	if trees==null:_stage_trees=_window_trees()
	var built: Dictionary=_scene_of(CRAFT_ROW,spec,out,list_key)
	if built.get("ok",false):
		var icon: Dictionary=_locate(built.scene,out,"Nd_Normal/Slot/Sp_IconSample")
		if icon.get("ok",false):_show_item_icon(icon.player,icon.offset,_recipe_picture(id))
		built["origin"]=_row_geometry(CRAFT_ROW).origin
	_stage_trees=trees
	return built

## A recipe row is a touch panel, no button: a tap that did not drag chooses it.
func _recipe_input(event: InputEvent, id: String, list_key: String) -> void:
	var released: bool=(event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)) and not event.pressed
	var tap: bool=released and _dragging==list_key and not _dragged()
	_list_input(event,list_key)
	if tap:_choose_recipe.call_deferred(id)

func _fill_craft_materials(root: Node2D, out: Dictionary) -> Dictionary:
	var rows: Array=[]
	for row: Dictionary in _craft_materials(_craft_quote()):
		var spec: Dictionary={"Nd_Normal/Label":{"role":"source_text","text":_material_label(row)},"Nd_Normal/Label_Count":{"role":"source_text","text":"%s/%s" % [_number(int(row.held)),_number(int(row.need))]},
			"Nd_Normal/Btn_Replace":{"visible":not str(row.slot).is_empty(),"activate":Callable(self,"_replace").bind(str(row.slot))},
			"Nd_Normal/Button":{"activate":Callable(self,"_open_item_info").bind(int(row.id))},"Nd_BtnSet":{"exclude":true}}
		_slot_spec(spec,"Nd_Normal/Slot/")
		for name: String in ["Sp_Select","Text_Amount"]:spec["Nd_Normal/Slot/"+name]={"visible":false}
		spec["Nd_Normal/Slot/Btn"]={"activate":Callable(self,"_open_item_info").bind(int(row.id))}
		rows.append({"member":CRAFT_MATERIAL,"spec":spec,"icon":"Nd_Normal/Slot/Sp_IconSample","item":{"id":int(row.id),"name":str(row.name),"record":row.record}})
	var placed: Dictionary=_put_rows(root,out,P_CRAFT+"Nd_Craft/Nd_Material/ListView",rows)
	return {"ok":true,"materials":rows.size(),"pictures":int(placed.pictures)} if placed.get("ok",false) else placed

## --- Material rows ----------------------------------------------------------------

## Fills the list of `root`. The rows of the open window stay: a row whose item
## is the same gets its new texts, another one is built again in its place, and
## the list keeps its scroll position.
func _put_rows(root: Node2D, out: Dictionary, suffix: String, rows: Array, horizontal: bool=false) -> Dictionary:
	var kept: Dictionary=_rows.get(suffix,{}) if is_same(root,_scene) else {}
	if not kept.is_empty() and (kept.rows as Array).size()==rows.size():return _update_rows(out,suffix,kept,rows)
	var list: Dictionary=_list(root,out,suffix)
	if not list.get("ok",false):return list
	var at: float=0.0
	if is_same(root,_scene):
		at=float(_scrolls.get(list.key,{}).get("value",0.0))
		_scrolls.erase(list.key)
		(list.content as Node2D).position=Vector2.ZERO
		for child: Node in (list.content as Node).get_children():
			child.hide()
			child.queue_free()
	_rows.erase(suffix)
	var placed: Dictionary=_fill_list(root,out,suffix,rows,NAN,horizontal)
	if not placed.get("ok",false):return placed
	if at!=0.0:_scroll_to(list.key,at)
	var pictures: int=0
	for index: int in rows.size():pictures+=_show_row_picture(placed.scenes[index],placed.outs[index],rows[index])
	_rows[suffix]={"rows":rows,"scenes":placed.scenes,"outs":placed.outs}
	return {"ok":true,"rows":rows.size(),"pictures":pictures}

func _update_rows(out: Dictionary, suffix: String, kept: Dictionary, rows: Array) -> Dictionary:
	for index: int in rows.size():
		var row: Dictionary=rows[index]
		var before: Dictionary=kept.rows[index]
		var old: Node2D=kept.scenes[index]
		if row.item==before.item and _same_unbound(before.spec,row.spec) and _apply_changed_bindings(old,kept.outs[index],before.spec,row.spec):
			kept.rows[index]=row
			continue
		var list: Dictionary=_list(_scene,out,suffix)
		if not list.get("ok",false):return list
		var row_out: Dictionary={}
		var built: Dictionary=_scene_of(row.member,row.spec,row_out,list.key)
		if not built.get("ok",false):return built
		var scene: Node2D=built.scene
		scene.position=old.position
		(list.content as Node2D).add_child(scene)
		(list.content as Node2D).move_child(scene,old.get_index())
		scene.set_meta(ROW_LIST_META,list.key)
		_forward_row_drags(scene,list.key,_outer_list_key(_scene))
		old.hide()
		old.queue_free()
		kept.rows[index]=row
		kept.scenes[index]=scene
		kept.outs[index]=row_out
		_show_row_picture(scene,row_out,row)
	return {"ok":true,"rows":rows.size(),"pictures":rows.size()}

func _show_row_picture(scene: Node2D, out: Dictionary, row: Dictionary) -> int:
	var icon: Dictionary=_locate(scene,out,row.icon)
	return 1 if icon.get("ok",false) and _show_item_icon(icon.player,icon.offset,_entry_picture(row.item)) else 0

func _entry_picture(entry: Dictionary) -> Dictionary:
	if int(entry.get("id",0))>0:return _item_picture(int(entry.id),str(entry.name))
	var record: Dictionary=entry.get("record",{})
	return SourceImages.describe_item(record,str(entry.name)) if not record.is_empty() else {"ok":false}

func _show_page(next: String) -> Dictionary:
	page=next
	recipe=""
	amount=1
	_scroller=null
	return _stage()

func _set_craft_tab(tab: String) -> Dictionary:
	craft_tab=tab
	return _stage()

func _choose_recipe(id: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	recipe=id
	amount=1
	# A recipe opened from the list starts from the automatic substitutes, as in
	# the 제작 window; a hand-picked one lasts while its detail stays shown.
	if not id.is_empty():
		_production()._detail_choices_for=""
		_production()._fresh_detail_choices(world(),id)
	_scroller=null
	return _stage()

func _set_amount(delta: int) -> Dictionary:
	var next: int=clampi(amount+delta,1,_most())
	if next==amount:return {"ok":true,"changed":false}
	amount=next
	return _restage()

func _replace(slot: String) -> Dictionary:
	var model: RefCounted=_production()
	model._replace(slot)
	return _restage()

func _make() -> Dictionary:
	if recipe.is_empty():return {"ok":false}
	if Craft.confirm_craft(hud(),world(),recipe,amount,Callable(self,"_made").bind(recipe,amount)):return {"ok":true,"confirmation_owner":"renewal_crafting.confirm_craft"}
	for row: Dictionary in _craft_materials(_craft_quote()):
		if int(row.held)<int(row.need):
			_message("%s %s · 보유 %s / 필요 %s" % [_rules().TEXT_MATERIAL_SHORT,_material_label(row),_number(int(row.held)),_number(int(row.need))])
			return {"ok":false,"code":"material_short"}
	_message(str(_craft_quote().get("reason","지금은 제작할 수 없습니다")))
	return {"ok":false,"code":"craft_refused"}

func crafts_in_place() -> bool:
	return is_open() and page=="craft"

func _made(_count: int, id: String, count: int) -> void:
	var owner: Object=world()
	var screen: Object=hud()
	if owner==null or screen==null or not is_open():return
	var before: Dictionary=_rules()._last_craft(owner)
	screen.emit_signal("craft_requested",id,count)
	var entry: Dictionary=_rules()._last_craft(owner)
	_production()._drop_spent_choices(owner,id)
	_restage()
	if is_same(before,entry) or str(entry.get("recipe_id",""))!=id:return
	var controller: Variant=screen.get("original_main_ui_controller")
	if is_instance_valid(controller):controller.try_open_overlay_window("craft_result",[_rules().craft_result(owner,entry)])

func _slot_spec(spec: Dictionary, p: String) -> void:
	spec[p+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	for name: String in SLOT_EXCLUDED:spec[p+name]={"exclude":true}

func _current() -> Dictionary:
	for row: Dictionary in _all_weapons:
		if str(row.uid)==selected:return row
	return {}

## --- Fill -----------------------------------------------------------------------

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	_rows={}
	var filled: Dictionary={"ok":true,"weapons":_weapons.size(),"selected":selected}
	_place_probability(root,out)
	var craft: Dictionary=_fill_craft(root,out)
	if not craft.get("ok",false):return craft
	var target: Dictionary=_fill_target(root,out)
	if not target.get("ok",false):return target
	filled["materials"]=int(target.get("rows",0))
	var pictures: int=int(target.get("pictures",0))
	var bag: Dictionary=_fill_inventory(root,out)
	if not bag.get("ok",false):return bag
	filled["lines"]=int(bag.lines)
	filled["pictures"]=pictures+int(bag.pictures)
	return filled

## The chosen weapon's picture and its material rows.
func _fill_target(root: Node2D, out: Dictionary) -> Dictionary:
	var icon: Dictionary=_locate(root,out,"Forge_List_Item_Sharpen/Nd_Slot/Common_Slot/Sp_IconSample")
	if page=="craft":return {"ok":true}
	if selected.is_empty():
		if icon.get("ok",false):icon.player.set_bound_visible(icon.offset,false)
		if is_same(root,_scene):_put_rows(root,out,P_SHARPEN+"Nd_Material/ListView",[],true)
		return {"ok":true}
	var pictures: int=1 if icon.get("ok",false) and _show_item_icon(icon.player,icon.offset,_item_picture(item_class(selected),str(_current().get("label","")))) else 0
	var materials: Dictionary=_fill_materials(root,out)
	if materials.get("ok",false):materials["pictures"]=int(materials.pictures)+pictures
	return materials

## The weapon's original cost rows: picture and owned / needed.
func _fill_materials(root: Node2D, out: Dictionary) -> Dictionary:
	var offer: Dictionary=quote(selected)
	var costs: Array=offer.get("rule",{}).get("costs",[])
	var rows: Array=[]
	for cost: Dictionary in costs:
		var have: int=owned(int(cost.item_class_id))
		var spec: Dictionary={"Panel/Label":{"role":"source_text","text":"%s/%s" % [_number(have),_number(int(cost.amount))]}}
		_slot_spec(spec,"Panel/Common_Slot/")
		spec["Panel/Common_Slot/Sp_Select"]={"visible":false}
		spec["Panel/Common_Slot/Text_Amount"]={"visible":false}
		spec["Panel/Common_Slot/Btn"]={"activate":Callable(self,"_material_info").bind(int(cost.item_class_id))}
		rows.append({"member":MATERIAL,"spec":spec,"icon":"Common_Slot/Sp_IconSample","item":{"id":int(cost.item_class_id),"name":item_name(int(cost.item_class_id))}})
	return _put_rows(root,out,P_SHARPEN+"Nd_Material/ListView",rows,true)

## The original leaves room for the % after its sentence; the sentence of the
## text table is longer than the scene's sample, so the button follows it.
func _place_probability(root: Node2D, out: Dictionary) -> void:
	var text: Dictionary=_locate(root,out,"Nd_Notice/Label")
	var button: Dictionary=_locate(root,out,"Nd_Notice/Btn_Probability")
	if not text.get("ok",false) or not button.get("ok",false):return
	var label: Node2D=text.player.source_nodes.get(text.offset)
	var node: Node2D=button.player.source_nodes.get(button.offset)
	if label==null or node==null or not label.has_meta("source_text"):return
	var drawn: Object=label.get_meta("source_text")
	var width: float=(drawn.original_font as Font).get_string_size(str(drawn.original_options.text),HORIZONTAL_ALIGNMENT_LEFT,-1,int(drawn.original_options.fontSize)).x
	node.position.x=maxf(node.position.x,label.position.x+width*0.5+24.0)

func _line_spec(line: int) -> Dictionary:
	var spec: Dictionary={"Nd_Slot/Fx_Slot_UnLock":{"exclude":true},"Nd_Slot_Extension":{"exclude":true},"Nd_Slot_Extension_Lock":{"exclude":true}}
	for index: int in range(SET_SLOTS.size()):
		var at: int=line*SET_SLOTS.size()+index
		var entry: Dictionary=_entries[at] if at<_entries.size() else {}
		var key: String="Nd_Slot/"+SET_SLOTS[index]+"/"
		_slot_spec(spec,key)
		if entry.is_empty():
			for name: String in ["Btn","Sp_IconSample","Sp_Select","Text_Amount"]:spec[key+name]={"exclude":true}
			continue
		spec[key+"Sp_Select"]={"visible":bool(entry.get("mark",false))}
		var text: String=str(entry.get("text",""))
		spec[key+"Text_Amount"]={"role":"source_text","text":text,"visible":not text.is_empty()}
		spec[key+"Btn"]={"activate":Callable(self,"_entry_pressed").bind(at)}
	return spec

## Inventory_Slot_Set lines (A안), four entries each, in the ScrollView. The
## lines that hold entries are built with the window, the empty ones one per
## frame after it is shown (_next_frame); the scroll range counts all of them.
func _fill_inventory(root: Node2D, out: Dictionary) -> Dictionary:
	_lines=[]
	_pending={}
	var located: Dictionary=_locate(root,out,P_INV+"ScrollView")
	if not located.get("ok",false):return located
	var scroll: Variant=located.player.source_nodes.get(located.offset)
	var content: Variant=(scroll as Node).find_child("SourceOriginalScrollContent",true,false) if is_instance_valid(scroll) else null
	if not content is Node2D:return _fail("source_forge_inventory_content_missing")
	var held: int=ceili(float(_entries.size())/float(SET_SLOTS.size()))
	_line_count=maxi(LINES,held)
	var pictures: int=0
	for line: int in held:
		var built: Dictionary=_build_line(content,line)
		if not built.get("ok",false):return built
		pictures+=int(built.pictures)
	# The ScrollView's drag area sits under its content (slot taps first).
	var area: Variant=scroll.get_meta("source_scroll").input_control() if scroll.has_meta("source_scroll") else null
	if area is Control and area.get_parent()!=null:area.get_parent().move_child(area,0)
	_grid=[content,_line_count]
	if _scroller!=null:_scroller.bind(content,FIRST_LINE.y,_line_count)
	_pending={"root":root.get_instance_id(),"content":content,"wait":2,"trees":_stage_trees}
	_await_frame()
	return {"ok":true,"lines":_line_count,"pictures":pictures}

func _build_line(content: Node2D, line: int) -> Dictionary:
	var spec: Dictionary=_line_spec(line)
	var row_out: Dictionary={}
	var built: Dictionary=_scene_of(SET,spec,row_out)
	if not built.get("ok",false):return built
	built.scene.position=FIRST_LINE+Vector2(0.0,LINE_PITCH*float(line))
	content.add_child(built.scene)
	_lines.append({"scene":built.scene,"out":row_out,"spec":spec})
	var pictures: int=0
	for index: int in range(SET_SLOTS.size()):
		var at: int=line*SET_SLOTS.size()+index
		if at>=_entries.size():break
		_forward_drag(built.scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Btn")
		var icon: Dictionary=_locate(built.scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Sp_IconSample")
		if icon.get("ok",false) and _show_item_icon(icon.player,icon.offset,_entry_picture(_entries[at])):pictures+=1
	return {"ok":true,"pictures":pictures}

func _await_frame() -> void:
	var tree: SceneTree=Engine.get_main_loop() as SceneTree
	if tree!=null and not tree.process_frame.is_connected(_next_frame):tree.process_frame.connect(_next_frame,CONNECT_ONE_SHOT)

## What the first frame of the window did not need: the scroller and the 제작
## rules (a worker reads them) and the empty grid lines, one per frame.
func _next_frame() -> void:
	if _pending.is_empty():return
	if not is_open() or _scene.get_instance_id()!=int(_pending.root) or not is_instance_valid(_pending.content):
		_pending={}
		return
	_pending.wait=int(_pending.wait)-1
	if int(_pending.wait)<=0:
		_ask(STORAGE)
		_ask(PRODUCTION)
		if _lines.size()<_line_count:
			var trees: Variant=_stage_trees
			_stage_trees=_pending.trees
			var built: Dictionary=_build_line(_pending.content,_lines.size())
			_stage_trees=trees
			if not built.get("ok",false):_line_count=_lines.size()
		if _lines.size()>=_line_count:
			_pending={}
			return
	_await_frame()

## Writes what a choice, a count or a finished action changed: the target, the
## material rows' texts, the marks and the counts. Another list of items (a tab, a
## used-up stack) builds the window again.
func _restage() -> Dictionary:
	if not is_open() or _line_count==0:return _stage()
	var keys: Array=_entries.map(func(entry: Dictionary) -> String:return entry.key)
	var before: Dictionary=_shown
	var next: Dictionary=_spec()
	if keys!=_entries.map(func(entry: Dictionary) -> String:return entry.key) or not _same_unbound(before,next) or not _apply_changed_bindings(_scene,_out,before,next):return _stage()
	for line: int in _lines.size():
		var spec: Dictionary=_line_spec(line)
		if not _apply_changed_bindings(_lines[line].scene,_lines[line].out,_lines[line].spec,spec):return _stage()
		_lines[line].spec=spec
	var trees: Variant=_stage_trees
	_stage_trees=_window_trees()
	var filled: Dictionary=_fill_craft_materials(_scene,_out) if page=="craft" else _fill_target(_scene,_out)
	_stage_trees=trees
	if not filled.get("ok",false):return filled
	last_result={"ok":true,"handled":true,"member":ROOT,"filled":{"ok":true,"weapons":_weapons.size(),"selected":selected,
		"materials":int(filled.get("rows",filled.get("materials",0))),"pictures":int(filled.get("pictures",0)),"lines":_line_count}}
	return last_result

func _forward_drag(root: Node2D, out: Dictionary, suffix: String) -> void:
	var located: Dictionary=_locate(root,out,suffix)
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	var button: Variant=node.get_meta("source_button",null) if is_instance_valid(node) and node.has_meta("source_button") else null
	var area: Variant=button.get("_input_area") if is_instance_valid(button) else null
	if area is Control:Router.connect_list_input(area,_grid_input)

static func _item_picture(item_class_id: int, title: String) -> Dictionary:
	if item_class_id<=0:return {"ok":false}
	return SourceImages.describe_item_class(item_class_id,title)

## --- Actions --------------------------------------------------------------------

## A slot of the right grid: a weapon is chosen, a material opens its information.
func _entry_pressed(index: int) -> Dictionary:
	if _grid_dragged():return {"ok":true,"ignored_after_drag":true}
	if index<0 or index>=_entries.size():return {"ok":true,"empty_slot":true}
	var entry: Dictionary=_entries[index]
	if int(entry.weapon)>=0:return _pressed(int(entry.weapon))
	return _open_item_info(int(entry.id))

func _toggle_skip() -> Dictionary:
	skip_result=not skip_result
	return _restage()

func _pressed(index: int) -> Dictionary:
	if _grid_dragged():return {"ok":true,"ignored_after_drag":true}
	if index<0 or index>=_weapons.size():return {"ok":true,"empty_slot":true}
	var row: Dictionary=_weapons[index]
	selected="" if str(row.uid)==selected else str(row.uid)
	if not selected.is_empty() and not bool(row.get("ok",false)):_message(str(row.get("reason","")) if not bool(row.get("honed",false)) else "이미 연마된 무기입니다")
	_keep_grid()
	return _restage()

func _set_bag_tab(tab: String) -> Dictionary:
	if not BAG_TABS.has(tab):return _fail("source_forge_window_tab_unknown")
	bag_tab=tab
	_scroller=null
	return _stage()

func select(uid: String) -> Dictionary:
	selected=uid
	return _stage()

func _clear() -> Dictionary:
	selected=""
	_keep_grid()
	return _restage()

func _material_info(item_class_id: int) -> Dictionary:
	# The cost row already shows owned / required. Use the same original
	# detail and second-tap close route as other Common_Slot rewards.
	var detail: Dictionary=_open_item_info(item_class_id)
	if detail.get("handled",false) or detail.get("ignored_after_drag",false):return detail
	_message("%s 보유 %s개" % [item_name(item_class_id),_number(owned(item_class_id))])
	return {"ok":true}

func _probability() -> Dictionary:
	var offer: Dictionary=quote(selected)
	var rule: Dictionary=offer.get("rule",{})
	if rule.is_empty():
		_message(str(offer.get("reason","연마 확률을 확인할 수 없습니다")))
		return {"ok":false}
	_message(WindowTexts.original_text(TEXT_CHANCE,WindowTexts.chance_value(float(rule.probability)*100.0/HONING.SCALE)))
	return {"ok":true}

func _craft_missing() -> Dictionary:
	if is_open() and _craft_pack() and not recipes().is_empty():return _show_page("craft")
	var host: Object=hud()
	var controller: Variant=host.get("original_main_ui_controller") if host!=null else null
	if host==null or not host.has_method("open_crafting"):
		_message("제작 창을 열 수 없습니다")
		return {"ok":false}
	close()
	host.call("open_crafting")
	var production: Variant=controller.production_window() if controller!=null and controller.has_method("production_window") else null
	if production==null or not production.is_open():return {"ok":false,"forge":false}
	var shown: Dictionary=production.show_forge()
	return {"ok":bool(shown.get("ok",false)),"forge":true,"recipes":int(shown.get("recipes",0))}

func _help() -> Dictionary:
	return _open_help(HELP)

## 연마: the service's quote, the HUD confirmation, then the attempt.
func _hone() -> Dictionary:
	if selected.is_empty():
		_message("연마할 무기를 고르세요")
		return {"ok":false}
	var offer: Dictionary=quote(selected)
	if not offer.get("ok",false):
		_message(str(offer.get("reason","연마할 수 없습니다")))
		return {"ok":false}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_forge_window_confirmation_unavailable")
	var uid: String=selected
	var weapon: String=str(_current().get("label","")).get_slice(" · 원본#",0)
	var gain: String="대미지 +%s%%" % WindowTexts.chance_value(float(offer.rule.get("damage_percent",0.0)))
	var epithet: String=str(offer.rule.get("epithet",{}).get("name",""))
	var ask: String=WindowTexts.original_text(TEXT_ASK,epithet).replace("{1}",gain)
	var body: String="\n".join([ask,WindowTexts.original_text(TEXT_LOSS),WindowTexts.original_text(TEXT_CHANCE,str(offer.get("percent","")).trim_suffix("%"))]).replace("\\n","\n")
	FeatureReview.request(owner,"대장간 연마",body,"연마",func(_count: int=1) -> void:
		var result: Dictionary=attempt(uid)
		var text: String=str(result.get("detail",result.get("reason","")))
		if result.get("ok",false):
			# Forge_Result shows the same sentence.
			if skip_result or not is_open():_message(WindowTexts.original_text(TEXT_SUCCESS if result.get("success",false) else TEXT_FAILURE))
			if owner.has_method("append_log"):owner.call("append_log",text)
		else:_message(text)
		if is_open():
			_keep_grid()
			_restage()
			if result.get("ok",false) and not skip_result:_show_result(uid,weapon,bool(result.get("success",false)),epithet+"\n"+gain))
	return {"ok":true,"existing_confirmation":true,"uid":uid}

## --- Forge_Result ------------------------------------------------------------------

func _show_result(uid: String, weapon: String, success: bool, option: String) -> Dictionary:
	_close_result()
	var spec: Dictionary={"Btn_Touch":{"activate":Callable(self,"_touch_result")},"Nd_Option/Label":{"role":"source_text","text":weapon+"\n"+option},
		"Fx_Message/Text_Item":{"role":"source_text","text":WindowTexts.original_text(TEXT_SUCCESS if success else TEXT_FAILURE)},"Fx_Start":{"exclude":true}}
	_slot_spec(spec,"Nd_Slot/Common_Slot/")
	_slot_spec(spec,"Common_Slot/")
	for name: String in ["Sp_Select","Text_Amount"]:spec["Common_Slot/"+name]={"visible":false}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(RESULT,spec,out)
	if not built.get("ok",false):return built
	_result=built.scene
	_scene.add_child(_result)
	_action_shown(false) # 화면을 터치하세요 stands there
	var icon: Dictionary=_locate(_result,out,"Common_Slot/Sp_IconSample")
	if icon.get("ok",false):_show_item_icon(icon.player,icon.offset,_item_picture(item_class(uid),weapon))
	var clip: String="Fx_Success" if success else "Fx_Fail"
	var shown: Node2D=_result
	shown.clip_finished.connect(func(_name: String) -> void:
		if is_instance_valid(shown) and is_same(shown,_result):shown.play(clip+"_Loop",true),CONNECT_ONE_SHOT)
	_result.play(clip,false)
	var message: Dictionary=_locate(_result,out,"Forge_Result_Message/Fx_Message")
	if message.get("ok",false):message.player.play("Fx_Message_On",false)
	return {"ok":true,"clip":clip}

func _action_shown(shown: bool) -> void:
	for suffix: String in ["Nd_Btn_Sharpen","Nd_Notice"]:
		var located: Dictionary=_locate(_scene,_out,suffix)
		if located.get("ok",false):located.player.set_bound_visible(located.offset,shown)

func _touch_result() -> Dictionary:
	preload("res://scripts/ui/touch_guard.gd").hold(hud())
	return _close_result()

func _close_result() -> Dictionary:
	if is_instance_valid(_result):
		_action_shown(true)
		_result.hide()
		_result.queue_free()
	_result=null
	return {"ok":true}

## The clip is modal: the HUD routes presses to it alone, and the back key
## closes it before the window (PROBABILITY_OWNERS in source_main_hud).
func probability_scene() -> Node2D:
	return _result if is_open() and is_instance_valid(_result) and not _result.is_queued_for_deletion() else null

func close_probability() -> bool:
	if probability_scene()==null:return false
	_close_result()
	return true

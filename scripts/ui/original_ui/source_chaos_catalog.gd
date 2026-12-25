extends RefCounted
## 523 Chaos and Order entry, physical Chaos materials and local trade.
const T=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const D=preload("res://scripts/resources/current523_definition_rows.gd")
const Identity=preload("res://scripts/ui/source523_item_identity.gd")
const CHOICE="UI/Refine/Refine_Popup_Select.csb"
const ROOT="UI/Alchemy/Alchemy_All.csb"
const ITEM="UI/Alchemy/Alchemy_Item.csb"
const CELL="UI/Alchemy/Alchemy_Slot.csb"
const INV="UI/Alchemy/Alchemy_Inventory.csb"
const PREFIX="Alchemy_Inventory/Nd_Inventory/ScrollView/Inventory_Slot_Set/Nd_Slot/"
const CAT="UI/Alchemy/Alchemy_Popup_Material.csb"
const SORT="UI/Alchemy/Alchemy_List_Sort.csb"
const SLOT="UI/Alchemy/Alchemy_Slot_Material.csb"
const RECORDS={
	CHOICE:[154873771,216520,"c64ee6f9f757a446cfec9a8a43b86df3774fd0572a9fb4490de905aabd3a231a"],
	ROOT:[590492,181266,"51d1e0f88c796f6faa78cfee419ff1347cb880f136accf1afef8ad87fd64e39a"],
	ITEM:[771789,146265,"de3e1011e90b1ab4a94c292df664c31b7eab6d7071f9fbeac1ae5ebd39f5afc1"],
	CELL:[1521032,40994,"6312b96288a4e09a0dae4722a1b487eea851883424de5bcafbc765247872d333"],
	INV:[1631002,64198,"f4a307aece8eff5b85071716f9d43d25e2f0c58a346e04a7be338b16e7af1383"],
	CAT:[3029654,28821,"63ece9a70157e884462caeb269be33799d275ae3d7f68ac72f46f652a7ba1a41"],
	SORT:[2985409,12508,"8ce26f32622c07d6113d5b10302f6aef8f8fb9a95ee2d7b418a7e02da08b3fb2"],
	SLOT:[3084590,13722,"9a82a2c21d2a37e11280dca4d3da28862bf9f6ebf1830e0550309e58311538bd"],
}

const PROB="UI/Alchemy/Alchemy_Popup_Probability.csb"
const LINE="UI/Alchemy/Alchemy_List_Probability.csb"
const ODDS_RECORDS={
	PROB:[3058519,26031,"121d52d4ff79f57ce6ec45cb649617e170cf3a0f6aded9e894b53b456e099e25"],
	LINE:[2948050,24094,"b068337140a1b767d83b8b64ad9f710a2b14f3dedde43e120833ab754b394086"],
	"UI/CommonUi/Common_Slot_Grade.csb":[2972181,13192,"5ad24392eb2fec121876d9f640cb12d698b2869765983145155fa80509f126c9"],
}
## The result sequence and the registered slot's light (optional: without them
## the result is told in words as before).
const Roulette=preload("res://scripts/ui/original_ui/source_alchemy_roulette.gd")
const ClipRest=preload("res://scripts/ui/original_ui/source_clip_rest.gd")
const EnchantWindow=preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
const HELP="UI/Alchemy/Alchemy_Tooltip_Help.csb"
const HELP_RECORDS={HELP:[3160922,76742,"f40c54d2c08b7dec1d985b61c8d206c1705e1ee4601fb7ae32726fc4cec2f194"]}
const HelpBox=preload("res://scripts/ui/original_ui/source_main_help_box.gd")
## The client's own sentences (UITextData_Korean).
const TEXT_CONFIRM=44304
const TEXT_ODDS=57203
const TABS={"all":"Btn_All","equip":"Btn_Equipment","consume":"Btn_Consume","etc":"Btn_Etc"}
## Slot rows of the 연금 재료 panel, filled or not.
const SLOT_ROWS=5
const REEL="UI/Alchemy/Alchemy_Roulette.csb"
const SLOT_FX="UI/Alchemy/Fx_Alchemy_Slot.csb"
const FX_RECORDS={
	REEL:[2511712,196371,"054af69e13af24b65501dfd7a279e5f866cc5d163bb37fbe006b478b318fb7fc"],
	SLOT_FX:[1562060,13318,"ac0fe1d4b9ca2f06dc1082df2cbfbfd5e43a8d50d18420ac6d9bae95299d4220"],
}
## The reel's six Sp_IconSample pictures (Icon_Dummy.png in the scene) are the
## items' own, as the pack declares for the same reel of Compose_Roulette.
const REEL_ICONS: Array[int]=[21204,19152,17272,15392,13512,11632]
## What the roulette covers (the 질서의 연금 window's own list).
const COVERED: Array[String]=["Alchemy_Item","Alchemy_Inventory","Btn_Alchemy","Label_Notice","Nd_TopMenu/Btn_Close"]
var roulette: RefCounted
var _reel: Node2D
var _won: String=""
var committing:=false
var _fx_ready:=false
var _help_ready:=false
var _help_box: RefCounted
var _tab:="all"
var _out: Dictionary={}
## What the page shows now: its scene, spec, listed items, slot rows and the
## registered items. {} for a page that is built again (after a result).
var _drawn: Dictionary={}
## The material just put on its slot: Fx_Registration plays once.
var _registered: String=""
const Trade=preload("res://scripts/refine523/chaos_trade523.gd")
const CELL_PATH="Alchemy_Item/Nd_Slot/Alchemy_Slot_%02d/Nd_Slot/Common_Slot/"
var _trade:=Trade.new()
var _selected: Array=[]
var _quote: Dictionary={}
var _odds_ready:=false
var _odds_open:=false
var _ticket:=0

const BASE=63
const CENTER=Vector2(600,-337.5)
const NOTICE="희귀 이상 2개 포함 장비 3~5개를 선택하세요."
var _host: WeakRef
var _tree: RefCounted
var _reads: Dictionary={}
var _groups: Dictionary={}
var _grade: int=0
var _line: int=0
var _rows: Array=[]
var _finger: int=-1
var _start: Vector2
var scene: Node2D
var popup: Node2D
var member: String=""
var pictures: int=0
var inventory_pictures: int=0
var _items: Array=[]
var _first: int=0

static func read_records(path: String, spans: Dictionary=RECORDS) -> Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return {}
	var result: Dictionary={}
	for key: String in spans:
		var span: Array=spans[key]
		if file.get_length()<int(span[0])+int(span[1]):return {}
		file.seek(span[0])
		var bytes:=file.get_buffer(span[1])
		var digest:=HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(bytes)
		if digest.finish().hex_encode()!=span[2]:return {}
		var record: Variant=JSON.parse_string(bytes.get_string_from_utf8())
		if not record is Dictionary or not record.get("nodeTree") is Dictionary:return {}
		result[key]=record
	return result

func present(host: RefCounted, parent: Node) -> bool:
	var selection:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if selection.is_empty():return false
	if host._pack.manifest.files.get(host.ALL,{}).get("sha256")!="af1b16c9b62ad335fd4d04c6b8d51fa09900ef361e5511db0da2854feef6051b":return false
	if host._pack.manifest.files.get(host.SLOT,{}).get("sha256")!="b0153e2324de4789e3a5f1d09030f370ed109583e893247656bee5affa3520d6":return false
	var records:=read_records(selection.get_base_dir().path_join("complete_pack/original_ui.json"))
	if records.is_empty():return false
	var odds:=read_records(selection.get_base_dir().path_join("complete_pack/original_ui.json"),ODDS_RECORDS)
	_odds_ready=not odds.is_empty()
	records.merge(odds)
	var effects:=read_records(selection.get_base_dir().path_join("complete_pack/original_ui.json"),FX_RECORDS)
	_fx_ready=not effects.is_empty()
	var external: Variant=host._pack.manifest.get("externally_bound_texture_nodes")
	if _fx_ready and external is Dictionary:external[REEL]=REEL_ICONS
	records.merge(effects)
	var help:=read_records(selection.get_base_dir().path_join("complete_pack/original_ui.json"),HELP_RECORDS)
	_help_ready=not help.is_empty() and host._pack.manifest.get("scenes",{}).has(HelpBox.LAYOUT)
	records.merge(help)
	var recipe:=D.row("AlchemyRecipeType",BASE)
	if recipe.get("Name")!="Base" or recipe.get("IsEnabled")!=true:return false
	_host=weakref(host)
	_tree=T.new(host._pack,host.MEMBER_SCOPES,true)
	for key: String in records:
		_reads["scene|"+str(host._pack.get_instance_id())+"|"+key]=records[key]
	var spec: Dictionary={
		"Nd_BtnSet/Btn_Alchemy":{"activate":_choose_chaos},
		"Nd_BtnSet/Btn_Refine":{"activate":_choose_order},
		"Sp_Event":{"exclude":true},"Fx_Glow":{"exclude":true},
		"Particle":{"exclude":true},"Particle_center":{"exclude":true}}
	var built: Dictionary=_tree.scene_of(CHOICE,spec,{},_reads)
	if not built.get("ok",false):return false
	scene=built.scene
	scene.position=CENTER
	scene.z_index=150
	parent.add_child(scene)
	member=CHOICE
	return true

func _choose_order() -> Dictionary:
	if member!=CHOICE:return {"ok":false}
	var host: RefCounted=_host.get_ref()
	var result: Dictionary=host.open(host._parent.get_ref(),host._world.get_ref())
	if result.get("ok",false):
		close()
		host.chaos=null
	else:host._hud.get_ref().show_message("질서의 연금 화면을 열 수 없습니다.")
	return result

func _choose_chaos() -> Dictionary:
	if member!=CHOICE:return {"ok":false}
	_items=_held(_host.get_ref()._world.get_ref())
	return _show_inventory(0)

func _show_inventory(first: int) -> Dictionary:
	_ticket+=1 # a question asked about the page before is over
	var host: RefCounted=_host.get_ref()
	var listed:=_listed()
	first=clampi(first,0,maxi(0,ceili(float(listed.size())/4.0)-SLOT_ROWS))
	var items:=listed.slice(first*4,(first+SLOT_ROWS)*4)
	var quote:=_trade.quote(host._world.get_ref(),_selected) if _odds_ready and _selected.size()>=3 else {}
	var valid: bool=quote.get("ok",false)
	var notice:=NOTICE
	if not _odds_ready:notice="재료 조회 전용 · 확률 화면을 확인할 수 없습니다."
	elif valid:notice=""
	elif not quote.is_empty():notice=quote.reason
	var spec: Dictionary={
		"Nd_Number/Label_Count":{"role":"source_text","text":str(_items.size())},
		"Nd_NoItem":{"visible":_items.is_empty()},
		"Btn_Help":{"activate":_help} if _help_ready else {"exclude":true},
		"Nd_TopMenu/Btn_Close":{"activate":host._close_requested},
		"Label_Notice":{"role":"source_text","text":notice,"visible":not notice.is_empty()},
		"Btn_Alchemy":{"activate":_review,"displaystate":valid},
		"Btn_Alchemy/Normal":{"visible":valid},
		"Btn_Alchemy/Normal/Label_Amount":{"role":"source_text","text":host._number(int(quote.get("gold_cost",0)))},
		"Btn_Alchemy/Normal/Fx_Active":{"exclude":true},
		"Btn_Alchemy/Disabled":{"visible":not valid},
		"Nd_Slot/Btn_Probability":{"activate":_odds,"visible":valid},
		"Nd_Slot/Btn_Material":{"activate":_catalog},
		"Sp_IconSample":{"role":"source_asset_slot","visible":false},
		"Sp_Select":{"visible":false},"Text_Amount":{"visible":false}}
	var selected: Array=[]
	for uid: String in _selected:
		for entry: Dictionary in _items:
			if entry.uid!=uid:continue
			selected.append(entry)
			break
	for index: int in Trade.SLOTS:
		var key:=CELL_PATH % (index+1)
		var level: int=selected[index].level if index<selected.size() else 0
		spec[key+"Btn"]={"activate":_inspect.bind(selected[index].uid) if index<selected.size() else host._empty_slot}
		spec[key+"Text_Amount"]={"role":"source_text","text":"+%d" % level,"visible":level>0}
		if _fx_ready:spec["Alchemy_Item/Nd_Slot/Alchemy_Slot_%02d/Fx_Alchemy_Slot" % (index+1)]={"visible":index<selected.size()}
	# Do not resolve the separate Law atlas or the recipe/event layer.
	for key: String in ["FullFrameType_Bless","Img_Bg_AlchemyBless","Nd_Spine","Nd_Spine_Front","Particle",
			"Fx_Alchemy_MagicBall","Fx_Alchemy_MagicBall_Bless","Alchemy_Roulette",
			"Fx_Alchemy_Item_Full","Alchemy_Slot_Recipe","Nd_Btn_Set","Nd_Recipe",
			"Nd_ButtonSet","Fx_Popup_RightBottom",
			"Fx_Popup_LeftUp","ToolTip","Fx_Slot_UnLock","Nd_Slot_Extension","Nd_Slot_Extension_Lock"]:
		spec[key]={"exclude":true}
	for name: String in TABS:
		spec["Tab/"+TABS[name]+"_On"]={"visible":name==_tab}
		spec["Tab/"+TABS[name]+"_Off"]={"visible":name!=_tab,"activate":_set_tab.bind(name)}
	# The beam and slot lights rest invisible until their clip plays.
	if not _fx_ready:
		for key: String in ["Nd_Fx","Fx_Alchemy_Slot","Fx_Inventory_Slot","Fx_Light","Sp_Frame_Light_01","Sp_Frame_Light_02","Alchemy_Item/Fx_Glow"]:spec[key]={"exclude":true}
	spec.merge(_cells(items,0,PREFIX),true)
	if _redraw(spec,items,selected):
		_quote=quote
		_first=first
		if _fx_ready:_play_slots()
		return {"ok":true}
	var out: Dictionary={}
	var rows: Array[Dictionary]=[]
	var built: Dictionary=_tree.scene_of(ROOT,spec,out,_reads)
	var duplicates: Dictionary=_tree.duplicate_paths.duplicate()
	if built.get("ok",false) and not _inventory(built.scene,out,items,rows):
		built.scene.free()
		return _unavailable()
	if not built.get("ok",false):
		host._hud.get_ref().show_message("혼돈의 연금 화면을 열 수 없습니다.")
		return built
	for i: int in range(selected.size()):
		var id: int=selected[i].id
		if not host._slot_picture(built.scene,out,(CELL_PATH % (i+1))+"Sp_IconSample",id,Identity.original_name(id)):
			built.scene.free()
			return _message("등록 장비를 확인할 수 없습니다.")
	_quote=quote
	var old:=scene
	scene=built.scene
	scene.position=CENTER
	scene.z_index=150
	old.get_parent().add_child(scene)
	old.hide()
	old.queue_free()
	_first=first
	member=ROOT
	_out=out
	_drawn={"scene":scene,"spec":spec,"items":items,"rows":rows,"slots":selected.map(func(entry: Dictionary) -> int:return entry.id),"lit":[],"duplicates":duplicates}
	if _fx_ready:_play_slots()
	return {"ok":true}

## Brings the page to the current selection by changing only what differs, so a
## tap builds no scene. False when other items are listed or the page cannot
## take a difference; _show_inventory then builds it.
func _redraw(spec: Dictionary, items: Array, selected: Array) -> bool:
	if _drawn.is_empty() or member!=ROOT or not is_instance_valid(scene) or _drawn.scene!=scene or _drawn.items!=items:return false
	if not EnchantWindow._apply(scene,_out,_drawn.spec,spec,_drawn.duplicates):return false
	_drawn.spec=spec
	for row: Dictionary in _drawn.rows:
		var wanted:=_further_cells(items,row.line)
		if not EnchantWindow._apply(row.scene,row.out,row.spec,wanted):return false
		row.spec=wanted
	for index: int in Trade.SLOTS:
		var id: int=selected[index].id if index<selected.size() else 0
		if id==(_drawn.slots[index] if index<_drawn.slots.size() else 0):continue
		var icon: String=(CELL_PATH % (index+1))+"Sp_IconSample"
		if not (_host.get_ref()._slot_picture(scene,_out,icon,id,Identity.original_name(id)) if id>0 else EnchantWindow._no_picture(scene,_out,icon)):return false
	_drawn.slots=selected.map(func(entry: Dictionary) -> int:return entry.id)
	return true

func _reduced_motion() -> bool:
	var world: Node=_host.get_ref()._world.get_ref()
	return bool(world.presentation_settings.get("reduced_motion",false))

func _project(suffix: String) -> Node:
	var found: Dictionary=T.locate(scene,_out,suffix)
	if not found.get("ok",false):return null
	var projected: Dictionary=found.player.project_player([found.offset])
	return projected.player if projected.get("ok",false) else null

## A slot whose material stays keeps its light; an emptied one goes dark.
func _play_slots() -> void:
	var fresh: String=_registered
	_registered=""
	for index: int in Trade.SLOTS:
		var uid: String=_selected[index] if index<_selected.size() else ""
		if uid==(_drawn.lit[index] if index<_drawn.lit.size() else ""):continue
		var path:="Alchemy_Item/Nd_Slot/Alchemy_Slot_%02d" % (index+1)
		var light: Node=_project(path+"/Fx_Alchemy_Slot")
		var player: Node=_project(path)
		if light!=null:ClipRest.rest(light)
		if player!=null:ClipRest.rest(player)
		if uid.is_empty() or _reduced_motion():continue
		if light!=null:ClipRest.play(light,"Fx_Loop",true)
		if player!=null and uid==fresh:ClipRest.play(player,"Fx_Registration",false)
	_drawn.lit=_selected.duplicate()

func _held(world: Node) -> Array:
	# ALCHEMY_TOOLTIP_HELP / PANEL_2 excludes locked and equipped copies
	# from the inventory only. Keep the full material reference list intact.
	var table: Dictionary={}
	for row: Dictionary in D.rows("AlchemyItem"):
		if row.get("RecipeTypeID")==BASE and row.get("IsRecipeItem")==false:
			table[int(row.ItemClassID)]=true
	var items: Array=[]
	for key: String in world.item_instances:
		var physical: Dictionary=world.item_instances[key]
		var id:=int(physical.get("record",{}).get("source_item_class_id",0))
		if not table.has(id) or physical.get("locked",false) or physical.get("equipped",false):continue
		var item_name:=str(physical.get("name",""))
		if world._item_locked(item_name,key) or world._item_locked(item_name) or world._is_instance_equipped(key):continue
		if not Identity.row(id).is_empty():items.append({"uid":key,"id":id,"level":int(physical.get("level",0))})
	return items

func _cells(items: Array, line: int, prefix: String) -> Dictionary:
	var spec: Dictionary={}
	for i: int in range(4):
		var n:=line*4+i
		var key:=prefix+"Slot_%d/" % (i+1)
		var level: int=items[n].level if n<items.size() else 0
		spec[key+"Text_Amount"]={"role":"source_text","visible":level>0,"text":"+%d" % level}
		if n<items.size():
			spec[key+"Btn"]={"activate":_inspect.bind(items[n].uid)}
			spec[key+"Sp_Select"]={"visible":_selected.has(items[n].uid)}
	return spec

## _cells of a line below the authored first one, a scene of its own.
func _further_cells(items: Array, line: int) -> Dictionary:
	var spec:=_cells(items,line,"Nd_Slot/")
	for k: String in ["Fx_Slot_UnLock","Nd_Slot_Extension","Nd_Slot_Extension_Lock"]:
		spec[k]={"exclude":true}
	spec["Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	spec["Sp_Select"]={"visible":false}
	return spec

func _inventory(page: Node2D, out: Dictionary, items: Array, rows: Array[Dictionary]) -> bool:
	var host: RefCounted=_host.get_ref()
	var found:=T.locate(page,out,"ScrollView/Inventory_Slot_Set")
	if not found.get("ok",false):return false
	var first: Node2D=found.player.source_nodes[found.offset]
	inventory_pictures=0
	var lines:=maxi(1,ceili(float(items.size())/4.0))
	for line: int in range(lines,SLOT_ROWS):
		if not host.blank_row(line,first,host.ROW_PITCH*line).ok:return false
	for line: int in lines:
		var row:=page
		var nodes:=out
		var path:=PREFIX
		if line>0:
			nodes={}
			path="Nd_Slot/"
			var spec:=_further_cells(items,line)
			var built: Dictionary=_tree.scene_of(host.SET,spec,nodes,_reads)
			if not built.get("ok",false):return false
			row=built.scene
			row.position=first.position+Vector2(0,host.ROW_PITCH*line)
			first.get_parent().add_child(row)
			rows.append({"scene":row,"out":nodes,"spec":spec,"line":line})
		for n: int in range(line*4,mini(line*4+4,items.size())):
			var id: int=items[n].id
			if host._slot_picture(row,nodes,path+"Slot_%d/Sp_IconSample" % (n%4+1),id,Identity.original_name(id)):
				inventory_pictures+=1
	return true

## The list of the current tab: every 연금 재료 is equipment.
func _listed() -> Array:
	return _items if _tab in ["all","equip"] else []

func _set_tab(tab: String) -> Dictionary:
	if member!=ROOT or is_instance_valid(popup):return {"ok":false}
	_tab=tab
	return _show_inventory(0)

func _help() -> Dictionary:
	var host: RefCounted=_host.get_ref()
	if _help_box==null:
		_help_box=HelpBox.new()
		_help_box.configure(host._pack,true)
		for key: String in _reads:
			if key.ends_with("|"+HELP):_help_box.extra_records[key]=_reads[key]
	return _help_box.open(scene.get_parent(),HELP)

static func _text(id: int) -> String:
	return str(D.row("UITextData_Korean",id).get("Description","")).replace("\r","").strip_edges()

func _inspect(uid: String) -> Dictionary:
	if member!=ROOT or is_instance_valid(popup):return {"ok":false}
	var prior:=_selected.duplicate()
	if _selected.has(uid):_selected.erase(uid)
	elif _selected.size()<Trade.SLOTS:
		_selected.append(uid)
		_registered=uid
	else:return _message("재료는 5개까지 선택할 수 있습니다.")
	var result:=_show_inventory(_first)
	if not result.ok:_selected=prior
	return result

func _message(text: String) -> Dictionary:
	_host.get_ref()._hud.get_ref().show_message(text)
	return {"ok":false,"reason":text}

func _review() -> Dictionary:
	if not _quote.get("ok",false) or is_instance_valid(popup):return {"ok":false}
	var hud: Node=_host.get_ref()._hud.get_ref()
	if hud.get_node_or_null("Root/TwilightConfirmation")!=null:return {"ok":false}
	_ticket+=1
	var dialog: Control=hud.confirm_source_action("",_text(TEXT_CONFIRM),"확인",_confirm.bind(_ticket,scene.get_instance_id()),true)
	return {"ok":is_instance_valid(dialog)}

func _confirm(_count: int, ticket: int, page: int) -> void:
	if ticket!=_ticket or not is_instance_valid(scene) or scene.get_instance_id()!=page or not scene.is_visible_in_tree():return
	_ticket+=1
	var world: Node=_host.get_ref()._world.get_ref()
	var pool: Array=_quote.get("pool",[])
	committing=true
	var result:=_trade.commit(world,_selected,_quote)
	committing=false
	_quote={}
	if result.ok and _fx_ready and _open_roulette(result.grant,pool):
		_items=_held(world)
		_selected.clear()
		return
	_items=_held(world)
	_selected.clear()
	if not _show_inventory(_first).ok:_host.get_ref()._close_requested()
	if result.ok:
		var name:=Identity.original_name(result.grant.item_class_id)
		_host.get_ref()._hud.get_ref().show_message("혼돈의 연금 · %s ×%d 획득" % [name,result.grant.amount])
	else:_message(result.reason)

## The saved result by the client's own sequence (source_alchemy_roulette.gd)
## over the page, which keeps the used materials for their beam.
func _open_roulette(grant: Dictionary, pool: Array) -> bool:
	var host: RefCounted=_host.get_ref()
	var show:=Roulette.new()
	var id:=int(grant.item_class_id)
	var enchant:=int(grant.get("enchant",0))
	_won="%s%s%s" % ["+%d " % enchant if enchant>0 else "",Identity.original_name(id)," ×%d" % int(grant.amount) if int(grant.amount)>1 else ""]
	var spec: Dictionary={"Panel_Touch/Bt_Touch":{"activate":show.touch},
		"Alchemy_Roulette_Message":{"exclude":true},"Fx_Item_Bless":{"exclude":true},"Fx_Item_Curse":{"exclude":true},
		"Text_Amount":{"visible":false},"Text_Inven_Enchant":{"visible":false},
		"Sp_IconSample":{"role":"source_asset_slot","visible":false},
		"Nd_ItemName/Label_Item":{"role":"source_text","text":_won},
		"Btn_Confirm":{"activate":_finish_roulette}}
	var keys: Dictionary={}
	var built: Dictionary=_tree.scene_of(REEL,spec,keys,_reads)
	if not built.get("ok",false):return false
	# Not world.rng: the picture draws nothing the game uses.
	var others: Array=pool.map(func(row: Dictionary) -> int:return int(row.ItemClassID))
	others.shuffle()
	var ids: Array[int]=Roulette.reel(id,others)
	for index: int in ids.size():host._slot_picture(built.scene,keys,"Nd_Item/Item_%d/Sp_IconSample" % index,ids[index],Identity.original_name(ids[index]))
	_reel=built.scene
	_reel.position=CENTER
	_reel.z_index=151
	scene.get_parent().add_child(_reel)
	roulette=show
	_drawn={} # the beam and the reel use the page up
	show.begin(_reel,keys,"","Roulette_Result_Loop",_project("Alchemy_Item"),_cover_page,_reduced_motion())
	return true

func _cover_page() -> void:
	for suffix: String in COVERED:
		var found: Dictionary=T.locate(scene,_out,suffix)
		if found.get("ok",false):found.player.source_nodes[found.offset].hide()

## 확인 on the settled result: back to the page without the used materials.
func _finish_roulette() -> Dictionary:
	if roulette==null:return {"ok":false}
	if not roulette.settled():return roulette.touch()
	preload("res://scripts/ui/touch_guard.gd").hold(_host.get_ref()._hud.get_ref())
	roulette=null
	_free_reel()
	var host: RefCounted=_host.get_ref()
	var text: String=_won
	if not _show_inventory(_first).ok:host._close_requested()
	host._hud.get_ref().show_message("혼돈의 연금 · %s 획득" % text)
	return {"ok":true}

func _free_reel() -> void:
	if is_instance_valid(_reel):
		_reel.hide()
		_reel.queue_free()
	_reel=null

## The scene whose buttons take touches now.
func input_scene() -> Node2D:
	if roulette!=null:return _reel
	if _help_box!=null and _help_box.is_open():return _help_box._scene
	return popup if is_instance_valid(popup) else scene

func _odds(line: int=0) -> Dictionary:
	if not _quote.get("ok",false):return {"ok":false}
	var out: Dictionary={}
	var host: RefCounted=_host.get_ref()
	var built: Dictionary=_tree.scene_of(PROB,{"Btn_Confirm":{"activate":dismiss},
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"Bg/Text_Title":{"role":"source_text","text":_text(TEXT_ODDS)}},out,_reads)
	if not built.get("ok",false):return _unavailable()
	var panel: Node2D=built.scene
	var list: Dictionary=host._preview_list(panel,out,"ListView",_tree,PROB,_reads)
	if list.is_empty():
		panel.free()
		return _unavailable()
	var pool: Array=_quote.pool
	var lines:=floori(list.size.y/float(_tree.row_panel(LINE,_reads).size[1]))
	line=clampi(line,0,maxi(0,ceili(pool.size()/5.0)-lines))
	var rows:=pool.slice(line*5,(line+lines)*5)
	var count:=0
	for n: int in range(ceili(rows.size()/5.0)):
		var spec: Dictionary={"Nd_Grade":{"exclude":true},"Sp_Select":{"visible":false},
			"Sp_IconSample":{"role":"source_asset_slot","visible":false}}
		var nodes: Dictionary={}
		for j: int in range(5):
			var key: String="Panel/Panel_%d/" % (j+1)
			var idx:=5*n+j
			if idx>=rows.size():
				spec[key.trim_suffix("/")]={"exclude":true}
				continue
			var row: Dictionary=rows[idx]
			var slot:=key+"Inventory_Slot/CommonSlot/"
			spec[slot+"Btn"]={"activate":_identify.bind(int(row.ItemClassID))}
			spec[slot+"Text_Amount"]={"role":"source_text","visible":row.Amount>1,"text":str(int(row.Amount))}
			spec[key+"Label_Probability"]={"role":"source_text","text":"%.5f%%" % (int(row.Probability)/100000.0)}
		var row_scene: Dictionary=_tree.scene_of(LINE,spec,nodes,_reads)
		if not row_scene.get("ok",false):
			panel.free()
			return _unavailable()
		_tree.add_row(list.content,LINE,row_scene.scene,n,list.size,0.0,_reads)
		for j: int in range(mini(5,rows.size()-5*n)):
			var id:=int(rows[5*n+j].ItemClassID)
			if host._slot_picture(row_scene.scene,nodes,"Panel/Panel_%d/Inventory_Slot/CommonSlot/Sp_IconSample" % (j+1),id,Identity.original_name(id)):count+=1
	dismiss()
	popup=panel
	scene.add_child(panel)
	panel.z_index=1
	_odds_open=true
	_line=line
	_rows=rows.map(func(r: Dictionary) -> int:return int(r.ItemClassID))
	pictures=count
	return {"ok":true}

func _catalog() -> Dictionary:
	if member!=ROOT or is_instance_valid(popup):return {"ok":false}
	if _groups.is_empty():
		var groups: Dictionary={0:[]}
		for row: Dictionary in D.rows("AlchemyItem"):
			if row.get("RecipeTypeID")!=BASE or row.get("IsRecipeItem")!=false:continue
			var id:=int(row.get("ItemClassID",0))
			var grade:=int(Identity.row(id).get("GradeID",0))
			if grade<=0:continue
			if not groups.has(grade):groups[grade]=[]
			groups[grade].append(id)
			groups[0].append(id)
		_groups=groups
	if _groups[0].is_empty():return _unavailable()
	return _display(0,0)

func _unavailable() -> Dictionary:
	_host.get_ref()._hud.get_ref().show_message("연금 재료 목록을 열 수 없습니다.")
	return {"ok":false}

func _display(grade: int, line: int=0) -> Dictionary:
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(CAT,{"Btn_Confirm":{"activate":dismiss},
		"Bg/Text_Title":{"role":"source_text","text":"연금 재료 목록"}},out,_reads)
	if not built.get("ok",false):return _unavailable()
	var panel: Node2D=built.scene
	var host: RefCounted=_host.get_ref()
	var list: Dictionary=host._preview_list(panel,out,"ListView",_tree,CAT,_reads)
	var filters: Dictionary=host._preview_list(panel,out,"ListView_Sort",_tree,CAT,_reads)
	if list.is_empty() or filters.is_empty():
		panel.free()
		return _unavailable()
	var keys:=_groups.keys()
	keys.sort()
	for n: int in range(keys.size()):
		var key: int=keys[n]
		var desc:=int(D.row("Grade",key).get("DescID",0))
		var name: String="전체" if key==0 else str(D.row("DescData_Korean",desc).get("Description",""))
		var spec: Dictionary={}
		for state: String in ["Btn_Normal","Btn_Pressed"]:
			spec[state]={"visible":(state=="Btn_Pressed")==(key==grade),"activate":_display.bind(key)}
			spec[state+"/Label"]={"role":"source_text","text":name}
		var row: Dictionary=_tree.scene_of(SORT,spec,{},_reads)
		if not row.get("ok",false):
			panel.free()
			return _unavailable()
		_tree.add_row(filters.content,SORT,row.scene,n,filters.size,0.0,_reads)
	var size: Array=_tree.row_panel(SLOT,_reads).size
	var columns:=floori(list.size.x/float(size[0]))
	var lines:=floori(list.size.y/float(size[1]))
	var ids: Array=_groups[grade]
	line=clampi(line,0,maxi(0,ceili(float(ids.size())/columns)-lines))
	var rows: Array=ids.slice(line*columns,(line+lines)*columns)
	var count:=0
	for n: int in range(rows.size()):
		var slot_out: Dictionary={}
		var slot: Dictionary=_tree.scene_of(SLOT,{"Nd_Grade":{"exclude":true},
			"CommonSlot/Sp_IconSample":{"role":"source_asset_slot","visible":false},
			"CommonSlot/Sp_Select":{"visible":false},"CommonSlot/Text_Amount":{"visible":false},
			"CommonSlot/Btn":{"activate":_identify.bind(rows[n])}},slot_out,_reads)
		if not slot.get("ok",false):
			panel.free()
			return _unavailable()
		_tree.add_row(list.content,SLOT,slot.scene,floori(float(n)/columns),list.size,0.0,_reads)
		slot.scene.position.x+=float(size[0])*(float(n%columns)-float(columns-1)*0.5)
		if host._slot_picture(slot.scene,slot_out,"CommonSlot/Sp_IconSample",rows[n],Identity.original_name(rows[n])):count+=1
	panel.set_bound_text(4060,"연금 재료 목록  %d~%d / %d" % [line*columns+1,line*columns+rows.size(),ids.size()])
	dismiss()
	popup=panel
	scene.add_child(panel)
	panel.z_index=1
	_grade=grade
	_line=line
	_rows=rows
	pictures=count
	return {"ok":true}

func _identify(id: int) -> Dictionary:
	if not is_instance_valid(popup) or not _rows.has(id):return {"ok":false}
	return popup.set_bound_text(3948 if _odds_open else 4060,Identity.original_name(id))

func gesture(event: InputEvent) -> bool:
	if not event is InputEventScreenTouch or roulette!=null or (_help_box!=null and _help_box.is_open()):return false
	var local: Vector2=scene.get_global_transform_with_canvas().affine_inverse()*event.position
	if event.pressed:
		if member==CHOICE and (absf(local.x)>350 or absf(local.y)>250):
			_host.get_ref()._close_requested()
			return true
		var viewport_rect:=Rect2(-148,-152,524,325) if is_instance_valid(popup) else Rect2(251,-224,310,393)
		if _odds_open:viewport_rect=Rect2(-400,-148,800,324)
		if member==ROOT and _finger<0 and viewport_rect.has_point(local):
			_start=local
			_finger=event.index
	elif _finger==event.index:
		_finger=-1
		if not event.canceled and absf(local.y-_start.y)>37:
			var steps:=clampi(roundi((_start.y-local.y)/74.0),-4,4)
			if _odds_open:_odds(_line+steps)
			elif is_instance_valid(popup):_display(_grade,_line+steps)
			elif _listed().size()>SLOT_ROWS*4:_show_inventory(_first+steps)
			return true
	return false

func dismiss() -> Dictionary:
	if _help_box!=null and _help_box.is_open():return _help_box.close()
	if not is_instance_valid(popup):return {"ok":true,"closed":false}
	popup.hide()
	popup.queue_free()
	popup=null
	_odds_open=false
	_finger=-1
	return {"ok":true,"closed":true}

func close() -> void:
	if _help_box!=null:_help_box.close()
	dismiss()
	roulette=null
	_free_reel()
	if is_instance_valid(scene):
		scene.hide()
		scene.queue_free()
		scene=null

func skippable() -> bool:
	return roulette!=null and not roulette.settled()

func skip_presentation() -> bool:
	roulette.skip()
	return true

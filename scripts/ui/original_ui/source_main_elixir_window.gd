extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## What the two pages of the original 523 엘릭서 window (Elixir_All) share:
## 스탯 (source_main_stat_window.gd) and 능력치 (source_main_half_elixir_window.gd).
## - the 능력치 panel on the right (Nd_Info_Elixir, one Elixir_StatInfo_Detail_List
##   card per stat) and behind 엘릭서 현황 the 달성률 / 사용 최댓값 panel;
## - the 엘릭서 복용 popup (Elixir_Popup_ItemSet, one row per held elixir);
## - the 엘릭서 제조 tab (source_main_elixir_recipe_page.gd) in the same window.
## The row scenes missing in the main UI pack are read from the installed
## complete manifest (source_extended_scene_pack.gd). Without them the window
## opens with only the parts the main pack draws.
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const RecipePage=preload("res://scripts/ui/original_ui/source_main_elixir_recipe_page.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const RadialFill=preload("res://scripts/ui/original_ui/source_radial_fill.gd")
const HalfView=preload("res://scripts/growth/half_elixir_view.gd")
const ROOT="UI/Elixir/Elixir_All.csb"
const TAB="UI/Elixir/Elixir_List_Button.csb"
const INFO="Nd_Info_Set/Nd_Info_Elixir/"
const ACHIEVED="Nd_Info_Set/Nd_Info_Achievement/"
const GROUP_ROW="UI/Elixir/Elixir_StatInfo_Detail_List.csb"
const DETAIL_ROW="UI/Elixir/Elixir_StatInfo_Detail_Text.csb"
const ACHIEVED_ROW="UI/Elixir/Elixir_StatInfo_Detail_Text_Achievement.csb"
const TAKE="UI/Elixir/Elixir_Popup_ItemSet.csb"
const TAKE_ROW="UI/Elixir/Elixir_Popup_ItemSet_List.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	TAKE_ROW:[81177540,21789,"9e4fb54ef5897cdb457b8db7cbeff2a6b119026fb0dcdbb648557a3a9876d53b"],
	GROUP_ROW:[81460581,13785,"fc8ea9b2d399ba427a6c0eb02db2faa2f5f56dd22dd2d861d40ccd7e1593c08d"],
	DETAIL_ROW:[81474411,8233,"17b9971310842e2a22d9c8937246cede12c2b733a158e160efd55c2feaa40d27"],
	ACHIEVED_ROW:[81486828,5466,"e2b30ab2aa68f9c5bea5081458d790c60e8ab932e49197cde441fc35da1c302f"]}
## The cards of the right panel, as the character window groups the same values
## (status_detail_sheet.gd ATTRIBUTES); every other value is in the last card.
const GROUPS: Array=[["STR",["근거리 대미지","근거리 명중"]],["DEX",["원거리 대미지","원거리 명중","AC","ER"]],
	["CON",["최대 소지 무게","물약 HP 회복"]],["INT",["마법 대미지","마법 명중","MP 소모 감소"]],["WIS",["MR","MP 회복(틱)"]]]
const BASE_STATS: Array[String]=["STR","DEX","CON","INT","WIS","CHA"]
const SHOWN_NAMES: Dictionary={"AC":"물리 방어력(AC)","ER":"원거리 회피력(ER)","MR":"마법 방어력(MR)","DG":"근거리 회피력(DG)"}
## A staged value is green (the original help pictures, HelpBox_Elixir 1-2).
const STAGED_COLOR: Array=[72,184,72]
var _panel: String="stats"
var _info_rows: Dictionary={}
var _take: Dictionary={}
var _recipe: RefCounted

static var _shared_pack: WeakRef
static var _shared_base: int=0

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	var configured: Dictionary=super.configure(pack,hud_node)
	if configured.get("ok",false):
		# Both pages read one overlay of the open pack.
		var kept: Variant=_shared_pack.get_ref() if _shared_pack!=null and _shared_base==pack.get_instance_id() else null
		var wider: RefCounted=kept if kept!=null else ExtendedPack.over(pack,SPANS)
		if wider!=null:
			_shared_pack=weakref(wider)
			_shared_base=pack.get_instance_id()
			_pack=wider
	return configured

func _root_member() -> String:
	return ROOT

func _extended() -> bool:
	return _pack!=null and _pack.manifest.get("scenes",{}).has(GROUP_ROW)

func close() -> void:
	_panel="stats"
	_info_rows={}
	_take={}
	if _recipe!=null:_recipe.close()
	_recipe=null
	super.close()

func _stage() -> Dictionary:
	# The popup and the 제조 page hang on the scene that this build replaces.
	_take={}
	var recipe: RefCounted=_recipe
	_recipe=null
	var result: Dictionary=super._stage()
	if result.get("ok",false) and recipe!=null and recipe.is_open():_open_recipe(recipe.selected())
	return result

## The nodes both pages bind the same way.
func _shared_spec() -> Dictionary:
	var stats: bool=_panel=="stats"
	return {"Nd_TopMenu/Btn_Close":{"activate":Callable(self,"_close_requested")},
		"Btn_Help":{"activate":Callable(self,"_help")},
		"Nd_Tab/Btn_Elixir_On":{"visible":true},
		"Nd_Tab/Btn_Elixir_Off":{"visible":false,"activate":Callable(self,"_leave_recipe")},
		"Nd_Tab/Btn_ElixirProduction_On":{"visible":false},
		"Nd_Tab/Btn_ElixirProduction_Off":production_tab(world()),
		"Elixir_Tab_StatInfo":{"visible":true},
		"Elixir_Tab_Recipe":{"exclude":true},
		"Elixir_Popup_ItemSet":{"exclude":true},
		"Nd_Info_Set":{"visible":_extended()},
		"Nd_Info_Set/Nd_Info_Elixir":{"visible":stats},
		INFO+"Btn_Achievement":{"activate":Callable(self,"_show_panel").bind("achieved")},
		"Nd_Info_Set/Nd_Info_Achievement":{"visible":not stats},
		ACHIEVED+"Btn_Achievement":{"activate":Callable(self,"_show_panel").bind("stats")},
		ACHIEVED+"Nd_Title/Btn_Achievement_On":{"visible":_panel!="most"},
		ACHIEVED+"Nd_Title/Btn_Achievement_Off":{"visible":_panel=="most","activate":Callable(self,"_show_panel").bind("achieved")},
		ACHIEVED+"Nd_Title/Btn_Max_On":{"visible":_panel=="most"},
		ACHIEVED+"Nd_Title/Btn_Max_Off":{"visible":_panel!="most","activate":Callable(self,"_show_panel").bind("most")},
		ACHIEVED+"Panel_Condition/Nd_Elixir_Complete/Text_Num":{"role":"source_text","text":""}}

## The left tabs 스 탯 / 능력치.
func _page_tabs(root: Node2D, out: Dictionary, half: bool, new_mark: bool=false) -> Dictionary:
	var rows: Array=[]
	for index: int in 2:
		var on: bool=half==(index==1)
		var text: Dictionary={"role":"source_text","text":"능력치" if index==1 else "스 탯"}
		rows.append({"member":TAB,"spec":{"Panel/Btn_Normal":{"visible":not on,"activate":Callable(self,"_route").bind("open_half_elixir" if index==1 else "open_stat_distribution")},
			"Panel/Btn_Pressed":{"visible":on,"activate":Callable(self,"_ignore")},"Panel/Icon_New":{"visible":index==0 and new_mark},
			"Btn_Normal/Label_Normal":text,"Btn_Pressed/Label_Pressed":text.duplicate()}})
	return _fill_list(root,out,"Elixir_Tab_StatInfo/Nd_Tab/ListView_Elixir",rows)

## --- The right panel --------------------------------------------------------

## Switches 능력치 / 달성률 / 사용 최댓값 without building the window again.
func _show_panel(panel: String) -> Dictionary:
	if panel==_panel or not is_open():return {"ok":true,"changed":false}
	var before: Dictionary=_shared_spec()
	var old: String=_panel
	_panel=panel
	if not _apply_changed_bindings(_scene,_out,before,_shared_spec()):
		_panel=old
		return _fail("source_elixir_panel_missing")
	if panel!="stats":
		var filled: Dictionary=_fill_achieved(_scene,_out)
		if not filled.get("ok",false):return filled
	return {"ok":true,"panel":panel}

## {label: value} now and with the staged points; pages override this.
func _sheets() -> Array[Dictionary]:
	var owner: Object=world()
	var now: Dictionary=owner.investment_sheet({}) if owner!=null and owner.has_method("investment_sheet") else {}
	return [now,now]

func _detail_spec(label: String, now: Dictionary, next: Dictionary) -> Dictionary:
	var value: int=int(next.get(label,0))
	var delta: int=value-int(now.get(label,0))
	var unit: String="%" if label.ends_with("내성") or label in ["물약 HP 회복","MP 소모 감소"] else ""
	var spec: Dictionary={"Text_Stat":{"role":"source_text","text":str(SHOWN_NAMES.get(label,label))},
		"Text_Value_Modify":{"role":"source_text","visible":delta!=0,"text":("%+d" % delta)+unit},
		"Text_Value":{"role":"source_text","text":str(value)+unit},"Text_Value_1":{"exclude":true}}
	if delta!=0:spec["Text_Value"]["color"]=STAGED_COLOR
	return spec

func _fill_info(root: Node2D, out: Dictionary) -> Dictionary:
	_info_rows={}
	if not _extended():return {"ok":true}
	var sheets: Array[Dictionary]=_sheets()
	var left: Array=[]
	for label: String in sheets[1]:
		if not label in BASE_STATS:left.append(label)
	var cards: Array=[]
	for group: Array in GROUPS:
		var labels: Array=[]
		for label: String in group[1]:
			if left.has(label):
				labels.append(label)
				left.erase(label)
		if not labels.is_empty():cards.append([group[0],labels])
	if not left.is_empty():cards.append(["기타",left])
	var list: Dictionary=_list(root,out,INFO+"ListView_Stat")
	if not list.get("ok",false):return list
	var y: float=(list.size as Vector2).y
	var row_size: Vector2=_row_geometry(DETAIL_ROW).size
	for card: Array in cards:
		var member: String=_card_member((card[1] as Array).size(),row_size.y)
		var card_out: Dictionary={}
		var built: Dictionary=_scene_of(member,{"Nd_Title/Label_Title":{"role":"source_text","text":card[0]}},card_out,str(list.key))
		if not built.get("ok",false):return built
		var geometry: Dictionary=_row_geometry(member)
		_place(list.content,built.scene,geometry,Vector2(0.0,y-(geometry.size as Vector2).y))
		_forward_row_drags(built.scene,str(list.key))
		var inner: Dictionary=_list(built.scene,card_out,"Panel/ListView")
		if not inner.get("ok",false):return inner
		var at: float=(inner.size as Vector2).y
		for label: String in card[1]:
			var row_out: Dictionary={}
			var spec: Dictionary=_detail_spec(label,sheets[0],sheets[1])
			var row: Dictionary=_scene_of(DETAIL_ROW,spec,row_out,str(list.key))
			if not row.get("ok",false):return row
			at-=row_size.y
			_place(inner.content,row.scene,_row_geometry(DETAIL_ROW),Vector2(0.0,at))
			_info_rows[label]={"scene":row.scene,"out":row_out,"spec":spec}
		y-=(geometry.size as Vector2).y+4.0
	_scrolls[str(list.key)]={"content":list.content,"min":minf(0.0,y+4.0),"value":0.0}
	return {"ok":true,"cards":cards.size()}

## The card for `lines` values. The authored one holds one line; the client
## makes its panel, background and ListView one text line taller per value.
func _card_member(lines: int, line_height: float) -> String:
	if lines<=1:return GROUP_ROW
	var member: String=GROUP_ROW+"#"+str(lines)
	if _pack.manifest.scenes.has(member):return member
	var record: Dictionary=_pack.scene(GROUP_ROW)
	var grow: float=line_height*float(lines-1)
	var panel: Dictionary=record.nodeTree.children[0]
	for node: Dictionary in [panel]+panel.children:
		var widget: Dictionary=node.options.get("widgetOptions",node.options.get("nodeOptions",{}))
		if node!=panel:widget.position[1]+=grow
		if node.classname=="SingleNode":continue
		widget.size[1]+=grow
		if node.classname=="ImageView":node.options.scale9Size[1]+=grow
	_pack._extra[member]=record
	_pack.manifest.scenes[member]=record
	return member

## Writes only the values that a staged point changed.
func _update_info() -> void:
	if _info_rows.is_empty() or _panel!="stats":return
	var sheets: Array[Dictionary]=_sheets()
	for label: String in _info_rows:
		var row: Dictionary=_info_rows[label]
		_update_row(row,_detail_spec(label,sheets[0],sheets[1]))

## Writes the changed texts, visibilities and colours of one kept row.
func _update_row(row: Dictionary, spec: Dictionary) -> bool:
	var before: Dictionary=row.spec
	if spec==before:return true
	row.spec=spec
	if not is_instance_valid(row.scene) or not _apply_changed_bindings(row.scene,row.out,before,spec):return false
	for suffix: String in spec:
		var had: Variant=(before.get(suffix,{}) as Dictionary).get("color")
		var has: Variant=(spec[suffix] as Dictionary).get("color")
		if had==has:continue
		var located: Dictionary=_locate(row.scene,row.out,suffix)
		if located.get("ok",false):located.player.set_bound_color(located.offset,has if has is Array else [])
	return true

## [[label, points in, most points], ...] of the 달성률 panel.
func _achieved_rows() -> Array:
	var runtime: Variant=world().get("half_elixir") if world()!=null else null
	var rows: Array=[]
	if runtime==null or runtime.source==null or not runtime.source.pairs.has(runtime.state.context):return rows
	var selected: Dictionary=runtime.source.profile(runtime.state.context)
	for id: String in half_ids(selected):
		rows.append([half_label(selected[id]),int(runtime.state.allocations.get(id,0))*int(selected[id].raw.Cost),int(runtime.source.cap(id,int(runtime.state.extension)))])
	return rows

static func half_ids(selected: Dictionary) -> Array:
	var ids: Array=selected.keys()
	ids.sort_custom(func(a: String,b: String) -> bool:return int(a)<int(b))
	return ids

## "스턴 내성", as the original panel writes a resistance with its target.
static func half_label(rule: Dictionary) -> String:
	var target: String=HalfView.target_label(str(rule.target)) if not str(rule.target).is_empty() else ""
	return (target+" " if not target.is_empty() else "")+str(rule.label)

func _fill_achieved(root: Node2D, out: Dictionary) -> Dictionary:
	var list: Dictionary=_list(root,out,ACHIEVED+"ListView_Stat")
	if not list.get("ok",false):return list
	for old: Node in (list.content as Node).get_children():
		old.hide()
		old.queue_free()
	var rows: Array=[]
	var into: int=0
	var most: int=0
	for row: Array in _achieved_rows():
		into+=int(row[1])
		most+=int(row[2])
		rows.append({"member":ACHIEVED_ROW,"spec":{"Panel_Text/Text_Stat":{"role":"source_text","text":row[0]},
			"Panel_Text/Text_Value_1":{"role":"source_text","text":str(row[2]) if _panel=="most" else "%d / %d" % [row[1],row[2]]}}})
	var share: Dictionary=_locate(root,out,ACHIEVED+"Panel_Condition/Nd_Elixir_Complete/Text_Num")
	if share.get("ok",false):share.player.set_bound_text(share.offset,"%d%%" % (100*into/maxi(1,most)))
	var ring: Dictionary=_locate(root,out,ACHIEVED+"Panel_Condition/Nd_Elixir_Complete/Graph_Complete")
	var graph: Variant=ring.player.source_nodes.get(ring.offset) if ring.get("ok",false) else null
	if graph is Node and graph.has_meta("source_sprite"):
		var sprite: Sprite2D=graph.get_meta("source_sprite")
		RadialFill.apply(sprite,float(into)/float(maxi(1,most)))
		var rgba: Array=graph.get_meta("source_rgba",[255,255,255,255])
		sprite.self_modulate=Color8(int(rgba[0]),int(rgba[1]),int(rgba[2]),int(rgba[3]))
	return _fill_list(root,out,ACHIEVED+"ListView_Stat",rows)

## --- 엘릭서 복용 ------------------------------------------------------------

## Held elixirs of this page: [{id, name, held, all, use: Callable(count)}].
func _take_rows() -> Array:
	return []

func _toggle_take() -> Dictionary:
	if not _take.is_empty():return _close_take()
	if not is_open() or not _extended():return {"ok":false,"code":"source_elixir_take_popup_missing"}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(TAKE,{"Btn_Touchable":{"activate":Callable(self,"_close_take")}},out)
	if not built.get("ok",false):return built
	var filled: Dictionary=_fill_take(built.scene,out)
	if not filled.get("ok",false):
		(built.scene as Node).free()
		return filled
	(built.scene as Node2D).seek_frame(25.0) # the end of its clip "On"
	_scene.add_child(built.scene)
	_take={"scene":built.scene,"out":out,"rows":filled.rows}
	return {"ok":true,"popup":"take","rows":(filled.rows as Array).size()}

func _fill_take(scene: Node2D, out: Dictionary) -> Dictionary:
	var rows: Array=[]
	for entry: Dictionary in _take_rows():rows.append({"member":TAKE_ROW,"spec":_take_spec(entry),"entry":entry})
	var listed: Dictionary=_fill_list(scene,out,"Panel_Elixir/ListView",rows)
	if not listed.get("ok",false):return listed
	var kept: Array=[]
	for index: int in rows.size():
		kept.append({"scene":listed.scenes[index],"out":listed.outs[index],"spec":rows[index].spec,"id":rows[index].entry.id})
		var icon: Dictionary=_locate(listed.scenes[index],listed.outs[index],"Common_Slot/Sp_IconSample")
		if icon.get("ok",false):_show_item_icon(icon.player,int(icon.offset),SourceImages.describe_item_class(int(rows[index].entry.id),str(rows[index].entry.name)))
	return {"ok":true,"rows":kept}

func _take_spec(entry: Dictionary) -> Dictionary:
	var spec: Dictionary={"Panel/Label_Name":{"role":"source_text","text":entry.name},
		"Panel/Label_Amount":{"role":"source_text","text":_number(int(entry.held))},
		"Common_Slot/Sp_IconSample":{"role":"source_asset_slot","visible":false},
		"Common_Slot/Btn":{"activate":Callable(self,"_open_item_info").bind(int(entry.id))}}
	for pair: Array in [["Btn_Item",1],["Btn_AllItem",int(entry.all)]]:
		var active: bool=int(entry.held)>0 and int(pair[1])>0
		spec["Panel/"+pair[0]]={"visible":pair[0]=="Btn_Item" or bool(entry.get("many",true)),"activate":Callable(self,"_take_pressed").bind(int(entry.id),pair[0]=="Btn_AllItem")}
		spec["Panel/"+pair[0]+"/Normal"]={"visible":active}
		spec["Panel/"+pair[0]+"/Disabled"]={"visible":not active}
	return spec

func _take_pressed(id: int, every: bool) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	for entry: Dictionary in _take_rows():
		if int(entry.id)!=id:continue
		return (entry.use as Callable).call(int(entry.all) if every else 1)
	return {"ok":false,"code":"source_elixir_not_held"}

## The popup's counts after a dose; a used-up elixir leaves its row at 0.
func _update_take() -> void:
	if _take.is_empty():return
	var entries: Dictionary={}
	for entry: Dictionary in _take_rows():entries[int(entry.id)]=entry
	for row: Dictionary in _take.rows:
		var spent: Dictionary={"id":row.id,"name":(row.spec["Panel/Label_Name"] as Dictionary).text,"held":0,"all":0,"many":(row.spec["Panel/Btn_AllItem"] as Dictionary).visible}
		_update_row(row,_take_spec(entries.get(int(row.id),spent)))

func _close_take() -> Dictionary:
	var scene: Variant=_take.get("scene")
	_take={}
	if is_instance_valid(scene):
		(scene as Node2D).hide()
		(scene as Node).queue_free()
	return {"ok":true,"popup":""}

## --- 엘릭서 제조 ------------------------------------------------------------
## The original ElixirCraft rows name the ItemCraft recipes of the tab, by
## Priority. Materials, chances and the craft are the existing crafting owner's.
const SOURCE_ROWS=preload("res://scripts/resources/current523_definition_rows.gd")

static func elixir_recipe_ids(owner: Object) -> Array[String]:
	var found: Array[String]=[]
	var crafting: Variant=owner.get("crafting") if owner!=null else null
	var recipes: Variant=crafting.get("recipes") if crafting is Object else null
	if not recipes is Dictionary:return found
	var rows: Array[Dictionary]=SOURCE_ROWS.rows("ElixirCraft")
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return int(a.get("Priority",0))<int(b.get("Priority",0)))
	for row: Dictionary in rows:
		for recipe_id: Variant in recipes:
			var recipe: Variant=recipes[recipe_id]
			if recipe is Dictionary and int(recipe.get("source_craft_id",-1))==int(row.get("ItemCraftID",0)) and not found.has(str(recipe_id)):found.append(str(recipe_id))
	return found

## The Off tab is shown (and tappable) only when an elixir recipe exists.
func production_tab(owner: Object) -> Dictionary:
	return {"visible":not elixir_recipe_ids(owner).is_empty(),"activate":Callable(self,"_production_requested")}

func _production_requested() -> Dictionary:
	var ids: Array[String]=elixir_recipe_ids(world())
	if ids.is_empty() or not is_open():
		_message("엘릭서 제조식을 찾을 수 없습니다")
		return {"ok":false}
	_close_take()
	return _open_recipe("")

## Shows the 제조 page over the hidden 엘릭서 page of the same window.
func _open_recipe(selected: String) -> Dictionary:
	var page: RefCounted=RecipePage.new()
	var opened: Dictionary=page.open_page(self,_scene,elixir_recipe_ids(world()),selected)
	if not opened.get("ok",false):
		_message("엘릭서 제조식을 찾을 수 없습니다")
		return opened
	_recipe=page
	_recipe_shown(true)
	return {"ok":true,"recipe_id":page.selected()}

func crafts_in_place() -> bool:
	return _recipe!=null and _recipe.is_open()

func _leave_recipe() -> Dictionary:
	if _recipe!=null:_recipe.close()
	_recipe=null
	_recipe_shown(false)
	return {"ok":true}

func _recipe_shown(shown: bool) -> void:
	var makes: bool=not elixir_recipe_ids(world()).is_empty()
	for pair: Array in [["Elixir_Tab_StatInfo",not shown],["Nd_Tab/Btn_Elixir_On",not shown],["Nd_Tab/Btn_Elixir_Off",shown],
			["Nd_Tab/Btn_ElixirProduction_On",shown],["Nd_Tab/Btn_ElixirProduction_Off",makes and not shown]]:
		var located: Dictionary=_locate(_scene,_out,pair[0])
		if located.get("ok",false):located.player.set_bound_visible(located.offset,pair[1])

func _help() -> Dictionary:
	var shown: Dictionary=_open_help(HelpBox.ELIXIR)
	return {"ok":true,"original_help":shown.get("handled",false)}

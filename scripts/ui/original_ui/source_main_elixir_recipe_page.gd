extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The 엘릭서 제조 page of the original 523 엘릭서 window (Elixir_Tab_Recipe with
## Elixir_Tab_Recipe_Group_Elixir and Elixir_RecipeItem), as HelpBox_Elixir's
## page 4 draws it: one left tab per ElixirCraft recipe, four material places
## (an unused one is locked), the chance in the ball ("?%" for a recipe with
## several results), the count buttons and 엘릭서 제조.
## The quote, the confirmation, the craft, its save and its chances are the
## existing crafting owner's (renewal_crafting.gd, world._craft_quote).
## 제조 실패 횟수 / 보상 받기 stands on the recipe that can fail; its count and
## reward are scripts/growth/elixir_craft_fails523.gd.
const Craft=preload("res://scripts/ui/renewal_crafting.gd")
const Production=preload("res://scripts/ui/original_ui/source_main_production_window.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const Fails=preload("res://scripts/growth/elixir_craft_fails523.gd")
const PAGE="UI/Elixir/Elixir_Tab_Recipe.csb"
const TAB="UI/Elixir/Elixir_List_Button.csb"
const G="Elixir_Tab_Recipe_Group_Elixir/Nd_Recipe_Group/"
const ITEM=G+"Elixir_RecipeItem/"
const BUTTONS=G+"Nd_Btn/"
const FAILS=G+"Nd_ElixirRecipeCount/"
const PLACES: int=4
## The most the 제작 window makes at once (source_main_production_window.gd).
const MOST: int=20
var _window: WeakRef
var _ids: Array[String]=[]
var _selected: String=""
var _count: int=1
var _tabs: Array[Dictionary]=[]
var _shown: Dictionary={}

func selected() -> String:
	return _selected

func open_page(window: RefCounted, parent: Node2D, ids: Array[String], focus: String) -> Dictionary:
	if ids.is_empty() or not window._pack.manifest.get("scenes",{}).has(PAGE):return _fail("source_elixir_recipe_page_missing")
	_window=weakref(window)
	_pack=window._pack
	_hud=window._hud
	_parent=weakref(parent)
	_ids=ids
	_selected=focus if ids.has(focus) else ids[0]
	return _stage()

func _root_member() -> String:
	return PAGE

func _root_position() -> Vector2:
	return Vector2.ZERO

func _build_stage() -> Dictionary:
	var result: Dictionary=super._build_stage()
	if result.get("ok",false):
		_scene.z_index=0
		_show_probability()
		var item: Dictionary=_locate(_scene,_out,ITEM+"Nd_RecipeItem")
		if item.get("ok",false):item.player.play("Fx_Loop",true)
		var full: Dictionary=_locate(_scene,_out,FAILS+"Fx_Gauge")
		var holder: Variant=full.player.source_nodes.get(full.offset) if full.get("ok",false) else null
		if is_instance_valid(holder) and holder.has_meta("source_project_player"):holder.get_meta("source_project_player").play("Fx_Loop",true)
	return result

func _show_probability() -> void:
	_scene.set_bound_visible(int(_out["/Btn_Probability"].offset),_recipe().has("outcomes"))

func _recipe() -> Dictionary:
	return Craft.recipe_of(world(),_selected)

func _most() -> int:
	return 1 if _recipe().has("outcomes") else MOST

func _spec() -> Dictionary:
	var owner: Object=world()
	var quote: Dictionary=owner._craft_quote(_selected,_count)
	var recipe: Dictionary=_recipe()
	var chance: bool=recipe.has("outcomes")
	var ready: bool=quote.get("ok",false)
	var most: int=_most()
	var need: int=Fails.need()
	var fails: int=int(owner.elixir_craft_fails)
	var reward: bool=Fails.ready(owner)
	var spec: Dictionary={G+"Nd_ElixirRecipeCount":{"visible":Fails.counts(recipe) and need>0},
		FAILS+"Label_Num_1":{"role":"source_text","text":"%02d / %02d" % [fails,need]},
		FAILS+"Gauge_Bar":{"role":"source_percent","percent":clampf(100.0*fails/maxf(1.0,need),0.0,100.0)},
		FAILS+"Fx_Gauge":{"visible":reward},
		FAILS+"Btn_Reward":{"activate":Callable(self,"_claim")},
		FAILS+"Btn_Reward/Normal":{"visible":reward},
		FAILS+"Btn_Reward/Disabled":{"visible":not reward},
		# The slots own a Btn_Probability as well: _show_probability picks the page's.
		"Btn_Probability":{"visible":false,"activate":Callable(self,"_probability")},
		ITEM+"Nd_RecipeItem/Nd_Info/Label_Percent":{"role":"source_text","text":"?%" if chance else "100%"},
		ITEM+"Nd_Notice":{"visible":chance},
		ITEM+"Nd_Amount/Label_Amount":{"role":"source_text","text":str(_count)},
		ITEM+"Nd_Amount/Btn_Minus":{"activate":Callable(self,"_add").bind(-1)},
		ITEM+"Nd_Amount/Btn_Plus":{"activate":Callable(self,"_add").bind(1)},
		BUTTONS+"Btn_Production":{"activate":Callable(self,"_craft")},
		BUTTONS+"Btn_Production/Normal":{"visible":ready},
		BUTTONS+"Btn_Production/Disabled":{"visible":not ready}}
	for pair: Array in [["Btn_Count_Reset",Callable(self,"_set_count").bind(1),_count>1],["Btn_Count_10",Callable(self,"_add").bind(10),_count<most],["Btn_Count_50",Callable(self,"_add").bind(50),_count<most]]:
		spec[BUTTONS+"Nd_Count/"+pair[0]]={"activate":pair[1]}
		spec[BUTTONS+"Nd_Count/"+pair[0]+"/Normal"]={"visible":pair[2]}
		spec[BUTTONS+"Nd_Count/"+pair[0]+"/Disabled"]={"visible":not pair[2]}
	var materials: Array=_materials(quote)
	for index: int in PLACES:
		var place: String=ITEM+"Nd_RecipeItem/ElixirSlot_Info_%d/" % (index+1)
		var used: bool=index<materials.size()
		var row: Dictionary=materials[index] if used else {}
		spec[place+"Elixir_Slot_1/Slot_Off"]={"visible":not used}
		spec[place+"Elixir_Slot_1/Slot_On"]={"visible":used}
		spec[place+"Slot_On/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		spec[place+"Slot_On/Btn"]={"activate":Callable(self,"_open_item_info").bind(int(row.get("id",0))) if used else Callable(self,"_ignore")}
		spec[place+"Label_Item"]={"role":"source_text","visible":used,"text":str(row.get("name",""))}
		spec[place+"Label_Item_Value"]={"role":"source_text","visible":used,"text":"%s / %s" % [_number(int(row.get("held",0))),_number(int(row.get("need",0)))]}
	_shown=spec
	return spec

## [{id, name, held, need}] of the chosen recipe at the chosen count.
func _materials(quote: Dictionary) -> Array:
	var rows: Array=[]
	for status: Dictionary in Craft.material_status(world(),_selected,_count,quote):
		# A good quote names only the amount it takes; the page shows all held.
		var held: int=maxi(int(status.available),int(world().inventory.get(status.item,0)))
		rows.append({"id":int(str(status.get("source_id","0"))),"name":str(status.item).get_slice(" · 원본#",0),"held":held,"need":int(status.required)})
	return rows

func _title(id: String) -> String:
	var recipe: Dictionary=world().crafting.recipes[id]
	# ElixirCraft.DescID: 1141194 하프 엘릭서, 1141514 케플리샤의 레시피.
	return "케플리샤의 레시피" if recipe.has("outcomes") else str(recipe.get("result",{}).get("item","")).get_slice(" · 원본#",0)

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var rows: Array=[]
	_tabs=[]
	for id: String in _ids:rows.append({"member":TAB,"spec":_tab_spec(id)})
	var listed: Dictionary=_fill_list(root,out,"Nd_Tab/ListView_Elixir",rows)
	if not listed.get("ok",false):return listed
	for index: int in rows.size():_tabs.append({"scene":listed.scenes[index],"out":listed.outs[index],"spec":rows[index].spec})
	_show_icons(root,out)
	return {"ok":true,"recipes":_ids.size()}

func _tab_spec(id: String) -> Dictionary:
	var on: bool=id==_selected
	var text: Dictionary={"role":"source_text","text":_title(id)}
	return {"Panel/Btn_Normal":{"visible":not on,"activate":Callable(self,"_select").bind(id)},"Panel/Btn_Pressed":{"visible":on,"activate":Callable(self,"_ignore")},
		"Panel/Icon_New":{"visible":false},"Btn_Normal/Label_Normal":text,"Btn_Pressed/Label_Pressed":text.duplicate()}

func _show_icons(root: Node2D, out: Dictionary) -> void:
	var materials: Array=_materials(world()._craft_quote(_selected,_count))
	for index: int in mini(PLACES,materials.size()):
		var icon: Dictionary=_locate(root,out,ITEM+"Nd_RecipeItem/ElixirSlot_Info_%d/Elixir_Slot_1/Slot_On/Sp_IconSample" % (index+1))
		if icon.get("ok",false):_show_item_icon(icon.player,int(icon.offset),SourceImages.describe_item_class(int(materials[index].id),str(materials[index].name)))

## Writes only what a tab, a count or a finished craft changed.
func refresh() -> Dictionary:
	if not is_open():return {"ok":true,"handled":false}
	var before: Dictionary=_shown
	if not _apply_changed_bindings(_scene,_out,before,_spec()):return _stage()
	_show_probability()
	for index: int in _tabs.size():
		var spec: Dictionary=_tab_spec(_ids[index])
		_apply_changed_bindings(_tabs[index].scene,_tabs[index].out,_tabs[index].spec,spec)
		_tabs[index].spec=spec
	return {"ok":true}

func _select(id: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if id==_selected or not _ids.has(id):return {"ok":true,"changed":false}
	_selected=id
	_count=1
	var result: Dictionary=refresh()
	_show_icons(_scene,_out)
	return result

func _add(delta: int) -> Dictionary:
	return _set_count(_count+delta)

func _set_count(value: int) -> Dictionary:
	value=clampi(value,1,_most())
	if value==_count:return {"ok":true,"changed":false}
	_count=value
	return refresh()

func _probability() -> Dictionary:
	var chances: PackedStringArray=[]
	for outcome: Dictionary in _recipe().get("outcomes",[]):
		chances.append("%s %.2f%%" % ["지급 없음" if outcome.get("empty_result",false) else "%s ×%d" % [str(outcome.item).get_slice(" · 원본#",0),int(outcome.quantity)],float(outcome.probability)/10000.0])
	_message(" / ".join(chances))
	return {"ok":true,"outcomes":chances.size()}

func _claim() -> Dictionary:
	var result: Dictionary=Fails.claim(world())
	if result.get("ok",false):
		var name: String=str(world().source_item_record(int(result.item_class_id)).get("name",""))
		_message("보상 획득 · %s ×1" % name)
		refresh()
	else:_message(str(result.error))
	return result

func _craft() -> Dictionary:
	var owner: Object=world()
	if not Craft.confirm_craft(hud(),owner,_selected,_count,Callable(self,"_confirmed").bind(_selected,_count)):
		for row: Dictionary in _materials(owner._craft_quote(_selected,_count)):
			if int(row.held)<int(row.need):
				_message("%s %s · 보유 %s / 필요 %s" % [Production.TEXT_MATERIAL_SHORT,row.name,_number(int(row.held)),_number(int(row.need))])
				return {"ok":false,"code":"material_short"}
		_message(str(owner._craft_quote(_selected,_count).get("reason","지금은 제작할 수 없습니다")))
		return {"ok":false,"code":"craft_refused"}
	return {"ok":true,"confirmation_owner":"renewal_crafting.confirm_craft"}

func _confirmed(_amount: int, recipe: String, count: int) -> void:
	var owner: Object=world()
	var screen: Object=hud()
	if owner==null or screen==null or not is_open():return
	var before: Dictionary=Production._last_craft(owner)
	screen.emit_signal("craft_requested",recipe,count)
	var entry: Dictionary=Production._last_craft(owner)
	refresh()
	if is_same(before,entry) or str(entry.get("recipe_id",""))!=recipe:return
	var controller: Variant=screen.get("original_main_ui_controller")
	if is_instance_valid(controller):controller.try_open_overlay_window("craft_result",[Production.craft_result(owner,entry)])

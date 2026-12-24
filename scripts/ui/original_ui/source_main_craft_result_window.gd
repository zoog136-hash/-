extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 제작 결과 window (ProductionResultScene /
## Production_Result) for one finished craft of the existing crafting
## (world.crafting_log's last entry, opened by source_main_production_window
## after its own 제작). It shows what the craft already saved; nothing here
## rolls, pays or stores.
## - Nd_Info: 대성공 / 성공 / 실패 counts: an outcome recipe's label (the
##   original ItemCraftOutputTypeID 0 실패 / 1 성공 / 2 대성공, matched by the
##   produced item), otherwise 성공 × batches;
## - ListView_Item: one Production_Result_List row (the item's original
##   picture, name ×quantity), none for 지급 없음;
## - 확 인 closes it.
## The saved outcome selects the authored success/failure clip, played where
## the client places it: each Production_Result_List row holds the
## Fx_Production_Result stamp at its Fx_Point (row (418, 36), ProjectNode_1,
## authored hidden). The result and close button are usable without it.
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const ROOT="UI/ProductionResultScene.csb"
const RESULT="UI/Production/Production_Result.csb"
const ROW="UI/Production/Production_Result_List.csb"
const EFFECT="UI/Effect/Effect_Source/Fx_Production_Result.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const P="Production_Result_Layout/"
const LABELS: Array[String]=["대성공","성공","실패"]
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Select","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Text_Amount","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
const BLESS_FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
var result: Dictionary={}
## The bless panel over the crafted item ("" for none).
var glint: String=""

func required_members() -> Array[String]:
	return [ROOT,RESULT,ROW,SLOT]

func _root_member() -> String:
	return ROOT

## ProductionResultScene is laid out on the 1200x675 design frame.
func _root_position() -> Vector2:
	return Vector2.ZERO

## ProductionResultScene is its own scene over the 제작 window
## (Production_Main), which stays open beneath it. Both windows sat at the
## kit's 150, so the 제작 window's nodes with an authored zOrder (Cocos:
## an order among siblings only; here z_index relative to the window, e.g.
## the category labels 전체 / 무기 / 방어구 at zOrder 1 -> 151) were drawn over
## the result's opaque Img_BG, opening flash and row. The result goes above
## the whole 제작 window and below the item information popup its row
## opens (source_main_item_tooltip Z_INDEX 165).
const Z: int=160

## `craft`: {name, quantity, batch, label (대성공 / 성공 / 실패 or ""),
## item_class_id, bless_raw (original ItemBlessCodeID)}.
func open(parent: Node, craft: Dictionary) -> Dictionary:
	result=craft.duplicate(true)
	return open_window(parent)

func _stage() -> Dictionary:
	var staged: Dictionary=super._stage()
	if is_open():_scene.z_index=Z
	return staged

## {대성공, 성공, 실패} counts of one craft.
static func counts(craft: Dictionary) -> Dictionary:
	var found: Dictionary={"대성공":0,"성공":0,"실패":0}
	if craft.has("crafts"):
		for made: Dictionary in craft.crafts:
			var one: Dictionary=counts(made)
			for label: String in found:found[label]+=int(one[label])
		return found
	var label: String=str(craft.get("label",""))
	if int(craft.get("quantity",0))<=0:label="실패"
	if label.is_empty():
		found["성공"]=maxi(1,int(craft.get("batch",1)))
	elif found.has(label):
		found[label]=1
	return found

## One entry per produced item: several chance crafts add up by item.
static func products(craft: Dictionary) -> Array:
	var rows: Array=[]
	for made: Dictionary in craft.get("crafts",[craft]):
		if int(made.get("quantity",0))<=0:continue
		var same: Array=rows.filter(func(row: Dictionary) -> bool:return [row.name,row.get("item_class_id",0),row.get("bless_raw",1)]==[made.name,made.get("item_class_id",0),made.get("bless_raw",1)])
		if same.is_empty():rows.append(made.duplicate())
		else:same[0].quantity=int(same[0].quantity)+int(made.quantity)
	return rows

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec[P+"Nd_BG/Img_BG"]={"role":"consume"}
	spec[P+"Nd_BG/Fx_Particle"]={"exclude":true}
	# Fx_Active (the opening flash: Fx_White_16x16 over the window, the title
	# lens flare and glow) is animated by the layout's own Fx_Fade_Active
	# clip (_play_opening); only its particle emitter stays out.
	spec[P+"Fx_Active/Fx_Particle"]={"exclude":true}
	spec[P+"Btn_Skip"]={"exclude":true}
	spec[P+"Btn_Ok"]={"activate":Callable(self,"_close_requested")}
	spec[P+"Nd_Floating_Result/Img_Touchable"]={"role":"consume"}
	# Nd_Info's Fx_LineGlow / _1 / _1_0 (authored alpha 0) are the sweeps
	# Fx_Font_Active draws under each count as it comes in (_play_info).
	var found: Dictionary=counts(result)
	for index: int in range(LABELS.size()):
		spec[P+"Nd_Info/Fx_Text_%02d/Text_Info_%d_Value" % [index+1,index+1]]={"role":"source_text","text":"%d회" % int(found[LABELS[index]])}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var rows: Array=[]
	var made: Array=products(result)
	for product: Dictionary in made:
		var spec: Dictionary={"Panel_Result_List/Label_Item":{"role":"source_text","text":"%s ×%s" % [str(product.get("name","")),_number(int(product.quantity))]}}
		# The row's own result stamp (shown and played by _play_outcome); its
		# particle emitter stays out as it did on the separate copy.
		spec[STAMP+"/Fx_Production_Result/Fx_Production_Hit/Fx_Particle"]={"exclude":true}
		spec["Production_Slot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		for name: String in SLOT_EXCLUDED:spec["Production_Slot/"+name]={"exclude":true}
		spec["Production_Slot/Btn"]={"activate":_open_item_info.bind(int(product.get("item_class_id",0))),"displaystate":int(product.get("item_class_id",0))>0}
		rows.append({"member":ROW,"spec":spec})
	var placed: Dictionary=_fill_list(root,out,P+"Nd_Floating_Result/ListView_Item",rows)
	if not placed.get("ok",false):return placed
	var pictures: int=0
	glint=""
	# The row fades in with the client's own Fx_Result_Active clip (its start
	# keyframe is transparent).
	for scene: Node2D in placed.scenes:scene.play("Fx_Result_Active",false)
	for index: int in range(made.size()):
		var icon: Dictionary=_locate(placed.scenes[index],placed.outs[index],"Production_Slot/Sp_IconSample")
		var id: int=int(made[index].get("item_class_id",0))
		if icon.get("ok",false) and id>0:
			var info: Dictionary=SourceImages.describe_item_class(id,str(made[index].get("name","")))
			if _show_item_icon(icon.player, icon.offset, info):
				pictures+=1
				# The crafted item's bless state, as its slot shows it anywhere
				# else (source_item_bless_fx.gd).
				glint=BLESS_FX.apply(icon.player.source_nodes.get(icon.offset),BLESS_FX.item_class_record(id,int(made[index].get("bless_raw",1))))
	stamp_node=null
	stamp_row=null
	opening_clip=_play_opening(root,out)
	for index: int in range(1,rows.size()):_play_outcome(root,placed.scenes[index],placed.outs[index])
	var stamp: Dictionary=_play_outcome(root,placed.scenes[0] if not rows.is_empty() else null,placed.outs[0] if not rows.is_empty() else {})
	effect_host=str(stamp.get("host",""))
	return {"ok":true,"rows":rows.size(),"counts":counts(result),"pictures":pictures,"effect_clip":str(stamp.get("clip","")),"effect_host":effect_host}

## The layout clip that opened the window ("" when Fx_Active is hidden).
var opening_clip: String=""
## Production_Result's clips in the order they played ("Fx_Fade_Active",
## "Fx_Font_Active", "Fx_Loop"), or ["Fx_Loop@55"] when reduced motion
## entered the settled pose directly.
var info_clips: Array[String]=[]
var _layout: Node2D

## Production_Result's own clips (its animationList; frames from its
## timeline):
## - Fx_Fade_Active 5-50: Fx_Active's flash fades out over the window; the
##   three Nd_Info counts (Fx_Text_01..03) are at alpha 0 (keys 4 and 51);
## - Fx_Font_Active 205-237: they come in one after another, Fx_Text_01
##   alpha 0 -> 255 at 207-217 (FrameEvent UI_PRODUCTION_RESULT_LIST at
##   207), Fx_Text_02 at 215-227, Fx_Text_03 at 225-238, each with its
##   Fx_LineGlow sweep (210 / 217 / 225 at full alpha);
## - Fx_Loop 55-200: all three at 255 while Nd_Title's Sp_Light_13 pulses
##   (alpha 46 -> 97 -> 46).
## TWILIGHT 해석: the client's order of the clips is code, not data; the
## layout reads as Fade -> Font -> Loop (repeating), the only order in which
## no count pops in or out. Without the flash clip the flash is hidden (its
## first keyframe would cover the window) and the layout enters Fx_Loop's
## first frame, so the counts are still shown.
func _play_opening(root: Node2D, out: Dictionary) -> String:
	info_clips=[]
	_layout=null
	var located: Dictionary=_locate(root,out,P+"Fx_Active")
	if not located.get("ok",false):return ""
	var flash: Variant=located.player.source_nodes.get(located.offset)
	var owner: Object=world()
	var reduced: bool=owner!=null and owner.get("presentation_settings") is Dictionary and owner.get("presentation_settings").get("reduced_motion",false)
	var layout: Node2D=located.player
	if not reduced and layout.play("Fx_Fade_Active",false).get("ok",false):
		_layout=layout
		info_clips.append("Fx_Fade_Active")
		layout.clip_finished.connect(_play_info)
		return "Fx_Fade_Active"
	if flash is Node2D:(flash as Node2D).hide()
	var loop: Dictionary=_clip_span(layout,"Fx_Loop")
	if not loop.is_empty():
		layout.seek_frame(float(loop.startIndex))
		layout.stop()
		info_clips.append("Fx_Loop@%d" % int(loop.startIndex))
	return ""

func _play_info(clip: String) -> void:
	if not is_instance_valid(_layout) or not is_open():return
	var next: String={"Fx_Fade_Active":"Fx_Font_Active","Fx_Font_Active":"Fx_Loop"}.get(clip,"")
	if next.is_empty():return
	if _layout.play(next,next=="Fx_Loop").get("ok",false):info_clips.append(next)
	if next=="Fx_Loop" and _layout.clip_finished.is_connected(_play_info):_layout.clip_finished.disconnect(_play_info)

static func _clip_span(player: Node2D, name: String) -> Dictionary:
	for clip: Dictionary in player.source_tree.get("animationList",[]):
		if clip.name==name:return clip
	return {}

## Where the last outcome stamp played: "row" (the result row's Fx_Point) or
## "window" (no result row: a craft that produced nothing).
var effect_host: String=""
## The node the last stamp plays on (the row's ProjectNode_1, or the window
## copy) and its result row (null for the window copy).
var stamp_node: Node2D
var stamp_row: Node2D
const STAMP="Fx_Point/ProjectNode_1"

func _play_outcome(root: Node2D, row: Node2D, row_out: Dictionary) -> Dictionary:
	var owner: Object = world()
	if owner != null and owner.get("presentation_settings") is Dictionary and owner.get("presentation_settings").get("reduced_motion",false):
		return {}
	if not _pack.manifest.get("scenes",{}).has(EFFECT): return {}
	var clip: String = "Fx_Active_Success" if not products(result).is_empty() else "Fx_Active_Fail"
	if row != null:
		var slot: Dictionary = _locate(row,row_out,STAMP)
		var effect: Dictionary = _locate(row,row_out,STAMP+"/Fx_Production_Result")
		if not slot.get("ok",false) or not effect.get("ok",false): return {}
		var holder: Variant = slot.player.source_nodes.get(slot.offset)
		if not holder is Node2D or not effect.player.play(clip,false).get("ok",false): return {}
		(holder as Node2D).show()
		stamp_node=holder
		stamp_row=row
		return {"clip":clip,"host":"row"}
	# A craft that produced nothing has no result row (no Fx_Point); the
	# stamp keeps its previous place on the window.
	var built: Dictionary = _scene_of(EFFECT,{"Fx_Particle":{"exclude":true}}, {})
	if not built.get("ok",false): return {}
	var effect_scene: Node2D = built.scene
	if not effect_scene.play(clip,false).get("ok",false):
		effect_scene.free()
		return {}
	effect_scene.position = Vector2(600.0,-337.5)
	root.add_child(effect_scene)
	stamp_node=effect_scene
	stamp_row=null
	return {"clip":clip,"host":"window"}

## 확 인: only this window closes (the 제작 window stays).
func _close_requested() -> Dictionary:
	close()
	return {"ok":true,"closed":true}

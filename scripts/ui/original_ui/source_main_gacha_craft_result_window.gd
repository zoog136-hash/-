extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 비법서 제작 result screen: UI/Compose/Compose_Fullscreen.csb
## over the 비법서 제작 window, for a craft patch523_gacha_craft already
## committed and saved (it never draws, pays or stores).
## The scene's own clips and texts:
##  - Compose_Fullscreen Fx_Start (5..40), then UI_Success (45..85) shows
##    Panel_Success "아이템 제작에 성공하였습니다." with Label_Item and 확 인.
##  - Compose_Roulette_Layout: Roulette_Start (5..30), Roulette_Stop
##    (35..300) and Roulette_Stop_Result (305..535). Its Nd_Item strip comes
##    to rest with Item_5 in the clipping window (Nd_Item y -438 + Item_5
##    324 × 1.5), so Item_5 holds the crafted item and Item_0..Item_4 the five
##    listed cells.
##  - Fx_Compose_Fullscreen_Layout: UIGachaCraftEffect of the picked group
##    (Probability per 10,000,000; EffectTypeID 13 names the clip family:
##    Fx_Red_Glass / Fx_Blue_Glass → _Start, _Loop, _End). Groups without a
##    row, and EffectTypeID 3 / 33 (no EffectValue), play no glass.
## A touch while it runs jumps to the settled UI_Success frame; 확 인 closes.
## Not connected: Fx_Compose_Spine_Layout (authored hidden; its Nd_Spine is
## filled by client code with a spine resource the 523 pack does not name),
## Fx_Compose_Fail_Layout (authored hidden; a 비법서 제작 always gives an item)
## and Bt_Compose_Touch (authored hidden).
const ROOT="UI/Compose/Compose_Fullscreen.csb"
const ROULETTE="UI/Compose/Compose_Roulette.csb"
const GLASS="UI/Compose/Fx_Compose_Fullscreen.csb"
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const BLESS_FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
const P_ROULETTE="Compose_Roulette_Layout"
const P_GLASS="Fx_Compose_Fullscreen_Layout"
const P_ITEM="Compose_Roulette_Layout/Node_2/Panel_Clipping/Nd_Item/"
const UNUSED: Array[String]=["Fx_Compose_Spine_Layout","Fx_Compose_Fail_Layout","Bt_Compose_Touch"]
const EFFECT_SCALE: int=10000000
const GLASS_EFFECT_TYPE: int=13
signal finished
var listed: Array=[]
var done: Dictionary={}
## {clip_family, effect_id} of the picked group, or {}.
var glass: Dictionary={}
var _steady: bool=false
var _held: bool=false
var _stage_step: int=0
var _tree_ref: WeakRef
var pictures: int=0

func required_members() -> Array[String]:
	return [ROOT,ROULETTE,GLASS]

func _root_member() -> String:
	return ROOT

func open(parent: Node, shown: Array, committed: Dictionary, settings: Dictionary={}) -> Dictionary:
	if is_open():close()
	listed=shown.duplicate(true)
	done=committed.duplicate(true)
	_steady=bool(settings.get("reduced_motion",false)) or float(settings.get("impact_intensity",1.0))<=0.0
	_held=false
	_stage_step=0
	glass=effect_for(int(done.get("candidate",{}).get("group_id",0)),int(done.get("bound_roll",0)))
	var built: Dictionary=open_window(parent)
	if not built.get("ok",false):return built
	_scene.z_index=190
	var input:=Control.new()
	input.name="ComposeResultTouch"
	input.mouse_filter=Control.MOUSE_FILTER_STOP
	input.position=Vector2(-1800,-1200)
	input.size=Vector2(3600,2400)
	input.gui_input.connect(_touch)
	_scene.add_child(input)
	_scene.move_child(input,0)
	if _steady:
		_settle()
	else:
		_scene.play("Fx_Start",false)
		_play(P_ROULETTE,"Roulette_Start",false)
		if not glass.is_empty():_play(P_GLASS,str(glass.clip_family)+"_Start",false)
		_tree_ref=weakref(parent.get_tree())
		parent.get_tree().process_frame.connect(_after_frame)
	return built

## UIGachaCraftEffect of `group_id`: one row by its Probability (per
## 10,000,000), drawn from the committed craft's bound roll (uniform in
## [0, 10,000,000), no new RNG). {} when the group has no glass row.
static func effect_for(group_id: int, roll: int) -> Dictionary:
	if group_id<=0 or SOURCE.not_installed():return {}
	var rows: Array=SOURCE.related("UIGachaCraftEffect","GachaCraftGroupID",group_id)
	if rows.is_empty():return {}
	var total: int=0
	for row: Dictionary in rows:total+=maxi(0,int(row.get("Probability",0)))
	if total<=0:return {}
	var at: int=absi(roll)%total
	var threshold: int=0
	for row: Dictionary in rows:
		threshold+=maxi(0,int(row.get("Probability",0)))
		if at<threshold:
			var value: String=str(row.get("EffectValue",""))
			if int(row.get("EffectTypeID",0))!=GLASS_EFFECT_TYPE or value.is_empty():return {}
			return {"clip_family":value,"effect_id":int(row.get("ID",0))}
	return {}

func _spec() -> Dictionary:
	var spec: Dictionary={}
	var output: Dictionary=done.get("output",{}) if done.get("output") is Dictionary else {}
	spec["Panel_Success/Label_Item"]={"role":"source_text","text":_item_text(output)}
	spec["Panel_Success/Btn_Ok"]={"activate":Callable(self,"_close_requested")}
	# Never shown here: left out, not built hidden (the failure's pictures
	# alone took 351 of the first result's 538 ms on a PC).
	for name: String in UNUSED:spec[name]={"exclude":true}
	for index: int in 6:
		var p: String=P_ITEM+"Item_%d/" % index
		var row: Dictionary=_row(index)
		spec[p+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		spec[p+"Text_Amount"]={"role":"source_text","text":str(int(row.get("amount",1))) if int(row.get("amount",1))>1 else " "}
		spec[p+"Text_Inven_Enchant"]={"role":"source_text","text":"+%d" % int(row.get("enchant",0)) if int(row.get("enchant",0))>0 else " "}
		var glint: String=_glint_of(row)
		spec[p+"Fx_Item_Bless"]={"visible":true} if not glint.is_empty() else {"exclude":true}
		if not glint.is_empty():
			for panel: String in BLESS_FX.PANELS:spec[p+"Fx_Item_Bless/"+panel]={"visible":true} if panel==glint else {"exclude":true}
		spec[p+"Fx_Item_Curse"]={"visible":true} if int(row.get("bless_raw",1))==3 else {"exclude":true}
	return spec

## Item_0..Item_4: the listed cells; Item_5: the crafted item.
func _row(index: int) -> Dictionary:
	if index==5:return done.get("output",{}) if done.get("output") is Dictionary else {}
	return listed[index] if index<listed.size() else {}

static func _item_text(output: Dictionary) -> String:
	var name: String=str(output.get("name",""))
	if int(output.get("enchant",0))>0:name="+%d %s" % [int(output.enchant),name]
	if int(output.get("amount",1))>1:name+=" (%d)" % int(output.amount)
	return name if not name.is_empty() else " "

## The Fx_Item_Bless panel of a blessed cell ("" otherwise).
static func _glint_of(row: Dictionary) -> String:
	if int(row.get("bless_raw",1))!=BLESS_FX.BLESSED_CODE:return ""
	return BLESS_FX.wanted(BLESS_FX.item_class_record(int(row.get("item_class_id",0)),BLESS_FX.BLESSED_CODE))

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	pictures=0
	for index: int in 6:
		var row: Dictionary=_row(index)
		var id: int=int(row.get("item_class_id",0))
		if id<=0:continue
		var located: Dictionary=_locate(root,out,P_ITEM+"Item_%d/Sp_IconSample" % index)
		if located.get("ok",false) and _show_item_icon(located.player,located.offset,SourceImages.describe_item_class(id,str(row.get("name","")))):pictures+=1
		# An embedded project starts paused at frame 0: play its own loop.
		if not _glint_of(row).is_empty():
			var bless: Dictionary=_locate(root,out,P_ITEM+"Item_%d/Fx_Item_Bless" % index)
			var loop: Dictionary=bless.player.project_player([bless.offset]) if bless.get("ok",false) else {}
			if loop.get("ok",false):loop.player.play(BLESS_FX.CLIP,true)
	return {"ok":true,"pictures":pictures}

## --- Flow ---------------------------------------------------------------------

func is_held() -> bool:
	return is_open() and _held

## Steps: 0 roulette start → 1 roulette stop (glass loop) → 2 stop result
## (glass end, UI_Success) → held.
func _after_frame() -> void:
	if not is_open():
		_stop_checking()
		return
	var roulette: Node=_player(P_ROULETTE)
	if roulette!=null and roulette.playback_status().get("playing",false):return
	match _stage_step:
		0:
			_stage_step=1
			_play(P_ROULETTE,"Roulette_Stop",false)
			if not glass.is_empty():_play(P_GLASS,str(glass.clip_family)+"_Loop",true)
		1:
			_stage_step=2
			_play(P_ROULETTE,"Roulette_Stop_Result",false)
			if not glass.is_empty():_play(P_GLASS,str(glass.clip_family)+"_End",false)
			_scene.play("UI_Success",false)
		_:
			if _scene.playback_status().get("playing",false):return
			_settle()

## The settled frame: the roulette resting on the crafted item and
## UI_Success's last frame (Panel_Success shown).
func _settle() -> void:
	_stop_checking()
	_stage_step=3
	var roulette: Node=_player(P_ROULETTE)
	if roulette!=null:_seek_end(roulette,"Roulette_Stop_Result")
	var effect: Node=_player(P_GLASS)
	if effect!=null:
		if glass.is_empty():(effect as Node2D).visible=false
		else:_seek_end(effect,str(glass.clip_family)+"_End")
	_seek_end(_scene,"UI_Success")
	_held=true

static func _seek_end(player: Node, clip: String) -> void:
	for span: Dictionary in player.source_tree.get("animationList",[]):
		if span.name==clip:
			player.seek_frame(float(span.endIndex))
			player.stop()
			return

func _player(suffix: String) -> Node:
	var located: Dictionary=_locate(_scene,_out,suffix)
	if not located.get("ok",false):return null
	var projected: Dictionary=located.player.project_player([located.offset])
	return projected.player if projected.get("ok",false) else null

func _play(suffix: String, clip: String, repeat: bool) -> bool:
	var player: Node=_player(suffix)
	if player==null:return false
	return player.play(clip,repeat).get("ok",false)

func _touch(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch) or event.pressed:return
	if _held:return
	_settle()
	preload("res://scripts/ui/touch_guard.gd").hold(hud())

func _stop_checking() -> void:
	var tree: Variant=_tree_ref.get_ref() if _tree_ref!=null else null
	if is_instance_valid(tree) and tree.process_frame.is_connected(_after_frame):
		tree.process_frame.disconnect(_after_frame)
	_tree_ref=null

func close() -> void:
	_stop_checking()
	super.close()

func _close_requested() -> Dictionary:
	close()
	finished.emit()
	return {"ok":true,"closed":true}

extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 result of an ended 오림의 흔적 run, from what
## dungeon_play.orim_result froze when it ended:
## - Hud_TracesOrim_RewardBox ("행운 보상 획득") after a killed boss: the chapter's
##   background (UIOrimsTrailStage.StageBgAssetID) and the lucky rewards, clips
##   Fx_On and Fx_Loop;
## - then Mission_Result: Fx_Dungeon_Clear with "보스 처치 보상" (케어 + 행운, only
##   after a killed boss) and "던전 성공 보상", or Fx_Dungeon_Fail without a reward.
## A touch goes on once the clip has reached the frame its Button_Close has
## there (Mission_Result) or has ended (the box); a touch on an item opens its
## information. The last one closes the screen and calls `closed` once. Nothing
## is drawn, paid or saved here.
## Both scenes are outside the main UI index: their records are read by exact
## span and hash from the installed complete UI manifest.
## TWILIGHT 근사: the box comes first (no table orders the two screens), and the
## rewards stand at its empty Nd_Box, where the client plays a chest
## (Spine_Lucky_Reward_Box) this game has no player for. For the same reason
## the left of Mission_Result (Spine_Character) is empty.
const Skip=preload("res://scripts/ui/presentation_skip.gd")
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const Pictures=preload("res://scripts/ui/original_ui/source_orim_pictures.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const ORIM_ENTRY=preload("res://scripts/orim523/orim523_entry.gd")
const RETIRED=preload("res://scripts/loot/retired_runtime_items523.gd")
const BOX="UI/Main/Hud_TracesOrim_RewardBox.csb"
const RESULT="UI/Mission/Mission_Result.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	BOX:[114182733,64032,"300b292dcaa1aa52e1f596788ab49cd76422d057a2126c7381b363c29eabb236"],
	RESULT:[134546350,186109,"04f9df123d7ab3666086d861c1ba56e3edd2a67c94c46f4425481a96c09b29fc"]}
## Common_Slot: its touch area, background, picture and amount.
const SLOT_NODES: Array=[15728,15316,15012,6880]
const SLOT_SIZE: float=76.0
const CLEAR="Fx_Dungeon_Clear"
const FAIL="Fx_Dungeon_Fail"
## VisibleForFrame of Button_Close in each clip.
const CLOSES_AT: Dictionary={CLEAR:120.0,FAIL:390.0}
## Where a player who reduces motion sees the scene at rest.
const REST: Dictionary={"Fx_On":90.0,CLEAR:150.0,FAIL:390.0}
const STAGE="Panel_Mask/Sp_Stage"
const STAGE_NODE: int=1356
## The scenes' own touch areas behind the rewards.
const BACKS: Dictionary={BOX:["Black_BG","Black_BG_0","Fx_Img_BG_Particle","Panel_Mask"],RESULT:["Img_bg1"]}
## Over every window (150), under an item's information (165).
const Z: int=160
var result: Dictionary={}
var member: String=RESULT
## Why the box could not be shown, {} when it was.
var box_problem: Dictionary={}
var _closed: Callable
var _still: bool=false
var _press: int=-1

func required_members() -> Array[String]:
	return [BOX,RESULT,SLOT]

func _root_member() -> String:
	return member

func _share_stage_records() -> bool:
	return true

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	var wide: RefCounted=ExtendedPack.over(pack,SPANS)
	if wide==null:return _fail("source_orim_result_not_in_pack")
	# The chapter's picture is set by ID, not from the authored atlas frame.
	var external: Dictionary=wide.manifest.get("externally_bound_texture_nodes",{}).duplicate()
	external[BOX]=[STAGE_NODE]
	wide.manifest["externally_bound_texture_nodes"]=external
	return super.configure(wide,hud_node)

func open(parent: Node, shown: Dictionary, closed: Callable) -> Dictionary:
	close()
	result=shown
	box_problem={}
	_closed=closed
	var settings: Variant=world().get("presentation_settings") if world()!=null else null
	_still=settings is Dictionary and bool(settings.get("reduced_motion",false))
	member=BOX if not items(result.lucky).is_empty() else RESULT
	var opened: Dictionary=open_window(parent)
	# The box alone must not keep the result from the player.
	if member!=BOX or opened.get("ok",false):return opened
	box_problem=opened
	return _next()

func _next() -> Dictionary:
	member=RESULT
	return _stage()

## The reward rows that can be shown, one slot each.
static func items(rows: Array) -> Array:
	return rows.filter(func(reward: Dictionary) -> bool:
		return reward.get("item") is Dictionary and not RETIRED.item(reward.item.row.ID) and not RETIRED.display_name(str(reward.item.name)))

func _spec() -> Dictionary:
	var spec: Dictionary={}
	for part: String in BACKS[member]:spec[part]={"input":Callable(self,"_touched")}
	if member==BOX:
		spec[STAGE]={"role":"source_asset_slot","visible":false}
		return spec
	var boss: bool=not items(result.boss).is_empty()
	spec.merge({"Nd_Title_Tower":{"exclude":true},"Nd_Reward_Defense":{"exclude":true},"Spine_Character":{"exclude":true},"Spine_Effect":{"exclude":true},
		# Its title "Button" names no font; _guard takes the touches.
		"Button_Close":{"exclude":true},"Label_Tower_Title":{"exclude":true},
		"Nd_Reward":{"visible":true} if result.success else {"exclude":true},
		"Nd_Reward_OrimBoss":{"visible":true} if boss else {"exclude":true}})
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	_guard(root)
	if member==BOX:
		var stage: Dictionary=_locate(root,out,STAGE)
		if stage.get("ok",false):Pictures.show(stage.player,stage.offset,Pictures.ui_image(_pack,ORIM_ENTRY.chapter_asset(int(result.chapter))))
		return _fill_box(root,out)
	if not result.success:return {"ok":true}
	for list: Array in [["Nd_Reward/ListView",result.clear],["Nd_Reward_OrimBoss/ListView",result.boss]]:
		var rewards: Array=items(list[1])
		if rewards.is_empty():continue
		var filled: Dictionary=_fill_list(root,out,list[0],rewards.map(_slot),NAN,true)
		if not filled.get("ok",false):return filled
		for i: int in rewards.size():_picture(filled.scenes[i],filled.outs[i],rewards[i])
	return {"ok":true}

## The lucky rewards in one row about Nd_Box.
func _fill_box(root: Node2D, out: Dictionary) -> Dictionary:
	var place: Dictionary=_locate(root,out,"Panel_Mask/Nd_Box")
	if not place.get("ok",false):return place
	var rewards: Array=items(result.lucky)
	for i: int in rewards.size():
		var slot_out: Dictionary={}
		var built: Dictionary=_scene_of(SLOT,_slot(rewards[i]).spec,slot_out)
		if not built.get("ok",false):return built
		built.scene.position.x=(SLOT_SIZE+8.0)*(float(i)-float(rewards.size()-1)*0.5)
		place.player.source_nodes[place.offset].add_child(built.scene)
		_picture(built.scene,slot_out,rewards[i])
	return {"ok":true}

func _slot(reward: Dictionary) -> Dictionary:
	return {"member":SLOT,"spec":{"Btn":{"activate":Callable(self,"_open_item_info").bind(int(reward.item.row.ID))},
		"Sp_IconSample":{"role":"source_asset_slot","visible":false},
		"Text_Amount":{"role":"source_text","text":_number(int(reward.row.Amount)),"visible":int(reward.row.Amount)>1}}}

func _picture(scene: Node2D, out: Dictionary, reward: Dictionary) -> void:
	var at: Dictionary=_locate(scene,out,"Sp_IconSample")
	if at.get("ok",false):_show_item_icon(at.player,at.offset,SourceImages.describe_item_class(int(reward.item.row.ID),str(reward.item.name)))

func _bind_indexed(source: String, key: String, chain: Array, rules: Dictionary, out: Dictionary, list_key: String) -> Dictionary:
	if source!=SLOT:return super._bind_indexed(source,key,chain,rules,out,list_key)
	var tree: Dictionary=_read_stage_tree(source)
	var scope: Array[int]=[]
	var bindings: Dictionary={}
	for offset: int in SLOT_NODES:_walk(Scene._node_at_offset(tree,offset),source,key,chain,rules,scope,bindings,[15012],out,list_key)
	return {"scope":scope,"bindings":bindings}

## A slot is as large as its background; its record starts with the smaller
## touch area.
func _row_geometry(row_member: String) -> Dictionary:
	if row_member!=SLOT:return super._row_geometry(row_member)
	return {"size":Vector2(SLOT_SIZE,SLOT_SIZE),"origin":Vector2(-SLOT_SIZE,-SLOT_SIZE)*0.5}

func _stage() -> Dictionary:
	var built: Dictionary=super._stage()
	if not built.get("ok",false):return built
	_scene.z_index=Z
	_press=-1
	var clip: String="Fx_On" if member==BOX else (CLEAR if result.success else FAIL)
	if not _scene.play(clip).get("ok",false) or _still:
		_scene.stop()
		_scene.seek_frame(REST[clip])
	elif member==BOX:_scene.clip_finished.connect(_loop.bind(_scene))
	return built

func _loop(clip: String, scene: Node2D) -> void:
	if clip=="Fx_On" and scene==_scene:scene.play("Fx_Loop",true)

## Whether a touch goes on.
func can_go_on() -> bool:
	if not is_open():return false
	var status: Dictionary=_scene.playback_status()
	if not status.playing:return true
	return status.clip!="Fx_On" if member==BOX else float(status.frame)>=float(CLOSES_AT[status.clip])

## Every touch beside the items ends here.
func _guard(root: Node2D) -> void:
	var guard:=Control.new()
	guard.name="OrimResultTouch"
	guard.position=Vector2(-4000.0,-4000.0)
	guard.size=Vector2(8000.0,8000.0)
	guard.mouse_filter=Control.MOUSE_FILTER_STOP
	guard.gui_input.connect(_touched)
	root.add_child(guard)
	root.move_child(guard,0)

## A finger that was down when the screen came does not close it.
func _touched(event: InputEvent) -> void:
	if not event is InputEventScreenTouch:return
	# The touch that closes an item's information does only that.
	if event.pressed:_press=-1 if _asked() else event.index
	elif _press==event.index:
		_press=-1
		if not event.canceled:advance.call_deferred()

func _asked() -> bool:
	var ui: Variant=hud().get("original_main_ui_controller") if hud()!=null else null
	return is_instance_valid(ui) and ui.item_tooltip_is_open()

func advance() -> void:
	if not can_go_on():return
	if member==BOX and _next().get("ok",false):return
	var closed: Callable=_closed
	close()
	if closed.is_valid():closed.call()

func close() -> void:
	_closed=Callable()
	if is_open() and _asked():hud().original_main_ui_controller.close_item_tooltip()
	super.close()

## As the other popups over the HUD: the controller hands its items' touches
## here, and the back key goes on like a touch.
func probability_scene() -> Node2D:
	return _scene if is_open() else null

func close_probability() -> bool:
	if not is_open():return false
	advance()
	return true

## Double tap (presentation_skip.gd): this screen's own opening; the box's
## rewards still wait for their touch.
func skippable() -> bool:
	return is_open() and not can_go_on()

func skip_presentation() -> bool:
	Skip.finish(_scene)
	return false

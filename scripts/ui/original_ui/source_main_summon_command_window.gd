extends RefCounted
## 소환수 명령: the original 523 Set_T_Cen_TargetLayout_Summon (공격 / 방어 /
## 휴식 / 해제 round buttons over the owner | summon name bar), which the client
## places top centre when a summon is the target. Its own opening clip Btn_On
## runs once. The main UI manifest lacks the scene; the installed complete UI
## manifest (ui_icons/complete_pack) holds its decoded record, read here by
## its exact span like source_store_order. Every picture and font comes from
## the active UI pack.
## The rules stay in scripts/skills/summon_service.gd command():
##   방어 -> guard, 공격 -> attack, 휴식 -> stay, 해제 -> dismiss.
## TWILIGHT 근사: the original has no fifth button for the existing follow
## order, so 따라오기 is a second copy of the authored Btn_Rest one pitch left
## of 공격, with the original walking picture of the 링크 pad. Its label is
## TWILIGHT's. What the client does on each button, which mark it shows for
## the current order and when it greys a button are 미확인: here the authored
## ring (Deco_Btn_Summon) is shown at full strength on the current order and
## the authored cover (Sp_Block) lies on a button that would be refused.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const OriginalMaterial=preload("res://scripts/ui/original_ui/source_material.gd")
const MEMBER="UI/Main/Set_T_Cen_TargetLayout_Summon.csb"
const SOURCE_SHA="036636586cc9415b331e5506f44b029c6a3d097122503058e1b53cab44c45e80"
# Byte offset, length and SHA-256 of the scene record in the complete manifest.
const RECORD: Array=[118391500,86307,"867bcff43739b3fd3e649929b5eb6ca2ddb5a964ab5646ee23325fe3a33e80c1"]
const CLIP="Btn_On"
const REST=8392
## order -> authored button. follow is the copy of Btn_Rest in _follow.
const BUTTONS: Dictionary={"attack":"Btn_Attack","guard":"Btn_Defense","stay":"Btn_Rest","dismiss":"Btn_Lift"}
const FOLLOW_LABEL="따라오기"
const FOLLOW_PICTURE={"resourceType":1,"plistFile":"UI_Resource/Atlas_Common2.plist","path":"Com_Icn_Link_Follow1.png"}
const RING={"resourceType":1,"plistFile":"UI_Resource/Atlas_Common.plist","path":"Deco_Btn_Summon.png"}
## Btn_Rest (x 41.07) moved to the authored pitch (80.33) left of 공격 (-119.6).
const FOLLOW_SHIFT: float=-241.0
## Authored height of a button's Icon box.
const ICON_HEIGHT: float=42.0
## Top centre of the 1200 x 675 design like the original target layout, one
## name bar lower so the selected monster's own name stays readable. It ends
## at x 761, left of the skill detail (825..1191), far above the quick slots.
const POSITION=Vector2(600.0,-615.0)
const REFUSAL="소환수 또는 공격 대상 없음"
const REFRESH_SECONDS: float=0.25
var _scene: Node2D
var _world: WeakRef
var _hud: WeakRef
## order -> {player, block, ring}
var _marks: Dictionary={}
var _name_bar: int=-1
var _name_text: int=-1
var _shown: String=""

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func close() -> void:
	var previous: Node2D=_scene
	_scene=null
	_marks.clear()
	_shown=""
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

## The scene's record from the installed complete UI manifest, or {}.
static func read_record() -> Dictionary:
	var selection: String=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if selection.is_empty():return {}
	var file:=FileAccess.open(selection.get_base_dir().path_join("complete_pack/original_ui.json"),FileAccess.READ)
	if file==null or file.get_length()<int(RECORD[0])+int(RECORD[1]):return {}
	file.seek(int(RECORD[0]))
	var bytes: PackedByteArray=file.get_buffer(int(RECORD[1]))
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	if digest.finish().hex_encode()!=str(RECORD[2]):return {}
	var record: Variant=JSON.parse_string(bytes.get_string_from_utf8())
	if not record is Dictionary or record.get("_source_sha256")!=SOURCE_SHA or not record.get("nodeTree") is Dictionary:return {}
	return record

func open(pack: RefCounted, parent: Node, world: Node, hud: Node) -> Dictionary:
	if pack==null or not is_instance_valid(parent) or not is_instance_valid(world) or not is_instance_valid(hud):return _fail("source_summon_command_host_unavailable")
	var service: Object=_summons_of(world)
	if service==null:return _fail("source_summon_command_service_unavailable")
	var record: Dictionary=read_record()
	if record.is_empty():return _fail("source_summon_command_not_in_pack")
	var ring: Texture2D=pack.texture(RING)
	var walking: Texture2D=pack.texture(FOLLOW_PICTURE)
	if ring==null or walking==null:return _fail("source_summon_command_picture_missing")
	close()
	_world=weakref(world)
	_hud=weakref(hud)
	var reads: Dictionary={"scene|"+str(pack.get_instance_id())+"|"+MEMBER:record}
	var spec: Dictionary={"Nd_Btn":{"visible":true},"Text_Target_Name":{"role":"source_text","text":""},"Text_Target_Summon":{"role":"source_text","text":""}}
	for order: String in BUTTONS:
		spec[BUTTONS[order]]={"activate":_command.bind(order)}
		spec[str(BUTTONS[order])+"/Sp_Block"]={"visible":false}
	var out: Dictionary={}
	var built: Dictionary=NamedTree.new(pack,{},true).scene_of(MEMBER,spec,out,reads)
	if not built.get("ok",false):return _failed(built)
	var scene: Node2D=built.scene
	var copy_out: Dictionary={}
	var copy: Dictionary=NamedTree.new(pack,{MEMBER:[REST]},true).scene_of(MEMBER,{
		"Btn_Rest":{"activate":_command.bind("follow")},
		"Btn_Rest/Icon":{"visible":false},
		"Btn_Rest/Sp_Block":{"visible":false},
		"Btn_Rest/Label":{"role":"source_text","text":FOLLOW_LABEL}},copy_out,reads)
	if not copy.get("ok",false):
		scene.free()
		return _failed(copy)
	var follow: Node2D=copy.scene
	scene.add_child(follow)
	follow.position.x=FOLLOW_SHIFT
	var marks: Dictionary={}
	for order: String in BUTTONS:marks[order]=_mark(scene,out,str(BUTTONS[order]),ring)
	marks["follow"]=_mark(follow,copy_out,"Btn_Rest",ring)
	var bar: Dictionary=NamedTree.locate(scene,out,"Nd_Btn")
	var owner_name: Dictionary=NamedTree.locate(scene,out,"Nd_Btn/Text_Target_Name")
	var summon_name: Dictionary=NamedTree.locate(scene,out,"Nd_Btn/Text_Target_Summon")
	if marks.values().any(func(mark: Dictionary) -> bool:return mark.is_empty()) or not bar.get("ok",false) or not owner_name.get("ok",false) or not summon_name.get("ok",false):
		scene.free()
		return _fail("source_summon_command_node_missing")
	var face: Sprite2D=_beside(follow,copy_out,"Btn_Rest/Icon",walking)
	if face!=null:face.scale=Vector2.ONE*(ICON_HEIGHT/float(walking.get_height()))
	_scene=scene
	_marks=marks
	_name_bar=int(bar.offset)
	_name_text=int(summon_name.offset)
	scene.set_bound_text(int(owner_name.offset),str(world.get("character_display_name")))
	scene.position=POSITION
	scene.z_index=165
	parent.add_child(scene)
	# A summon ends by time, death or the shield change without a button.
	var timer:=Timer.new()
	timer.wait_time=REFRESH_SECONDS
	timer.autostart=true
	timer.timeout.connect(refresh)
	scene.add_child(timer)
	refresh()
	scene.play(CLIP)
	follow.play(CLIP)
	return {"ok":true,"handled":true,"member":MEMBER,"active":service.active(),"order":current_order()}

## The order of the living summon, "" without one.
func current_order() -> String:
	var service: Object=_summons()
	return str(service.order) if service!=null and service.active() else ""

## Name bar, current-order ring and refused covers from the live service.
func refresh() -> void:
	if not is_open():return
	var service: Object=_summons()
	var living: bool=service!=null and service.active()
	var order: String=current_order()
	var target: bool=_target()!=null
	var summon: String=str(service.skill.get("name","")) if living else ""
	var state: String="%s|%s|%s|%s" % [living,order,target,summon]
	if state==_shown:return
	_shown=state
	_scene.set_bound_visible(_name_bar,living)
	_scene.set_bound_text(_name_text,summon)
	for key: String in _marks:
		var mark: Dictionary=_marks[key]
		(mark.ring as Sprite2D).visible=key==order
		mark.player.set_bound_visible(mark.block,not living or (key=="attack" and not target))

func _command(order: String) -> Dictionary:
	if not is_open():return {"ok":false}
	var service: Object=_summons()
	var done: bool=service!=null and service.command(order,_target())
	if not done:
		var hud: Object=_hud.get_ref() if _hud!=null else null
		if hud!=null:hud.show_message(REFUSAL)
	refresh()
	return {"ok":done,"order":order}

## The selected monster while it lives; a freed one must not reach the typed
## parameter of command().
func _target() -> TwilightMonster:
	var world: Object=_world.get_ref() if _world!=null else null
	if world==null:return null
	var enemy: Variant=world.get("selected_monster")
	return enemy if is_instance_valid(enemy) and enemy is TwilightMonster and not enemy.dead else null

func _summons() -> Object:
	var world: Object=_world.get_ref() if _world!=null else null
	return _summons_of(world) if world!=null else null

static func _summons_of(world: Object) -> Object:
	var skills: Variant=world.get("original_skills")
	return skills.get("summons") if skills is Object and is_instance_valid(skills) else null

static func _mark(scene: Node2D, out: Dictionary, path: String, texture: Texture2D) -> Dictionary:
	var button: Dictionary=NamedTree.locate(scene,out,path)
	var block: Dictionary=NamedTree.locate(scene,out,path+"/Sp_Block")
	var ring: Sprite2D=_beside(scene,out,path+"/Sp_Deco",texture)
	if not button.get("ok",false) or not block.get("ok",false) or ring==null:return {}
	ring.visible=false
	return {"player":block.player,"block":int(block.offset),"ring":ring,"button":button.player.source_nodes.get(button.offset)}

## `texture` drawn just over the authored sprite `path`, at its own place.
static func _beside(scene: Node2D, out: Dictionary, path: String, texture: Texture2D) -> Sprite2D:
	var located: Dictionary=NamedTree.locate(scene,out,path)
	var node: Node2D=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	if node==null or node.get_parent()==null:return null
	var sprite:=Sprite2D.new()
	sprite.texture=texture
	sprite.material=OriginalMaterial.original_default(texture)
	# The renderer keeps a node's origin on its anchor (the centre of these).
	sprite.position=node.position
	node.add_sibling(sprite)
	return sprite

static func _failed(result: Dictionary) -> Dictionary:
	return result.merged({"ok":false,"handled":false,"code":str(result.get("code",result.get("error","source_summon_command_build_failed")))},true)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}

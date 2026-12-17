extends RefCounted
## Original ToolTipScene's Skill_ToolTip_Layout (728 at 1008,345).
## Only the details with data in the selected TWILIGHT skill are shown.
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Rules=preload("res://scripts/skill_rules.gd")
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const INDEX="res://data/ui/current523_skill_detail_index.json"
const MEMBER="UI/ToolTip/ToolTip_HudType_Skill.csb"
const SHA="1d7512e791b02975dc6be141f443d5f98c746c752ab6c7717ef3998013b32dc2"
const LIST=15176
const ROW="ItemInfo/ListView_BasicInfo/Panel_set"
const POSITION=Vector2(1008.0,-345.0)
const ROW_HEIGHT=20.0
const MAX_ROWS=17
var _scene: Node2D
var _dismiss: Callable
var _target: Node2D
var _locks: Node2D

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func close() -> void:
	var previous: Node2D=_scene
	_scene=null
	_target=null
	_locks=null
	_dismiss=Callable()
	if is_instance_valid(previous):
		previous.hide()
		previous.queue_free()

static func available(pack: RefCounted) -> bool:
	return pack!=null and pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")==SHA and pack.manifest.get("scenes",{}).has(MEMBER)

static func resolve_pack(active: RefCounted) -> RefCounted:
	if available(active): return active
	var installed: RefCounted=COMPLETE.open_selected(INDEX)
	return installed if available(installed) else null

func open(pack: RefCounted,parent: Node,record: Dictionary,hud: Node,dismiss: Callable) -> Dictionary:
	if not available(pack):
		return {"ok":false,"code":"source_skill_detail_not_in_pack"}
	if not is_instance_valid(parent) or not dismiss.is_valid() or str(record.get("name","")).is_empty():
		return {"ok":false,"code":"source_skill_detail_host_unavailable"}
	var skill: Dictionary=record
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	if is_instance_valid(world):
		var service: Variant=world.get("original_skills")
		if service is Object and service.get("catalog") is Object:
			var resolved: Dictionary=service.catalog.resolve(record)
			if not resolved.is_empty():skill=resolved
	var rows: Array=readout(record,skill)
	var spec: Dictionary={
		"Inven_Base/Bg":{"role":"consume"},
		"Title/Label":GradeFx.name_spec(record,str(record.name)),
		"ItemInfo/Text_1":{"exclude":true},
		"ItemInfo/ListView_SetBuff":{"exclude":true},
		"ItemInfo/Btn_Unlock":{"exclude":true},
		"ItemInfo/Btn_Lock":{"exclude":true},
		"ItemInfo/Nd_Help":{"exclude":true},
		"ItemInfo/Nd_Target":{"exclude":true},
		"Btn_Close":{"activate":Callable(self,"_close_pressed")},
	}
	spec.merge(_row_spec(rows[0]))
	var tree=NamedTree.new(pack)
	var out: Dictionary={}
	var built: Dictionary=tree.scene_of(MEMBER,spec,out)
	if not built.get("ok",false):return built
	var next: Node2D=built.scene
	var located: Dictionary=NamedTree.locate(next,out,"ItemInfo/ListView_BasicInfo")
	var list: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	var content: Variant=list.get_meta("source_list_content") if is_instance_valid(list) and list.has_meta("source_list_content") else null
	if not content is Node2D:
		next.free()
		return {"ok":false,"code":"source_skill_detail_list_unavailable"}
	var row_tree=NamedTree.new(pack,{MEMBER:[LIST]})
	for index: int in range(1,rows.size()):
		var row_out: Dictionary={}
		var clone: Dictionary=row_tree.scene_of(MEMBER,_row_spec(rows[index]),row_out)
		if not clone.get("ok",false):
			next.free()
			return clone
		var line: Node2D=clone.scene
		next.add_child(line)
		line.position.y=ROW_HEIGHT*index
	close()
	_scene=next
	_dismiss=dismiss
	next.position=POSITION
	next.z_index=165
	_mount_target(pack,skill)
	if is_instance_valid(world):_mount_lock(pack,world,skill)
	parent.add_child(next)
	return {"ok":true,"handled":true,"member":MEMBER,"rows":rows.size(),"game_state_written":false}

## The tooltip has a transparent unlocked touch area. Reuse its counterpart
## from SkillCard_Tab_Skill_Info (9232) at the authored lock centre.
func _mount_lock(pack: RefCounted, world: Node, skill: Dictionary) -> void:
	var cards: Variant=world.get("skill_cards523")
	if cards==null or not cards.has_method("registered_card"):return
	var id: int=cards.registered_card(str(skill.get("id","")),int(skill.get("source523",{}).get("spell_id",0)))
	if id<=0:return
	var icon: Texture2D=pack.texture({"resourceType":1,"plistFile":"UI_Resource/Atlas_Common.plist","path":"Icn_Btn_Restraint_Off.png"})
	if icon==null:return
	var locked: bool=cards.material_locked(id)
	var spec: Dictionary={
		"ItemInfo/Btn_Unlock":{"enabled_variants_only":true,"activate":_change_lock.bind(world,id,true),"visible":not locked},
		"ItemInfo/Btn_Lock":{"enabled_variants_only":true,"activate":_change_lock.bind(world,id,false),"visible":locked}}
	var result:=NamedTree.layout_branch(pack,MEMBER,SHA,[1000,12264,12972,13020],spec)
	if not result.ok:return
	_locks=result.scene
	var face:=Sprite2D.new()
	face.texture=icon
	face.material=preload("res://scripts/ui/original_ui/source_material.gd").original_default(icon)
	face.position=Vector2(23,-14.5)
	_locks.source_nodes[12264].add_child(face)
	_scene.add_child(_locks)

func _change_lock(world: Node, id: int, locked: bool) -> Dictionary:
	if not is_open() or not is_instance_valid(_locks):return {"ok":false}
	var result: Dictionary=world.skill_cards523.change_material_lock(id,locked)
	if result.ok:
		_locks.set_bound_visible(12264,not locked)
		_locks.set_bound_visible(12972,locked)
	else:world.hud.show_message(result.reason)
	return result

## UI52 keeps Nd_Target in the full layout, outside the admitted tooltip
## scope. Bind only its two authored faces. An older layout or a skill with
## no verified targeting data must still open the ordinary detail.
func _mount_target(pack: RefCounted, skill: Dictionary) -> void:
	var source: Dictionary=skill.get("source523",{})
	if Rules.is_passive(skill) or not source.has_all(["target_kind","targeting_type","area_radius_raw"]):return
	if str(source.target_kind) in ["","None"] or bool(source.get("estimated_self_only",false)):return
	var text:=preload("res://scripts/skills/player_skills523.gd").target_text(source)
	if text.is_empty() or text.contains("("):return
	var spec: Dictionary={
		"Nd_Target/Btn_Targer_Default":{"enabled_variants_only":true,"activate":_show_target.bind(true),"visible":true},
		"Nd_Target/Btn_Targer_More":{"enabled_variants_only":true,"activate":_show_target.bind(false),"visible":false},
		"Btn_Targer_More/Label":{"role":"source_text","text":"대상 : "+text}}
	var result: Dictionary=NamedTree.layout_branch(pack,MEMBER,SHA,[1080,2256,1136,1184],spec)
	if not result.ok:return
	_target=result.scene
	_scene.add_child(_target)

func _show_target(expanded: bool) -> Dictionary:
	if not is_open() or not is_instance_valid(_target):return {"ok":false}
	_target.set_bound_visible(2256,not expanded)
	return _target.set_bound_visible(1136,expanded)

static func _row_spec(row: Array) -> Dictionary:
	return {ROW+"/Text_Title":{"role":"source_text","text":str(row[0])},ROW+"/Text_Desc":{"role":"source_text","text":str(row[1])},ROW+"/Btn_Help":{"exclude":true}}

static func readout(record: Dictionary,skill: Dictionary) -> Array:
	var passive: bool=Rules.is_passive(skill)
	var rows: Array=[["종류","패시브" if passive else "액티브"]]
	var job: String=str(skill.get("display_class",record.get("class","")))
	if not job.is_empty():rows.append(["클래스",job])
	if not passive:
		for field: Array in [["mp","MP"],["hp","HP"]]:
			if skill.get(field[0]) is int or skill.get(field[0]) is float:rows.append([field[1],str(int(skill[field[0]]))])
		if skill.get("cooldown") is int or skill.get("cooldown") is float:rows.append(["재사용","%.1f초" % float(skill.cooldown)])
	var description: String=str(skill.get("runtime_desc",record.get("desc",""))).replace("\r\n","\n")
	# Release and playtest builds: no "(TWILIGHT 설정)" / "추정" provenance.
	description=preload("res://scripts/ui/release_text.gd").body(description)
	var damage: String = preload("res://scripts/skills/player_skills523.gd").damage_summary(skill)
	if not passive and not damage.is_empty(): description = damage + "\n" + description
	for paragraph: String in description.split("\n",false):
		while not paragraph.is_empty() and rows.size()<MAX_ROWS:
			var width: int=mini(15,paragraph.length())
			if width<paragraph.length():
				var whitespace: int=paragraph.left(width+1).rfind(" ")
				if whitespace>0:width=whitespace
			rows.append(["",paragraph.left(width)])
			paragraph=paragraph.substr(width).strip_edges()
	return rows

func _close_pressed() -> Dictionary:
	var dismiss: Callable=_dismiss
	close()
	if dismiss.is_valid():dismiss.call()
	return {"ok":true,"closed":true}

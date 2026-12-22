extends RefCounted
## Original ToolTipScene's Skill_ToolTip_Layout (728 at 1008,345).
## Only the details with data in the selected TWILIGHT skill are shown.
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Rules=preload("res://scripts/skill_rules.gd")
const Scrub=preload("res://scripts/ui/release_screen_scrub.gd")
const HostBooks=preload("res://scripts/shop/host_skill_books523.gd")
const OriginalBooks=preload("res://scripts/shop/source523_skill_books.gd")
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const INDEX="res://data/ui/current523_skill_detail_index.json"
const MEMBER="UI/ToolTip/ToolTip_HudType_Skill.csb"
const SHA="1d7512e791b02975dc6be141f443d5f98c746c752ab6c7717ef3998013b32dc2"
const LIST=15176
## Img_Texture_R: the left half's picture with flipX, both anchored to the
## centre line by their right edge. The original widget flips by a negative
## scale, i.e. around its anchor; the shared renderer flips a nine-slice in
## place, which drew this half over the left one and left the right side bare.
const TEXTURE_RIGHT=21424
const TEXTURE_WIDTH=161.0
## Named from the list down: the cloned rows bind the list alone, so a path
## through ItemInfo left every row after the first on its placeholder text.
const ROW="ListView_BasicInfo/Panel_set"
const POSITION=Vector2(1008.0,-345.0)
const ROW_HEIGHT=20.0
const MAX_ROWS=17
## The authored Text_Desc is 240 wide: 15 Korean letters a row.
const ROW_LETTERS=15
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
	var learning: Array=[]
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	if is_instance_valid(world):
		var service: Variant=world.get("original_skills")
		if service is Object and service.get("catalog") is Object:
			var resolved: Dictionary=service.catalog.resolve(record)
			if not resolved.is_empty():skill=resolved
			learning=learning_rows(record,service.catalog)
	var rows: Array=readout(record,skill,learning)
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
	var right: Variant=next.source_nodes.get(TEXTURE_RIGHT)
	if is_instance_valid(right):right.position.x+=TEXTURE_WIDTH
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

static func is_learned(record: Dictionary,catalog: Object) -> bool:
	return int(catalog.learned.get(str(record.get("id","")),0))>0 or bool(catalog.owned(record)) or not (catalog.source_learning_status(record) as Dictionary).is_empty()

## Rows of a skill that is not learned yet: where its book is sold and the
## first unmet condition. 획득처 and 마법 상인 are the original words (523
## DescData_Korean skill texts: "[획득처 : 혈맹 상인, 마법 상인]"). Other
## routes (drop, card, equipment) are not known here and get no 획득처 row.
static func learning_rows(record: Dictionary,catalog: Object) -> Array:
	if is_learned(record,catalog):return []
	var rows: Array=[]
	if HostBooks.is_book(record) or OriginalBooks.original_book_skill_ids().has(str(record.get("id",""))):rows.append(["획득처","마법 상인"])
	var unmet: String=player_text(str(catalog.reason(record,true)))
	for part: String in _wrapped(unmet):
		rows.append(["조건" if rows.is_empty() or rows[-1][0]=="획득처" else "",part])
	return rows

## Release and playtest builds: whole lines through the screen filter, before
## wrapping would part a developer note ("… 자체 밸런스입니다") from the words
## that mark it. When a line is dropped for one such sentence, its other
## sentences (what the skill does) stay.
static func player_text(text: String,developer: bool=preload("res://scripts/boot/build_flags.gd").developer_ui()) -> String:
	if developer:return text
	var kept: PackedStringArray=[]
	for paragraph: String in text.split("\n",false):
		var shown: String=Scrub.line(paragraph)
		if shown.is_empty():
			var sentences: PackedStringArray=[]
			for sentence: String in paragraph.split(". ",false):
				var part: String=Scrub.line(sentence)
				if not part.is_empty():sentences.append(part.trim_suffix(".")+".")
			shown=" ".join(sentences)
		if not shown.is_empty():kept.append(shown)
	return "\n".join(kept)

static func _wrapped(text: String) -> PackedStringArray:
	var parts: PackedStringArray=[]
	for paragraph: String in text.split("\n",false):
		while not paragraph.is_empty():
			var width: int=mini(ROW_LETTERS,paragraph.length())
			if width<paragraph.length():
				var whitespace: int=paragraph.left(width+1).rfind(" ")
				if whitespace>0:width=whitespace
			parts.append(paragraph.left(width))
			paragraph=paragraph.substr(width).strip_edges()
	return parts

static func readout(record: Dictionary,skill: Dictionary,learning: Array=[]) -> Array:
	var passive: bool=Rules.is_passive(skill)
	var rows: Array=[["종류","패시브" if passive else "액티브"]]
	var job: String=str(skill.get("display_class",record.get("class","")))
	if not job.is_empty():rows.append(["클래스",job])
	if not passive:
		for field: Array in [["mp","MP"],["hp","HP"]]:
			if skill.get(field[0]) is int or skill.get(field[0]) is float:rows.append([field[1],str(int(skill[field[0]]))])
		if skill.get("cooldown") is int or skill.get("cooldown") is float:rows.append(["재사용","%.1f초" % float(skill.cooldown)])
	# Before the description, which is the part the row limit may cut.
	rows.append_array(learning)
	var description: String=str(skill.get("runtime_desc",record.get("desc",""))).replace("\r\n","\n")
	# Release and playtest builds: no "(TWILIGHT 설정)" / "추정" provenance.
	description=player_text(description)
	var damage: String = preload("res://scripts/skills/player_skills523.gd").damage_summary(skill)
	if not passive and not damage.is_empty(): description = damage + "\n" + description
	for part: String in _wrapped(description):
		if rows.size()>=MAX_ROWS:break
		rows.append(["",part])
	return rows

func _close_pressed() -> Dictionary:
	var dismiss: Callable=_dismiss
	close()
	if dismiss.is_valid():dismiss.call()
	return {"ok":true,"closed":true}

extends RefCounted
## Original ToolTipScene's Skill_ToolTip_Layout (728 at 1008,345).
## Only the details with data in the selected TWILIGHT skill are shown.
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Rules=preload("res://scripts/skill_rules.gd")
const ItemIdentity=preload("res://scripts/ui/source523_item_identity.gd")
const Texts=preload("res://scripts/ui/original_ui/source_main_compose_probability_window.gd")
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
const STAT_EFFECTS=preload("res://scripts/progression/stat_effects523.gd")
const TEXTURE_WIDTH=161.0
## Named from the list down: the cloned rows bind the list alone, so a path
## through ItemInfo left every row after the first on its placeholder text.
const ROW="ListView_BasicInfo/Panel_set"
const POSITION=Vector2(1008.0,-345.0)
const ROW_HEIGHT=20.0
## Panel_set's Text_Desc: 240 wide, the column of every value and of the text.
const DESC=16328
const DESC_WIDTH=240.0
## 15 Korean letters fill that column.
const ROW_LETTERS=15
const Rows=preload("res://scripts/resources/current523_definition_rows.gd")
const Wrap=preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const Metrics=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
## The client's sentences of a skill card's lock, as in the skill card window.
const TEXT_LOCKED: Array=["UITextData_Korean",48382,"잠금 상태에서는 합성 및 스킬 강화 재료로 사용할 수 없습니다."]
const TEXT_UNLOCKED: Array=["UITextData_Korean",48392,"잠금이 해제되어 합성 및 스킬 강화 재료로 사용할 수 있습니다."]
const SourceText=preload("res://scripts/ui/original_ui/source_text.gd")
var _scene: Node2D
var _dismiss: Callable
var _target: Node2D
var _locks: Node2D
## The authored list (ListView_BasicInfo, touchable, clipped) scrolls when its
## rows are taller than its 350 px.
var _content: Node2D
var _content_top: float=0.0
var _scroll: float=0.0
var _scroll_min: float=0.0
var _dragging: bool=false

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func close() -> void:
	var previous: Node2D=_scene
	_scene=null
	_target=null
	_locks=null
	_content=null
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
	if is_guardian(record):skill=guardian_skill(record,world)
	elif is_instance_valid(world):
		var service: Variant=world.get("original_skills")
		if service is Object and service.get("catalog") is Object:
			var resolved: Dictionary=service.catalog.resolve(record)
			if not resolved.is_empty():skill=resolved
			learning=merchant_rows(record,service.catalog)+learning_rows(record,service.catalog)
	var rows: Array=readout(record,skill,learning,STAT_EFFECTS.mp_percent(world))
	if str(record.get("local_kind",""))=="elemental_weapon" and is_instance_valid(world):rows.append_array(world.original_skills.local_runtime.elemental_weapon_rows())
	var body: String=description(record,skill)
	if is_instance_valid(world) and not is_guardian(record):body=(body+"\n\n"+need_lines(record,world.get("original_skills"))).strip_edges()
	if is_instance_valid(world) and not is_guardian(record):rows.append_array(proc_rows(record,skill,world.get("original_skills"),body))
	var spec: Dictionary={
		"Inven_Base/Bg":{"role":"consume"},
		"Title/Label":GradeFx.name_spec(record,str(record.name).trim_suffix(" (장비)")),
		"ItemInfo/Text_1":{"exclude":true},
		"ItemInfo/ListView_SetBuff":{"exclude":true},
		"ItemInfo/Btn_Unlock":{"exclude":true},
		"ItemInfo/Btn_Lock":{"exclude":true},
		"ItemInfo/Nd_Help":{"exclude":true},
		"ItemInfo/Nd_Target":{"exclude":true},
		"Btn_Close":{"activate":Callable(self,"_close_pressed")},
	}
	spec.merge(_row_spec(rows[0]))
	spec["ItemInfo/ListView_BasicInfo"]={"input":Callable(self,"_list_input")}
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
	# Further rows are the authored row again, one row lower inside the list.
	var row_tree=NamedTree.new(pack,{MEMBER:[LIST]})
	var to_scene: Transform2D=_relative(content,next)
	for index: int in range(1,rows.size()):
		var row_out: Dictionary={}
		var clone: Dictionary=row_tree.scene_of(MEMBER,_row_spec(rows[index]).merged({"ListView_BasicInfo":{"input":Callable(self,"_list_input")}}),row_out)
		if not clone.get("ok",false):
			next.free()
			return clone
		var line: Node2D=clone.scene
		line.transform=to_scene.affine_inverse()*Transform2D(0.0,Vector2(0.0,ROW_HEIGHT*index))
		content.add_child(line)
	var written: Dictionary=_add_text(next,content,body,rows.size()+1)
	if not written.get("ok",false):
		next.free()
		return written
	var list_height: float=NamedTree.list_size(out,pack,MEMBER,"ItemInfo/ListView_BasicInfo").y
	var right: Variant=next.source_nodes.get(TEXTURE_RIGHT)
	if is_instance_valid(right):right.position.x+=TEXTURE_WIDTH
	close()
	_scene=next
	_dismiss=dismiss
	_content=content
	_content_top=content.position.y
	_scroll=0.0
	_scroll_min=minf(0.0,list_height-ROW_HEIGHT*float(rows.size()+1+int(written.lines)))
	_dragging=false
	next.position=POSITION
	next.z_index=165
	_mount_target(pack,skill)
	if is_instance_valid(world):_mount_lock(pack,world,skill)
	parent.add_child(next)
	return {"ok":true,"handled":true,"member":MEMBER,"rows":rows.size(),"lines":written.lines,"scroll_min":_scroll_min,"game_state_written":false}

static func _relative(node: Node2D,ancestor: Node) -> Transform2D:
	var result: Transform2D=node.transform
	var parent: Node=node.get_parent()
	while parent!=null and parent!=ancestor:
		if parent is Node2D:result=parent.transform*result
		elif parent is Control:result=Transform2D(0.0,parent.position)*result
		parent=parent.get_parent()
	return result

## The description under the rows, after an empty one: one text of the row's own Text_Desc font,
## size, colour and column, as tall as it needs, at the pitch of the rows.
func _add_text(next: Node2D,content: Node2D,body: String,at_row: int) -> Dictionary:
	if body.is_empty():return {"ok":true,"lines":0}
	var row: Variant=next.source_nodes.get(DESC)
	var first: Variant=row.get_meta("source_text") if is_instance_valid(row) and row.has_meta("source_text") else null
	if not first is Node2D:return {"ok":false,"code":"source_skill_detail_text_unavailable"}
	var options: Dictionary=first.original_options.duplicate(true)
	var font_size: int=int(options.fontSize)
	var wrapped: Dictionary=Wrap.flow_lines(first.original_font,body,font_size,DESC_WIDTH)
	if not wrapped.get("ok",false):return wrapped
	var lines: PackedStringArray=wrapped.lines
	var height: float=ROW_HEIGHT*float(lines.size())
	options.text="\n".join(lines)
	options["_cocos_wrap"]=false
	options["_line_spacing"]=ROW_HEIGHT-Metrics.line_height(first.original_font,font_size)
	var holder:=Node2D.new()
	var label: Node2D=SourceText.new()
	var configured: Dictionary=label.configure(first.original_font,options,Vector2(DESC_WIDTH,height))
	if not configured.get("ok",false):
		label.free()
		holder.free()
		return configured
	holder.name="Description"
	holder.add_child(label)
	holder.set_meta("source_text",label)
	# A source text hangs from the top of its box (y up): keep the box's top.
	holder.transform=_relative(first,content)
	holder.position.y+=ROW_HEIGHT*float(at_row)+height-first.original_size.y
	holder.modulate=first.modulate
	content.add_child(holder)
	return {"ok":true,"lines":lines.size()}

func _list_input(event: InputEvent) -> void:
	if not is_open() or not is_instance_valid(_content):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		_dragging=event.pressed and not event.is_canceled()
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.y
	elif event is InputEventMouseMotion and _dragging:delta=event.relative.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=ROW_HEIGHT*3.0*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0:return
	# The list gets viewport events (source_button_router connect_list_input).
	var scale_y: float=absf(_content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
	_scroll=clampf(_scroll+delta,_scroll_min,0.0)
	_content.position.y=_content_top+_scroll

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
		world.hud.show_message(Texts.original_text(TEXT_LOCKED if locked else TEXT_UNLOCKED))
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

## A 수호성 use skill (growth_runtime.guardian_skill_record), not a catalog one.
static func is_guardian(record: Dictionary) -> bool:
	return record.get("origin")=="TWILIGHT_GUARDIAN523"

## A copy of the record that names the SpellClass row of its current stage,
## where original_text finds the description.
static func guardian_skill(record: Dictionary,world: Node) -> Dictionary:
	var skill: Dictionary=record.duplicate(true)
	var growth: Variant=world.get("growth") if is_instance_valid(world) else null
	var rewards: Array=growth.guardian_rewards(str(record.id).trim_prefix("guardian:")) if growth is Object else []
	if not rewards.is_empty():skill["source523"]={"spell_id":int(rewards[0].spell.ID)}
	return skill

static func is_learned(record: Dictionary,catalog: Object) -> bool:
	return int(catalog.learned.get(str(record.get("id","")),0))>0 or bool(catalog.owned(record)) or not (catalog.source_learning_status(record) as Dictionary).is_empty()

## Rows of a skill that is not learned yet: where its book is sold and the
## first unmet condition. The row says where TWILIGHT sells the book (구입, as
## the merchant windows say); 획득처 stays the word of the original text below it,
## which names the original routes ("[획득처 : 혈맹 상인, 마법 상인]"). Other routes (drop, card, equipment) get no row.
static func learning_rows(record: Dictionary,catalog: Object) -> Array:
	if is_learned(record,catalog):return []
	var rows: Array=[]
	if HostBooks.is_book(record) or OriginalBooks.original_book_skill_ids().has(str(record.get("id",""))):rows.append(["구입","마법 상인"])
	var unmet: String=player_text(str(catalog.reason(record,true)))
	for part: String in _wrapped(unmet):
		rows.append(["조건" if rows.is_empty() or rows[-1][0]=="구입" else "",part])
	return rows

## A skill built from its own rows is not in original_book_skill_ids: whether
## the 마법 상인 sells its book is read from the merchant's goods.
static func merchant_rows(record: Dictionary,catalog: Object) -> Array:
	if not bool(record.get("source_bag_book",false)) or is_learned(record,catalog):return []
	var spell: int=int(record.get("source_spell_class_id",0))
	if spell<=0:return []
	for sale: Dictionary in Rows.related("MerchantGoods","MerchantsID",HostBooks.MERCHANT_ID):
		if int(sale.get("DialogActionTypeID",0))==1 and int(Rows.row("BuffCard",int(sale.get("LimitRepeatedBuyCardID",0))).get("SpellClassID",0))==spell:return [["구입","마법 상인"]]
	return []

## Rows of a learned ON/OFF skill or attack proc: its state now, the material
## of one proc unless the text below names it, and the weapon it lacks.
static func proc_rows(record: Dictionary,skill: Dictionary,service: Variant,body: String) -> Array:
	var id: String=str(record.get("id",""))
	if not service is Object or not service.catalog.owned(record):return []
	var toggle: bool=str(skill.get("mode",""))=="toggle_proc" or service.progression.is_toggle(skill)
	var form: bool=not service.attack_forms.forms(id).is_empty()
	if not toggle and not service.original_procs.data().has(id):return []
	var rows: Array=[]
	if toggle or form:rows.append(["상태","ON" if (service.attack_forms.is_on(id) if form else service.original_procs.is_on(id)) else "OFF"])
	if form:rows.append(["전환","퀵슬롯을 위로 끌기"])
	elif skill.has("switch523"):rows.append(["전환","퀵슬롯에 등록해 켜고 끄기"])
	for item: String in skill.get("proc_items",{}):
		if not body.contains(item):rows.append(["재료","%s %d개" % [item,int(skill["proc_items"][item])]])
	var title: String="조건"
	for part: String in _wrapped(service.original_procs.weapon_need(id,true if toggle else null)):
		rows.append([title,part])
		title=""
	return rows

## The original's own description of this skill (SpellClass.EffectDescID ->
## DescData_Korean), with its line breaks; "" when the tables or the text are
## missing.
static func original_text(skill: Dictionary) -> String:
	# A skill built from its own rows (m523:spell:<ID>) carries the row's ID.
	var id: int=int((skill.get("source523",{}) as Dictionary).get("spell_id",skill.get("source_spell_class_id",0)))
	if id<=0:return ""
	var text_id: Variant=Rows.row("SpellClass",id).get("EffectDescID")
	if not (text_id is int or text_id is float) or int(text_id)<=1:return ""
	return str(Rows.row("DescData_Korean",int(text_id)).get("Description","")).replace("\r\n","\n").replace("\r","\n").strip_edges()

## The same text for the self-made skill window on a release screen. Its own
## summary names BonusType and InvokeOptionType rows (MeleeEvasion 8.0), which
## debug builds keep. The summary stays for a skill without an original text.
static func plain_summary(skill: Dictionary,summary: String,developer: bool=preload("res://scripts/boot/build_flags.gd").developer_ui()) -> String:
	var text: String="" if developer else original_text(skill)
	if text.is_empty():return summary
	return text+"\n\n"+str(skill.note523) if skill.has("note523") else text

## What the detail says below its rows: the original text, or the game's own
## one for a skill without it (user 2026-12-22: 스킬 창은 원본 형식). An
## attack skill keeps its 기본 피해 line in front: the original text never
## gives the number.
static func description(record: Dictionary,skill: Dictionary) -> String:
	var text: String=original_text(skill)
	# Release and playtest builds: no "(TWILIGHT 설정)" / "추정" provenance.
	if text.is_empty():text=player_text(str(skill.get("runtime_desc",record.get("desc",""))).replace("\r\n","\n"))
	# What the original text leaves out of a rule the player must know.
	if skill.has("note523"):text=(text+"\n\n"+str(skill.note523)).strip_edges()
	var damage: String="" if Rules.is_passive(skill) else str(preload("res://scripts/skills/player_skills523.gd").damage_summary(skill))
	return text if damage.is_empty() else (damage+"\n\n"+text).strip_edges()

## A part of the skill that waits for another one, while that is not learned.
## The original text above stays as it is. Learned or not, the skill shows it.
static func need_lines(record: Dictionary,service: Variant) -> String:
	if not service is Object or not service.get("catalog") is Object or not service.catalog.get("source523") is Object:return ""
	var catalog: Object=service.catalog
	var lines: PackedStringArray=[]
	for id: String in catalog.source523.child_needs(str(record.get("id",""))):
		var name: String=str(catalog.by_id.get(id,{}).get("name",""))
		if name.is_empty() or int(catalog.learned.get(id,0))>0:continue
		lines.append(ItemIdentity.particles("%s(을)(를) 배우면 켜지는 효과가 있습니다" % name,name))
	return "\n".join(lines)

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

## A row value in lines of the authored column width.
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

static func readout(record: Dictionary,skill: Dictionary,learning: Array=[],mp_percent: int=0) -> Array:
	var passive: bool=Rules.shown_passive(skill)
	var rows: Array=[["종류","패시브" if passive else "액티브"]]
	var job: String=str(skill.get("display_class",record.get("class","")))
	if not job.is_empty():rows.append(["클래스",job])
	if not passive:
		if skill.has("attack_change523"):skill=skill.attack_change523.off
		for field: Array in [["mp","MP"],["hp","HP"]]:
			if skill.get(field[0]) is int or skill.get(field[0]) is float:rows.append([field[1],str(STAT_EFFECTS.reduced_mp(int(skill.mp),mp_percent) if field[0]=="mp" else int(skill[field[0]]))])
		if skill.has("attack_paced"):rows.append(["재사용","일반 공격 간격"])
		elif skill.get("cooldown") is int or skill.get("cooldown") is float:rows.append(["재사용","%.1f초" % float(skill.cooldown)])
		if is_guardian(record) or Rules.hand_only(record):
			# "재료" is the original's word (its craft windows); 명예 코인 is
			# SpellMaterialType 41 of the SpellClass row, with its amount.
			for material: String in record.get("items",{}):rows.append(["재료","%s %d개" % [material,int(record["items"][material])]])
	rows.append_array(learning)
	return rows

func _close_pressed() -> Dictionary:
	var dismiss: Callable=_dismiss
	close()
	if dismiss.is_valid():dismiss.call()
	return {"ok":true,"closed":true}

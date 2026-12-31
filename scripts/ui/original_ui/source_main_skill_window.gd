extends RefCounted
## The original 523 skill window: Skill_All (frame, close, tab strip,
## ScrollView_All, 상세 보기) at its FloatingUiScene place. The current job's
## skills (the existing skills window's list: hud.job_skills filtered by job,
## grade then name) are original MainFloating/Slot_Skill slots, four per row
## inside ScrollView_All; each shows the skill's original picture
## (Source523SkillBuffImages), the authored Img_Disabled cover while the
## skill is not learned and the authored passive mark. Tapping a slot selects
## it (Sp_slot_select). 상세 보기 opens the original detail
## (ToolTip_HudType_Skill, source_main_skill_detail); the self-made workspace
## stays only for packs without that scene.
## The tab strip is one Skill_Tab_Btn per tab: 전체 (every listed skill),
## 정령 (요정 only: the elemental school skills, record school fire / earth /
## water / wind; ScrollView_Special), 전용 (the card-bound skills, original
## SpellLearnLimit.LimitBuffCardID -> record approx_required_card;
## ScrollView_MythSkill) and 특수 (the skills worn equipment gives, record
## equipment_spell523, and the opened 수호성 use skills, growth's
## guardian_skill_record; Nd_ItempEquip with its 착용 스킬 notice). The captions
## are the original's; which skills a tab lists is a TWILIGHT approximation
## (미확인), but for one written rule: opened 수호성 use skills belong to 특수
## (UIStaticTextData SKILLTREE_TOOLTIP\PANEL_2\LABEL_HELP). They are listed in
## 전체 too, only while opened, and share one cooldown. A slot shows
## the remaining cooldown (world.skill_cooldowns, Label_CoolTime), the quick
## slot's original count (Text_Amount: ammo or stackable charges only) and
## the equipment mark of an equipment skill; times refresh four times a
## second. A tap shows the skill's name over the slot for a moment, as a tap
## on a bag slot shows the item's name (TWILIGHT single-tap name).
## 스킬 카드 opens the 스킬 카드 window; 속성 변경 (요정) and 디버프 (마법사,
## the MagicMaster groups) open the existing 스킬 계열 전환 screen, which
## holds the original GameClassSpellGroup choice, cost and save.
## Every listed skill is reachable: rows are built only near the view.
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SummonCommands=preload("res://scripts/ui/original_ui/source_main_summon_command_window.gd")
const Detail=preload("res://scripts/ui/original_ui/source_main_skill_detail.gd")
const Images=preload("res://scripts/ui/source523_skill_buff_images.gd")
const RULES=preload("res://scripts/skill_rules.gd")
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const QUICK=preload("res://scripts/ui/original_ui/source_main_quickslot_bindings.gd")
const ROOT="UI/FloatingUi/Skill_All.csb"
const TAB="UI/FloatingUi/Skill_Tab_Btn.csb"
const SLOT="UI/MainFloating/Slot_Skill.csb"
## Slot_Skill keeps its button, skill picture group, marks and selection.
const MEMBER_SCOPES={SLOT:[20348,16896,10540,1228]}
const REQUIRED: Array[String]=[ROOT,TAB,SLOT]
const GRADES: Array[String]=["일반","고급","희귀","영웅","전설","신화","유일"]
const COLUMNS: int=4
const PITCH: float=78.0
## tab -> [Skill_Tab_Btn panel, pressed button, released button, scroll view]
const TABS: Dictionary={
	"all":["Panel_All","Btn_All_On","Btn_All_Off","ScrollView_All"],
	"spirit":["Panel_Skill","Btn_Skill_On","Btn_Skill_Off","ScrollView_Special"],
	"myth":["Panel_MythSkill","Btn_MythSkill_On","Btn_MythSkill_Off","ScrollView_MythSkill"],
	"equip":["Panel_EquipSkill","Btn_EquipSkill_On","Btn_Equip_Off","Nd_ItempEquip/ScrollView_EquipSkill"],
}
## The captions whose CSB text differs from the client's own text table.
## UIStaticTextData_Korean keys a text by its widget path (TextDesc). Nearly
## every authored CSB text has such a row, and the live notices are in the
## table only (MONSTERBOOK_ALL\LABEL_COLLECTIONGUIDE names 2026-10 dates the
## CSB does not have), so the table is taken as the text the client shows.
## In Skill_All and Skill_Tab_Btn only these two differ; 전체, 정령, 특수
## (Panel_EquipSkill), 상세 보기, 속성 변경, 디버프 and the 착용 스킬 notice
## read the same in both and stay the CSB's own.
## Constants, not a table read on open: TextDesc has no index and reading the
## 21,046 rows took 0.12 s each time, about a whole reopen of this window.
## original_ui_skill_window_tabs_test compares them with the rows.
const TAB_TEXT: Dictionary={
	# SKILL_TAB_BTN\PANEL_MYTHSKILL\BTN_MYTHSKILL_ON|OFF\LABEL (CSB: 특수)
	"myth":"전용",
}
# SKILL_ALL\MENU_BUTTON\BTN_SKILLCARD\NORMAL|DISABLED\LABEL (CSB: 스킬 카드)
const SKILL_CARD_TEXT: String="스킬카드"
const SPIRIT_SCHOOLS: Array[String]=["fire","earth","water","wind"]
const TAB_PITCH: float=70.0
const REFRESH_SECONDS: float=0.25
signal closed
var _pack: RefCounted
var _tree: RefCounted
var _hud: WeakRef
var _parent: WeakRef
var _scene: Node2D
var _content: Node2D
var _records: Array[Dictionary]=[]
var _selected: String=""
var _scroll: float=0.0
var _scroll_min: float=0.0
var _drag: bool=false
var _moved: float=0.0
var last_result: Dictionary={}
var tab: String="all"
var _timer: Timer
var _search_parts: Dictionary={}
var _detail: RefCounted
var _detail_restore: Callable
var _detail_pack: RefCounted
var _detail_pack_checked: bool=false
## Only the rows near the visible part of the list exist as nodes: a class
## lists 200+ skills, each Slot_Skill is ~40 nodes, and building
## all of them (again on every selection tap) froze phones for many seconds
## (2026-11-14 phone record: 11,133 nodes, 18.8 s frame after "ui.scene_scope
## ×243"). Rows are added/removed as the list scrolls.
const ROW_MARGIN: int=1
var _slots: Dictionary={}
var _view: Vector2=Vector2.ZERO
var _left: float=0.0
var _pictures: int=0

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_skill_window_member_missing","member":member}
	if _pack!=pack:
		_detail_pack=null
		_detail_pack_checked=false
	_pack=pack
	_tree=NamedTree.new(pack,MEMBER_SCOPES)
	_hud=weakref(hud)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func open(parent: Node) -> Dictionary:
	if not is_instance_valid(parent):return _fail("source_skill_window_host_unavailable")
	_parent=weakref(parent)
	_scroll=0.0
	tab="all"
	return _stage()

func close() -> void:
	_hide_name()
	_close_companion()
	if _detail!=null:_detail.close()
	_detail=null
	_detail_restore=Callable()
	var previous: Node2D=_scene
	_scene=null
	_content=null
	_search_parts.clear()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func selected() -> String:
	return _selected

func records() -> Array[Dictionary]:
	return _records

## The current job's skills, the way the existing window lists them.
func _skills(hud: Node) -> Array[Dictionary]:
	var world: Node=hud.get_parent()
	var catalog: Object=world.original_skills.catalog
	var job: String=str(hud.character_state.get("job_class","기사"))
	var source_class: int=int(world.BASE508.source_class_id(job))
	var list: Array[Dictionary]=[]
	for value: Variant in hud.job_skills:
		if not value is Dictionary:continue
		var record: Dictionary=value
		# A skill with no original 523 spell is not shown (user rule 2026-12-08).
		if catalog.has_method("original_chain_bound") and not catalog.original_chain_bound(record):continue
		# A map skill (GivenSpellClassID) is listed only while its Land gives it.
		if record.has("map_spell523") and not catalog.owned(record):continue
		var status: Dictionary=catalog.source_learning_status(record)
		var source_for_job: bool=not status.is_empty() and int(status.learned_class_id)==source_class
		var allowed: Array=record.get("classes",[record.get("class","공용")])
		if not allowed.has(job) and not allowed.has("공용") and str(record.get("class",""))!="공용" and not source_for_job:continue
		list.append(record)
	list.append_array(guardian_records(world))
	list.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var ga: int=GRADES.find(str(a.get("grade","일반")))
		var gb: int=GRADES.find(str(b.get("grade","일반")))
		return str(a.get("name",""))<str(b.get("name","")) if ga==gb else ga<gb)
	return list.filter(func(record: Dictionary) -> bool: return in_tab(record,tab))

## The opened 수호성 use skills, each exactly growth's own record (its picture
## is given only for an unchanged one).
static func guardian_records(world: Node) -> Array[Dictionary]:
	var found: Array[Dictionary]=[]
	var growth: Variant=world.get("growth")
	if not growth is Object or not (growth as Object).has_method("guardian_skill_record"):return found
	for id: Variant in (growth.state as Dictionary).get("nodes",[]):
		var record: Dictionary=growth.guardian_skill_record("guardian:"+str(id))
		if not record.is_empty():found.append(record)
	return found

## True when `record` belongs to tab `name`.
static func in_tab(record: Dictionary, name: String) -> bool:
	match name:
		"spirit":return str(record.get("class",""))=="요정" and str(record.get("school","")) in SPIRIT_SCHOOLS
		"myth":return int(record.get("approx_required_card",0))!=0
		"equip":return record.has("equipment_spell523") or Detail.is_guardian(record)
	return true

## The tabs the current job shows (정령 is the 요정's).
static func tabs_for(job: String) -> Array[String]:
	var names: Array[String]=["all"]
	if job=="요정":names.append("spirit")
	names.append_array(["myth","equip"])
	return names

## The 계열 전환 button the job shows: 속성 변경 (요정), 디버프 (마법사) or none.
## User decision 2026-12-11 ("원본처럼"): the original Skill_All 속성 변경
## (Btn_Property) is back for the 요정, replacing the 2026-11-21 removal for
## it. 디버프 (마법사, Btn_MagicMaster) is back too (user decision 2026-12-31).
## 투사 "각성": the free choice of 드래곤 마스터리 (same day). 추정: no row names
## its button, so it is Btn_Property with its own text.
const GROUP_CONVERSION_JOBS: Array[String]=["요정","마법사","투사"]

static func group_button(job: String) -> String:
	return {"요정":"Btn_Property","마법사":"Btn_MagicMaster","투사":"Btn_Property"}.get(job,"")

static func _id(record: Dictionary) -> String:
	return str(record.get("id",record.get("name","")))

func _stage() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if parent==null or hud==null:return _fail("source_skill_window_host_unavailable")
	var job: String=str(hud.character_state.get("job_class","기사"))
	var shown_tabs: Array[String]=tabs_for(job)
	if tab not in shown_tabs:tab="all"
	var phase: int=FRAME_HITCH.now()
	_records=_skills(hud)
	phase=FRAME_HITCH.detail_next("skills.window_list",phase)
	var ids: Array=_records.map(func(r: Dictionary) -> String: return _id(r))
	if _selected not in ids:_selected=""
	var scroll_name: String=str(TABS[tab][3])
	var spec: Dictionary={
		"Btn_Close":{"activate":Callable(self,"_close_requested")},
		"ScrollView_All":{"exclude":true},
		"ScrollView_Special":{"exclude":true},
		"ScrollView_MythSkill":{"exclude":true},
		"Nd_ItempEquip":{"exclude":tab!="equip","visible":true},
		"Nd_ItempEquip/Label_Notice":{"visible":tab=="equip" and _records.is_empty()},
		"Tab/ListView":{"role":"source_list","row_offsets":[],"input":Callable(_tree,"_ignore_input")},
		"Menu_Button/Btn_Search":{"activate":Callable(self,"_detail_requested"),"displaystate":not _selected.is_empty()},
		"Menu_Button/Btn_Search/Normal":{"visible":not _selected.is_empty()},
		"Menu_Button/Btn_Search/Disabled":{"visible":_selected.is_empty()},
		"Menu_Button/Btn_SkillCard":{"activate":Callable(self,"_skill_cards_requested")},
		"Menu_Button/Btn_SkillCard/Normal/Label":{"role":"source_text","text":SKILL_CARD_TEXT},
		"Menu_Button/Btn_SkillCard/Disabled/Label":{"role":"source_text","text":SKILL_CARD_TEXT},
		"Menu_Button/Btn_Property":{"visible":false},
		"Menu_Button/Btn_MagicMaster":{"visible":false},
	}
	spec[scroll_name]={"visible":true,"role":"source_scroll","input":Callable(self,"_list_input")}
	# The 전체 메뉴 tile stays retired (2026-11-21 #1, not an original menu);
	# the 요정's original 속성 변경 opens the conversion (2026-12-11).
	var group: String=group_button(job) if job in GROUP_CONVERSION_JOBS else ""
	if not group.is_empty():
		var ready: bool=_group_conversion_ready(hud)
		spec["Menu_Button/"+group]={"visible":true,"activate":Callable(self,"_group_requested"),"displaystate":ready}
		spec["Menu_Button/"+group+"/Normal"]={"visible":ready}
		spec["Menu_Button/"+group+"/Disabled"]={"visible":not ready}
		if job=="투사":
			for state: String in ["Normal","Disabled"]:spec["Menu_Button/"+group+"/"+state+"/Label"]={"role":"source_text","text":"각성"}
	var out: Dictionary={}
	var reads: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,out,reads)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	var scroll: Dictionary=NamedTree.locate(next,out,scroll_name)
	var scroll_node: Variant=scroll.player.source_nodes.get(scroll.offset) if scroll.get("ok",false) else null
	var content: Node2D=_scroll_content(scroll_node)
	if content==null:
		next.free()
		return _fail("source_skill_window_scroll_content_missing")
	var view: Vector2=NamedTree.list_size(out,_pack,ROOT,scroll_name,reads)
	_view=view
	# Four 78-wide Slot_Skill buttons centred in the 326-wide view, rows top-down.
	_left=(view.x-PITCH*float(COLUMNS))*0.5
	_slots={}
	_refused_slots={}
	_pictures=0
	# One Skill_Tab_Btn per shown tab, left to right in the tab strip.
	var tabs: Dictionary=NamedTree.locate(next,out,"Tab/ListView")
	var tab_node: Variant=tabs.player.source_nodes.get(tabs.offset) if tabs.get("ok",false) else null
	var tab_content: Variant=(tab_node.get_meta("source_list_content") if tab_node.has_meta("source_list_content") else null) if is_instance_valid(tab_node) else null
	var tab_scenes: int=0
	for index: int in shown_tabs.size():
		var name: String=shown_tabs[index]
		var tab_spec: Dictionary={}
		for other: String in TABS:
			if other!=name:tab_spec[str(TABS[other][0])]={"exclude":true}
		var panel: String=str(TABS[name][0])
		tab_spec[panel+"/"+str(TABS[name][1])]={"exclude":name!=tab,"visible":true,"activate":Callable(self,"_tab_requested").bind(name)}
		tab_spec[panel+"/"+str(TABS[name][2])]={"exclude":name==tab,"visible":true,"activate":Callable(self,"_tab_requested").bind(name)}
		tab_spec[panel+"/Sp_New"]={"exclude":true}
		if TAB_TEXT.has(name):
			tab_spec[panel+"/"+str(TABS[name][1])+"/Label"]={"role":"source_text","text":TAB_TEXT[name]}
			tab_spec[panel+"/"+str(TABS[name][2])+"/Label"]={"role":"source_text","text":TAB_TEXT[name]}
		var tab_out: Dictionary={}
		var tab_scene: Dictionary=_tree.scene_of(TAB,tab_spec,tab_out,reads)
		if not tab_scene.get("ok",false):continue
		if tab_content is Node2D:
			tab_scene.scene.position=Vector2(35.0+TAB_PITCH*float(index),-23.0)
			tab_content.add_child(tab_scene.scene)
			tab_scenes+=1
		else:tab_scene.scene.free()
	FRAME_HITCH.detail("skills.window_nodes",phase)
	var previous: Node2D=_scene
	# Skill_All_Layout sits at (1008, 345) in FloatingUiScene.
	next.position=Vector2(1008.0,-345.0)
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_content=content
	_search_parts={
		"button":NamedTree.locate(next,out,"Menu_Button/Btn_Search"),
		"normal":NamedTree.locate(next,out,"Menu_Button/Btn_Search/Normal"),
		"disabled":NamedTree.locate(next,out,"Menu_Button/Btn_Search/Disabled"),
	}
	var rows: int=ceili(float(_records.size())/float(COLUMNS))
	_scroll_min=minf(0.0,view.y-PITCH*float(rows))
	_scroll=clampf(_scroll,_scroll_min,0.0)
	_content.position.y=_scroll_base+_scroll
	var filled: bool=_ensure_visible_rows(reads,FILL_USEC)
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	_timer=Timer.new()
	_timer.wait_time=REFRESH_SECONDS
	_timer.autostart=true
	_timer.timeout.connect(refresh_times)
	next.add_child(_timer)
	last_result={"ok":true,"handled":true,"member":ROOT,"skills":_records.size(),"pictures":_pictures,"selected":_selected,"built_slots":_slots.size(),"tab":tab,"tabs":shown_tabs,"tab_scenes":tab_scenes,"group_button":group}
	_filling=null if filled else next
	_fill_reads={} if filled else reads
	_fill_later()
	return last_result

## The rest of the slots of a window just shown, a few per frame from the top:
## the first open read every picture of 28 slots inside the tap.
const FILL_USEC: int=8000
var _filling: Node2D
## Slots the layout refused, not asked again while the window fills.
var _refused_slots: Dictionary={}

## True while slots of the shown window are still to come.
func filling() -> bool:
	return is_instance_valid(_filling) and _filling==_scene

## The scene records the slots of this window share while it fills.
var _fill_reads: Dictionary={}

## One wait for the next frame at a time: another tab built meanwhile goes on
## with the wait of the one before.
func _fill_later() -> void:
	if not is_instance_valid(_filling):return
	var tree: SceneTree=_filling.get_tree()
	if tree==null:_fill_next(0)
	elif not tree.process_frame.is_connected(_fill_next):tree.process_frame.connect(_fill_next,CONNECT_ONE_SHOT)

func _fill_next(budget: int=FILL_USEC) -> void:
	var filled: bool=not filling() # closed meanwhile
	if not filled:
		filled=_ensure_visible_rows(_fill_reads,budget)
		last_result["pictures"]=_pictures
		last_result["built_slots"]=_slots.size()
	if filled:
		_filling=null
		_fill_reads={}
	else:_fill_later()

func _tab_requested(name: String) -> Dictionary:
	if name==tab:return {"ok":true,"same":true}
	tab=name
	_scroll=0.0
	return _stage()

## The remaining cooldown of `record` (seconds; 0 ready).
func cooldown_of(record: Dictionary) -> float:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if hud!=null else null
	var cooldowns: Variant=world.get("skill_cooldowns") if world!=null else null
	if not cooldowns is Dictionary:return 0.0
	return maxf(float(cooldowns.get(str(record.get("name","")),0.0)),float(cooldowns.get(_id(record),0.0)))

static func cooldown_text(seconds: float) -> String:
	if seconds<=0.0:return ""
	return "%.1f" % seconds if seconds<10.0 else str(ceili(seconds))

## Live cooldown / count labels of the built slots.
func refresh_times() -> int:
	var changed: int=0
	for index: int in _slots:
		var slot: Dictionary=_slots[index]
		if index>=_records.size():continue
		var record: Dictionary=_records[index]
		for pair: Array in [["cooldown",cooldown_text(cooldown_of(record))],["amount",_amount_text(record)]]:
			var label: Variant=slot.get(pair[0])
			if not label is Dictionary or not is_instance_valid(label.player):continue
			var text: String=str(pair[1])
			if str(label.get("text",""))==text:continue
			label.text=text
			if not text.is_empty():label.player.set_bound_text(int(label.offset),text)
			label.player.set_bound_visible(int(label.offset),not text.is_empty())
			changed+=1
	return changed

## Text_Amount by the quick slot's original count rule (same Slot_Skill):
## an ammo skill's ammo count or a stackable spell's charges. A skill that
## only spends bag materials shows no count (the client keeps no spell
## counter for it; user report 2026-12-08: "14523" was 명예 코인 casts).
func _amount_text(record: Dictionary) -> String:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if hud!=null else null
	if world==null or not world.has_method("_quickslot_ammo_source"):return ""
	var ammo: Dictionary=world.call("_quickslot_ammo_source",{"kind":"skill","id":str(record.get("name",""))})
	if ammo.is_empty():return ""
	var shown: Dictionary=QUICK.amount_presentation(true,"",ammo)
	return str(shown.get("text","")) if bool(shown.get("visible",false)) else ""

func _group_conversion_ready(hud: Node) -> bool:
	var world: Node=hud.get_parent()
	var conversion: Variant=world.get("spell_group_conversion") if world!=null else null
	return conversion is Object and str((conversion as Object).call("opening_problem"))=="" and hud.has_method("_navigate")

## 스킬 카드: the 스킬 카드 window (the menu's own entry).
func _skill_cards_requested() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not hud.has_method("_navigate"):return _fail("source_skill_window_host_unavailable")
	close()
	hud.call("_navigate","skill_card523")
	return {"ok":true,"routed":"skill_card523"}

## 속성 변경 / 디버프: the existing 스킬 계열 전환 screen.
func _group_requested() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_skill_window_host_unavailable")
	if not _group_conversion_ready(hud):
		var world: Node=hud.get_parent()
		var conversion: Variant=world.get("spell_group_conversion") if world!=null else null
		var problem: String=str((conversion as Object).call("opening_problem")) if conversion is Object else "계열 전환을 사용할 수 없습니다"
		if hud.has_method("show_message"):hud.call("show_message",problem)
		return {"ok":false,"handled":true,"code":"source_skill_window_group_conversion_unavailable","reason":problem}
	close()
	# The retired menu section is not navigable; the original button has its
	# own entry (renewal_hud.open_spell_group_conversion).
	if hud.has_method("open_spell_group_conversion"):hud.call("open_spell_group_conversion")
	else:hud.call("_navigate","spell_groups")
	return {"ok":true,"routed":"spell_groups"}

## Rows from the first partly visible one to the last, plus ROW_MARGIN.
func visible_row_range() -> Vector2i:
	var rows: int=ceili(float(_records.size())/float(COLUMNS))
	var first: int=maxi(0,floori(-_scroll/PITCH)-ROW_MARGIN)
	var last: int=mini(rows-1,ceili((-_scroll+_view.y)/PITCH)+ROW_MARGIN)
	return Vector2i(first,last)

## Builds the missing slots of the visible rows; with `budget` (usec) it stops
## after the slot that used it up and returns false.
func _ensure_visible_rows(reads: Dictionary={}, budget: int=0) -> bool:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not is_instance_valid(_content):return true
	var started: int=Time.get_ticks_usec()
	var spent: bool=false
	var rows: Vector2i=visible_row_range()
	for index: int in _slots.keys():
		var row: int=int(index)/COLUMNS
		if row<rows.x or row>rows.y:
			var old: Variant=_slots[index].get("scene")
			if is_instance_valid(old):old.queue_free()
			_slots.erase(index)
	for row: int in range(rows.x,rows.y+1):
		for column: int in COLUMNS:
			var index: int=row*COLUMNS+column
			if index>=_records.size() or _slots.has(index):continue
			if budget>0 and _refused_slots.has(index):continue
			if spent:return false
			var slot: Dictionary=_slot(hud,_records[index],reads)
			spent=budget>0 and Time.get_ticks_usec()-started>=budget
			if not slot.get("ok",false):
				_refused_slots[index]=true
				continue
			if slot.get("picture",false):_pictures+=1
			# Content-local: the view's top edge is -view.y in the ScrollView and
			# the content sits at its authored offset (_scroll_base) below it.
			slot.scene.position=Vector2(_left+PITCH*(float(column)+0.5),-_view.y-_scroll_base+PITCH*(float(row)+0.5))
			_content.add_child(slot.scene)
			_slots[index]=slot
	return true

var _scroll_base: float=0.0

## The content node of an original ScrollView (its inner container).
func _scroll_content(scroll_node: Variant) -> Node2D:
	if not is_instance_valid(scroll_node):return null
	var found: Node=scroll_node.find_child("SourceOriginalScrollContent",true,false)
	if found is Node2D:
		_scroll_base=(found as Node2D).position.y
		return found
	return null

func _slot(hud: Node, record: Dictionary, reads: Dictionary) -> Dictionary:
	var phase: int=FRAME_HITCH.now()
	var world: Node=hud.get_parent()
	var catalog: Object=world.original_skills.catalog
	# A listed 수호성 skill is an opened one, and never a catalog record.
	var guardian: bool=Detail.is_guardian(record)
	var learned: bool=guardian or bool(catalog.owned(record)) or not (catalog.source_learning_status(record) as Dictionary).is_empty()
	var passive: bool=not guardian and RULES.is_passive(catalog.resolve(record))
	var id: String=_id(record)
	var amount: String=_amount_text(record)
	var cool: String=cooldown_text(cooldown_of(record))
	var spec: Dictionary={
		"Btn_Skill_Slot_1":{"activate":Callable(self,"_slot_pressed").bind(id)},
		"Nd_Skill_1/Sp_IconSample":{"role":"source_asset_slot","visible":false},
		"Nd_Skill_1/Text_Amount":{"role":"source_text","text":amount if not amount.is_empty() else "0","visible":not amount.is_empty()},
		"Nd_Skill_1/Label_Center":{"visible":false},
		"Nd_Skill_1/Label_CoolTime":{"role":"source_text","text":cool if not cool.is_empty() else "0","visible":not cool.is_empty()},
		"Nd_Skill_1/Img_Disabled":{"visible":not learned},
		"Sp_slot_select":{"visible":id==_selected},
	}
	for mark: String in ["Sp_Inven_Slot_Icon_Equip","Sp_Inven_Slot_Icon_Aura","Sp_Inven_Slot_Icon_Target","Sp_Inven_Slot_Repair","Sp_Inven_Slot_Icon_Auto","Sp_Inven_Slot_Icon_Self","Sp_Inven_Slot_Icon_Party","Sp_Inven_Slot_Icon_Increase","Sp_Item_Equip_Spell_Icon","Sp_Item_Infinity_Icon","Nd_Grace"]:
		spec["Nd_Icon/"+mark]={"exclude":true}
	spec["Nd_Icon/Sp_Inven_Slot_Icon_Passive"]={"exclude":not passive,"visible":true}
	spec["Nd_Icon/Sp_Item_Equip_Spell_Icon"]={"exclude":not record.has("equipment_spell523"),"visible":true}
	var out: Dictionary={}
	phase=FRAME_HITCH.detail_next("skills.slot_state",phase)
	var built: Dictionary=_tree.scene_of(SLOT,spec,out,reads)
	if not built.get("ok",false):return built
	phase=FRAME_HITCH.detail_next("skills.slot_nodes",phase)
	var picture: bool=false
	var image: Dictionary=Images.describe_guardian_skill(record,world.get("growth")) if guardian else Images.describe_skill(record)
	phase=FRAME_HITCH.detail_next("skills.slot_image",phase)
	if image.get("handled",false) and image.get("texture") is Texture2D:
		var located: Dictionary=NamedTree.locate(built.scene,out,"Nd_Skill_1/Sp_IconSample")
		if located.get("ok",false):
			var owner: Dictionary={"ok":true,"texture":image.texture,"status":str(image.get("status","")),"provenance":image.get("provenance",{})}
			picture=located.player.set_bound_source_visual_result(located.offset,owner).get("ok",false) and located.player.set_bound_visible(located.offset,true).get("ok",false)
	elif image.get("reason")=="unsupported_csb":
		# The original icon is an animated csb scene (뱅가드, 블레이드 스턴):
		# the same icon-scene path the bag and the quick slot use.
		var scene_slot: Dictionary=NamedTree.locate(built.scene,out,"Nd_Skill_1/Sp_IconSample")
		if scene_slot.get("ok",false):picture=NativeIcons.show_item(scene_slot.player,scene_slot.offset,image,hud)
	FRAME_HITCH.detail("skills.slot_picture",phase)
	# Dragging over a slot scrolls the list; the slot keeps its tap.
	var button: Dictionary=NamedTree.locate(built.scene,out,"Btn_Skill_Slot_1")
	if button.get("ok",false):
		var node: Variant=button.player.source_nodes.get(button.offset)
		var source_button: Variant=(node.get_meta("source_button") if node.has_meta("source_button") else null) if is_instance_valid(node) else null
		var area: Variant=source_button.get("_input_area") if is_instance_valid(source_button) else null
		if area is Control:
			area.gui_input.connect(_list_input)
			button["area"]=area
	var labels: Dictionary={}
	for pair: Array in [["cooldown","Nd_Skill_1/Label_CoolTime",cool],["amount","Nd_Skill_1/Text_Amount",amount]]:
		var located_label: Dictionary=NamedTree.locate(built.scene,out,str(pair[1]))
		if located_label.get("ok",false):labels[pair[0]]={"player":located_label.player,"offset":int(located_label.offset),"text":str(pair[2])}
	var slot: Dictionary={"ok":true,"scene":built.scene,"picture":picture,"out":out,"id":id,"name":str(record.get("name","")),"area":button.get("area"),"texture":image.get("texture") if picture else null}
	slot.merge(labels)
	return slot

## The source viewport borrows PointerTransfer's single captured gesture
## for both the slots and the spaces between them. A clipped or empty slot
## can scroll but it cannot select/carry a skill.
func hit_at(viewport_point: Vector2) -> Dictionary:
	if not is_open() or not viewport_point.is_finite():return {}
	var scroll_area: Control=_scroll_area()
	if not _contains(scroll_area,viewport_point):return {}
	var found: Dictionary={"from":"skill","id":"","entry":{},"source_native":true,"source_skill_window":true,"skill_window_epoch":_scene.get_instance_id()}
	for index: int in _slots:
		var slot: Dictionary=_slots[index]
		var area: Variant=slot.get("area")
		if not area is Control or not _contains(area,viewport_point):continue
		var exact_id: String=str(slot.get("id",""))
		if exact_id.is_empty():break
		found.merge({"id":exact_id,"entry":{"kind":"skill","id":exact_id},"texture":slot.get("texture")},true)
		break
	return found

func gesture_is_live(epoch: int) -> bool:
	return is_open() and _scene.visible and _scene.get_instance_id()==epoch

func tap_from_pointer(epoch: int, skill_id: String, release_point: Vector2, detail_parent: Node = null) -> Dictionary:
	if skill_id.is_empty() or not gesture_is_live(epoch) or str(hit_at(release_point).get("id",""))!=skill_id:
		return {"ok":false,"handled":false}
	# This pointer never delivered a press to the native slot's GUI handler.
	_moved=0.0
	var hud: Node = _hud.get_ref() if _hud!=null else null
	if detail_parent == null and _use_requested(skill_id,hud):
		return {"ok":true,"handled":true,"used":skill_id}
	var selected: Dictionary = _slot_pressed(skill_id)
	if not selected.get("ok",false) or not is_instance_valid(hud): return selected
	var record: Dictionary = hud.get_parent()._skill_record(skill_id)
	if record.is_empty(): return selected
	if detail_parent == null:
		# The band over the slot already names it.
		if name_shown!=skill_id:hud.show_message(title_of(record))
		return selected
	var detail: Dictionary = _open_detail_and_commands(detail_parent,record,hud)
	return detail if detail.get("ok",false) else _open_existing_skill_actions()

## A second tap on the selected skill, while its name shows, uses it. The
## original tutorial points at one slot for both steps: Tutorial_Scene_18_3
## "실드 마법을 선택하세요." and Tutorial_Scene_18 "실드 마법을 사용하세요."
## (70 / 71 the same). The name as the armed mark is the bag's rule here
## (user list 2026-11-21 #22/#23); how long the original waits is 미확인.
## A passive or unlearned skill only shows its name again.
func _use_requested(skill_id: String, hud: Node) -> bool:
	if skill_id!=_selected or name_shown!=skill_id or not is_instance_valid(hud) or not hud.has_signal("job_skill_pressed"):return false
	var world: Node=hud.get_parent()
	if not is_instance_valid(world) or not world.has_method("_quickslot_registration_error") or not str(world._quickslot_registration_error("skill",skill_id)).is_empty():return false
	# Disarm first: a third tap starts over with the name.
	_hide_name()
	hud.job_skill_pressed.emit(skill_id)
	return true

func scroll_from_pointer(epoch: int, viewport_delta_y: float) -> void:
	if not gesture_is_live(epoch) or not is_finite(viewport_delta_y):return
	var scale_y: float=absf(_content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0:_move_scroll(viewport_delta_y/scale_y)

func _scroll_area() -> Control:
	if not is_instance_valid(_content):return null
	var node: Node=_content.get_parent()
	while node!=null and node!=_scene:
		if node.has_meta("source_scroll"):
			var scroll: Variant=node.get_meta("source_scroll")
			var control: Variant=scroll.input_control() if is_instance_valid(scroll) and scroll.has_method("input_control") else null
			return control if control is Control else null
		node=node.get_parent()
	return null

static func _contains(control: Control, point: Vector2) -> bool:
	return is_instance_valid(control) and control.is_visible_in_tree() and Rect2(Vector2.ZERO,control.size).has_point(control.get_global_transform_with_canvas().affine_inverse()*point)

func _slot_pressed(id: String) -> Dictionary:
	if absf(_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	show_name(id)
	if id==_selected:return {"ok":true,"selected":id}
	var first_selection: bool=_selected.is_empty()
	_selected=id
	if (first_selection and not _enable_detail_button()) or not _move_highlight():return _stage()
	last_result["selected"]=_selected
	return last_result

func _enable_detail_button() -> bool:
	if _search_parts.is_empty():return false
	for part: Dictionary in _search_parts.values():
		if not part.get("ok",false) or not is_instance_valid(part.player):return false
	var button: Dictionary=_search_parts.button
	var normal: Dictionary=_search_parts.normal
	var disabled: Dictionary=_search_parts.disabled
	return button.player.set_bound_displaystate(button.offset,true).get("ok",false) \
		and normal.player.set_bound_visible(normal.offset,true).get("ok",false) \
		and disabled.player.set_bound_visible(disabled.offset,false).get("ok",false)

func _move_highlight() -> bool:
	for index: int in _slots:
		var slot: Dictionary=_slots[index]
		var located: Dictionary=NamedTree.locate(slot.scene,slot.out,"Sp_slot_select")
		if not located.get("ok",false):return false
		var node: Variant=located.player.source_nodes.get(located.offset)
		if not is_instance_valid(node):return false
		(node as CanvasItem).visible=str(slot.id)==_selected
	return true

## 상세 보기: the original detail over this window's own canvas. The list
## scene is only hidden, so closing shows the same scroll and selection.
func _detail_requested() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var parent: Node=_parent.get_ref() as Node if _parent!=null else null
	var at: int=_records.find_custom(func(row: Dictionary) -> bool:return _id(row)==_selected) if not _selected.is_empty() else -1
	if is_instance_valid(hud) and is_instance_valid(parent) and at>=0 and original_detail_available():
		var opened: Dictionary=_open_detail_and_commands(parent,_records[at],hud)
		if opened.get("ok",false):return opened
	return _open_existing_skill_actions()

## Both ways from the list to the detail (상세 보기 and a held slot). A summon
## skill whose command panel cannot be drawn fails as a whole: the caller then
## opens the self-made workspace, which still has the same commands.
func _open_detail_and_commands(parent: Node, record: Dictionary, hud: Node) -> Dictionary:
	var opened: Dictionary=open_original_detail(parent,record,Callable(hud,"_sync_screen_focus"))
	if not opened.get("ok",false):return opened
	var commands: Dictionary=_open_companion(parent,record,hud)
	if commands.get("ok",false):return opened
	close_detail()
	return commands

static func _catalog(hud: Node) -> Object:
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	var service: Variant=world.get("original_skills") if is_instance_valid(world) else null
	return service.get("catalog") if service is Object else null

## The summon commands (source_main_summon_command_window) beside the detail
## of a learned summon skill; close_detail and close end them with it.
var _companion: RefCounted

## ok without a panel for every other skill.
func _open_companion(parent: Node, record: Dictionary, hud: Node) -> Dictionary:
	_close_companion()
	var catalog: Object=_catalog(hud)
	if catalog==null or not Detail.is_learned(record,catalog) or str(catalog.resolve(record).get("mode",""))!="summon":return {"ok":true}
	var panel:=SummonCommands.new()
	var result: Dictionary=panel.open(_pack,parent,hud.get_parent(),hud)
	if result.get("ok",false):_companion=panel
	return result

func _close_companion() -> void:
	var previous: RefCounted=_companion
	_companion=null
	if previous!=null:previous.close()

func original_detail_available() -> bool:
	return _original_detail_pack()!=null

func _original_detail_pack() -> RefCounted:
	if not _detail_pack_checked:
		_detail_pack_checked=true
		_detail_pack=Detail.resolve_pack(_pack)
	return _detail_pack

func open_original_detail(parent: Node, record: Dictionary, restore: Callable) -> Dictionary:
	if detail_is_open(): return _fail("source_skill_detail_already_open")
	var detail=Detail.new()
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var result: Dictionary=detail.open(_original_detail_pack(),parent,record,hud,Callable(self,"close_detail"))
	if result.get("ok",false):
		_detail=detail
		_detail_restore=restore
		# The tapped name belongs to the list slot that is now covered.
		_hide_name()
		if is_open():_scene.hide()
	return result

func detail_is_open() -> bool:
	return _detail!=null and _detail.is_open()

func close_detail() -> void:
	_close_companion()
	if _detail==null:return
	_detail.close()
	_detail=null
	var restore: Callable=_detail_restore
	_detail_restore=Callable()
	if is_open():_scene.show()
	if restore.is_valid():restore.call()

## The self-made workspace: packs without the original detail.
func _open_existing_skill_actions() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or _selected.is_empty():return _fail("source_skill_window_skill_unselected")
	var focus: String=_selected
	close()
	# That workspace details catalog records only; its list has its own 수호성 tab.
	hud.call("open_skills_workspace","" if focus.begins_with("guardian:") else focus)
	return {"ok":true,"existing_skill_window":true,"skill":focus}

func _close_requested() -> Dictionary:
	close()
	closed.emit()
	return {"ok":true,"closed":true}

func _list_input(event: InputEvent) -> void:
	if not is_instance_valid(_content):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		_drag=event.pressed
		if event.pressed:_moved=0.0
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.y
	elif event is InputEventMouseMotion and _drag:delta=event.relative.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=PITCH*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0:return
	var scale_y: float=absf(_content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
	_moved+=delta
	_move_scroll(delta)

func _move_scroll(delta: float) -> void:
	# Dragging up (negative) reveals lower rows. Stay cheap while a
	# captured finger pushes against either end of the list.
	var next: float=clampf(_scroll+delta,_scroll_min,0.0)
	if next==_scroll:return
	# A scrolled list must not leave a name over another slot.
	_hide_name()
	_scroll=next
	_content.position.y=_scroll_base+_scroll
	_ensure_visible_rows()

## --- Tapped skill name -------------------------------------------------------
## User request 2026-12-08 "아이템처럼 한 번 클릭하면 스킬 이름만 보이게":
## the bag's single-tap name (renewal_inventory InventoryItemName: the
## original slot font Font/font_B.ttf, 14 px, black outline, centred just
## above the tapped slot, ITEM_NAME_DURATION_MS 3 s, over the original
## windows at z 400). Skill_All has no name / tooltip node of its own.
const NAME_FONT="Font/font_B.ttf"
const NAME_DURATION_SECONDS: float=3.0
const NAME_GAP: float=4.0
const NAME_Z: int=400
var name_hint: Label
var _line_desc:=preload("res://scripts/ui/original_ui/source_line_desc.gd").new()
var name_shown: String=""
var _name_token: int=0

func show_name(id: String) -> bool:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
	var canvas: Variant=controller.get("_canvas") if is_instance_valid(controller) else null
	var host: Control=(canvas as WeakRef).get_ref() as Control if canvas is WeakRef else null
	var area: Control=null
	var title: String=""
	var rgb: Array=[]
	for index: int in _slots:
		var slot: Dictionary=_slots[index]
		if str(slot.get("id",""))==id and slot.get("area") is Control and is_instance_valid(slot.area):
			area=slot.area
			title=title_of(slot)
			if index>=0 and index<_records.size():rgb=GradeFx.name_rgb(_records[index])
	if host==null or area==null or title.is_empty() or not area.is_visible_in_tree():
		_hide_name()
		return false
	if not is_instance_valid(name_hint):
		name_hint=Label.new()
		name_hint.name="SkillName"
		name_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
		name_hint.focus_mode=Control.FOCUS_NONE
		name_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		name_hint.add_theme_font_size_override("font_size",14)
		name_hint.add_theme_color_override("font_outline_color",Color.BLACK)
		name_hint.add_theme_constant_override("outline_size",4)
		name_hint.z_as_relative=false
		name_hint.z_index=NAME_Z
	if name_hint.get_parent()!=host:
		if name_hint.get_parent()!=null:name_hint.get_parent().remove_child(name_hint)
		host.add_child(name_hint)
	var font: Variant=controller.call("original_ui_font",NAME_FONT) if controller.has_method("original_ui_font") else null
	if font is Font:name_hint.add_theme_font_override("font",font)
	name_hint.add_theme_color_override("font_color",Color8(rgb[0],rgb[1],rgb[2]) if rgb.size()==3 else Color(0.94,0.92,0.86))
	name_hint.text=title
	var inverse: Transform2D=host.get_global_transform_with_canvas().affine_inverse()
	var slot_rect: Rect2=inverse*(area.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,area.size))
	var bounds: Rect2=inverse*host.get_viewport_rect()
	var used: Font=name_hint.get_theme_font("font")
	var width: float=minf(used.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+12.0,maxf(1.0,bounds.size.x-16.0))
	name_hint.size=Vector2(width,0.0)
	name_hint.size.y=name_hint.get_minimum_size().y
	_line_desc.present(name_hint,controller,rgb)
	# Over the first row the band would cover the tabs: it goes under the slot.
	var list: Control=_scroll_area()
	var band: float=maxf(name_hint.size.y,_line_desc.height(name_hint,controller))
	var under: bool=is_instance_valid(list) and slot_rect.position.y-NAME_GAP-band<(inverse*list.get_global_transform_with_canvas().origin).y
	name_hint.position=Vector2(clampf(slot_rect.get_center().x-width*0.5,bounds.position.x+8.0,bounds.end.x-width-8.0),slot_rect.end.y+NAME_GAP if under else slot_rect.position.y-name_hint.size.y-NAME_GAP)
	if under:slot_rect=Rect2(slot_rect.position.x,slot_rect.end.y+NAME_GAP*2.0+band,slot_rect.size.x,0.0)
	_line_desc.position_at(name_hint,controller,slot_rect,bounds,NAME_GAP)
	name_hint.show()
	name_shown=id
	# One deadline, replaced on each tap; an older timer cannot hide a newer name.
	_name_token+=1
	var token: int=_name_token
	var tree: SceneTree=host.get_tree()
	if tree!=null:tree.create_timer(NAME_DURATION_SECONDS).timeout.connect(func() -> void: if token==_name_token:_hide_name())
	return true

## The skill's name as shown. " (장비)" only tells the record of a worn item's
## skill apart; the original marks it by the E on the slot (Icn_Slot_Equip_Skill).
static func title_of(record: Dictionary) -> String:
	return str(record.get("name","")).trim_suffix(" (장비)")

func _hide_name() -> void:
	name_shown=""
	if is_instance_valid(name_hint):name_hint.hide()

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}

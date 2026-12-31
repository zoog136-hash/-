extends SceneTree
## User report 2026-12-08 on the original 523 skill window (actual Main with
## the private UI pack, --source523-pack):
## 1. "14523" in a slot: Text_Amount follows the quick slot's original count
##    rule (ammo / stackable charges). A skill that only spends bag materials
##    (명예 코인) shows no count.
## 2. Empty slots with only the "E" mark: equipment skills (eqspell523_<id>)
##    show their original SpellClass picture; skills whose original icon is
##    a csb scene (뱅가드, 블레이드 스턴) show it through the icon-scene path.
##    Every built slot of the job's list has a picture.
## 3. A tap shows the skill's name over the slot (the bag's single-tap name)
##    for three seconds; a scroll hides it.
## The window opens from a real touch on the HUD's 스킬 button, and the tab and
## button captions are UIStaticTextData_Korean's (2026-12-22: 전용 / 특수 /
## 스킬카드, not the self-made 착용) for 기사 and 요정.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const TABS_TEST=preload("res://tests/original_ui_skill_window_tabs_test.gd")
const SKILL_BUTTON: int=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd").SKILL
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var kept_saves: Dictionary={}

## The job change writes a save: start from none and put the profile's own back.
func take_saves(restore: bool) -> void:
	for file: String in DirAccess.get_files_at("user://"):
		if not file.begins_with("twilight_v20_save"):continue
		var path: String="user://"+file
		if not restore:kept_saves[path]=FileAccess.get_file_as_bytes(path)
		DirAccess.remove_absolute(path)
	if not restore:return
	for path: String in kept_saves:
		var out: FileAccess=FileAccess.open(path,FileAccess.WRITE)
		if out!=null:out.store_buffer(kept_saves[path])

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SKILL_SLOTS_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

## Touch the original Hud_TopMenu 스킬 button.
func touch_skill_button(controller: Object) -> bool:
	var top: Variant=controller.get("_menu_scene") if controller!=null else null
	var node: Variant=top.source_nodes.get(SKILL_BUTTON) if is_instance_valid(top) else null
	var button: Variant=node.get_meta("source_button") if is_instance_valid(node) and node.has_meta("source_button") else null
	var area: Control=button.get("_input_area") as Control if is_instance_valid(button) else null
	if area==null or not area.is_visible_in_tree():return false
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=7;event.pressed=pressed
		event.position=area.get_global_transform_with_canvas()*(area.size*0.5)
		root.push_input(event,true)
		await process_frame
	return true

func captions_are(w: Object, wanted: Array, absent: Array, label: String) -> void:
	var texts: Array[String]=TABS_TEST.captions(w._scene)
	check(wanted.all(func(t: String) -> bool:return texts.count(t)==1) and absent.all(func(t: String) -> bool:return not texts.has(t)),label+": "+str(texts))

func finish(mounted: bool) -> void:
	print("SKILL_SLOTS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence},mounted,"original skill window")))
	if is_instance_valid(world):world.queue_free()
	await process_frame
	take_saves(true)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_skill_window.gd")
	check(source.contains("QUICK.amount_presentation(") and not source.contains("func uses_of(") and source.contains("func show_name("),"Text_Amount uses the quick slot's count rule and a tap shows the name")
	var images: String=FileAccess.get_file_as_string("res://scripts/ui/source523_skill_buff_images.gd")
	check(images.contains('record.get("equipment_spell523",0)'),"an equipment skill's picture is its SpellClass row's")
	take_saves(false)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	# Plenty of 명예 코인: a material skill would have shown thousands.
	world.inventory["명예 코인"]=14523
	world._update_hud()
	await frames(3)
	var controller: Object=world.hud.original_main_ui_controller
	if controller==null or controller.get("_pack")==null:
		await finish(false)
		return
	check(await touch_skill_button(controller),"the HUD's 스킬 button takes the touch")
	await frames(5)
	var w: Object=controller.skill_window()
	if not check(w!=null and w.is_open(),"the touch opens the original skill window: "+str(world.hud.original_main_ui_status.get("skill_window",{})).left(300)):
		await finish(true)
		return
	evidence["nodes"]=w._scene.find_children("*","",true,false).size()
	while w.filling():await process_frame
	captions_are(w,["전체","전용","특수","스킬카드","상세 보기"],["정령","착용","스킬 카드","속성 변경"],"기사 captions")
	var missing: Array=[]
	var counted: Array=[]
	var equipment: int=0
	var scenes: int=0
	for index: Variant in w._slots:
		var slot: Dictionary=w._slots[index]
		var record: Dictionary=w._records[int(index)]
		if not bool(slot.get("picture",false)):missing.append(str(record.get("name","")))
		if record.has("equipment_spell523"):equipment+=1
		if str(record.get("name","")) in ["뱅가드","블레이드 스턴"]:scenes+=1
		var amount: Variant=slot.get("amount")
		if amount is Dictionary and not str(amount.get("text","")).is_empty():counted.append([str(record.get("name","")),str(amount.text)])
		if (record.get("items",{}) as Dictionary).has("명예 코인"):
			check(w._amount_text(record)=="","a 명예 코인 skill shows no count: "+str(record.get("name","")))
	evidence["built"]=w._slots.size()
	evidence["equipment_built"]=equipment
	evidence["scene_icon_built"]=scenes
	evidence["missing_pictures"]=missing
	evidence["counts"]=counted
	check(equipment>0 and scenes>0,"the list includes equipment skills and csb-icon skills")
	check(missing.is_empty(),"every built slot shows its original picture (missing: %s)" % str(missing))
	# 3. Tap → name.
	var first: Dictionary=w._slots[w._slots.keys()[0]]
	w._slot_pressed(str(first.id))
	await frames(2)
	var hint: Label=w.name_hint
	if check(is_instance_valid(hint) and hint.is_visible_in_tree(),"a tap shows the skill name"):
		check(hint.text==str(first.name),"the shown name is the tapped skill's (%s)" % hint.text)
		var area: Control=first.area
		var slot_rect: Rect2=area.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,area.size)
		var hint_rect: Rect2=hint.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,hint.size)
		evidence["slot_rect"]=str(slot_rect)
		evidence["name_rect"]=str(hint_rect)
		# The first row's name would lie over the tabs: it sits just under the slot.
		var list_top: float=w._scroll_area().get_global_transform_with_canvas().origin.y
		check(hint_rect.position.y>=slot_rect.end.y-0.5 and hint_rect.position.y-slot_rect.end.y<40.0 and hint_rect.position.y>=list_top,"the first row's name sits just under its slot, clear of the tabs: %s, slot %s, list %.0f" % [hint_rect,slot_rect,list_top])
		check(absf(hint_rect.get_center().x-slot_rect.get_center().x)<1.0 or hint_rect.position.x<=8.5,"and centred on it")
		var lower: Array=w._slots.values().filter(func(row: Dictionary) -> bool:return row.area is Control and (row.area as Control).get_global_transform_with_canvas().origin.y>slot_rect.end.y+1.0 and not str(row.get("id","")).is_empty())
		if check(not lower.is_empty() and w.show_name(str(lower[0].id)),"a second row is built"):
			var under: Rect2=(lower[0].area as Control).get_global_transform_with_canvas()*Rect2(Vector2.ZERO,(lower[0].area as Control).size)
			var named: Rect2=hint.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,hint.size)
			check(named.end.y<=under.position.y+0.5 and named.position.y>=list_top,"a lower row's name stays just above its slot: %s, slot %s" % [named,under])
			w.show_name(str(first.id))
		if OS.get_environment("SKILL_SLOTS_OUTPUT")!="" and DisplayServer.get_name()!="headless":
			await frames(30)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("SKILL_SLOTS_OUTPUT"))
		var second: Dictionary=w._slots[w._slots.keys()[1]]
		w._slot_pressed(str(second.id))
		await frames(2)
		check(hint.text==str(second.name) and hint.is_visible_in_tree(),"another tap replaces the name")
		await create_timer(3.3).timeout
		check(not hint.is_visible_in_tree(),"the name hides after three seconds")
		w._slot_pressed(str(first.id))
		await frames(2)
		w._move_scroll(-40.0)
		check(not hint.is_visible_in_tree(),"scrolling hides the name")
	controller.close_skill_window() if controller.has_method("close_skill_window") else w.close()
	await frames(2)
	check(not is_instance_valid(w.name_hint) or not w.name_hint.is_visible_in_tree(),"closing the window hides the name")
	world.hud._close_workspace()
	check(QA.enter_game(world,"요정"),"요정 entry")
	world.max_hp=999999;world.hp=999999
	await frames(10)
	world.hud._close_workspace()
	await frames(3)
	check(await touch_skill_button(controller),"요정: the 스킬 button takes the touch")
	await frames(5)
	if check(w.is_open(),"요정: the touch opens the window"):
		captions_are(w,["전체","정령","전용","특수","스킬카드","상세 보기","속성 변경"],["착용","스킬 카드"],"요정 captions")
	controller.close_skill_window()
	await finish(true)

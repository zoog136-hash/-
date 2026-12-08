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
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SKILL_SLOTS_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

func finish(mounted: bool) -> void:
	print("SKILL_SLOTS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence},mounted,"original skill window")))
	if is_instance_valid(world):world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_skill_window.gd")
	check(source.contains("QUICK.amount_presentation(") and not source.contains("func uses_of(") and source.contains("func show_name("),"Text_Amount uses the quick slot's count rule and a tap shows the name")
	var images: String=FileAccess.get_file_as_string("res://scripts/ui/source523_skill_buff_images.gd")
	check(images.contains('record.get("equipment_spell523",0)'),"an equipment skill's picture is its SpellClass row's")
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
	var opened: Dictionary=controller.try_open_skill_window() if controller!=null and controller.has_method("try_open_skill_window") else {}
	await frames(5)
	var w: Object=controller.get("_skill_window") if controller!=null else null
	if w==null or not opened.get("ok",false):
		await finish(false)
		return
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
		check(hint_rect.end.y<=slot_rect.position.y+0.5 and absf(hint_rect.get_center().x-slot_rect.get_center().x)<1.0 or hint_rect.position.x<=8.5,"the name sits centred just above the slot")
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
	await finish(true)

extends SceneTree
## The HUD buff strip on actual Main with the original 523 pack: MainScene's
## Set_T_Cen_BuffLayout place, one Set_T_Cen_Buff_Slot per effect (icon and
## remaining seconds in Text_1's font), and real touches on a slot and on
## Btn_BuffOpen open 버프 정보. The effects are given by real quick slot taps.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const Scene = preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Strip = preload("res://scripts/ui/original_ui/source_main_buff_strip.gd")
const Records = preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
## 속도향상 물약, 용기의 물약, 드래곤의 진주: three timed effects at once.
const POTIONS: Array[int] = [380,335,887]
var failures: Array[String] = []
var checks: int = 0
var ready: bool = false
var world: Node
var hud: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, why: String) -> bool:
	checks += 1
	if not ok:
		failures.append(why)
		print("HUD_BUFF_STRIP_FAIL ",why)
	return ok

func frames(count: int = 5) -> void:
	for i: int in count: await process_frame

func rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,control.size)

func tap(control: Control, label: String) -> void:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),label+" is on the screen"): return
	for down: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.position = rect(control).get_center()
		event.pressed = down
		root.push_input(event,true)
		await process_frame
	await frames(10)

func run() -> void:
	ready = PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty()
	if ready: await _strip()
	print("HUD_BUFF_STRIP_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},ready,"the original HUD buff strip on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _strip() -> void:
	check(not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated profile")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000.0
	await frames(8)
	if not check(QA.enter_game(world),"class selection completes"): return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	hud = world.hud
	var controller: Node = hud.original_main_ui_controller
	world._update_hud()
	await frames()
	var strip: RefCounted = controller.buff_strip()
	if not check(strip != null and is_same(hud.buff_row,strip.row),"the HUD's effects stand in the original strip"): return
	check(strip.row.find_children("*","Label",true,false).is_empty(),"no TWILIGHT text in the empty strip")
	var open: Node = null
	for scene: Node in controller._coordinates.get_children():
		if scene.get("source_member") == Strip.LAYOUT: open = scene.source_nodes[Strip.OPEN]
	if not check(open != null,"Btn_BuffOpen is mounted"): return
	await tap(open.get_meta("source_button")._input_area,"Btn_BuffOpen without effects")
	check(controller.feature_window_is_open("buff_info"),"Btn_BuffOpen opens 버프 정보 without effects too")
	controller.close_feature_windows()
	await frames()

	# Place: MainScene project 21896 and ListView_Buff of its layout.
	var pack: RefCounted = Records.selected(controller._pack,Strip.SPANS,{})
	var place: Dictionary = Scene._node_at_offset(controller._pack.layout_source(Strip.MAIN).nodeTree,Strip.PROJECT).options.nodeOptions
	var list: Dictionary = Scene._node_at_offset(pack.scene(Strip.LAYOUT).nodeTree,Strip.LIST).options.widgetOptions
	var scale: Vector2 = controller._coordinates.get_global_transform_with_canvas().get_scale()
	var origin: Vector2 = controller._coordinates.get_global_transform_with_canvas()*Vector2(place.position[0]+list.position[0],-place.position[1]-list.position[1]-list.size[1]*list.scale[1]*0.5)
	check(rect(strip.row).position.distance_to(origin) < 1.0,"the list starts at ListView_Buff's place: %s %s" % [rect(strip.row).position,origin])

	var request: Array = []
	for id: int in POTIONS:
		world.catalog_db["아이템"].append(world.source_item_definition(id).get("native_record",{}))
		request.append({"item_class_id":id,"amount":2,"bless_raw":1,"enchant":0})
	world._index_catalog_item_sources()
	if not check(SUPPLY.commit(world,request,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"three potions"): return
	for uid: String in world.item_instances:
		var item: Dictionary = world.item_instances[uid]
		if int(item.get("record",{}).get("source_item_class_id",0)) not in POTIONS: continue
		world.item_use_cooldowns.clear()
		world.quickslots[hud.quickslot_index(0)] = {"kind":"item","id":str(item.name)}
		world._update_hud()
		await frames(3)
		await tap(hud.original_quickslot_control(0),"quick slot potion")
	world._update_hud()
	await frames()
	var active: Dictionary = world._combined_active_buffs()
	var slots: Array[Node] = strip.row.get_children()
	if not check(active.size() == 3 and slots.size() == mini(8,3+hud.passive_buff_rows().size()),"one slot per effect: %d of %d" % [slots.size(),active.size()]): return
	var side: float = 32.0*float(list.scale[0])*scale.x
	for index: int in 3:
		var slot: Button = slots[index]
		var key: Variant = active.keys()[index]
		var view: Dictionary = hud._buff_views[key]
		check(is_same(view.button,slot),"slots keep the effects' order")
		check(rect(slot).size.distance_to(Vector2(side,side)) < 0.5,"a slot is Panel_Icon_Buff's 32x32: "+str(rect(slot).size))
		check(is_equal_approx(rect(slot).position.x,rect(strip.row).position.x+side*index),"slots stand side by side, itemMargin 0")
		var icon: TextureRect = slot.get_child(0)
		check(icon.texture != null and icon.size == Vector2(32,32) and icon.position == Vector2.ZERO,"the original icon fills the slot")
		var left: int = int(ceil(float(active[key].remaining)))
		check("".join(view.remaining.source_lines) == (str(left) if left <= 99 else "") and view.remaining.original_font == controller.original_font("Font/font_B.ttf"),"the last 99 seconds in font_B, the icon alone before: "+str(view.remaining.source_lines))
	check(Strip.time_text(-1).is_empty() and Strip.time_text(99) == "99" and Strip.time_text(100).is_empty(),"passives and times over 99 seconds show no number")

	# The left column's own buttons stay clear of the strip.
	for name: String in ["ReturnFromAdenPlayButton","BossSkillsButton"]:
		var button: Control = root.find_child(name,true,false)
		if is_instance_valid(button) and button.is_visible_in_tree(): check(not rect(button).intersects(rect(strip.row)),name+" is not under the strip")

	# The same views are kept while only the time changes.
	var kept: Array[Node] = strip.row.get_children()
	world._update_hud()
	await frames()
	check(strip.row.get_children() == kept,"a publish keeps the slots")

	await tap(slots[1] as Control,"a buff slot")
	var info: RefCounted = controller.feature_window("buff_info")
	check(info != null and info.is_open() and info._selected == str(active.keys()[1]),"a slot opens 버프 정보 on its own effect")
	check(info._shown_keys.size() >= 3,"every effect is listed there by name")
	controller.close_feature_windows()
	await frames()
	await tap(open.get_meta("source_button")._input_area,"Btn_BuffOpen")
	check(info.is_open(),"Btn_BuffOpen opens 버프 정보")
	controller.close_feature_windows()

	# More effects than the HUD's eight: one row, inside the list's own width.
	var many: Dictionary = {}
	for index: int in 12:
		many["효과 %d" % index] = (active[active.keys()[index%3]] as Dictionary).duplicate(true)
		many["효과 %d" % index].remaining = 95.0 if index == 0 else 100.0
	hud._publish_active_buffs(many)
	await frames()
	check(strip.row.get_child_count() == 8 and rect(strip.row).grow(0.5).encloses(rect(strip.row.get_child(7))),"twelve effects: eight slots in one row inside ListView_Buff")
	check("".join(hud._buff_views["효과 0"].remaining.source_lines) == "95" and "".join(hud._buff_views["효과 1"].remaining.source_lines).is_empty(),"95 seconds shows its number, 100 seconds only the icon")
	world.queue_free()
	await frames(2)

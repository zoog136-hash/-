extends SceneTree
## User 523.1719: quick slot drags were blocked entirely (bag and skill
## window). The original 선택 보상 window (RewardSelectBoxScene) hides its
## fallback dialog (patch523_reward_choice) and stands for it. Closed from
## outside (close_feature_windows: any other original window opening, or the
## HUD closing its workspace) it left the hidden dialog alive; its HUD meta
## kept reward_choice_blocks_pointer() true, so pointer_transfer cancelled
## every gesture until a restart. Actual Main with the pack: the window
## closed from outside frees the dialog, the block clears, and a real touch
## drag from the bag registers on a quick slot. Without the pack, exercise ownership and same-frame
## reopen with the real window lifecycle and a layout-only fixture.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
const L = preload("res://scripts/ui/reference_layout.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const CONTROLLER = preload("res://scripts/ui/original_ui/source_main_hud.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class FakeDialog extends Control:
	func original_rows() -> Array:
		return [{"entity_id":11,"item_class_id":0,"name":"가","amount":1,"blessing":1,"enchant":0},
			{"entity_id":12,"item_class_id":0,"name":"나","amount":1,"blessing":1,"enchant":0}]
	func box_info() -> Dictionary:
		return {"name":"선택 상자","item_class_id":0}
	func claim_entity(_entity_id: int) -> bool:
		return false

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("REWARD_SELECT_POINTER_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 6) -> void:
	for frame: int in range(count): await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event,true)

func drag(at: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0; event.position = at; event.relative = relative
	root.push_input(event,true)

func gesture(from: Vector2, to: Vector2, hold: float, steps: int = 8) -> void:
	touch(from,true)
	if hold > 0.0: await create_timer(hold).timeout
	else: await process_frame
	for step: int in range(1,steps+1):
		drag(from.lerp(to,float(step)/steps),(to-from)/steps)
		await process_frame
	touch(to,false)
	await frames(8)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*0.5) if is_instance_valid(control) else Vector2.INF

func slot_control(hud: Node, visible: int) -> Control:
	return hud.original_quickslot_control(visible)

func empty_visible(world: Node, hud: Node) -> int:
	for visible: int in range(10):
		var index: int = hud.quickslot_index(visible)
		if index < world.quickslots.size() and (world.quickslots[index] as Dictionary).is_empty(): return visible
	return -1

func registrable_item(world: Node) -> String:
	for key: String in world.inventory:
		if int(world.inventory[key]) > 0 and world._quickslot_registration_error("item",key).is_empty() and world._quickslot_auto_allowed({"kind":"item","id":key}) and int(world._find_catalog_item_record(key).get("heal",0)) > 0: return key
	for key: String in world.inventory:
		if int(world.inventory[key]) > 0 and world._quickslot_registration_error("item",key).is_empty() and world._quickslot_auto_allowed({"kind":"item","id":key}): return key
	# No original pack (CI): give the test fixture's healing potion
	# (tests/support/original_item_fixture.gd).
	ITEM_FIXTURE.install(world, ["potion"])
	for record: Variant in world.catalog_db.get("아이템",[]):
		if not record is Dictionary or record.get("source_m_native_item") == true or int(record.get("heal",0)) <= 0: continue
		var key: String = str(record.get("name",""))
		if key.is_empty() or not world._quickslot_item_supported(key): continue
		world.inventory[key] = 5
		if world._quickslot_registration_error("item",key).is_empty() and world._quickslot_auto_allowed({"kind":"item","id":key}):
			world.hud.refresh_inventory(world.inventory)
			return key
		world.inventory.erase(key)
	return ""

func bag_point(world: Node, hud: Node, item: String) -> Vector2:
	var size: Vector2 = root.get_visible_rect().size
	var native: bool = hud.original_inventory_is_open()
	for y: int in range(0,int(size.y),8):
		for x: int in range(0,int(size.x),8):
			var point := Vector2(x,y)
			if native:
				var hit: Dictionary = hud.original_inventory_hit_at(point)
				if not hit.is_empty() and str(hit.get("id",hit.get("reference",""))).get_slice("@@@",0) == item: return point+Vector2(4,4)
	if not native:
		var bag: Control = hud.lineage_inventory_ui
		for id: String in bag.slot_buttons:
			var button: Control = bag.slot_buttons[id]
			if str(bag._base_item_name(id)) == item and button.is_visible_in_tree():
				var middle: Vector2 = center(button)
				evidence["bag_button"] = [str(button.get_global_rect()), str(middle), hud.pointer_transfer.inside(button,middle), JSON.stringify(hud.pointer_transfer._source_at(middle)).left(160)]
				if hud.pointer_transfer.inside(button,middle): return middle
				# Clipped by the grid scroll: show the slot first.
				var scroll: Variant = bag.get("grid_scroll")
				if scroll is ScrollContainer: (scroll as ScrollContainer).ensure_control_visible(button)
				await process_frame
				await process_frame
				middle = center(button)
				if hud.pointer_transfer.inside(button,middle): return middle
		evidence["bag_slots"] = [bag.slot_buttons.size(), str(bag.slot_buttons.keys().slice(0,6)), bag.is_visible_in_tree(), bag.inventory_panel.visible]
	return Vector2.INF


class ChoiceFixture extends "res://scripts/ui/original_ui/source_main_reward_select_window.gd":
	func _stage() -> Dictionary:
		if not is_instance_valid(_scene):
			_scene=Node2D.new()
			_parent.get_ref().add_child(_scene)
		return {"ok":true,"handled":true}

class CashHost extends Node:
	var hud: Node
	var inventory: Dictionary={"first":2,"second":2}
	func _find_catalog_item_record(_item: String, _source: String="") -> Dictionary:
		return {"source_item_class_id":900100}

class CashHud extends Node:
	var original_main_ui_controller: Node

# CashPackages replaces its selector without explicitly closing the window.
# Exercise that actual owner -> HUD -> window route; only the layout is a
# fixture. The old owner's deferred tree exit must not cancel the new owner.
func _cash_replace() -> void:
	var host:=CashHost.new()
	root.add_child(host)
	var hud:=CashHud.new()
	host.hud=hud
	host.add_child(hud)
	var controller:=CONTROLLER.new()
	hud.add_child(controller)
	controller.set_process(false)
	controller._hud=weakref(hud)
	controller._coordinates=Node2D.new()
	hud.add_child(controller._coordinates)
	hud.original_main_ui_controller=controller
	var window:=ChoiceFixture.new()
	window._hud=weakref(hud)
	controller._feature_windows["reward_select"]=window
	var before: PackedByteArray=var_to_bytes(host.inventory)
	var rows: Array=[{"entity_id":71,"item_class_id":900001,"amount":1,"bless":1}]
	var first: Node=CASH._choose(host,"first",rows)
	check(window.is_open() and window.dialog()==first,"cash owner opens through the real HUD route")
	check(window.open(controller._coordinates,first).get("handled",false),"the same owner may reopen its window")
	await frames(2)
	check(is_instance_valid(first) and window.is_open() and window.dialog()==first,"same-owner reopen does not cancel its owner")
	var second: Node=CASH._choose(host,"second",rows)
	check(window.is_open() and window.dialog()==second,"cash replacement is displayed before the old owner exits")
	await frames(2)
	var survived: bool=window.is_open() and is_instance_valid(second) and window.dialog()==second
	evidence["cash_replacement_survives_old_exit"]=survived
	check(not is_instance_valid(first) and survived,"the replaced cash owner's exit preserves the new selector")
	# A caller can also supply a new owner before queuing the old one.
	var third:=FakeDialog.new()
	hud.add_child(third)
	check(window.open(controller._coordinates,third).get("handled",false),"a new dialog can replace the cash owner")
	await frames(2)
	check(not is_instance_valid(second) and is_instance_valid(third) and window.is_open() and window.dialog()==third,"direct replacement disposes only its previous owner")
	window._cancel()
	await frames(2)
	check(not window.is_open() and not is_instance_valid(third),"cancel closes the replacement and releases its owner")
	check(before==var_to_bytes(host.inventory),"reopen, replacement and cancel keep both boxes")
	host.free()

func _reopen() -> void:
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-100000
	if not check(QA.enter_game(world),"Main reward chooser fixture"):return
	await frames()
	var hud: Node=world.hud
	var window:=ChoiceFixture.new()
	window._hud=weakref(hud)
	var before: PackedByteArray=var_to_bytes([world.inventory,world.gold,world.quickslots])
	for attempt: int in 2:
		var dialog:=FakeDialog.new()
		dialog.hide()
		hud.add_child(dialog)
		hud.set_meta("patch523_reward_choice",dialog)
		check(window.open(hud,dialog).ok and hud.reward_choice_blocks_pointer(),"dialog owns pointer")
		if attempt==0:
			window.close()
			check(not hud.reward_choice_blocks_pointer(),"external close releases the pointer immediately")
	await frames(2)
	check(window.is_open() and hud.reward_choice_blocks_pointer(),"the previous tree exit cannot close a new choice")
	window.close()
	await frames(2)
	check(not window.is_open() and not hud.reward_choice_blocks_pointer(),"second external close clears the block")
	check(before==var_to_bytes([world.inventory,world.gold,world.quickslots]),"no debit, reward or quickslot edit on close")
	if hud.has_meta("patch523_reward_choice"):hud.remove_meta("patch523_reward_choice")
	world.queue_free()
	await frames(2)

func run() -> void:
	await _cash_replace()
	var ran: bool = false
	for argument: String in OS.get_cmdline_user_args(): ran = ran or argument.begins_with("--source523-pack=")
	if ran: await live()
	else: await _reopen()
	print("REWARD_SELECT_POINTER_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, ran, "original 선택 보상 window closed from outside on actual Main")))
	quit(0 if failures.is_empty() else 1)

func live() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main map entry"): return
	world._clear_monsters()
	await frames(30)
	var hud: Node = world.hud
	var controller: Variant = hud.original_main_ui_controller
	if not check(is_instance_valid(controller) and controller.has_method("try_open_feature_window"), "original UI controller"): return
	var dialog := FakeDialog.new()
	dialog.visible = false
	hud.set_meta("patch523_reward_choice", dialog)
	hud.add_child(dialog)
	var opened: Dictionary = controller.try_open_feature_window("reward_select", [dialog])
	evidence["opened"] = JSON.stringify(opened).left(160)
	if not check(opened.get("handled", false) and controller.feature_window("reward_select").is_open(), "the original 선택 보상 window stands for the hidden dialog"): return
	check(hud.reward_choice_blocks_pointer(), "while it is open the chooser owns the pointer")
	# Closed from outside, as when another original window opens.
	controller.close_feature_windows()
	await frames(4)
	check(not controller.feature_window("reward_select").is_open(), "the window closed from outside")
	check(not is_instance_valid(dialog), "the hidden dialog is cancelled with it (box kept)")
	check(not hud.reward_choice_blocks_pointer(), "no pointer block is left behind")
	if hud.has_meta("patch523_reward_choice") and not is_instance_valid(hud.get_meta("patch523_reward_choice")): hud.remove_meta("patch523_reward_choice")
	var item: String = registrable_item(world)
	var target: int = empty_visible(world, hud)
	if not check(not item.is_empty() and target >= 0, "a registrable item and an empty quick slot"): return
	hud.toggle_inventory()
	await frames(30)
	var start: Vector2 = await bag_point(world, hud, item)
	if not check(start.is_finite(), "the item has a slot in the open bag"): return
	await gesture(start, center(slot_control(hud, target)), L.TOUCH_HOLD_SECONDS + 0.2)
	var entry: Dictionary = world.quickslots[hud.quickslot_index(target)]
	evidence["entry"] = JSON.stringify(entry)
	check(str(entry.get("kind", "")) == "item" and str(entry.get("id", "")) == item, "a real touch drag from the bag registers the item on the quick slot")
	world.queue_free()
	await frames(2)

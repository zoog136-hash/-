extends SceneTree
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
## Quick slot use on the actual Main with real screen touches (ScreenTouch /
## ScreenDrag through the viewport), original UI when the pack is installed:
##  - bag item: hold, drag onto an empty quick slot -> registered (not dropped)
##  - quick slot: short drag down -> AUTO on, up -> AUTO off; the AUTO potion is
##    used by the consumable poll at the HP threshold
##  - quick slot: horizontal swipe -> next/previous page (5 pages)
##  - an attack skill pressed with no target says why ("대상이 없습니다"); the
##    automatic passes stay silent
##  - original skill window (UI pack): long-press a skill slot and drop it on a
##    quick slot -> registered; a short tap still only selects the slot
## Everything this test writes under user:// is put back at the end.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const L = preload("res://scripts/ui/reference_layout.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("QUICKSLOT_REGISTER_FAIL: ",label)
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
	if hold > 0.0:
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec()-start < hold*1000.0: await process_frame
	else: await process_frame
	for step: int in range(1,steps+1):
		drag(from.lerp(to,float(step)/steps),(to-from)/steps)
		await process_frame
	touch(to,false)
	await frames(8)

func tap(at: Vector2) -> void:
	touch(at,true); await process_frame
	touch(at,false); await frames(6)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*0.5) if is_instance_valid(control) else Vector2.INF

func slot_control(hud: Node, visible: int) -> Control:
	return hud.original_quickslot_control(visible)

func empty_visible(world: Node, hud: Node) -> int:
	for visible: int in range(10):
		var index: int = hud.quickslot_index(visible)
		if index < world.quickslots.size() and (world.quickslots[index] as Dictionary).is_empty(): return visible
	return -1

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files():
		user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full,FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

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
				# The headless fallback can clip the center of a large cell.
				# Still exercise a touch on its visible portion.
				for y: int in range(4,int(size.y),8):
					for x: int in range(4,int(size.x),8):
						var sample := Vector2(x,y)
						if hud.pointer_transfer.inside(button,sample) and hud.pointer_transfer._source_at(sample).get("id") == id:return sample
		evidence["bag_slots"] = [bag.slot_buttons.size(), str(bag.slot_buttons.keys().slice(0,6)), bag.is_visible_in_tree(), bag.inventory_panel.visible]
	return Vector2.INF

## The no-pack runner can lay the TWILIGHT grid outside the headless
## viewport. Use the visible row if possible, otherwise position that real
## bag cell within the test viewport. Keep the button, hit testing, item
## identity, Main event dispatch and registration handlers intact.
func visible_bag_point(world: Node,hud: Node,item: String) -> Vector2:
	var start: Vector2 = await bag_point(world,hud,item)
	if start.is_finite() or hud.original_inventory_is_open():return start
	var bag: Control = hud.lineage_inventory_ui
	hud.refresh_inventory(world.inventory)
	bag.clear_inventory_search()
	bag.repaint_restored_inventory_view()
	await frames(3)
	var refs: Array = bag.sorted_references.duplicate()
	evidence["inventory_layout"] = [str(bag.get_global_rect()),bag.is_visible_in_tree(),bag.inventory_panel.visible,refs.size(),bag.slot_buttons.size()]
	for ref: String in refs:
		if bag._base_item_name(ref)!=item:continue
		if not refs.is_empty() and ref!=refs[0]:bag.move_inventory_before(ref,refs[0])
		break
	bag.grid_scroll.scroll_vertical = 0
	await frames(4)
	start = await bag_point(world,hud,item)
	if start.is_finite():return start
	for ref: String in bag.slot_buttons:
		if bag._base_item_name(ref)!=item:continue
		var button: Control = bag.slot_buttons[ref]
		evidence["fallback_cell_fixture"] = str(button.get_global_rect())
		# A non-container host sizes the actual Button to its authored
		# minimum without changing the bag's model or its slot map.
		var host := Control.new()
		host.name = "BagCellViewport"
		host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.get_node("Root").add_child(host)
		host.position = Vector2(450,200)
		host.size = Vector2(76,76)
		button.reparent(host,false)
		button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await frames(2)
		var at: Vector2 = center(button)
		if hud.pointer_transfer._source_at(at).get("id")==ref:return at
	return Vector2.INF

## Exercise the live Main service -> HUD -> original scene player update
## without a graphics pack. Only node metadata is supplied by the fixture.
## current523_main_ui_test checks the actual art when installed.
const BLESSING = preload("res://scripts/ui/original_ui/source_main_blessing_bindings.gd")
const PLAYER = preload("res://scripts/ui/original_ui/sprite_scene.gd")
# No image is generated. Empty texture handles test identity and the
# partial-pack branch; the installed pack below checks the real frame.
class StatPack extends RefCounted:
	var manifest: Dictionary = {"files":{}}
	var frame: Texture2D
	var requests: int = 0
	func texture(ref: Dictionary, cocos: bool) -> Texture2D:
		requests += 1
		if cocos and ref.get("path")=="Hud_Cha_Icn_RD.png" and ref.get("plistFile")=="UI_Resource/Atlas_Hud.plist":return frame
		return null

class Readout extends Node2D:
	var current_state: String = "normal"
	var shown: String = ""
	func set_source_text(value: String) -> Dictionary:
		shown = value
		return {"ok":true}

func blessing_updates(world: Node,hud: Node) -> void:
	var pack = preload("res://tests/original_ui_blessing_tooltip_test.gd").FakePack.new()
	var service: Object = world.ain_service
	var old: Array = [service.blessing,service.dragon_orb_expires_at,service.source_jade_level_override]
	service.source_jade_level_override = 1
	for entry: int in 2:
		world._update_ain_hud()
		var contract: Dictionary = BLESSING.build(pack,hud)
		if not check(contract.get("ok",false) and contract.icons.size()==5,"Main blessing entry "+str(entry)):break
		var wallet = PLAYER.new()
		var parent = PLAYER.new()
		var slot = PLAYER.new()
		hud.get_node("Root").add_child(wallet)
		wallet.add_child(parent)
		parent.add_child(slot)
		wallet._bindings = contract.bindings
		wallet.source_nodes[BLESSING.PROJECT] = parent
		parent.set_meta("source_project_player",parent)
		parent._bindings = contract.bindings[BLESSING.PROJECT].bindings
		parent.source_nodes[BLESSING.SLOT_PROJECT] = slot
		slot.set_meta("source_project_player",slot)
		slot._bindings = parent._bindings[BLESSING.SLOT_PROJECT].bindings
		var button := Readout.new()
		parent.add_child(button)
		parent.source_nodes[BLESSING.BUTTON] = button
		button.current_state = "disabled" if contract.state.disabled else "normal"
		button.set_meta("source_button",button)
		var count := Readout.new()
		slot.add_child(count)
		slot.source_nodes[BLESSING.AMOUNT] = count
		count.set_meta("source_text",count)
		for offset: int in contract.icons.values():
			var icon := Node2D.new()
			slot.add_child(icon)
			slot.source_nodes[offset] = icon
		var previous: int = -1
		for sample: Array in [[201,false],[0,false],[0,true],[1,false],[201,false]]:
			service.blessing = sample[0]
			service.dragon_orb_expires_at = int(Time.get_unix_time_from_system())+600 if sample[1] else 0
			world._update_ain_hud()
			var state: Dictionary = BLESSING.source_state(hud)
			var result: Dictionary = BLESSING.refresh(wallet,state,false,contract.icons,previous)
			check(result.get("ok",false) and state.stage==service.stage() and count.shown==str(sample[0]),"live amount and owner stage")
			for index: int in contract.icons:
				check(slot.source_nodes[contract.icons[index]].is_visible_in_tree()==(service.stage()==index),"one active stage after a live update")
			previous = state.stage
		wallet.free()
	service.blessing = old[0]
	service.dragon_orb_expires_at = old[1]
	service.source_jade_level_override = old[2]
	world._update_ain_hud()

func attack_readout(world: Node,hud: Node) -> void:
	var stats = preload("res://scripts/ui/original_ui/source_main_primary_stats.gd")
	# Keep the actual parent/child relationship even in CI without UI52.
	var fixture = PLAYER.new()
	hud.get_node("Root").add_child(fixture)
	fixture.source_member = stats.MEMBER
	var pack := StatPack.new()
	var melee := PlaceholderTexture2D.new()
	var bow := PlaceholderTexture2D.new()
	bow.size = Vector2(38,38)
	pack.frame = bow
	fixture.source_pack = pack
	fixture.source_pack.manifest.files[stats.MEMBER] = {"sha256":stats.SHA256}
	var container := Node2D.new()
	fixture.add_child(container)
	var artwork := Sprite2D.new()
	artwork.texture = melee
	container.add_child(artwork)
	container.set_meta("source_sprite",artwork)
	var text := Readout.new()
	container.add_child(text)
	text.set_meta("source_text",text)
	fixture.source_nodes[stats.MD_ICON] = container
	fixture.source_nodes[stats.MD_TEXT] = text
	fixture._bindings = {stats.MD_ICON:{"visible":true},stats.MD_TEXT:{"role":"source_text"}}
	var previous: Dictionary = {"ac":0}
	var equipment: Dictionary = world.equipped_items.duplicate(true)
	for kind: String in ["한손검","활","활","한손검"]:
		world.equipped_items["weapon"] = {"type":kind}
		world._invalidate_equipment_static()
		var values: Dictionary = world._character_stats_snapshot()
		var ranged: bool = kind == "활"
		check(values.weapon_attack_kind == ("ranged" if ranged else "melee"),"attack kind follows "+kind)
		values.melee_damage = 41
		values.ranged_damage = 0 if ranged and not evidence.has("rd_zero") else 73
		if ranged:evidence["rd_zero"] = true
		hud.set_character_state(values)
		var model: Dictionary = stats.snapshot(hud)
		var expected: String = str(values.ranged_damage) if ranged else "41"
		check(model.get("attack_text") == expected and model.get("ac") == values.ac,"primary damage follows switch "+expected)
		previous.ac = values.ac
		check(stats.refresh(fixture,model,previous).get("ok",false) and text.is_visible_in_tree() and text.shown==expected and artwork.visible and artwork.texture==(bow if ranged else melee),"nested attack text stays visible "+expected)
		previous = model
		if is_instance_valid(hud.original_main_ui_controller):
			var scene: Node = hud.original_main_ui_controller._primary_stats_scene
			if check(is_instance_valid(scene),"original attack readout mounted"):
				var use_rd: bool = ranged and scene.source_nodes.has(stats.RD_ICON)
				var label: Node = scene.source_nodes[stats.RD_TEXT if use_rd else stats.MD_TEXT].get_meta("source_text")
				var icon: Sprite2D = scene.source_nodes[stats.RD_ICON if use_rd else stats.MD_ICON].get_meta("source_sprite")
				check(label.is_visible_in_tree() and label.original_options.text == expected,"actual visible original damage "+expected)
				var frame: Texture2D = scene.source_pack.texture(stats.RD_FRAME if ranged else {"path":"Hud_Cha_Icn_MD.png","plistFile":"UI_Resource/Atlas_Hud.plist","resourceType":1},true)
				check(icon.is_visible_in_tree() and icon.texture==frame,"original attack artwork follows weapon "+expected)
		check(hud.v20_stat_text.text.begins_with(("원거리 "+str(values.ranged_damage)) if ranged else "근거리 41"),"fallback stat follows switch "+expected)
	check(pack.requests==1,"same-mode number updates do not request another frame")
	pack.frame = null
	check(stats.set_attack_icon(fixture,true).get("ok",false) and not artwork.visible and text.is_visible_in_tree(),"missing RD frame keeps number without melee art")
	check(stats.set_attack_icon(fixture,false).get("ok",false) and artwork.visible and artwork.texture==melee,"original melee frame restored")
	# A newly built scope has separate RD and MD parents. Equal numeric
	# damage must still update the newly visible text on a weapon switch.
	var pair := Node2D.new()
	fixture.add_child(pair)
	var rd := Readout.new()
	pair.add_child(rd)
	rd.set_meta("source_text",rd)
	fixture.source_nodes[stats.RD_ICON] = pair
	fixture.source_nodes[stats.RD_TEXT] = rd
	fixture._bindings[stats.RD_ICON] = {"visible":false}
	fixture._bindings[stats.RD_TEXT] = {"role":"source_text"}
	for ranged: bool in [true,false]:
		var next := {"ac":previous.ac,"ranged":ranged,"attack_text":previous.attack_text}
		check(stats.refresh(fixture,next,previous).get("ok",false) and rd.shown==previous.attack_text and rd.is_visible_in_tree()==ranged and text.is_visible_in_tree()!=ranged,"switch exact source branch with equal damage")
		previous = next
	fixture.free()
	world.equipped_items = equipment
	world._invalidate_equipment_static()
	hud.set_character_state(world._character_stats_snapshot())

func completion_banner(world: Node,hud: Node) -> void:
	# Exercise the actual Main HUD from the same completion entry point
	# as World, with an isolated in-memory collection model.
	var original: Object = world.card_collections
	var runtime = preload("res://scripts/cards/collection_runtime.gd").new()
	runtime.world = world
	runtime.core.definitions.assign([
		{"id":"a","name":"첫 번째","effects":[{"key":"max_hp","value":30,"label":"최대 HP +30"},{"key":"attack_speed","value":1.5,"label":"공격 속도 +1.5%"},{"key":"mr","value":1,"label":"MR +1"}]},
		{"id":"b","name":"두 번째","effects":[{"key":"dex","value":1,"label":"DEX +1"}]}])
	runtime._completed={"a":true,"b":true}
	world.card_collections = runtime
	var ids: Array[String]=["a","a","b"]
	hud.note_card_collection_completion(ids)
	world.card_collections = original
	var queue: Array=hud._collection_notices
	check(queue.size()==3 and queue[0].effects=="최대 HP +30\n공격 속도 +1.5%" and queue[1].effects=="MR +1" and queue[2].effects=="DEX +1","Main shows actual effects, spills to another page, then the next completion")
	await frames(2)
	check(queue.size()==2,"the first banner leaves both later notices queued")
	if not is_instance_valid(hud.original_main_ui_controller):
		check("최대 HP +30" in hud.message_label.text and "공격 속도 +1.5%" in hud.message_label.text,"fallback HUD shows the actual gains")
	hud.reset_inventory_notice()
	check(queue.is_empty() and not hud._collection_notice_active,"returning to character selection clears pending notices")

func run() -> void:
	snapshot_user("user://")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world._clear_monsters()
	await frames(30)
	var hud: Node = world.hud
	attack_readout(world,hud)
	blessing_updates(world,hud)
	evidence["original_quickslots"] = slot_control(hud,0) != hud.v20_quickslot_buttons[0]
	# 1. bag -> quick slot (hold, drag, release over the slot)
	var item: String = registrable_item(world)
	evidence["item"] = item
	var target: int = empty_visible(world,hud)
	if check(not item.is_empty() and target >= 0, "a registrable consumable and an empty quick slot"):
		hud.toggle_inventory()
		await frames(30)
		evidence["bag"] = "original" if hud.original_inventory_is_open() else "twilight"
		var start: Vector2 = await visible_bag_point(world,hud,item)
		if check(start.is_finite(), "the item has a slot in the open %s bag %s" % [evidence.bag,str(evidence)]):
			var to: Vector2 = center(slot_control(hud,target))
			var count: int = int(world.inventory.get(item,0))
			var before: Array = world.quickslots.duplicate(true)
			touch(start,true)
			touch(to,false)
			check(world.quickslots == before, "coalesced fast release cannot bind")
			touch(start,true)
			drag(start + Vector2(-25,0),Vector2(-25,0))
			hud.pointer_transfer.pressed_at -= 2100
			await frames(2)
			check(not hud.pointer_transfer.preview.visible, "moving early then waiting cannot pick up a bag item")
			touch(to,false)
			check(world.quickslots == before and int(world.inventory.get(item,0)) == count, "early motion cannot register or use the bag item")
			await gesture(start,to,L.TOUCH_HOLD_SECONDS+0.2)
			var entry: Dictionary = world.quickslots[hud.quickslot_index(target)]
			check(str(entry.get("kind","")) == "item" and str(entry.get("id","")) == item, "dragging onto the quick slot registers it (%s)" % JSON.stringify(entry))
			check(int(world.inventory.get(item,0)) == count and not hud.original_drop_confirm_is_open(), "registration is not a floor drop")
			evidence["bag_drag"] = [str(start),str(to)]
			var repeat: Vector2 = await visible_bag_point(world,hud,item)
			if check(repeat.is_finite(),"bag stays open for re-registration"):
				var assigned: Array=[]
				hud.quickslot_assignment_requested.connect(func(index: int,kind: String,reference: String) -> void: assigned.append([index,kind,reference]),CONNECT_ONE_SHOT)
				touch(repeat,true)
				hud.pointer_transfer.pressed_at -= 2000
				touch(to,false)
				await frames(4)
				check(assigned.size()==1 and assigned[0][0]==hud.quickslot_index(target) and assigned[0][1]=="item","release-only bag drop re-registers without tapping")
				check(int(world.inventory.get(item,0)) == count and not hud.original_drop_confirm_is_open(),"re-register never uses or discards")
		var fixture: Node = hud.get_node_or_null("Root/BagCellViewport")
		if fixture != null:
			for button: Node in fixture.get_children():button.reparent(hud.lineage_inventory_ui.item_grid,false)
			fixture.queue_free()
		hud.toggle_inventory()
		await frames(10)
	# 2. AUTO by a short drag down / up on the slot
	var slot_index: int = hud.quickslot_index(target) if target >= 0 else -1
	if slot_index >= 0 and not (world.quickslots[slot_index] as Dictionary).is_empty():
		var point: Vector2 = center(slot_control(hud,target))
		await gesture(point,point+Vector2(0,L.AUTO_DISTANCE+20),0.0,5)
		check(bool(world.quickslots[slot_index].get("auto",false)), "drag down turns AUTO on")
		await gesture(point,point-Vector2(0,L.AUTO_DISTANCE+20),0.0,5)
		check(not bool(world.quickslots[slot_index].get("auto",true)), "drag up turns AUTO off")
		await gesture(point,point+Vector2(0,L.AUTO_DISTANCE+20),0.0,5)
		check(bool(world.quickslots[slot_index].get("auto",false)), "drag down again turns AUTO on")
		# AUTO potion at the HP threshold of the settings window
		var settings: Dictionary = world.get_consumable_auto_settings()
		if int(world._find_catalog_item_record(item).get("heal",0)) > 0 and bool(settings.get("hp_enabled",false)):
			world.hp = maxi(1,int(world._effective_max_hp()*float(settings.hp_percent)/100.0)-10)
			var before: int = int(world.inventory.get(item,0))
			world.item_use_cooldowns.clear()
			world.auto_item_clock = 0.0
			world._run_auto_item_quickslots(0.25)
			await frames(3)
			check(int(world.inventory.get(item,0)) == before-1, "AUTO potion is used below HP %d%%" % int(settings.hp_percent))
			evidence["auto_potion"] = [before,int(world.inventory.get(item,0))]
	# NC guide: five independent pages of five slots on each side.
	var pages: Array = world._quickslot_pages().duplicate()
	var seen := {}
	for group: int in range(2):
		for page: int in range(5):
			var expected: Array = pages.duplicate()
			expected[group] = posmod(int(pages[group])+page,5)
			check(world._quickslot_pages() == expected, "swipe changes only its group %s" % str(expected))
			for column: int in range(5):
				var visible := group*5+column
				var control := slot_control(hud,visible)
				check(is_instance_valid(control) and control.is_visible_in_tree(), "visible quickslot control %d" % visible)
				var index: int = hud.quickslot_index(visible)
				check(index == int(expected[group])*10 + visible, "page maps to its five distinct slots")
				seen[index] = true
			var point := center(slot_control(hud,group*5))
			await gesture(point,point-Vector2(L.QUICK_PAGE_SWIPE_DISTANCE+40,0),0.0,5)
		check(world._quickslot_pages() == pages, "group wraps independently")
	check(seen.size() == 50, "all 50 slot indices reachable")
	if target >= 0:
		var entries: Array = world.quickslots.duplicate(true)
		var group_start := target / 5 * 5
		var other := group_start + (4 if target % 5 < 2 else 0)
		var start := center(slot_control(hud,target))
		var end := center(slot_control(hud,other))
		await gesture(start,end,0.0,5)
		var expected := pages.duplicate()
		expected[target / 5] = posmod(int(pages[target / 5]) + (1 if other < target else -1),5)
		check(world._quickslot_pages() == expected and world.quickslots == entries, "swipe across an occupied group without moving or using the item")
		await gesture(end,start,0.0,5)
		check(world._quickslot_pages() == pages and world.quickslots == entries, "opposite swipe restores the page")
	# Release outside the group (also works from a filled first slot).
	var left := center(slot_control(hud,0))
	await gesture(left,left-Vector2(L.QUICK_PAGE_SWIPE_DISTANCE+40,0),0.0,5)
	check(int(world._quickslot_pages()[0]) == posmod(int(pages[0])+1,5), "swipe left shows the next page")
	left = center(slot_control(hud,4))
	await gesture(left,left+Vector2(L.QUICK_PAGE_SWIPE_DISTANCE+40,0),0.0,5)
	check(world._quickslot_pages() == pages, "swipe right returns to the page")
	# 4. attack skill without a target says why; automatic casts stay silent
	var catalog: Object = world.original_skills.catalog
	var attack: Dictionary = {}
	for record: Dictionary in catalog.records:
		if not catalog.permitted(record) or str(record.get("activation","")) != "active" or catalog.level_locked(record): continue
		var resolved: Dictionary = catalog.resolve(record)
		if bool(resolved.get("runtime_blocked",false)) or str(resolved.get("mode","")) != "attack" or int(resolved.get("ammo_per_hit",0)) > 0 or str(resolved.get("shape","single")) == "self_circle": continue
		if not catalog.source_learning_status(record).is_empty(): continue
		attack = record; break
	evidence["attack"] = str(attack.get("name",""))
	if check(not attack.is_empty(), "an attack skill of the class"):
		catalog.learned[str(attack.id)] = 1
		var visible: int = empty_visible(world,hud)
		if check(visible >= 0, "a free quick slot for the skill"):
			world._on_quickslot_assignment_requested(hud.quickslot_index(visible),"skill",str(attack.name))
			await frames(6)
			world._clear_monsters(); world.selected_monster = null
			world.mp = world._effective_max_mp(); world.skill_global_cooldown = 0.0; world.skill_cooldowns.clear()
			hud.message_label.text = ""
			var mp_before: int = world.mp
			# The original 523 starting village rejects combat before it checks
			# the target. Exercise that guard, then test open ground separately.
			var start_position: Vector2 = world.player.global_position
			if world.field_map != null and world.field_map.is_safe(start_position):
				await tap(center(slot_control(hud,visible)))
				check(hud.message_label.text == "이 지역에서는 스킬을 사용할 수 없습니다" and world.mp == mp_before and world.pending_attack.is_empty(), "village refusal costs nothing")
				var ground: Vector2 = preload("res://tests/active_source_test_positions.gd").input_corridor(world, [])
				if check(ground.is_finite(), "a real walkable combat cell outside the village"):
					world.player.global_position = ground
				hud.message_label.text = ""
			await tap(center(slot_control(hud,visible)))
			check(str(hud.message_label.text) == "대상이 없습니다" and world.mp == mp_before and world.pending_attack.is_empty(), "pressing it without a target says 대상이 없습니다 and spends nothing (%s)" % str(hud.message_label.text))
			hud.message_label.text = ""
			world.skill_global_cooldown = 0.0
			check(not world._cast_job_skill(str(attack.name),false) and str(hud.message_label.text).is_empty(), "an automatic cast without a target stays silent")
			world.player.global_position = start_position
			# Main is paused in this fixture. Clear through the same edit signal
			# as a player so the original row and the live slot agree.
			hud.quickslot_edit_requested.emit("clear",hud.quickslot_index(visible),-1)
			await frames(3)
	# 5. original skill window long-press (UI pack only)
	hud.open_skills()
	await frames(20)
	var controller: Object = hud.get("original_main_ui_controller")
	var window_open: bool = is_instance_valid(controller) and controller.has_method("skill_window_is_open") and controller.skill_window_is_open()
	evidence["skill_window"] = "original" if window_open else "twilight"
	if "--require-original-skill-detail" in OS.get_cmdline_user_args():
		check(window_open, "the native UI49 skill entry opens")
	if window_open:
		var size: Vector2 = root.get_visible_rect().size
		var held := Vector2.INF
		var held_id: String = ""
		var window: Object = controller.skill_window()
		while window.filling(): await process_frame
		# The middle of a fully shown slot (rows near the view edge are built
		# but clipped; a corner can sit under the tab strip).
		var catalog_now: Object = world.original_skills.catalog
		for slot: Dictionary in window._slots.values():
			var area: Variant = slot.get("area")
			if not area is Control: continue
			var middle: Vector2 = center(area)
			var hit: Dictionary = hud.original_skill_window_hit_at(middle)
			if hit.is_empty(): continue
			# A fresh character owns few skills: learn the shown one for the drop.
			var shown: Dictionary = catalog_now.record_for(str(hit.id))
			if not shown.is_empty() and str(shown.get("activation","")) == "active": catalog_now.learned[str(shown.id)] = 1
			if not world._quickslot_registration_error("skill",str(hit.id)).is_empty(): continue
			if hud.original_skill_window_hit_at(middle+Vector2(0,30)).is_empty() or hud.original_skill_window_hit_at(middle-Vector2(0,30)).is_empty(): continue
			held = middle; held_id = str(hit.id); break
		evidence["held_skill"] = held_id
		var visible: int = empty_visible(world,hud)
		if check(held.is_finite() and visible >= 0, "a registrable skill slot in the original skill window"):
			var before_tap: String = JSON.stringify(world.quickslots)
			await tap(held)
			evidence["tap_selected"] = str(window.selected())
			check(controller.skill_window_is_open() and hud.pointer_transfer.pointer == -2 and str(window.selected()) == held_id and JSON.stringify(world.quickslots) == before_tap, "a short tap selects the exact source row without registering or casting")
			var shown_name: String = str(world._skill_record(held_id).get("name",""))
			# Once, over the slot; the bottom line does not repeat it (8a88585c).
			check(not shown_name.is_empty() and window.name_shown == held_id and is_instance_valid(window.name_hint) and window.name_hint.is_visible_in_tree()
				and window.name_hint.text == shown_name and hud.message_label.text != shown_name and not window.detail_is_open(),
				"a short touch shows only the exact skill name")
			if window.original_detail_available() or "--require-original-skill-detail" in OS.get_cmdline_user_args():
				var before_mp: int = world.mp
				touch(held,true)
				await create_timer(L.DETAIL_HOLD_SECONDS+0.15).timeout
				touch(held,false)
				await frames(6)
				check(window.detail_is_open() and controller.modal_owns_pointer(), "a stationary hold opens the original skill tooltip")
				check(world.mp == before_mp and JSON.stringify(world.quickslots) == before_tap, "a stationary hold neither casts nor registers the skill")
				var back := InputEventKey.new()
				back.keycode = KEY_ESCAPE
				back.pressed = true
				root.push_input(back,true)
				await frames(6)
				check(not window.detail_is_open() and window.gesture_is_live(int(window._scene.get_instance_id())) and str(window.selected()) == held_id,
					"Back restores the same skill list and selection")
			var to: Vector2 = center(slot_control(hud,visible))
			check(hud.pointer_transfer._quickslot_target(to) == hud.quickslot_index(visible),"the exact empty destination is live and visible")
			touch(held,true)
			await process_frame
			check(hud.pointer_transfer.source.get("id")==held_id and hud.pointer_transfer.mode=="pending","the first press captures the same original skill ID")
			evidence["captured_source_id"] = str(hud.pointer_transfer.source.get("id",""))
			await create_timer(L.DETAIL_HOLD_SECONDS+0.15).timeout
			check(str(hud.pointer_transfer.mode) == "drag", "holding the skill slot starts a quick slot drag")
			for step: int in range(1,9):
				drag(held.lerp(to,step/8.0),(to-held)/8.0)
				await process_frame
			touch(to,false)
			await frames(8)
			var entry: Dictionary = world.quickslots[hud.quickslot_index(visible)]
			check(str(entry.get("kind",""))=="skill" and str(entry.get("skill_id",entry.get("id","")))==held_id,"dropping it on the quick slot registers the exact skill (%s)" % JSON.stringify(entry))
			world.quickslots[hud.quickslot_index(visible)] = {}
		if controller.has_method("close_skill_window"): controller.close_skill_window()
	await completion_banner(world,hud)
	finish(world)

func finish(world: Node) -> void:
	world.queue_free()
	await process_frame
	await process_frame
	restore_user("user://")
	print("QUICKSLOT_REGISTER_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, evidence.get("skill_window") == "original", "original bag drag and original skill window touches")))
	quit(0 if failures.is_empty() else 1)

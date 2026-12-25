extends SceneTree
## Original skill materials on the actual Main, for every class (user report
## 2026-11-29: 다크스타 · 디지즈 · 힐 올 · 인챈트 스테이터스 · 데스 레이븐 said
## "마력의 돌 1개 필요" / "영혼석 1개 필요" with the NPC 상점 "(각인)" stack in
## the bag; #1038 had only fixed the skills whose cost came from the applied
## source row). Every learnable skill whose cost names an original material
## (player_skills523.HOST_MATERIAL_ALIASES) must be paid the same way from
## the plain name stack (테스트 아이템 지급 / 이름 수량 형태) and from the
## engraved NPC 상점 stack, whichever owner set the cost.
## With the real 523 pack (--source523-pack, original UI pack): the material is
## bought at the town merchant's original Store_All window (row tap -> the
## original keypad -> 확 인), the skill is learned with the skill window's
## 스킬북 구입 -> 스킬 습득 buttons, registered with 퀵슬롯 · 자동 -> 왼쪽 1, and
## cast with a screen touch on that quick slot: the cast pays exactly the
## material count from the engraved stack. Without the pack (CI) the same
## learn / register / touch path runs on the catalog with the engraved stack
## placed in the bag. Toggle procs (사이클론 등) are quoted through the proc cost
## owner. Everything written under user:// is put back at the end.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const RULES := preload("res://scripts/skill_rules.gd")
const SOURCE := preload("res://scripts/skills/player_skills523.gd")
const PROFILES := preload("res://scripts/skills/reference_profiles523.gd")
const NAMED := preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const DROPS := preload("res://scripts/loot/patch523_monster_drops.gd")
const NF := preload("res://scripts/loot/current523_native_fields.gd")
const BOOK := preload("res://scripts/loot/patch523_skill_book.gd")
const EXTRA := preload("res://scripts/cards/skill_card_extra523.gd")
const REPORTED := ["다크스타","디지즈","힐 올","인챈트 스테이터스","데스 레이븐"]
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {"jobs":{}, "skills":[]}
var user_files: Dictionary = {}
var world: Node
var service
var pack_mode: bool = false
var sellers: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_MATERIAL_ENGRAVED_FAIL ", note)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

func touch(at: Vector2, pressed: bool, index: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index; event.position = at; event.pressed = pressed
	root.push_input(event,true)

func tap(at: Vector2, index: int = 0) -> void:
	touch(at,true,index); await process_frame
	touch(at,false,index); await frames(2)

func drag(from: Vector2, to: Vector2) -> void:
	touch(from,true,3); await process_frame
	var last: Vector2 = from
	for step: int in range(1,9):
		var at: Vector2 = from.lerp(to,float(step)/8.0)
		var event := InputEventScreenDrag.new()
		event.index = 3; event.position = at; event.relative = at-last
		root.push_input(event,true)
		last = at
		await process_frame
	touch(to,false,3); await process_frame

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*0.5) if is_instance_valid(control) else Vector2.INF

func slot_control() -> Control:
	var control: Control = world.hud.original_quickslot_control(0) if world.hud.has_method("original_quickslot_control") else null
	return control if control != null else world.hud.v20_quickslot_buttons[0]

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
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

func _find_script(node: Node, file: String) -> Node:
	var script: Variant = node.get_script()
	if script != null and str(script.resource_path).ends_with(file): return node
	for child: Node in node.get_children():
		var found: Node = _find_script(child, file)
		if found != null: return found
	return null

## --- Skill window / quick slot (the phone path) ------------------------------

func open_detail(id: String) -> Node:
	if world.hud.workspace.visible: world.hud._close_workspace()
	world.hud.open_skills_workspace(id)
	await frames(2)
	var view = world.hud.skills_view
	if not is_instance_valid(view) or str(view.selected.get("id","")) != id: return null
	view._process(1.0)
	return view

## 스킬북 구입 -> 스킬 습득 on the skill window.
func learn(record: Dictionary) -> String:
	var c = service.catalog
	if c.owned(record): return "ok"
	var view = await open_detail(str(record.id))
	if view == null: return "detail"
	if not view.book_button.disabled: view.book_button.pressed.emit()
	view = await open_detail(str(record.id))
	if view != null and not view.learn_button.disabled: view.learn_button.pressed.emit()
	if c.owned(record): return "ok"
	var window_reason: String = str(c.reason(record))
	# Books the skill window does not sell (스킬 카드 뽑기·합성 #1051, quest,
	# drop): 테스트 아이템 지급 of the original book -> two bag touches.
	if pack_mode:
		var tried: Array = []
		var books: Array = book_records(record)
		var card_book: int = card_books().get(str(record.id), 0)
		if card_book > 0:
			var native: Dictionary = DROPS.variant_item(DROPS.definition_id(str(card_book)).get("native_record", {}), 1)
			if not native.is_empty():
				if world._catalog_item_from_source_id("m523:item:" + str(card_book)).is_empty():
					# The phone pack lists no full item catalog: the drawn book joins
					# the catalog the grant tool searches (as #1051's test does).
					world.catalog_db["아이템"].append(native)
					world._index_catalog_item_sources()
				books.push_front(world._catalog_item_from_source_id("m523:item:" + str(card_book)) if not world._catalog_item_from_source_id("m523:item:" + str(card_book)).is_empty() else native)
		var schools: Array = [""]
		if str(world.job_class) == "요정": schools = ["", "water", "earth", "wind", "fire"]
		var keep: String = str(c.schools.get("요정", "water"))
		for school: String in schools:
			# 요정 정령 계열 books need their spell group (#1051's 계열 rule).
			if not school.is_empty(): c.schools["요정"] = school
			for book: Dictionary in books:
				var used: bool = await use_from_bag(book)
				tried.append([str(book.name), school, used, str(world.hud.message_label.text)])
				if used and c.owned(record): return "ok:book:" + str(book.name) + (":" + school if not school.is_empty() else "")
		c.schools["요정"] = keep
		if not tried.is_empty(): return "learn:" + window_reason + " books:" + str(tried)
	return "learn:" + window_reason

var _card_books: Dictionary = {}
var _card_books_job: String = ""
## local skill id -> the original book item a 스킬 카드 뽑기 / 합성 (#1051) hands out.
func card_books() -> Dictionary:
	if _card_books_job == str(world.job_class): return _card_books
	_card_books_job = str(world.job_class); _card_books = {}
	var items: Dictionary = {}
	var tickets = world.source_shop.inventory_tickets
	for key: String in tickets.document.get("pools", {}):
		var rows: Array = tickets.document.pools[key]
		if rows.is_empty(): continue
		var drawn: Dictionary = tickets._candidates([{"pool_id":int(key), "count":1}])
		if not drawn.get("ok", false) or drawn.get("category") != tickets.SKILL_BOOKS: continue
		for candidate: Dictionary in drawn.pools[key]: items[int(candidate.entry.item_class_id)] = true
	for grade_id: int in [4, 5, 32]:
		for candidate: Dictionary in world.skill_cards523.merge_candidates(grade_id): items[int(candidate.item_class_id)] = true
	var adapter = BOOK._adapter(service.catalog)
	for id: int in items:
		var native: Dictionary = DROPS.variant_item(DROPS.definition_id(str(id)).get("native_record", {}), 1)
		var spec: Dictionary = NF.full(native).get("source_use_spec", {})
		var local: String = str(BOOK.resolve(adapter, spec).get("local_skill_id", ""))
		if not local.is_empty() and not _card_books.has(local): _card_books[local] = id
	return _card_books

func book_records(record: Dictionary) -> Array:
	var out: Array = []
	var marker: String = "(" + str(record.name) + ")"
	for rec: Variant in world.item_db:
		if not rec is Dictionary: continue
		var name: String = str(rec.get("name",""))
		if str(rec.get("source_skill_id","")) == str(record.id) or (name.contains(marker) and not name.contains("혈맹")):
			if not out.has(rec): out.append(rec)
	return out

func open_bag() -> bool:
	var hud: Node = world.hud
	if hud.original_inventory_is_open() and hud.active_section == "inventory": return true
	if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
	if hud.workspace != null and hud.workspace.visible: hud._close_workspace()
	hud.toggle_inventory()
	await frames(6)
	return hud.original_inventory_is_open()

func bag_reference(name: String) -> String:
	for entry: Dictionary in world.hud.lineage_inventory_ui._inventory_entries():
		var ref: String = str(entry.get("reference", ""))
		if ref.get_slice("@@@", 0) == name: return ref
	return ""

func bag_point(ref: String) -> Vector2:
	var hud: Node = world.hud
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	for attempt: int in 60:
		if view._hits.has(ref):
			var control: Control = view._hits[ref].control
			var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
			if str(hud.original_inventory_hit_at(point).get("reference", "")) == ref: return point
		var step := InputEventScreenDrag.new()
		step.index = 0; step.relative = Vector2(0, -60)
		view._forward_scroll_input(step)
		await process_frame
	return Vector2.INF

## 테스트 아이템 지급 (선택 아이템 1개) -> bag touch -> touch again (사용).
func use_from_bag(book: Dictionary) -> bool:
	var hud: Node = world.hud
	var before: int = world.inventory.size()
	hud.catalog_category = "아이템"; hud.selected_catalog_record = book
	var button: Variant = hud.get("playtest_grant_button")
	if not is_instance_valid(button): return false
	(button as Button).pressed.emit()
	await frames(2)
	if not await open_bag(): return false
	hud.refresh_inventory(world.inventory); await frames(2)
	var ref: String = bag_reference(str(book.name))
	if ref.is_empty():
		for key: Variant in world.inventory.keys():
			if str(key).contains("(" + str(book.get("name","")).get_slice("(",1).get_slice(")",0) + ")") and not bag_reference(str(key)).is_empty(): ref = bag_reference(str(key)); break
	if ref.is_empty(): hud._close_workspace(); return false
	var at: Vector2 = await bag_point(ref)
	if not at.is_finite(): hud._close_workspace(); return false
	await tap(at); await frames(2); await tap(at); await frames(4)
	if hud.original_inventory_is_open(): hud.toggle_inventory()
	if hud.workspace.visible: hud._close_workspace()
	await frames(2)
	return true

## 퀵슬롯 · 자동 -> the picker -> 왼쪽 1.
func register(record: Dictionary) -> String:
	var view = await open_detail(str(record.id))
	if view == null: return "detail"
	if view.quick_button.disabled: return "quick_disabled:" + view.quick_button.tooltip_text
	view.quick_button.pressed.emit()
	await frames(1)
	if world.hud.pending_quickslot_binding.is_empty(): return "picker:" + str(world.hud.message_label.text)
	var picked: bool = false
	for b: Node in world.hud.workspace.find_children("*","Button",true,false):
		if b is Button and (b as Button).text == "왼쪽 1" and (b as Button).is_visible_in_tree():
			(b as Button).pressed.emit(); picked = true; break
	await frames(1)
	var entry: Dictionary = world.quickslots[world.hud.quickslot_index(0)]
	if world.hud.workspace.visible: world.hud._close_workspace()
	if not picked: return "picker_button_missing"
	return "ok" if str(entry.get("skill_id",entry.get("id",""))) in [str(record.id),str(record.name)] else "picker_not_assigned"

func spawn(offset: Vector2):
	var actor = MONSTER.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"material_target","hp":60000,"lv":1,"mr":0,"ac":0},world.player,world,null)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	return actor

## A screen touch on quick slot 1 with a target beside the player.
func cast(record: Dictionary) -> Dictionary:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	for m: Node in world.monsters_root.get_children(): m.free()
	var target = spawn(Vector2(world.tile_size*0.3,0))
	world.selected_monster = target
	world.hp = int(world._effective_max_hp()*0.5)
	var resolved: Dictionary = service.catalog.resolve(record)
	var restores_mp: bool = str(resolved.get("mode","")) == "convert" or resolved.get("source523",{}).get("applied",[]).has("mana")
	world.mp = int(world._effective_max_mp()*0.5) if restores_mp else world._effective_max_mp()
	world.hud.message_label.text = ""
	world.hud._close_workspace()
	world._update_hud()
	await frames(1)
	await tap(center(slot_control()))
	var result := {"pending":not world.pending_attack.is_empty(),"msg":str(world.hud.message_label.text)}
	if result.pending:
		var id: int = int(world.pending_attack.get("id",-1))
		world._release_player_attack(id)
		world._release_player_attack(id)
	for f: int in 12: world.combat_flights._physics_process(1.0/30.0)
	await frames(2)
	world.hud._close_workspace()
	world.pending_attack.clear(); world.player.cancel_attack()
	for m: Node in world.monsters_root.get_children(): m.free()
	world.selected_monster = null
	return result

var weapon_by_type: Dictionary = {}
func equip_for(record: Dictionary) -> void:
	if weapon_by_type.is_empty():
		# With the 523 pack the weapons are original catalog records
		# (catalog_db 아이템), not legacy item_db rows: 사신 데스 레이븐 needs a
		# 사이드 (WeaponType 84), which only the catalog holds.
		for rec: Variant in world.item_db + world.catalog_db.get("아이템", []):
			if rec is Dictionary and str(rec.get("slot","")) == "weapon" and not str(rec.get("name","")).is_empty():
				var t: String = world._normalized_weapon_type(str(rec.get("type","")))
				if not t.is_empty() and not weapon_by_type.has(t): weapon_by_type[t] = rec
	for t: String in weapon_by_type:
		var rec: Dictionary = weapon_by_type[t]
		world.equipped_items["weapon"] = {"name":str(rec.name),"type":str(rec.get("type","")),"slot":"weapon"}
		world._invalidate_equipment_static()
		if service.catalog.enabled(record): return

func setup_grid() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-17, -17, 38, 38)
	grid.cell_size = Vector2.ONE * world.tile_size
	grid.update()
	world.astar = grid

## --- NPC 상점 (original Store_All + keypad) ---------------------------------

func open_store(npc: Dictionary) -> Object:
	var hud: Node = world.hud
	var ctl: Variant = hud.get("original_main_ui_controller")
	world.player.global_position = Vector2(float(npc.position[0]), float(npc.position[1])) + Vector2(20, 0)
	await process_frame
	hud.open_npc_dialogue(str(npc.id))
	await frames(4)
	var talk: Node = _find_script(hud, "renewal_dialogue.gd")
	for guard: int in 6:
		if talk == null or not is_instance_valid(talk): break
		var choices: Array = talk.source_dialogue_model.get("choices", [])
		if choices.is_empty(): break
		var action: String = str(choices[0].action)
		talk.call("_choice_picked", str(choices[0].next), action)
		await frames(3)
		if not action.is_empty(): break
	var window: Object = ctl.get("_store_window") if is_instance_valid(ctl) else null
	return window if window != null and window.is_open() else null

func close_store(window: Object) -> void:
	if window != null: window.close()
	world.hud.call("_close_workspace")
	await frames(2)

## Which merchant sells which engraved original material (name -> npc).
func find_sellers() -> void:
	var wanted: Dictionary = {}
	for item: String in SOURCE.HOST_MATERIAL_ALIASES:
		for alias: String in SOURCE.HOST_MATERIAL_ALIASES[item]: wanted[alias] = item
	var spawns: Array = world.field_map.data.get("npc_spawn", [])
	var here: Vector2 = world.player.global_position
	var seen_classes: Dictionary = {}
	for npc: Dictionary in spawns:
		if not "shop" in npc.get("source523_actions", []): continue
		var key: String = str(npc.get("source523_earth_object_class_id", npc.name))
		if seen_classes.has(key): continue
		seen_classes[key] = true
		var window: Object = await open_store(npc)
		if window != null:
			for g: Dictionary in window.goods():
				if wanted.has(str(g.name)) and bool(g.ok) and not sellers.has(str(g.name)): sellers[str(g.name)] = npc
		await close_store(window)
	world.player.global_position = here
	metrics["sellers_" + str(world.job_class)] = sellers.keys().map(func(k: String) -> String: return k + "@" + str(sellers[k].name))

static func button_point(node: Variant) -> Vector2:
	var button: Variant = node.get_meta("source_button") if node is Node and is_instance_valid(node) and node.has_meta("source_button") else null
	var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
	if not area is Control: return Vector2.INF
	return (area as Control).get_global_transform_with_canvas() * ((area as Control).size * 0.5)

static func _slot_root(node: Node) -> Node:
	if node.has_meta("source_slot_routed"): return node
	for child: Node in node.get_children():
		var hit: Node = _slot_root(child)
		if hit != null: return hit
	return null

static func _owner_of(node: Node, found: Array) -> Variant:
	if node is CanvasItem and not (node as CanvasItem).visible: return null
	if node.has_meta("source_button") and found.has(node.get_meta("source_button")) and node.get_meta("source_button").call("_input_available"): return node
	for child: Node in node.get_children():
		var hit: Variant = _owner_of(child, found)
		if hit != null: return hit
	return null

static func routable_button(node: Node) -> Variant:
	var found: Array = []
	preload("res://scripts/ui/original_ui/source_main_hud.gd")._collect_native_buttons(node, found)
	return _owner_of(node, found)

func keypad_point(keypad: RefCounted, suffix: String) -> Vector2:
	var located: Dictionary = NAMED.locate(keypad.get("_scene"), keypad.get("_out"), suffix)
	if not located.get("ok", false): return Vector2.INF
	return button_point(located.player.source_nodes.get(located.offset))

## Buys `count` of `name` at its merchant: row tap -> keypad digits -> 확 인.
func buy(name: String, count: int) -> int:
	var before: int = engraved_count(name)
	var npc: Dictionary = sellers.get(name,{})
	if npc.is_empty(): return 0
	var guard: int = 0
	while engraved_count(name) - before < count and guard < 8:
		guard += 1
		var window: Object = await open_store(npc)
		if window == null:
			metrics["buy_problem_" + name] = {"store":"not_open","npc":str(npc.get("name",""))}
			return engraved_count(name) - before
		var index: int = -1
		var goods: Array = window.goods()
		for at: int in goods.size():
			if str(goods[at].name) == name: index = at; break
		if index < 0:
			metrics["buy_problem_" + name] = {"index":-1,"goods":goods.size()}
			await close_store(window); break
		var list: Object = window.get("_list")
		var viewport: Rect2 = root.get_visible_rect()
		for scroll: int in 30:
			await frames(2)
			var row: Node = list.content.get_child(index) if is_instance_valid(list.content) and index < list.content.get_child_count() else null
			var slot: Node = _slot_root(row) if row != null else null
			var button: Variant = routable_button(slot) if slot != null else null
			var at: Vector2 = button_point(button) if button != null else Vector2.INF
			if at.is_finite() and viewport.grow(-40).has_point(at):
				await tap(at, 3)
				await frames(2)
				if window.calculator.is_open(): break
			var first: Vector2 = button_point(routable_button(list.content.get_child(0))) if is_instance_valid(list.content) else Vector2.INF
			var start: Vector2 = viewport.get_center() if not first.is_finite() else Vector2(first.x, viewport.get_center().y)
			await drag(start, start + Vector2(0, -120))
		if not window.calculator.is_open():
			metrics["buy_problem_" + name] = {"index":index,"goods":goods.size(),"keypad":window.calculator.last_result if "last_result" in window.calculator else null}
			await close_store(window); break
		var need: int = clampi(count - (engraved_count(name) - before), 1, mini(100, int(window.calculator.maximum)))
		var bag_before: Dictionary = world.inventory.duplicate()
		for digit: String in str(need):
			await tap(keypad_point(window.calculator, "Nd_Keypad/Btn_No_" + digit), 3)
		await tap(keypad_point(window.calculator, "Btn_Select"), 3)
		await preload("res://tests/shop_purchase523_test.gd").confirm_cart(self,window)
		await frames(4)
		var bought: Dictionary = window.get("last_purchase")
		await close_store(window)
		if not bought.get("ok", false) or engraved_count(name) == engraved_count(name, bag_before):
			var diff: Dictionary = {}
			for key: Variant in world.inventory:
				if int(world.inventory[key]) != int(bag_before.get(key,0)): diff[key] = [bag_before.get(key,0), world.inventory[key]]
			metrics["buy_problem_" + name] = {"purchase":bought,"typed":need,"bag_diff":diff}
			break
	return engraved_count(name) - before

## --- Material bookkeeping ---------------------------------------------------

func cost_of(skill: Dictionary) -> Dictionary:
	var toggle: bool = str(skill.get("mode",""))=="toggle_proc" or (skill.get("items",{}).is_empty() and not skill.get("proc_items",{}).is_empty())
	return skill.get("proc_items",{}) if toggle else skill.get("items",{})

func original_materials(skill: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var cost: Dictionary = cost_of(skill)
	for item: String in cost:
		if SOURCE.HOST_MATERIAL_ALIASES.has(item) and int(cost[item]) > 0: out[item] = int(cost[item])
	return out

## Bag stacks of an engraved material: the name, or the name with its
## original ID when two original rows share it (에테르 결정체 (각인) · 원본#N).
func engraved_keys(engraved: String, bag: Dictionary = {}) -> Array:
	var out: Array = []
	for key: Variant in (bag if not bag.is_empty() else world.inventory):
		if str(key) == engraved or str(key).begins_with(engraved + " · 원본#"): out.append(str(key))
	return out

func engraved_count(engraved: String, bag: Dictionary = {}) -> int:
	var source: Dictionary = bag if not bag.is_empty() else world.inventory
	var total: int = 0
	for key: String in engraved_keys(engraved, source): total += int(source.get(key,0))
	return total

## A bought NPC 상점 stack is a physical original stack with a use ledger
## (7b722cb2 2026-12-08). Removing it from the bag behind the game's back
## leaves a ledger row with remaining quantity and no physical unit, and every
## later save (the next purchase) is refused ("남은 원본 물리 개체가 없습니다").
## The test therefore empties a stack through the game's own 휴지통 delete
## (inventory_item_delete: one save carries the debit and the ledger row).
func take_out(key: String) -> void:
	var DELETE = preload("res://scripts/loot/inventory_item_delete.gd")
	for guard: int in 16:
		if int(world.inventory.get(key, 0)) <= 0: break
		var uid: String = ""
		for id: Variant in world.item_instances:
			if str((world.item_instances[id] as Dictionary).get("name","")) == key: uid = str(id); break
		var reference: String = key + ("@@@" + uid if not uid.is_empty() else "")
		var offered: Dictionary = DELETE.quote(world, reference)
		if not offered.get("ok", false) or not DELETE.commit(world, offered, int(offered.maximum)).get("ok", false):
			metrics["take_out_problem_" + key] = str(offered.get("message", offered))
			break
	if int(world.inventory.get(key, 0)) <= 0: world.inventory.erase(key)

## Only the wanted spelling of each material stays in the bag (the engraved
## stacks stay unless `engraved_too`).
func clear_material(skill: Dictionary, item: String, engraved_too: bool = false) -> void:
	for key: String in [PROFILES.local_item_name(skill,item), item]: take_out(key)
	if engraved_too or not pack_mode:
		for alias: String in SOURCE.HOST_MATERIAL_ALIASES[item]:
			for key: String in engraved_keys(alias): take_out(key)

func job_records(job: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in service.catalog.records:
		var allowed: Array = r.get("classes",[r.get("class","공용")])
		if not (allowed.has(job) or str(r.get("class","")) == "공용"): continue
		if r.has("equipment_spell523") or bool(r.get("runtime_blocked",false)): continue
		if original_materials(service.catalog.resolve(r)).is_empty(): continue
		out.append(r)
	return out

func sweep(job: String) -> void:
	check(QA.enter_game(world, job), "enter " + job)
	await frames(4)
	var c = service.catalog
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world._clear_monsters()
	c.learned.clear(); c.seed_starters(); c.revision += 1
	for i: int in world.quickslots.size(): world.quickslots[i] = {}
	world.active_skill_buffs.clear()
	world.level = 80
	world.gold = 2000000000
	world.save_timer = -100000.0
	var home: Vector2 = world.player.global_position
	var records := job_records(job)
	var stats := {"listed":records.size(),"cast_engraved":0,"cast_plain":0,"toggle_quoted":0,"refused_other":0,"material_refused":[],"not_learned":[]}
	# Buy every engraved material this class needs at the merchant first.
	var totals: Dictionary = {}
	for r: Dictionary in records:
		var mats: Dictionary = original_materials(c.resolve(r))
		for item: String in mats:
			var engraved: String = SOURCE.HOST_MATERIAL_ALIASES[item][0]
			totals[engraved] = int(totals.get(engraved,0)) + int(mats[item])
	if pack_mode and not totals.is_empty():
		# The 잡화상인 shelf lists only rows the active class can use (original
		# ItemClassLimit, c4c5c0f8 2026-12-06): 정령옥 · 영혼석 ... appear only
		# for their own class, so each class finds its sellers itself.
		sellers.clear()
		await find_sellers()
		world.player.global_position = home
	for engraved: String in totals:
		for key: String in engraved_keys(engraved): take_out(key)
		if pack_mode:
			var got: int = await buy(engraved, int(totals[engraved]))
			# The bag weight limit stops large counts (정제석 4000+): buy up to it.
			check(got >= mini(int(totals[engraved]), 100), job + " NPC 상점 sells %s (need %d, got %d)" % [engraved,int(totals[engraved]),got])
			if not metrics.has("bought"): metrics["bought"] = {}
			metrics.bought[job + ":" + engraved] = [got, engraved_keys(engraved)]
	# Bought up to the full bag: the original refuses every cast above 82% weight.
	preload("res://tests/weightless_bag.gd").apply(world)
	world.player.global_position = home
	setup_grid()
	# A new character stands in an original village, a safe zone where casts
	# are refused before payment (64598c78 / 8191b97e, 2026-12-10/12). With the
	# source map, cast on its own clear combat ground outside the village, as
	# reference_skills523_main_test does; the grid stays the no-pack fixture.
	var combat_ground: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(world.tile_size*0.3,0)]) if world.current523_aden_source_active() else Vector2.INF
	world.player.global_position = combat_ground if combat_ground.is_finite() else Vector2.ONE * world.tile_size * 0.5
	for r: Dictionary in records:
		var skill: Dictionary = c.resolve(r)
		var row := {"job":job,"name":str(r.name),"materials":original_materials(skill),"mode":str(skill.get("mode",""))}
		row["learn"] = await learn(r)
		if not str(row.learn).begins_with("ok"):
			stats.not_learned.append(str(r.name)+":"+str(row.learn)); metrics.skills.append(row); continue
		skill = c.resolve(r)
		if RULES.is_passive(skill): row["result"] = "passive"; metrics.skills.append(row); continue
		if not c.enabled(r): equip_for(r)
		var mats: Dictionary = original_materials(skill)
		# 1) the engraved NPC 상점 stack only.
		for item: String in mats:
			clear_material(skill,item)
			var engraved: String = SOURCE.HOST_MATERIAL_ALIASES[item][0]
			var held: int = engraved_count(engraved)
			if held < int(mats[item]):
				# No pack (CI), or past the bag weight limit: the same stack name.
				world.inventory[engraved] = int(world.inventory.get(engraved,0)) + int(mats[item]) - held
				if pack_mode: row["topped_up"] = row.get("topped_up",[]) + [engraved]
		var keys: Dictionary = {}
		for item: String in mats: keys[item] = SOURCE.inventory_keys(skill,item)
		if skill.get("items",{}).has("총알") and int(world.inventory.get("총알",0)) < 20: await grant_plain("총알", 10)
		row["keys"] = keys
		if cost_of(skill) != skill.get("items",{}):
			# Toggle procs pay on a weapon hit: the proc cost owner quotes them.
			var cost := skill.duplicate(true); cost["mp"] = 0; cost["hp"] = 0; cost["items"] = cost_of(skill)
			var before: Dictionary = world.inventory.duplicate()
			var paid: bool = service.spend(cost)
			var exact: bool = paid
			for item: String in mats:
				var engraved: String = SOURCE.HOST_MATERIAL_ALIASES[item][0]
				exact = exact and engraved_count(engraved, before) - engraved_count(engraved) == int(mats[item])
			row["result"] = "toggle_proc_paid" if exact else "toggle_proc_refused:" + str(service.material_plan(cost).reason)
			if exact: stats.toggle_quoted += 1
			else: stats.material_refused.append(str(r.name)+":"+row.result)
			metrics.skills.append(row); continue
		var reg: String = await register(r)
		if reg != "ok": row["result"] = "register:" + reg; stats.refused_other += 1; metrics.skills.append(row); continue
		var before_bag: Dictionary = world.inventory.duplicate()
		var result: Dictionary = await cast(r)
		var spent_ok: bool = true
		for item: String in mats:
			var engraved: String = SOURCE.HOST_MATERIAL_ALIASES[item][0]
			spent_ok = spent_ok and engraved_count(engraved, before_bag) - engraved_count(engraved) == int(mats[item])
		var need_text: bool = str(result.msg).contains("재료") or mats.keys().any(func(item: String) -> bool: return str(result.msg).contains(item) and (str(result.msg).contains("필요") or str(result.msg).contains("부족")))
		if spent_ok:
			stats.cast_engraved += 1; row["result"] = "cast_engraved"
		elif need_text:
			stats.material_refused.append(str(r.name)+":"+str(result.msg)); row["result"] = "material_refused:" + str(result.msg)
		else:
			# Refused for a reason that is not the material (MP, weapon): the
			# cost owner must still quote the held engraved stack.
			stats.refused_other += 1; row["result"] = "other:" + str(result.msg)
			row["material_quote"] = str(service.material_plan(c.resolve(r)).reason)
			if not str(row.material_quote).is_empty(): stats.material_refused.append(str(r.name)+":quote:"+str(row.material_quote))
		# 2) the plain name stack (테스트 아이템 지급 / 이름 수량 형태) only.
		if spent_ok:
			for item: String in mats:
				for alias: String in SOURCE.HOST_MATERIAL_ALIASES[item]:
					for key: String in engraved_keys(alias): take_out(key)
				clear_material(skill,item,true)
				await grant_plain(item, int(mats[item]))
			before_bag = world.inventory.duplicate()
			var plain: Dictionary = await cast(r)
			var plain_ok: bool = true
			for item: String in mats: plain_ok = plain_ok and int(before_bag.get(item,0)) - int(world.inventory.get(item,0)) == int(mats[item])
			if not plain_ok and not str(plain.msg).contains("재료") and not str(plain.msg).contains("개 필요") and not str(plain.msg).contains("부족합니다"):
				# The first cast's own state (a summoned 가디언, a running buff) may
				# refuse the second press: the cost owner must still quote the plain stack.
				plain_ok = str(service.material_plan(c.resolve(r)).reason).is_empty()
				row["plain_quote"] = str(plain.msg)
			row["plain"] = "cast_plain" if plain_ok else str(plain.msg)
			if plain_ok: stats.cast_plain += 1
			else: stats.material_refused.append(str(r.name)+":plain:"+str(plain.msg))
			for item: String in mats: take_out(item)
		for item: String in mats: clear_material(skill,item)
		metrics.skills.append(row)
		if REPORTED.has(str(r.name)):
			check(row.result == "cast_engraved" and row.get("plain","") == "cast_plain", job + " reported skill " + str(r.name) + " casts from the engraved and the plain stack " + str(row))
	check(stats.material_refused.is_empty(), job + " no original material skill refuses a held engraved / plain material " + str(stats.material_refused))
	metrics.jobs[job] = stats

## 테스트 아이템 지급 (선택 아이템 1개 임시 지급) presses when it hands out the
## plain name; large counts (정제석 3000) are placed as the same name stack.
func grant_plain(item: String, count: int) -> void:
	var hud: Node = world.hud
	var record: Dictionary = world._find_catalog_item_record(item)
	if pack_mode and count <= 10 and not record.is_empty() and is_instance_valid(hud.get("playtest_grant_button")) and hud.catalog_grant_tools_visible():
		hud.catalog_category = "아이템"; hud.selected_catalog_record = record
		for press: int in count: (hud.get("playtest_grant_button") as Button).pressed.emit()
		await frames(1)
		if int(world.inventory.get(item,0)) >= count: return
	world.inventory[item] = count

func rules() -> void:
	for item: String in SOURCE.HOST_MATERIAL_ALIASES:
		for skill: Dictionary in [{}, {"source523":{"applied":[]}}, {"source523":{"applied":["materials"]}}, {"reference_approx523":true}, {"reference_approx523":true,"reference_native_material":"1"}]:
			var keys: Array = SOURCE.inventory_keys(skill,item)
			check(keys.has(item) and keys.has(item + " (각인)") and keys[0] == PROFILES.local_item_name(skill,item), "%s %s accepts the plain and engraved stack %s" % [item,str(skill),str(keys)])
	check(SOURCE.inventory_keys({},"명예 코인") == ["명예 코인"] and SOURCE.inventory_keys({},"화살") == ["화살"], "other items keep their own name")

func run() -> void:
	snapshot_user("user://")
	rules()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main entry")
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	service = world.original_skills
	var ctl: Variant = world.hud.get("original_main_ui_controller")
	pack_mode = world.current523_aden_source_active() and is_instance_valid(ctl) and ctl.call("can_open_shop_window")
	metrics["pack_mode"] = pack_mode
	for job: String in world.JOB_CLASS_ORDER: await sweep(job)
	var reported: Array = metrics.skills.filter(func(row: Dictionary) -> bool: return REPORTED.has(row.name))
	if not service.catalog.source523.profiles.is_empty():
		check(reported.size() >= 6, "the six reported skills were all swept " + str(reported.size()))
	else:
		# Without the 523 pack no original SpellClass cost is bound; the removed
		# self-made reagent table (#1419) must leave these skills free, not
		# asking for a material (사용자 결정 2026-12-08, 선택 B).
		metrics["scope"] = "523 pack not installed: the reported skills' original material cost needs the pack"
		var free: int = 0
		for r: Dictionary in service.catalog.records:
			if not REPORTED.has(str(r.get("name",""))): continue
			var cost: Dictionary = cost_of(service.catalog.resolve(r))
			var local: Array = cost.keys().filter(func(item: String) -> bool: return PROFILES.LOCAL_REAGENT_ITEMS.has(item))
			if check(local.is_empty(), "%s asks for no removed self-made reagent %s" % [str(r.name), str(cost)]): free += 1
		check(free >= 5, "the reported skills were checked without the pack " + str(free))
		print("VALIDATION_SCOPE ", metrics.scope)
	world.queue_free()
	await frames(2)
	restore_user("user://")
	print("SKILL_MATERIAL_ENGRAVED_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"metrics":metrics}, pack_mode, "material bought at the original Store_All window and skill-window purchase/learn buttons")))
	quit(0 if failures.is_empty() else 1)

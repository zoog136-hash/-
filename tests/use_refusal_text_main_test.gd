extends SceneTree
## Player wording of refused skill casts and item uses (phone report
## 2026-11-30: "정확한 원문 스킬 재료 소지 개체·잔량 부족 · 기존 비용 보존" on
## the screen when a skill's material was missing).
##   godot --headless --path <repo> --script res://tests/use_refusal_text_main_test.gd
## 1) Rules: a missing material reads the original UITextData_Korean 45721
##    "%param%(이)(가) 부족합니다." with the material's name; internal admission
##    reasons map to the original UIErrorTextData_Korean sentences.
## 2) Every literal refusal reason of the skill / item use owners is read from
##    the scripts: none still shows developer wording once it reaches the screen.
## 3) Actual Main, debug build (the phone runs the project in the editor): a
##    learned material skill on quick slot 1, a screen touch without the
##    material -> "마력의 돌이 부족합니다." (or the name the skill needs); a bag
##    use and a quick slot item use of a held original reward -> the original
##    item sentence. Everything written under user:// is put back at the end.
const QA := preload("res://tests/qa_class_selection.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const RULES := preload("res://scripts/skill_rules.gd")
const TEXT := preload("res://scripts/ui/use_refusal_text.gd")
const SOURCE := preload("res://scripts/skills/player_skills523.gd")
const OWNERS := {
	"skill": ["res://scripts/skills/skill_service.gd", "res://scripts/skills/stackable_spell523.gd", "res://scripts/skills/progression_runtime523.gd", "res://scripts/skills/estimated_nodes523.gd", "res://scripts/skills/spell_move523.gd"],
	"item": ["res://scripts/loot/current523_native_stack.gd", "res://scripts/consumable_service.gd", "res://scripts/loot/patch523_item_use.gd"],
}
## world.gd functions that run inside a bag / quick slot use or a skill press.
const WORLD_FUNCTIONS := {"item": ["_activate_inventory_impl", "_use_quick_item_impl"], "skill": ["_cast_job_skill_impl", "_spend_skill_mp"]}
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}
var user_files: Dictionary = {}
var world: Node
var service

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("USE_REFUSAL_TEXT_FAIL ", note)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event,true)

func tap(at: Vector2) -> void:
	touch(at,true); await process_frame
	touch(at,false); await frames(2)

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

## --- 1) rules --------------------------------------------------------------

func rules() -> void:
	check(TEXT.material("마력의 돌") == "마력의 돌이 부족합니다.", "batchim name: " + TEXT.material("마력의 돌"))
	check(TEXT.material("명예 코인") == "명예 코인이 부족합니다.", "코인: " + TEXT.material("명예 코인"))
	check(TEXT.material("정령옥 (각인)") == "정령옥이 부족합니다.", "engraved key reads the original name: " + TEXT.material("정령옥 (각인)"))
	check(TEXT.material("에테르 결정체 (각인) · 원본#289412") == "에테르 결정체가 부족합니다.", "native key: " + TEXT.material("에테르 결정체 (각인) · 원본#289412"))
	check(TEXT.skill("정확한 원문 스킬 재료 소지 개체·잔량 부족 · 기존 비용 보존") == "마법재료가 부족합니다.", "the reported reason without a name")
	check(TEXT.skill("마력의 돌 1개 필요") == "마력의 돌이 부족합니다.", "'N개 필요'")
	check(TEXT.skill("재사용 대기 중") == "스킬 쿨 타임 중이라 사용할 수 없습니다.", "cooldown")
	check(TEXT.skill("MP 부족") == "MP가 부족합니다." and TEXT.skill("HP 부족") == "HP가 부족합니다.", "MP / HP")
	check(TEXT.skill("속성 계열 또는 사용 무기 제한") == "필요 장비를 착용하지 않았습니다.", "weapon")
	check(TEXT.skill("Lv.45 필요") == "레벨이 부족하여 사용할 수 없습니다.", "level")
	check(TEXT.skill("미습득 또는 직업 제한") == "시전 할 수 없는 스펠입니다.", "not learned")
	check(TEXT.item("원본 사용 효과 미연결 · 보관/판매 가능 · 아이템 보존") == "해당 아이템을 사용할 수 없습니다.", "item owner reason")
	check(TEXT.item("원본 소지 무게 한도 초과 · 아이템 보존") == "무거워서 사용할 수 없습니다.", "weight")
	# A timed-out scroll arrival keeps the Land and the cost: it is not a cost
	# shortage. The reason is read from the arrival owner so it stays the real one.
	var controller: String = FileAccess.get_file_as_string("res://scripts/maps/current523_aden_play_controller.gd")
	var timeout: String = "도착 화면 준비 시간이 초과되었습니다. 현재 지역과 비용을 보존했습니다."
	check(controller.contains("problem=\"" + timeout + "\""), "the arrival owner still reports the timeout reason")
	var cost: String = TEXT.original(TEXT.COST)
	var teleport: String = TEXT.original(TEXT.TELEPORT_TIMEOUT)
	for kind: String in ["item", "skill"]:
		for shown: String in [TEXT.scoped(timeout, kind), TEXT.item(timeout) if kind == "item" else TEXT.skill(timeout)]:
			check(shown != cost and not shown.contains("비용이 부족") and shown == teleport, "timed-out arrival is not a cost shortage (" + kind + "): " + shown)
	check(teleport == "텔레포트 시간이 초과되었습니다.", "teleport timeout reads UIErrorTextData_Korean 18192: " + teleport)
	# A real cost shortage still reads the original cost sentence: the
	# unconfirmed523 cost owner's reason, and a developer-worded cost shortage
	# shown during a use.
	check(cost == "비용이 부족합니다." and TEXT.item("지정한 비용 개체 수량 부족") == cost, "cost owner shortage keeps the cost sentence: " + TEXT.item("지정한 비용 개체 수량 부족"))
	check(TEXT.scoped("원본 비용 부족 · 아이템 보존", "item") == cost, "cost shortage during a use keeps the cost sentence: " + TEXT.scoped("원본 비용 부족 · 아이템 보존", "item"))
	check(TEXT.scoped("실제 장비 개체를 선택하세요", "item") == "장비 아이템을 선택하세요", "an instruction stays readable: " + TEXT.scoped("실제 장비 개체를 선택하세요", "item"))
	for kept: String in ["사용할 수 없는 대상입니다", "중독 상태가 아닙니다", "HP가 가득 차 있습니다", "소환할 수 있는 자리가 없습니다", "아이템이 없습니다"]:
		check(TEXT.skill(kept) == kept and TEXT.item(kept) == kept and TEXT.scoped(kept, "skill") == kept, "player sentence stays: " + kept)
	# A success line during a use keeps its meaning and loses provenance words only.
	check(TEXT.scoped("카운터 디텍션 · 2명 탐지 · 재은신 8초 차단 (추정)", "skill") == "카운터 디텍션 · 2명 탐지 · 재은신 8초 차단", "success line: " + TEXT.scoped("카운터 디텍션 · 2명 탐지 · 재은신 8초 차단 (추정)", "skill"))
	check(TEXT.scoped("메디테이션 ON", "skill") == "메디테이션 ON", "toggle line")

## --- 2) every literal reason of the use owners ------------------------------

func _literals(source: String) -> Array[String]:
	var found: Array[String] = []
	var pattern := RegEx.create_from_string("(?:_failure|show_message|_message|denied|fail)\\(\\s*\"((?:[^\"\\\\]|\\\\.)*)\"|\"(?:reason|message|error)\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
	for m: RegExMatch in pattern.search_all(source):
		var text: String = m.get_string(1) if not m.get_string(1).is_empty() else m.get_string(2)
		text = text.replace("%s", "마력의 돌").replace("%d", "3").replace("%.1f", "1.0").replace("%.0f", "1").replace("\\n", " ")
		if not text.strip_edges().is_empty() and not found.has(text): found.append(text)
	return found

func _world_function(source: String, name: String) -> String:
	var start: int = source.find("\nfunc " + name + "(")
	if start < 0: return ""
	var end: int = source.find("\nfunc ", start + 6)
	return source.substr(start, (end if end > 0 else source.length()) - start)

func owners() -> void:
	var stats: Dictionary = {}
	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	for kind: String in ["skill", "item"]:
		var texts: Array[String] = []
		for path: String in OWNERS[kind]:
			for text: String in _literals(FileAccess.get_file_as_string(path)): if not texts.has(text): texts.append(text)
		for name: String in WORLD_FUNCTIONS[kind]:
			var body: String = _world_function(world_source, name)
			check(not body.is_empty(), "world.gd still has " + name)
			for text: String in _literals(body): if not texts.has(text): texts.append(text)
		var row: Dictionary = {"literals":texts.size(), "developer":0, "player_wording":0, "kept":0, "left":[]}
		for text: String in texts:
			if not TEXT.developer(text):
				row.kept += 1
				continue
			row.developer += 1
			var shown: String = TEXT.scoped(text, kind)
			if shown.strip_edges().is_empty() or TEXT.developer(shown): row.left.append(text + " -> " + shown)
			else: row.player_wording += 1
		check(row.developer > 0 and row.left.is_empty(), kind + " use owners: no reason reaches the screen in developer wording " + str(row.left.slice(0, 12)))
		stats[kind] = row
	metrics["owners"] = stats

## --- 3) actual Main ----------------------------------------------------------

func open_detail(id: String) -> Node:
	if world.hud.workspace.visible: world.hud._close_workspace()
	world.hud.open_skills_workspace(id)
	await frames(2)
	var view = world.hud.skills_view
	if not is_instance_valid(view) or str(view.selected.get("id","")) != id: return null
	view._process(1.0)
	return view

func learn(record: Dictionary) -> bool:
	var c = service.catalog
	if c.owned(record): return true
	var view = await open_detail(str(record.id))
	if view == null: return false
	if not view.book_button.disabled: view.book_button.pressed.emit()
	view = await open_detail(str(record.id))
	if view != null and not view.learn_button.disabled: view.learn_button.pressed.emit()
	return c.owned(record)

func register(record: Dictionary) -> bool:
	var view = await open_detail(str(record.id))
	if view == null or view.quick_button.disabled: return false
	view.quick_button.pressed.emit()
	await frames(1)
	for b: Node in world.hud.workspace.find_children("*","Button",true,false):
		if b is Button and (b as Button).text == "왼쪽 1" and (b as Button).is_visible_in_tree():
			(b as Button).pressed.emit(); break
	await frames(1)
	var entry: Dictionary = world.quickslots[world.hud.quickslot_index(0)]
	if world.hud.workspace.visible: world.hud._close_workspace()
	return str(entry.get("skill_id",entry.get("id",""))) in [str(record.id),str(record.name)]

func clear_material(skill: Dictionary, item: String) -> void:
	for key: Variant in world.inventory.keys():
		var name: String = str(key)
		if name in SOURCE.inventory_keys(skill, item) or name.begins_with(item + " (각인)"): world.inventory.erase(key)
	for uid: Variant in world.item_instances.keys():
		var entry: Variant = world.item_instances[uid]
		if entry is Dictionary and str(entry.get("name","")).begins_with(item): world.item_instances.erase(uid)

func move_to_castable_field() -> bool:
	# The original field owns village restrictions. A local AStar origin is
	# not a casting fixture there; find an actual walkable point outside town.
	var field = world.field_map
	var origin: Vector2 = world.player.global_position
	var candidates: Array[Vector2] = [origin]
	var cell: Vector2i = field.coordinates.origin + world._world_to_cell(origin)
	for village: Rect2i in field._villages():
		if not village.has_point(cell): continue
		for edge: Vector2i in [Vector2i(cell.x,village.position.y-3),Vector2i(cell.x,village.end.y+2),Vector2i(village.position.x-3,cell.y),Vector2i(village.end.x+2,cell.y)]:
			candidates.append(field.coordinates.to_world(Vector2(edge)))
	# Partial original QA packs may have no loaded walkable village edge.
	for slot: Variant in world.field_population.slots:
		if slot.region.get("source_rect") is Rect2i:
			candidates.append(field.coordinates.to_world(Vector2(slot.region.source_rect.get_center())))
	for point: Vector2 in candidates:
		var offer: Dictionary = field.nearest_clear_point(point,8,func(pos: Vector2) -> bool: return not field.is_safe(pos))
		if not offer.get("ok",false): continue
		world.player.global_position = offer.position
		world.player.clear_click_path()
		if not world._skill_zone_blocked(): return true
	world.player.global_position = origin
	return false

func material_press(job: String) -> void:
	QA.enter_game(world, job)
	await frames(4)
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world._clear_monsters()
	world.level = 80
	world.gold = 2000000000
	if world.current523_aden_source_active():
		if not check(move_to_castable_field(), "a walkable original point outside the village admits the material check"): return
	else:
		var grid := AStarGrid2D.new()
		grid.region = Rect2i(-17, -17, 38, 38)
		grid.cell_size = Vector2.ONE * world.tile_size
		grid.update()
		world.astar = grid
		world.player.global_position = Vector2.ONE * world.tile_size * 0.5
	var c = service.catalog
	var pressed: int = 0
	for r: Dictionary in c.records:
		if pressed >= 2: break
		var allowed: Array = r.get("classes",[r.get("class","공용")])
		if not allowed.has(job) or r.has("equipment_spell523") or bool(r.get("runtime_blocked",false)): continue
		var resolved: Dictionary = c.resolve(r)
		var items: Dictionary = resolved.get("items", {})
		if items.is_empty() or RULES.is_passive(resolved) or not SOURCE.HOST_MATERIAL_ALIASES.has(str(items.keys()[0])): continue
		if not await learn(r) or not c.enabled(r) or not await register(r): continue
		var item: String = str(items.keys()[0])
		clear_material(resolved, item)
		world.skill_cooldowns.clear(); world.skill_global_cooldown = 0
		world.hp = int(world._effective_max_hp()*0.5); world.mp = world._effective_max_mp()
		for m: Node in world.monsters_root.get_children(): m.free()
		var target = MONSTER.instantiate()
		world.monsters_root.add_child(target)
		target.setup({"name":"refusal_target","hp":60000,"lv":1,"mr":0,"ac":0},world.player,world,null)
		target.set_physics_process(false)
		target.global_position = world.player.global_position + Vector2(world.tile_size*0.3,0)
		world.selected_monster = target
		world.hud.message_label.text = ""
		world._update_hud()
		await frames(1)
		await tap(center(slot_control()))
		var shown: String = str(world.hud.message_label.text)
		var expected: String = TEXT.material(item)
		check(shown == expected, "%s %s without %s shows the original sentence: '%s' (expected '%s')" % [job, str(r.name), item, shown, expected])
		check(not TEXT.developer(shown), "%s %s: no developer wording '%s'" % [job, str(r.name), shown])
		metrics[job + ":" + str(r.name)] = shown
		world.pending_attack.clear(); world.player.cancel_attack()
		for m: Node in world.monsters_root.get_children(): m.free()
		world.selected_monster = null
		pressed += 1
	if not c.source523.profiles.is_empty():
		check(pressed > 0, job + ": a material skill was pressed")
	else:
		# User decision 2026-12-08 (B): without the original rows no skill pays a
		# self-made reagent, so no material skill exists to press. Prove that no
		# record still carries a removed reagent cost instead.
		var reagent_costs: Array = []
		for r: Dictionary in c.records:
			var cost: Dictionary = c.resolve(r).get("items", {}) if bool(r.get("reference_approx523", false)) else {}
			for item: Variant in cost:
				if preload("res://scripts/skills/reference_profiles523.gd").LOCAL_REAGENT_ITEMS.has(str(item)): reagent_costs.append("%s:%s" % [str(r.name), str(item)])
		check(pressed > 0 or reagent_costs.is_empty(), job + ": a material skill was pressed, or no approximation still pays a removed reagent: " + str(reagent_costs.slice(0, 8)))

func item_uses() -> void:
	# A held original reward the bag cannot use yet: its owner reason.
	var reference: String = "[원본 보상] 마력의 돌"
	world.hud.message_label.text = ""
	world._activate_inventory_input(reference)
	await frames(1)
	var bag: String = str(world.hud.message_label.text)
	check(not bag.is_empty() and not TEXT.developer(bag), "bag use refusal in player wording: " + bag)
	world.hud.message_label.text = ""
	world._use_quick_item(reference)
	await frames(1)
	var quick: String = str(world.hud.message_label.text)
	check(not quick.is_empty() and not TEXT.developer(quick), "quick slot item refusal in player wording: " + quick)
	check(world.hud.use_refusal_scope.is_empty(), "the scope ends with the use")
	metrics["bag"] = bag; metrics["quick"] = quick

func run() -> void:
	snapshot_user("user://")
	rules()
	owners()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "마법사"), "actual Main entry")
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	service = world.original_skills
	await material_press("마법사")
	await item_uses()
	world.queue_free()
	await frames(2)
	TEXT.reset()
	restore_user("user://")
	print("USE_REFUSAL_TEXT_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"metrics":metrics}))
	quit(0 if failures.is_empty() else 1)

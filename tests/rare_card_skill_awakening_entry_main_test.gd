extends SceneTree
## User 2026-12-08 "희귀 각성은 옵션 각성이 없으니 각성 버튼 자체가 막혀
## 있어". In the 523 tables a 희귀 card has no option awakening
## (BuffCardOptionAwakenGroup starts at 영웅) but has skill awakening
## (BuffCardSkillAwakenValue / SkillInvokeProb rows and a 희귀 각성서 from
## 희귀), and the original Change_Awaken_All authors Nd_Awaken_Tab_2
## (스킬 각성 · 스킬 각성 경험치, no 옵션 각성 tab) for such a card. The
## card window's 각 성 only asked for option awakening and stopped at
## "이 카드는 현재 옵션 각성을 지원하지 않습니다".
## Actual Main with the original 523 pack (-- --source523-pack=<dir>), real
## screen touches: card list (마법인형) -> a 희귀 doll -> 각 성 -> the skill
## awakening page (its 스킬 각성 tab, no 옵션 각성 tab) -> 각 성 with a held
## physical 각성서 -> confirmation -> the skill is awakened, the book and the
## fee are spent and the save keeps it. A 영웅 doll still opens option
## awakening from the same button. Without the pack: SKIPPED.
const QA = preload("res://tests/qa_class_selection.gd")
const P = preload("res://scripts/ui/source_card_presentation.gd")
const Model = preload("res://scripts/expedition/estimated_simulation.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var w: Node

func ck(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("RARE_SKILL_AWAKENING_ENTRY_FAIL ", label)
	return condition

func _initialize() -> void: call_deferred("run")
func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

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
			var out := FileAccess.open(full, FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap(control: Control) -> bool:
	if not ck(is_instance_valid(control) and control.is_visible_in_tree(), "the touch target is on screen"): return false
	var at: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	touch(at, true); await process_frame
	touch(at, false); await frames(5)
	return true

## The visible input area of the original button whose activation is `method`.
func button_for(node: Node, method: String, bound: Array = []) -> Control:
	for meta: String in ["source_button", "source_checkbox"]:
		var source: Variant = node.get_meta(meta) if node.has_meta(meta) else null
		if is_instance_valid(source):
			var callback: Callable = source.get("_activation") if source.get("_activation") is Callable else Callable()
			var area: Variant = source.get("_input_area")
			if callback.is_valid() and str(callback.get_method()) == method and (bound.is_empty() or callback.get_bound_arguments() == bound) and area is Control and (area as Control).is_visible_in_tree():
				return area
	for child: Node in node.get_children():
		var found: Control = button_for(child, method, bound)
		if found != null: return found
	return null

func pick(category: String, grade: String) -> String:
	for row: Dictionary in w.catalog_db.get(category, []):
		if str(row.get("grade", "")) != grade: continue
		var id: String = str(P.CARDS.card_id(row))
		var skill: Dictionary = w.skill_awakening.view(id)
		if skill.get("ok", false) and not (skill.get("book_requirement", {}) as Dictionary).is_empty() and (skill.get("candidates", []) as Array).size() > 0:
			return id
	return ""

## Selects `id` in the original card window by touching its card.
func choose(category: String, id: String) -> RefCounted:
	w.hud.open_catalog(category)
	await frames(6)
	var change: RefCounted = w.hud.original_main_ui_controller.get("_change_window")
	if not ck(change != null and change.is_open(), "the original %s card window opens" % category): return null
	# The card's own grade in the window's grade list narrows the list to it.
	var grade: String = str(w.skill_awakening.view(id).card.get("grade", ""))
	var grade_button: Control = button_for(change._scene, "_select_grade", [grade])
	if grade_button != null:
		await tap(grade_button)
		change = w.hud.original_main_ui_controller.get("_change_window")
	evidence[category + "_grade_tab"] = grade_button != null
	for row: Node in change._card_scenes.values():
		if row.get_meta("source_change_card", {}).get("id") != id: continue
		for node: Node2D in row.source_nodes.values():
			if node.has_meta("source_checkbox") and change._selected != id:
				await tap(node.get_meta("source_checkbox").get("_input_area"))
		break
	if not ck(change._selected == id, "a touch selects the card " + id): return null
	return change

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(1280, 720)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w; w.save_timer = -100000
	var skipped: bool = false
	if ck(QA.enter_game(w, "기사"), "actual Main entry"):
		w.set_process(false); w.field_population.set_process(false); w.player.set_physics_process(false)
		w._clear_monsters()
		await frames(10)
		var controller: Variant = w.hud.get("original_main_ui_controller")
		var ready: bool = is_instance_valid(controller) and controller.has_method("feature_window_available") and controller.feature_window_available("card_awakening") and not pick("마법인형", "희귀").is_empty()
		if not ready: skipped = true
		else: await exercise()
	if is_instance_valid(w): w.source_save_blocked = true; w.queue_free()
	await frames(4)
	restore_user("user://")
	if skipped:
		print("RARE_SKILL_AWAKENING_ENTRY_RESULT ", JSON.stringify({"result": "SKIPPED", "skipped": true, "checks": 0, "failures": []}))
		quit(0); return
	print("RARE_SKILL_AWAKENING_ENTRY_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)

func exercise() -> void:
	w.card_draw_fusion.grant_full_collection_for_playtest(1)
	var rare: String = pick("마법인형", "희귀")
	var hero: String = pick("마법인형", "영웅")
	evidence["rare"] = rare
	var ov: Dictionary = w.option_awakening.view("마법인형", rare)
	ck(str(ov.get("code", "")) == "unavailable" and w._skill_awakening_entry("마법인형", rare), "the 희귀 doll's 각 성 goes to its skill awakening")
	# The same rule for a 희귀 변신 card; 일반/고급 have neither awakening.
	var rare_transform: String = pick("변신", "희귀")
	ck(not rare_transform.is_empty() and str(w.option_awakening.view("변신", rare_transform).get("code", "")) == "unavailable" and w._skill_awakening_entry("변신", rare_transform), "a 희귀 변신 card's 각 성 goes to its skill awakening too")
	for low: Dictionary in w.catalog_db.get("마법인형", []):
		if str(low.get("grade", "")) != "고급": continue
		ck(not w._skill_awakening_entry("마법인형", str(P.CARDS.card_id(low))), "a 고급 doll has no skill awakening to open")
		break
	ck(not w.option_awakening.view("마법인형", rare).get("ok", false), "the 희귀 doll has no option awakening (523: no BuffCardOptionAwakenGroup)")
	# A held physical 각성서 for it (the expedition reward route makes the
	# canonical physical instance) and the fee.
	var requirement: Dictionary = w.skill_awakening.core.book_requirement(rare)
	var book_key: String = Model.key(int(requirement.item_class_id))
	w.expedition_local.state.storage[book_key] = 1
	if not ck(w.expedition_local.withdraw(book_key).ok, "the 각성서 is in the bag"): return
	var book_name: String = w.expedition_local.state.issued[book_key]
	w.gold = int(requirement.fee) + 1000000
	ck(w._save_game(true) == OK, "baseline save")
	evidence["book"] = book_name
	# Card list -> 희귀 doll -> 각 성.
	var change: RefCounted = await choose("마법인형", rare)
	if change == null: return
	var awaken: Control = button_for(change._scene, "_awaken_requested")
	if not await tap(awaken): return
	await frames(6)
	var page: RefCounted = w.hud.original_main_ui_controller.feature_window("card_awakening")
	var opened: bool = page != null and page.is_open() and str(page.identity) == rare
	evidence["skill_page_open"] = opened
	evidence["message"] = str(w.hud.message_label.text)
	if not ck(opened, "각 성 on a 희귀 doll opens its skill awakening page (got: %s)" % str(w.hud.message_label.text)): return
	ck(not w.hud.source_option_awakening_is_open(), "the option awakening page does not open for it")
	# The page shows Nd_Awaken_Tab_2 (스킬 각성 tab, no 옵션 각성 tab).
	var tab2: Variant = page._locate(page._scene, page._out, "Nd_Awaken_Tab_2")
	var tab1: Variant = page._locate(page._scene, page._out, "Nd_Awaken_Tab_1")
	var tab2_node: Node2D = tab2.player.source_nodes.get(tab2.offset) if tab2.get("ok", false) else null
	var tab1_node: Node2D = tab1.player.source_nodes.get(tab1.offset) if tab1.get("ok", false) else null
	ck(tab2_node != null and tab2_node.is_visible_in_tree(), "the 스킬 각성 tab bar (Nd_Awaken_Tab_2) is shown")
	ck(tab1_node == null or not tab1_node.is_visible_in_tree(), "the 옵션 각성 tab bar (Nd_Awaken_Tab_1) is not")
	# 각성서 제작 / 각성서 조각 제작 (audit 2026-12-10 A13) are live buttons.
	ck(button_for(page._scene, "_production", ["book"]) != null and button_for(page._scene, "_production", ["piece"]) != null, "각성서 제작 and 각성서 조각 제작 are shown")
	# 각 성 with the held book, then the review's confirmation.
	var gold_before: int = int(w.gold)
	var go: Control = button_for(page._scene, "_review")
	if not await tap(go): return
	var box: Node = w.hud.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(box), "각 성 asks for confirmation"): return
	if box.has_method("_show_page") and box.get("_pages") is Array:
		while int(box._page) + 1 < (box._pages as Array).size():
			await tap(box.confirm_button)
	await tap(box.confirm_button)
	await frames(10)
	var entry: Dictionary = w.skill_awakening.view(rare).get("entry", {})
	evidence["entry"] = entry
	ck(int(entry.get("spell_id", 0)) > 0 and int(entry.get("level", 0)) == 1, "the 희귀 doll's skill is awakened (Lv.1)")
	ck(int(w.inventory.get(book_name, 0)) == 0, "the 각성서 is spent")
	ck(int(w.gold) == gold_before - int(requirement.fee), "the fee is paid (%d)" % int(requirement.fee))
	if w.hud.has_method("source_awakening_result_is_open") and w.hud.source_awakening_result_is_open():
		var result: RefCounted = w.hud.original_main_ui_controller.feature_window("awakening_result")
		if result != null and result.has_method("close"): result.close()
	w._load_game(true)
	await frames(4)
	ck(int(w.skill_awakening.view(rare).get("entry", {}).get("spell_id", 0)) == int(entry.get("spell_id", -1)), "reload keeps the awakened skill")
	w.hud._close_workspace()
	await frames(4)
	# 각성서 조각 제작 opens the original 제작 window on the 각성서 조각 recipe.
	var again: RefCounted = await choose("마법인형", rare)
	if again != null and await tap(button_for(again._scene, "_awaken_requested")):
		await frames(6)
		var skill_page: RefCounted = w.hud.original_main_ui_controller.feature_window("card_awakening")
		if ck(skill_page != null and skill_page.is_open(), "the skill awakening page opens again"):
			if await tap(button_for(skill_page._scene, "_production", ["piece"])):
				await frames(8)
				var production: RefCounted = w.hud.original_main_ui_controller.production_window()
				var chosen: String = production.selected() if production != null and production.is_open() else ""
				var made: String = str((w.crafting.recipes.get(chosen, {}) as Dictionary).get("result", {}).get("source_id", ""))
				evidence["piece_recipe"] = [chosen, made]
				ck(made == "98454", "각성서 조각 제작 opens the 제작 window on the 각성서 조각 recipe: " + str(evidence.piece_recipe))
				if production != null: production.close()
	w.hud._close_workspace()
	await frames(4)
	# A 영웅 doll still opens option awakening from the same 각 성.
	if not hero.is_empty():
		change = await choose("마법인형", hero)
		if change != null and await tap(button_for(change._scene, "_awaken_requested")):
			await frames(6)
			ck(w.hud.source_option_awakening_is_open(), "각 성 on a 영웅 doll still opens option awakening")

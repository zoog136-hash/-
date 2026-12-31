extends SceneTree
## 사용자 요청 2026-11-30 "스킬 뽑기 화면 이상. 스킬 뽑기 시 해당 직업 스킬만, 아이템이 아닌
## 스킬 카드 중복 형태로 획득. 스킬 합성도 변신처럼." (scripts/cards/skill_card523.gd)
## - 523 표 없이: 덱 저장(state.owned) 검증·기존 저장 보존, 중복(spare) 규칙, 뽑기 창의
##   원본 스킬 등급 빛 장면 목록.
## - 523 표와 원본 UI 팩이 있으면 실제 Main(기사)에서:
##   테스트 아이템 지급 → 가방 터치 두 번으로 스킬 카드 뽑기팩 사용 → 원본 뽑기 창
##   (BM_Gacha Nd_SkillCardSet, 카드 뒷면) → 카드 터치: 카드 안 후보 릴만 돌다가(Fx_Roultte_Start → Fx_Stop_Tornado) 멈춤 →
##   원본 등급 빛(UI/SkillCard/Fx_Active_*) → 그 카드 자리에 스킬 아이콘 · 새 카드 NEW →
##   가방에 스킬서가 생기지 않고 덱에 카드 수량으로 쌓임(중복 포함), 결과는 모두 이 직업 스킬;
##   레벨이 모자라 못 배운 카드는 레벨 업에서 배움 → 스킬 창 → 퀵슬롯 등록 → 퀵슬롯 터치 시전;
##   스킬 카드 창 합성 탭: 중복 카드 → 카드 자동 등록 → 합 성 → 확인 → 변신 합성처럼 원본 결과 페이지
##   (카드 뒷면 → 터치 시 후보 릴 회전 → 결과 공개) → 화면 터치로 합성 탭 복귀, 재료 카드
##   차감·결과 카드가 덱에; 이미 배운 스킬의 기존 스킬서는 가방 터치로 중복 카드 1장.
## user:// 는 끝에 원래대로 되돌린다. 화면 저장: -- --capture-dir=<dir>
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const CARDS = preload("res://scripts/cards/skill_card523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const NF = preload("res://scripts/loot/current523_native_fields.gd")
const RULES = preload("res://scripts/skill_rules.gd")
const GACHA = preload("res://scripts/ui/original_ui/source_main_card_gacha_window.gd")
const GRADE_FX = preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const SKILL_WINDOW = preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
const RESULT_PAGE = preload("res://scripts/ui/original_ui/source_main_fusion_result_window.gd")
const MONSTER = preload("res://scenes/Monster.tscn")
## 기사 스킬 카드 뽑기팩 (원본 직업 풀, skill_card_extra_pools_main_test와 같은 팩).
const KNIGHT_PACK: int = 176972
## 라이트 (기사가 처음부터 배운 원본 스킬) 의 정상 스킬서.
const LEARNED_CARD: int = 14701
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var capture_dir: String = ""
var w: Node
var hud: Node

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="): capture_dir = arg.trim_prefix("--capture-dir=")
	run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_CARD_DECK_FAIL: ", note)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

func capture(label: String) -> void:
	if capture_dir.is_empty(): return
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	root.get_texture().get_image().save_png(capture_dir.path_join(label + ".png"))

## --- rules without the 523 tables ----------------------------------------------

func rules() -> void:
	check(CARDS.validate({"schema":1, "cards":{}, "owned":{"15541":2, "14701":1}}).is_empty(), "a held-card deck validates")
	check(not CARDS.validate({"schema":1, "cards":{}, "owned":{"15541":0}}).is_empty(), "a zero copy count is refused")
	check(not CARDS.validate({"schema":1, "cards":{}, "owned":{"x":1}}).is_empty(), "a non-ID card key is refused")
	check(not CARDS.validate({"schema":1, "cards":{}, "owned":[1]}).is_empty(), "a non-table deck is refused")
	var old: Dictionary = {"schema":1, "cards":{"15541":{"level":1, "exp":3}}, "swaps":{"15541":1}}
	var cards = CARDS.new()
	cards.import_state(old.duplicate(true))
	check(cards.export_state() == old, "an old save without held cards is kept as it was")
	var deck: Dictionary = {"schema":1, "cards":{}, "owned":{"15541":3, "14701":1}}
	cards.import_state(deck.duplicate(true))
	check(cards.export_state() == deck and cards.copies(15541) == 3 and cards.copies(99) == 0, "held copies round-trip through the save")
	check(cards.spare(15541, null, {}) == 2 and cards.spare(14701, null, {}) == 0, "the first copy is the registered card, the rest are duplicates")
	check(cards.spare(15541, null, {15541:true}) == 3, "a card registered by a skill book counts every held copy as a duplicate")
	var bad = CARDS.new()
	bad.import_state({"schema":1, "cards":{}, "owned":{"15541":-1}})
	check(not bad.problem.is_empty() and bad.export_state() == {"schema":1, "cards":{}, "owned":{"15541":-1}}, "an unreadable deck is preserved, not rewritten")
	check(GACHA.SKILL_LIGHT.get(4, []) == ["UI/SkillCard/Fx_Skill_ActiveGreade_Legend.csb", "UI/SkillCard/Fx_Active_Legend.csb"] and GACHA.SKILL_LIGHT.get(1, []) == ["", "UI/SkillCard/Fx_Active_Common.csb"] and GACHA.SKILL_LIGHT_CLIP == "Fx_Active", "the original skill grade light scenes")
	var face_args: Array = []
	for method: Dictionary in GACHA.new().get_method_list():
		if method.name == "_show_skill_face": face_args = method.args.map(func(arg: Dictionary) -> String: return str(arg.name))
	check(face_args == ["root", "out", "cell", "card", "animate"], "the skill face is mounted by its cell path (the cell's own place)")

## --- Main runtime ---------------------------------------------------------------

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

func touch(at: Vector2, pressed: bool, index: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap(at: Vector2) -> void:
	touch(at, true); await process_frame
	touch(at, false); await frames(4)

func tap_control(control: Control) -> void:
	for pressed: bool in [true, false]:
		touch(control.get_global_transform_with_canvas() * (control.size * 0.5), pressed, 14)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5) if is_instance_valid(control) else Vector2.INF

func gacha_window() -> RefCounted:
	return hud.original_main_ui_controller.feature_window("card_gacha_result") if is_instance_valid(hud.get("original_main_ui_controller")) else null

func close_popups() -> void:
	var gacha: RefCounted = gacha_window()
	if gacha != null and gacha.is_open(): gacha.close()
	for dialog: Node in hud.get_node("Root").get_children():
		if dialog.name == "TwilightConfirmation" and dialog.has_method("dismiss"): dialog.dismiss()
	await frames(2)

func open_bag() -> bool:
	if hud.original_inventory_is_open() and hud.active_section == "inventory": return true
	await close_popups()
	if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
	if hud.workspace != null and hud.workspace.visible: hud._close_workspace()
	hud.toggle_inventory()
	await frames(6)
	return hud.original_inventory_is_open()

func reference(name: String) -> String:
	for entry: Dictionary in hud.lineage_inventory_ui._inventory_entries():
		var ref: String = str(entry.get("reference", ""))
		if ref.get_slice("@@@", 0) == name: return ref
	return ""

func slot_point(ref: String) -> Vector2:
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

## Bag touch: once (사용 shown), once more (used).
func use_from_bag(name: String) -> Dictionary:
	if not await open_bag(): return {"error":"bag"}
	hud.refresh_inventory(w.inventory); await frames(2)
	var ref: String = reference(name)
	var at: Vector2 = await slot_point(ref) if not ref.is_empty() else Vector2.INF
	if not at.is_finite(): return {"error":"slot", "ref":ref}
	hud.message_label.text = ""; w.item_use_cooldowns = {}
	var before: int = int(w.inventory.get(name, 0))
	await tap(at)
	await tap(at)
	var message: String = str(hud.message_label.text)
	await frames(3)
	return {"used":before - int(w.inventory.get(name, 0)), "message":message}

## The catalog's 테스트 아이템 지급 (name and quantity on the phone pack).
func grant(item_class_id: int, amount: int) -> String:
	var record: Dictionary = w._catalog_item_from_source_id("m523:item:" + str(item_class_id))
	if record.is_empty():
		record = DROPS.variant_item(DROPS.definition_id(str(item_class_id)).get("native_record", {}), 1)
		if record.is_empty(): return ""
		w.catalog_db["아이템"].append(record)
		w._index_catalog_item_sources()
	hud.playtest_catalog_grant_requested.emit(str(record.name), amount)
	await frames(2)
	return str(record.name)

func book_count() -> int:
	var count: int = 0
	for uid: Variant in w.item_instances:
		var spec: Dictionary = NF.full(STACK.proof(w, str(uid)).get("record", {})).get("source_use_spec", {})
		if spec.get("kind") == "source_skill_book": count += int(STACK.proof(w, str(uid)).get("remaining", 0))
	return count

func held_total() -> int:
	var total: int = 0
	for key: String in w.skill_cards523.state.get("owned", {}): total += int(w.skill_cards523.state.owned[key])
	return total

func window_point(window: RefCounted, suffix: String) -> Vector2:
	var located: Dictionary = window._locate(window._scene, window._out, suffix)
	if not located.get("ok", false): return Vector2.INF
	var node: Variant = located.player.source_nodes.get(located.offset)
	var button: Variant = node.get_meta("source_button") if node is Node and node.has_meta("source_button") else null
	var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
	if not area is Control or not (area as Control).is_visible_in_tree(): return Vector2.INF
	return (area as Control).get_global_rect().get_center()

## One draw pack from the bag, its cards opened in the original window.
func draw_from_bag(pack: String, detail: bool) -> Dictionary:
	var before_total: int = held_total()
	var before_books: int = book_count()
	var used: Dictionary = await use_from_bag(pack)
	var window: RefCounted = gacha_window()
	var sample: Dictionary = {"used":used, "window":window != null and window.is_open()}
	if not check(int(used.get("used", 0)) == 1 and window != null and window.is_open() and window.category == GACHA.SKILL_CATEGORY, "bag touch opens one skill draw pack in the original draw window %s" % JSON.stringify(used)): return sample
	var results: Array = window.results.duplicate(true)
	sample["results"] = results.map(func(r: Dictionary) -> String: return "%s/%s%s" % [r.get("name"), r.get("grade"), "/NEW" if r.get("new", false) else ""])
	check(book_count() == before_books, "no skill book item is put in the bag")
	check(held_total() == before_total + results.size(), "every drawn card is held in the skill card deck (%d -> %d)" % [before_total, held_total()])
	var class_id: int = CASH.current_class(w)
	check(results.all(func(r: Dictionary) -> bool: return CASH.skill_draw_allows_class(SOURCE.row("BuffCard", int(r.source_buff_card_id)), class_id)), "every drawn card is a skill of this class")
	if detail:
		await create_timer(3.2).timeout
		var set_name: String = str(window.last_result.filled.set)
		check(set_name.begins_with("Nd_SkillCardSet") and hud.original_inventory_is_open() and window._scene.z_index > int(hud.original_main_ui_controller._inventory_view.presentation().scene.z_index), "the original skill card set is dealt over the bag, which stays open below")
		await capture("1_backs")
		var pick: int = 0
		for i: int in results.size():
			if bool(results[i].get("new", false)): pick = i; break
		var cell: String = "%s/Card_%02d" % [set_name, pick]
		var back: Node2D = GRADE_FX.cell_node(window, window._scene, window._out, cell + "/Fx_Glow/Card_Back")
		check(back != null and back.is_visible_in_tree(), "the card lies face down (Img_SkillCard_Back)")
		var at: Vector2 = window_point(window, cell + "/Btn_Card")
		if not check(at.is_finite(), "the card accepts a touch"): return sample
		var reel_host: Node2D = GRADE_FX.cell_node(window, window._scene, window._out, cell + "/Card_Roultte")
		check(reel_host != null and not reel_host.visible and int(reel_host.get_meta("skill_reel_icons", 0)) == 0, "the closed card has no bound candidate icons")
		await tap(at)
		reel_host = GRADE_FX.cell_node(window, window._scene, window._out, cell + "/Card_Roultte")
		check(reel_host != null and int(reel_host.get_meta("skill_reel_icons", 0)) == SKILL_WINDOW.REEL_SIZE, "the first tap binds all six original skill icons")
		var nested: Node2D = GRADE_FX.project(window, window._scene, window._out, cell)
		var reel: Node2D = GRADE_FX.project(window, window._scene, window._out, cell + "/Card_Roultte")
		# 2026-12-01 "원본처럼 카드 후보만 돌아가라고": only the reel moves, the card does not turn.
		check(reel != null and str(reel.playback_status().get("clip", "")) == SKILL_WINDOW.REEL_SPIN_CLIP and reel_host.visible and not back.visible, "the touch spins the candidate reel in place of the card back")
		check(nested != null and str(nested.playback_status().get("clip", "")) != "Fx_Tornado", "the card itself does not turn (no Fx_Tornado)")
		await create_timer(0.4).timeout
		await capture("2_flip")
		await create_timer(0.6).timeout
		check(str(reel.playback_status().get("clip", "")) == SKILL_WINDOW.REEL_STOP_CLIP, "then the reel's Fx_Stop_Tornado stops on the drawn skill")
		var mid: Node2D = GRADE_FX.cell_node(window, window._scene, window._out, cell + "/Panel")
		check(mid == null or mid.get_node_or_null("SkillCardResultFace") == null, "the face waits for the turn to end")
		await create_timer(1.4).timeout
		var glow: Node2D = GRADE_FX.cell_node(window, window._scene, window._out, cell + "/Fx_Glow")
		var lights: int = glow.find_children("SkillCardGradeLight", "", false, false).size() if glow != null else 0
		check(lights >= 1 and not reel_host.visible, "after the reel stops: the original skill grade light (%d scenes), the reel put away" % lights)
		var host: Node2D = GRADE_FX.cell_node(window, window._scene, window._out, cell + "/Panel")
		var face: Node2D = host.get_node_or_null("SkillCardResultFace") if host != null else null
		check(face != null and face.is_visible_in_tree() and back != null and face.global_position.distance_to(back.global_position) < 1.0, "the face shows at the card's own place (%s vs %s)" % [str(face.global_position) if face != null else "-", str(back.global_position) if back != null else "-"])
		var info: Node2D = GRADE_FX.cell_node(window, window._scene, window._out, cell + "/Nd_Info/Icon_New")
		check(not bool(results[pick].get("new", false)) or (info != null and info.is_visible_in_tree()), "a card new to the deck shows NEW")
		await capture("3_open")
		window.open_all()
		await create_timer(2.4).timeout
		await capture("4_all")
	window.close()
	await frames(3)
	return sample

## 스킬 창 → 퀵슬롯 · 자동 → 왼쪽 1 → 퀵슬롯 터치 (대상 선택).
func quick_cast(skill_id: String) -> Dictionary:
	var catalog = w.original_skills.catalog
	var record: Dictionary = catalog.record_for(skill_id)
	if RULES.is_passive(catalog.resolve(record)): return {"passive":true, "learned":catalog.owned(record)}
	await close_popups()
	if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
	if hud.workspace.visible: hud._close_workspace()
	if not catalog.enabled(record): equip_for(record)
	hud.open_skills_workspace(skill_id)
	await frames(2)
	var view = hud.skills_view
	if not is_instance_valid(view) or str(view.selected.get("id", "")) != skill_id: return {"error":"detail"}
	view._process(1.0)
	if view.quick_button.disabled: return {"error":"quick_disabled:" + str(view.quick_button.tooltip_text)}
	view.quick_button.pressed.emit()
	await frames(1)
	var picked: bool = false
	for b: Node in hud.workspace.find_children("*", "Button", true, false):
		if b is Button and (b as Button).text == "왼쪽 1" and (b as Button).is_visible_in_tree():
			(b as Button).pressed.emit(); picked = true; break
	await frames(1)
	if hud.workspace.visible: hud._close_workspace()
	var entry: Dictionary = w.quickslots[hud.quickslot_index(0)]
	if not picked or str(entry.get("skill_id", entry.get("id", ""))) not in [skill_id, str(record.name)]: return {"error":"register"}
	w.player.cancel_attack(); w.pending_attack.clear(); w.skill_cooldowns.clear(); w.skill_global_cooldown = 0
	for m: Node in w.monsters_root.get_children(): m.free()
	var target = MONSTER.instantiate()
	w.monsters_root.add_child(target)
	target.setup({"name":"skill_card_deck_target", "hp":60000, "lv":1, "mr":0, "ac":0}, w.player, w, null)
	target.set_physics_process(false)
	target.global_position = w.player.global_position + Vector2(w.tile_size * 0.3, 0)
	w.selected_monster = target
	w.hp = int(w._effective_max_hp() * 0.5); w.mp = w._effective_max_mp()
	# The drawn card is random: 클리어 also asks for 명예 코인.
	for material: String in catalog.resolve(record).get("items", {}): w.inventory[material] = maxi(int(w.inventory.get(material, 0)), 1000)
	var before := {"thp":target.hp, "mp":w.mp, "buffs":w.active_skill_buffs.duplicate(true), "toggles":w.original_skills.toggles.duplicate()}
	hud.message_label.text = ""
	w._update_hud(); await frames(1)
	var control: Control = hud.original_quickslot_control(0) if hud.has_method("original_quickslot_control") else null
	if control == null: control = hud.v20_quickslot_buttons[0]
	await tap(center(control))
	var result := {"pending":not w.pending_attack.is_empty(), "cooldown":float(w.skill_cooldowns.get(str(record.name), 0)), "mp":int(before.mp) - w.mp, "msg":str(hud.message_label.text)}
	if result.pending:
		var id: int = int(w.pending_attack.get("id", -1))
		w._release_player_attack(id); w._release_player_attack(id)
	for f: int in 45:
		w.combat_flights._physics_process(1.0 / 30.0)
		if f % 3 == 0: await process_frame
	result["damage"] = int(before.thp) - (int(target.hp) if is_instance_valid(target) else 0)
	result["buff"] = w.active_skill_buffs != before.buffs or w.original_skills.toggles != before.toggles
	result["cast"] = result.pending or result.cooldown > 0 or result.mp > 0 or result.buff
	w.pending_attack.clear(); w.player.cancel_attack()
	for m: Node in w.monsters_root.get_children(): m.free()
	w.selected_monster = null
	return result

## A skill with an original weapon rule gets a catalog weapon of that type.
func equip_for(record: Dictionary) -> void:
	# Weapons come from the original 523 item registration (catalog_db 아이템)
	# since #1513 removed the Inven catalog from item_db; item_db is kept
	# for the pack-less fixture records.
	for rec: Variant in w.item_db + w.catalog_db.get("아이템", []):
		if not rec is Dictionary or str(rec.get("slot", "")) != "weapon" or str(rec.get("name", "")).is_empty(): continue
		w.equipped_items["weapon"] = {"name":str(rec.name), "type":str(rec.get("type", "")), "slot":"weapon"}
		w._invalidate_equipment_static()
		if w.original_skills.catalog.enabled(record): return
	w.equipped_items.erase("weapon")
	w._invalidate_equipment_static()

func setup_grid() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-17, -17, 38, 38)
	grid.cell_size = Vector2.ONE * w.tile_size
	grid.update()
	w.astar = grid
	# A new character stands in an original village, a safe zone where casts
	# are refused before payment (64598c78 / 8191b97e, 2026-12-10/12). With the
	# source map, use its own clear combat ground outside the village, as
	# reference_skills523_main_test does.
	var combat_ground: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(w, [Vector2(w.tile_size*0.3,0)]) if w.current523_aden_source_active() else Vector2.INF
	w.player.global_position = combat_ground if combat_ground.is_finite() else Vector2.ONE * w.tile_size * 0.5

func press(window: RefCounted, suffix: String) -> bool:
	var located: Dictionary = window._locate(window._scene, window._out, suffix)
	if not located.get("ok", false): return false
	var widget: Node2D = located.player.source_nodes[located.offset]
	var button: Control = widget.get_meta("source_button")._input_area
	if not is_instance_valid(button) or not button.is_visible_in_tree(): return false
	tap_control(button)
	return true

func accept_review() -> void:
	for count: int in 8:
		var dialog: Variant = hud.get_node_or_null("Root/TwilightConfirmation")
		if not is_instance_valid(dialog) or dialog.is_queued_for_deletion(): return
		tap_control(dialog.confirm_button)
		await process_frame

func seed_for(probability: int, size: int, index: int) -> int:
	var rng := RandomNumberGenerator.new()
	for value: int in range(1, 2000000):
		rng.seed = value
		var before := rng.state
		if rng.randi_range(0, 999999) < probability and rng.randi_range(0, size - 1) == index: return before
	return 0

func runtime() -> void:
	root.size = Vector2i(1280, 720)
	if not check(QA.enter_game(w, "기사"), "actual Main entry as 기사"): return
	await frames(10)
	if not is_instance_valid(hud.get("original_main_ui_controller")) or not hud.original_main_ui_controller.feature_window_available("card_gacha_result"):
		evidence["mode"] = "no_original_ui"
		return
	evidence["mode"] = "original_pack"
	w.set_process(false); w.player.set_physics_process(false); w.player.set_auto_enabled(false)
	w._clear_monsters(); w._clear_drops()
	w.field_population.set_process(false)
	w.inventory = {}; w.item_instances = {}; w.item_use_cooldowns = {}
	w.gold = 1000000000
	for i: int in w.quickslots.size(): w.quickslots[i] = {}
	setup_grid()
	hud.refresh_inventory(w.inventory)
	var cards = w.skill_cards523
	var catalog = w.original_skills.catalog
	evidence["level"] = w.level
	# 뽑기팩: the first one is opened card by card on screen.
	var pack: String = await grant(KNIGHT_PACK, 20)
	if not check(not pack.is_empty() and int(w.inventory.get(pack, 0)) == 20, "테스트 아이템 지급 puts the 기사 skill draw pack in the bag"): return
	evidence["draw_1"] = await draw_from_bag(pack, true)
	# More packs until a level-locked card (쇼크 스턴, Lv.50) and sixteen 일반
	# duplicates (one synthesis that succeeds, one that fails) are held.
	var draws: int = 1
	while draws < 20 and (cards.materials(1).reduce(func(sum: int, e: Dictionary) -> int: return sum + int(e.remaining), 0) < 16 or cards.copies(15541) == 0):
		await draw_from_bag(pack, false)
		draws += 1
	evidence["draws"] = draws
	var deck: Array = cards.deck_cards()
	evidence["deck"] = deck.map(func(d: Dictionary) -> String: return "%s x%d" % [d.name, d.count])
	check(deck.any(func(d: Dictionary) -> bool: return int(d.count) > 1), "duplicates are held as card counts (as 변신 cards)")
	# 레벨이 되지 않은 카드: held, learned at the level up.
	var pending: Dictionary = {}
	for entry: Dictionary in deck:
		var key: String = cards.skill_key(int(entry.card_id))
		var record: Dictionary = catalog.record_for(key) if not key.is_empty() else {}
		if not record.is_empty() and int(catalog.learned.get(key, 0)) == 0 and int(w.level) < catalog.minimum_level_for(record) and not RULES.is_passive(catalog.resolve(record)):
			pending = {"card_id":int(entry.card_id), "key":key, "level":catalog.minimum_level_for(record), "name":str(entry.name)}
			break
	evidence["pending"] = pending
	if check(not pending.is_empty(), "a drawn card above this level is held without its skill"):
		while int(w.level) < int(pending.level):
			w.experience = int(w.exp_need)
			w._check_level_up(true)
		await frames(2)
		var learned_record: Dictionary = catalog.record_for(str(pending.key))
		if check(catalog.owned(learned_record), "the level up teaches the held card's skill %s" % str(pending.name)):
			var cast: Dictionary = await quick_cast(str(pending.key))
			evidence["cast"] = cast
			check(cast.get("passive", false) or cast.get("cast", false), "skill window → quick slot → quick slot touch casts %s %s" % [str(pending.name), JSON.stringify(cast)])
	# 합성 (변신 합성과 같은 흐름): 중복 일반 카드 → 카드 자동 등록 → 합 성 → 결과.
	var rule: Dictionary = cards.merge_rule(1)
	var pool: Array = cards.merge_candidates(int(rule.get("SuccessGradeID", 0)))
	if check(not rule.is_empty() and not pool.is_empty(), "the 일반 synthesis has 기사 영웅 results"):
		check(pool.all(func(c: Dictionary) -> bool: return CASH.skill_draw_allows_class(SOURCE.row("BuffCard", int(c.card_id)), CASH.current_class(w))), "every synthesis result is a skill of this class")
		await close_popups()
		if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
		hud.open_skill_cards()
		await frames(3)
		var window: Variant = hud.original_main_ui_controller._feature_windows.get("skill_cards")
		if check(window != null and window.is_open() and press(window, "Nd_SkillCard_Tab/Btn_Compose_Off"), "the original skill card window opens its 합성 tab"):
			await frames(2)
			window._grade(1)
			await frames(2)
			await capture("5_compose")
			var compose_spec: Dictionary = window._spec()
			check(compose_spec.get("FullFrameType_A/Fx_Img_BG_Particle", {}).get("exclude", false) and compose_spec.get(SKILL_WINDOW.COMPOSE_INFO + "Nd_TabMenu/Btn_Fixed_Off", {}).get("visible", false), "the compose tab as the original: 일반 합성 / 확정 합성 tabs, no backdrop particle")
			var spare_before: int = cards.materials(1).reduce(func(sum: int, e: Dictionary) -> int: return sum + int(e.remaining), 0)
			var held_before: int = held_total()
			check(press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Auto"), "카드 자동 등록")
			await frames(2)
			var registered: int = 0
			for key: String in window.registered: registered += int(window.registered[key])
			check(registered == int(rule.SourceAmount) and window.registered.keys().all(func(key: String) -> bool: return key.begins_with(CARDS.CARD_PREFIX)), "auto registration takes %d duplicate cards %s" % [int(rule.SourceAmount), JSON.stringify(window.registered)])
			await capture("6_registered")
			var slots: Array = []
			var list_located: Dictionary = window._locate(window._scene, window._out, SKILL_WINDOW.REGISTERED_LIST)
			if list_located.get("ok", false):
				var content: Node2D = window._scrolls.get(str(list_located.key), {}).get("content")
				var held_slots: Dictionary = content.get_meta("registered_slots", {}) if content != null else {}
				for copies: Array in held_slots.values():
					for slot: Dictionary in copies: slots.append(slot.scene)
			slots.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.get_index() < b.get_index())
			var rows_ok: bool = slots.size() == 8
			if rows_ok:
				for i: int in range(1, 5): rows_ok = rows_ok and is_equal_approx(slots[i].position.y, slots[0].position.y) and is_equal_approx(slots[i].position.x - slots[i - 1].position.x, SKILL_WINDOW.REGISTERED_PITCH_X)
				rows_ok = rows_ok and is_equal_approx(slots[5].position.x, slots[0].position.x) and slots[5].position.y - slots[0].position.y >= SKILL_WINDOW.REGISTERED_ROW and slots[5].position.y - slots[0].position.y <= SKILL_WINDOW.REGISTERED_ROW + 20.0
			check(rows_ok, "the registered cards sit five to a row as SkillCard_List_Compose (pitch 94, row 113): %s" % str(slots.map(func(n: Node2D) -> Vector2: return n.position)))
			cards.rng.state = seed_for(int(rule.SuccessProbability), pool.size(), 0)
			check(press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Compose"), "합 성")
			await frames(1)
			await accept_review()
			await frames(2)
			var page: RefCounted = hud.original_main_ui_controller.feature_window("fusion_result")
			if RESULT_PAGE.skill_available(window._pack):
				# As 변신 합성: the client's result page over the covered skill card window.
				evidence["merge"] = {"page":page != null and page.is_open()}
				if check(page != null and page.is_open() and page.is_skill() and page.results.size() == 1 and not window._scene.visible, "합 성 opens the original result page (Change_Fusion_All + SkillCard_Fusion_CardSet) over the covered window"):
					var award: Dictionary = page.results[0]
					evidence["merge"]["result"] = str(award.get("name", ""))
					check(int(award.card_id) == int(pool[0].card_id) and int(award.grade_id) == int(rule.SuccessGradeID), "the synthesis gives the chosen 영웅 card")
					check(cards.materials(1).reduce(func(sum: int, e: Dictionary) -> int: return sum + int(e.remaining), 0) == spare_before - int(rule.SourceAmount), "the %d duplicate cards are spent, the registered cards stay" % int(rule.SourceAmount))
					check(held_total() == held_before - int(rule.SourceAmount) + 1 and cards.copies(int(pool[0].card_id)) >= 1 and book_count() == 0, "the result is a held skill card, not a skill book")
					var back: Node2D = GRADE_FX.cell_node(page, page._cells, page._cell_out, "Panel/Card_00/Fx_Glow/Card_Back")
					var reel_host: Node2D = GRADE_FX.cell_node(page, page._cells, page._cell_out, "Panel/Card_00/Card_Roultte")
					await create_timer(1.2).timeout
					check(back != null and back.is_visible_in_tree() and reel_host != null and not reel_host.visible and int(reel_host.get_meta("skill_reel_icons", 0)) == 0, "the result card lies face down, with no bound candidate icons")
					await capture("7_result_back")
					var cell_button: Node2D = GRADE_FX.cell_node(page, page._cells, page._cell_out, "Panel/Card_00/Btn_Card")
					var area: Variant = cell_button.get_meta("source_button")._input_area if cell_button != null and cell_button.has_meta("source_button") else null
					if check(area is Control and (area as Control).is_visible_in_tree(), "the result card takes a touch"):
						await tap((area as Control).get_global_rect().get_center())
						reel_host = GRADE_FX.cell_node(page, page._cells, page._cell_out, "Panel/Card_00/Card_Roultte")
						check(reel_host != null and int(reel_host.get_meta("skill_reel_icons", 0)) == SKILL_WINDOW.REEL_SIZE, "the first fusion result tap binds all six original skill icons")
						var nested: Node2D = GRADE_FX.project(page, page._cells, page._cell_out, "Panel/Card_00")
						var page_reel: Node2D = GRADE_FX.project(page, page._cells, page._cell_out, "Panel/Card_00/Card_Roultte")
						check(page_reel != null and str(page_reel.playback_status().clip) == SKILL_WINDOW.REEL_SPIN_CLIP and reel_host.visible and not back.visible and str(nested.playback_status().clip) != "Fx_Tornado", "the touch spins the result card's candidate reel, the card does not turn")
						await create_timer(0.5).timeout
						await capture("7_result_turn")
						await create_timer(2.0).timeout
						var host: Node2D = GRADE_FX.cell_node(page, page._cells, page._cell_out, "Panel/Card_00/Panel")
						var face: Node2D = host.get_node_or_null("SkillCardResultFace") if host != null else null
						check(page.is_revealed(0) and face != null and face.is_visible_in_tree() and not reel_host.visible, "then the face of the result at the card's place")
						await capture("7_result")
						# The full-screen Btn_Close, away from the card in its middle.
						var close_at: Vector2 = window_point(page, "Btn_Close")
						await tap(Vector2(160.0, close_at.y))
						await frames(3)
						check(not page.is_open() and window.is_open() and window._scene.visible and window.tab == "compose", "the full-screen touch closes the page, the compose tab shows again")
						await capture("8_back")
						await preload("res://tests/support/touch_calm.gd").wait(self)
						# A failed synthesis: 실패 이력 조회 (the TJ coupon failure records) was
						# removed with the coupon system (2026-12-08); nothing records or shows it.
						if cards.materials(1).reduce(func(sum: int, e: Dictionary) -> int: return sum + int(e.remaining), 0) >= int(rule.SourceAmount) and check(press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Auto"), "카드 자동 등록 again"):
							await frames(2)
							cards.rng.seed = 7
							check(press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Compose"), "합 성 again")
							await frames(1)
							await accept_review()
							await frames(3)
							check(not window._fusion_result.is_empty() and not window._fusion_result.success and w.get("tj_coupons") == null, "a failed synthesis completes without a TJ failure record")
							window._open_fusion_result()
							await create_timer(2.2).timeout
							check(press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Compose"), "확인 after the failed result")
							await frames(2)
							check(not press(window, "SkillCard_Tab_Compose/Nd_Fail_History/Btn_History"), "the removed 실패 이력 조회 button is not shown")
							check(not window.has_method("_fail_history"), "the skill card window has no 실패 이력 조회 action")
			else:
				var result: Dictionary = window._fusion_result
				evidence["merge"] = {"success":result.get("success"), "result":result.get("result", {}).get("name", ""), "new":result.get("result", {}).get("new", false)}
				check(result.get("success", false) and int(result.result.card_id) == int(pool[0].card_id), "the synthesis gives the chosen 영웅 card")
				check(cards.materials(1).reduce(func(sum: int, e: Dictionary) -> int: return sum + int(e.remaining), 0) == spare_before - int(rule.SourceAmount), "the %d duplicate cards are spent, the registered cards stay" % int(rule.SourceAmount))
				check(held_total() == held_before - int(rule.SourceAmount) + 1 and cards.copies(int(pool[0].card_id)) >= 1 and book_count() == 0, "the result is a held skill card, not a skill book")
				var card: Node2D = window._scene.find_child("SkillFusionResultCard", true, false) if window._scene != null else null
				if card != null and card.source_nodes.has(1644):
					var button: Control = card.source_nodes[1644].get_meta("source_button")._input_area
					if button.is_visible_in_tree(): tap_control(button)
				await create_timer(2.2).timeout
				await capture("7_result")
		hud._close_workspace()
		await frames(2)
	await fixed_merge()
	# 기존 저장의 스킬서: 이미 배운 스킬의 스킬서는 중복 카드 1장으로 등록된다.
	var light_key: String = cards.skill_key(LEARNED_CARD)
	var book_id: int = int(cards._book_items().get(LEARNED_CARD, 0))
	if check(not light_key.is_empty() and int(catalog.learned.get(light_key, 0)) > 0 and book_id > 0, "기사 already knows 라이트 (book #%d)" % book_id):
		var before: int = cards.copies(LEARNED_CARD)
		var spare_before: int = cards.spare(LEARNED_CARD)
		var name: String = await grant(book_id, 1)
		var used: Dictionary = await use_from_bag(name)
		evidence["old_book"] = used
		# The first copy of a card not yet in the deck registers it; later copies are duplicates.
		var registered: bool = before > 0 or cards.book_cards().has(LEARNED_CARD)
		check(int(used.get("used", 0)) == 1 and cards.copies(LEARNED_CARD) == before + 1 and cards.spare(LEARNED_CARD) == spare_before + (1 if registered else 0) and int(catalog.learned.get(light_key, 0)) > 0, "bag touch on a learned skill's book registers one more card copy %s" % JSON.stringify(used))
		var second: Dictionary = await use_from_bag(await grant(book_id, 1))
		check(int(second.get("used", 0)) == 1 and cards.copies(LEARNED_CARD) == before + 2 and cards.spare(LEARNED_CARD) >= 1, "the next book of it is a duplicate card %s" % JSON.stringify(second))

## 확정 합성 (TWILIGHT 근사 of the original BuffCardRuleFixedMergeView deck 41:
## 일반 414 → 영웅, 영웅 7 → 전설, 전설 8 → 신화). Seven 영웅 duplicates cannot be
## drawn in a test run, so the deck is given them directly (test setup only);
## the rest is the real path: 합성 탭 → 영웅 → 확정 합성 tab → 카드 자동 등록 →
## 합 성 → 확인 → result page → a 전설 card.
func fixed_merge() -> void:
	var cards = w.skill_cards523
	check(cards.fixed_merge_rule(1).get("SourceAmount") == 414 and cards.fixed_merge_rule(4).get("SourceAmount") == 7 and int(cards.fixed_merge_rule(4).get("SuccessGradeID")) == 5 and cards.fixed_merge_rule(5).get("SourceAmount") == 8, "the original fixed rows of deck 41 (414 / 7 / 8)")
	var heroes: Array = cards.merge_candidates(4)
	var legends: Array = cards.merge_candidates(5)
	if not check(not heroes.is_empty() and not legends.is_empty(), "기사 has 영웅 and 전설 skill cards"): return
	var saved: Variant = cards.export_state()
	var seeded: Dictionary = (saved as Dictionary).duplicate(true)
	var owned: Dictionary = seeded.get("owned", {})
	owned[str(int(heroes[0].card_id))] = int(owned.get(str(int(heroes[0].card_id)), 0)) + 8
	seeded["owned"] = owned
	cards.import_state(seeded)
	await close_popups()
	hud.open_skill_cards()
	await frames(3)
	var window: Variant = hud.original_main_ui_controller._feature_windows.get("skill_cards")
	if not check(window != null and window.is_open() and press(window, "Nd_SkillCard_Tab/Btn_Compose_Off"), "the 합성 tab opens again"): return
	await frames(2)
	window._grade(4)
	await frames(2)
	check(press(window, SKILL_WINDOW.COMPOSE_INFO + "Nd_TabMenu/Btn_Fixed_Off"), "확정 합성 tab takes a touch")
	await frames(2)
	var spec: Dictionary = window._spec()
	check(window.fixed_mode and spec.get(SKILL_WINDOW.COMPOSE_INFO + "Nd_Fixed", {}).get("visible", false) and str(spec.get(SKILL_WINDOW.COMPOSE_INFO + "Nd_Fixed/Label", {}).get("text", "")) == "영웅 7장 합성 시 전설 1장 획득" and spec.get(SKILL_WINDOW.COMPOSE_INFO + "Nd_TabMenu/Btn_Fixed_On", {}).get("visible", false), "확정 합성: the client's on tab and the fixed line %s" % str(spec.get(SKILL_WINDOW.COMPOSE_INFO + "Nd_Fixed/Label", {})))
	check(press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Auto"), "카드 자동 등록 (확정)")
	await frames(2)
	var count: int = 0
	for key: String in window.registered: count += int(window.registered[key])
	check(count == 7, "seven 영웅 duplicates registered (%d)" % count)
	await capture("10_fixed")
	var held_before: int = held_total()
	check(press(window, SKILL_WINDOW.COMPOSE_INFO + "Btn_Compose"), "합 성 (확정)")
	await frames(1)
	await accept_review()
	await frames(3)
	var page: RefCounted = hud.original_main_ui_controller.feature_window("fusion_result")
	if check(page != null and page.is_open() and page.results.size() == 1, "확정 합성 opens the result page"):
		var award: Dictionary = page.results[0]
		check(int(award.grade_id) == 5 and legends.any(func(c: Dictionary) -> bool: return int(c.card_id) == int(award.card_id)), "확정 합성 gives a 전설 card of this class (%s)" % str(award.get("name", "")))
		check(held_total() == held_before - 7 + 1, "seven duplicates spent, one card held")
		page._card(0)
		await create_timer(2.2).timeout
		await capture("11_fixed_result")
		page.close()
		await frames(2)
	hud._close_workspace()
	await frames(2)

func run() -> void:
	rules()
	if not SOURCE.not_installed():
		snapshot_user("user://")
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene = w
		w.save_timer = -100000.0
		hud = w.hud
		await runtime()
		w.queue_free()
		await frames(4)
		restore_user("user://")
	else:
		evidence["mode"] = "no_original_tables"
	print("SKILL_CARD_DECK_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, not SOURCE.not_installed(), "skill card deck on actual Main")))
	quit(0 if failures.is_empty() else 1)

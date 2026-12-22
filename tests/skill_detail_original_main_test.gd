extends "res://tests/skill_material_engraved_main_test.gd"
## 상세 보기 of the original skill window on actual Main (user request
## 2026-12-22: skill screens in the original form). By screen touch at the
## phone's 2000x897: HUD 스킬 -> swipe the list -> a slot -> 상세 보기 opens the
## original ToolTip_HudType_Skill, not the self-made workspace; its X (and the
## back key) returns to the same scroll and selection. An unlearned 교본 or
## original-book skill names the 마법 상인 and the unmet condition, a learned one
## does not and still drags to a quick slot. A fixed-price class book that only
## the workspace sells still reaches its purchase there. Without the pack the
## routing rule and rows are checked and the workspace stays the fallback.
const WINDOW := preload("res://scripts/ui/original_ui/source_main_skill_window.gd")
const DETAIL := preload("res://scripts/ui/original_ui/source_main_skill_detail.gd")
const BOOKS := preload("res://scripts/shop/host_skill_books523.gd")
const MENU := preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")

class FakeCatalog extends RefCounted:
	var learned: Dictionary = {}
	var unmet: String = ""
	func owned(record: Dictionary) -> bool: return learned.has(record.id)
	func source_learning_status(_record: Dictionary, _new: bool = false) -> Dictionary: return {}
	func reason(_record: Dictionary, _buying: bool = false) -> String: return unmet

var hud: Node
var last_open: Dictionary = {}
var window: Object

func run() -> void:
	snapshot_user("user://")
	_rules()
	root.size = Vector2i(2000,897)
	for full: String in user_files:
		if full.get_file().begins_with("twilight_v20_save"): DirAccess.remove_absolute(full)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames(20)
		hud = world.hud
		service = world.original_skills
		var ctl: Variant = hud.get("original_main_ui_controller")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and not PRESENCE.SOURCE.not_installed()
		if pack_mode: await _touch_route(ctl)
		else:
			hud.open_skills()
			await frames(3)
			check(not hud.original_skill_window_is_open() and is_instance_valid(hud.skills_view) and hud.workspace.visible,"without the original window the workspace stays the fallback")
	print("SKILL_DETAIL_ORIGINAL_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"metrics":metrics}, pack_mode, "touch route through the original skill window and detail")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _rules() -> void:
	var catalog := FakeCatalog.new()
	var book: Dictionary = {"id":"a","name":"가","book_name":BOOKS.PREFIX+"가 (기사)","book_cost":1450}
	var fixed: Dictionary = {"id":"b","name":"나","book_name":"마법서 (나)","book_cost":90000}
	check(WINDOW._purchase_only_in_workspace(fixed,catalog), "a fixed-price class book is sold only in the workspace")
	for other: Dictionary in [book,{"id":"c","book_name":"마법서 (다)","book_cost":null},{"id":"d","book_name":"","book_cost":100}]:
		check(not WINDOW._purchase_only_in_workspace(other,catalog), "the original detail opens for "+str(other))
	check(DETAIL.learning_rows(book,catalog) == [["획득처","마법 상인"]], "a 교본 names the merchant")
	catalog.unmet = "Lv.70 필요"
	check(DETAIL.learning_rows(book,catalog) == [["획득처","마법 상인"],["조건","Lv.70 필요"]], "and the unmet condition")
	check(DETAIL.learning_rows(fixed,catalog) == [["조건","Lv.70 필요"]], "a book the merchant does not sell names no merchant")
	catalog.unmet = "선행 스킬 필요: 아주 긴 이름을 가진 선행 스킬(베테랑)"
	var rows: Array = DETAIL.learning_rows(book,catalog)
	check(rows.size() > 2 and rows.slice(2).all(func(row: Array) -> bool: return row[0] == "" and str(row[1]).length() <= DETAIL.ROW_LETTERS), "a long condition continues on untitled rows: "+str(rows))
	var long: Dictionary = {"name":"가","desc":"긴 설명 ".repeat(200)}
	check(DETAIL.readout(long,long,rows).size() == DETAIL.MAX_ROWS and rows.all(func(row: Array) -> bool: return row in DETAIL.readout(long,long,rows)), "the row limit cuts the description, never the learning rows")
	var note: String = "언데드 NPC에 확률적 즉사를 시도합니다. 원작 수치 미확인: 보스 제외는 자체 밸런스입니다."
	check(DETAIL.player_text(note,false) == "언데드 NPC에 확률적 즉사를 시도합니다." and DETAIL.player_text(note,true) == note, "a release screen drops the developer sentence and keeps what the skill does")
	check(DETAIL.player_text("위력38 · 총알 소모는 자체 설정 · 원본 노드 복원 아님",false) == "위력38", "and drops a developer part of a line")
	catalog.learned = {"a":1,"b":1}
	check(not WINDOW._purchase_only_in_workspace(fixed,catalog) and DETAIL.learning_rows(book,catalog).is_empty(), "a learned skill has neither")

func _shot(label: String) -> void:
	# Pictures only on request (-- --shots=<folder>) with a real display.
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots=") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--shots=").path_join(label+".png"))

func _button(scene: Node, method: StringName) -> Control:
	if not is_instance_valid(scene): return null
	for node: Node in scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"): continue
		var button: Variant = node.get_meta("source_button")
		if is_instance_valid(button) and button._activation.get_method() == method and button._input_available(): return button._input_area
	return null

func _texts(scene: Node) -> PackedStringArray:
	var out: PackedStringArray = []
	var seen: Array = []
	for node: Node in scene.source_nodes.values()+scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_text"): continue
		var text: String = str(node.get_meta("source_text").original_options.get("text",""))
		if not text.is_empty() and not node in seen: out.append(text)
		seen.append(node)
	return out

## The press and the first move come in one frame: on a slow renderer a
## frame between them would already be a hold, which carries the skill.
func _swipe(from: Vector2, to: Vector2) -> void:
	touch(from,true)
	var last: Vector2 = from
	for step: int in range(1,4):
		var move := InputEventScreenDrag.new()
		move.index = 0; move.position = from.lerp(to,step/3.0); move.relative = move.position-last
		root.push_input(move,true)
		last = move.position
		await process_frame
	touch(to,false)

## Swipes the list as a player does until the slot of `id` takes a touch.
func _slot_point(id: String) -> Vector2:
	var index: int = window.records().find_custom(func(row: Dictionary) -> bool: return str(row.id) == id)
	for attempt: int in 60:
		var area: Variant = window._slots.get(index,{}).get("area")
		if area is Control and str(hud.original_skill_window_hit_at(center(area)).get("id","")) == id: return center(area)
		var view: Control = window._scroll_area()
		var row_y: float = -window._scroll-window._view.y*0.5
		var up: bool = float(index/window.COLUMNS)*window.PITCH > row_y+window._view.y*0.5
		var middle: Vector2 = center(view)
		await _swipe(middle, middle+Vector2(0,-150 if up else 150))
		await frames(2)
	return Vector2.INF

## Slot touch -> 상세 보기 touch, timed.
func _open_by_touch(record: Dictionary) -> bool:
	var id: String = str(record.id)
	var at: Vector2 = await _slot_point(id)
	if not check(at.is_finite(), str(record.name)+" has a slot in reach"): return false
	if window.selected() != id:
		# One frame, as _swipe: a held touch is the long-press detail gesture.
		touch(at,true)
		touch(at,false)
		await frames(2)
	var search: Control = _button(window._scene,&"_detail_requested")
	if not check(window.selected() == id and search != null, str(record.name)+" is selected and 상세 보기 is lit"): return false
	var nodes: int = get_node_count()
	touch(center(search),true)
	await process_frame
	var started: int = Time.get_ticks_usec()
	touch(center(search),false)
	var press_ms: float = snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	var peak: int = 0
	for i: int in 4:
		var frame: int = Time.get_ticks_usec()
		await process_frame
		peak = maxi(peak,Time.get_ticks_usec()-frame)
	last_open = {"skill":record.name,"press_ms":press_ms,"peak_frame_ms":snappedf(peak/1000.0,0.1),"nodes_before":nodes,"nodes_after":get_node_count(),"scroll":window._scroll}
	return true

func _original_detail(record: Dictionary, label: String) -> PackedStringArray:
	if not await _open_by_touch(record): return []
	var scroll: float = window._scroll
	if not check(window.detail_is_open() and not hud.workspace.visible and not window._scene.visible, label+": the original detail opens, not the workspace"): return []
	var texts: PackedStringArray = _texts(window._detail._scene)
	metrics[label] = last_open.merged({"detail_nodes":window._detail._scene.find_children("*","",true,false).size()})
	check(not texts.has("요정/환술사"), label+": no row keeps the layout's placeholder")
	check(texts.has(str(record.name)), label+": it is this skill")
	await _shot(label)
	await tap(center(_button(window._detail._scene,&"_close_pressed")))
	check(not window.detail_is_open() and window.is_open() and window._scene.visible and window._scroll == scroll and window.selected() == str(record.id) and not hud.workspace.visible, label+": X returns to the same scroll and selection")
	return texts

func _pick(want: Callable) -> Dictionary:
	# From the end: lower rows make the list scroll first.
	for index: int in range(window.records().size()-1,-1,-1):
		if want.call(window.records()[index]): return window.records()[index]
	return {}

func _touch_route(ctl: Object) -> void:
	var catalog: Object = service.catalog
	var top: Variant = ctl.get("_menu_scene")
	var tile: Node = top.source_nodes.get(MENU.SKILL) if is_instance_valid(top) else null
	if not check(tile != null and tile.has_meta("source_button"), "the HUD 스킬 button"): return
	await tap(center(tile.get_meta("source_button")._input_area))
	await frames(8)
	window = ctl.skill_window()
	if not check(window != null and window.is_open(), "touching it opens the original skill window"): return
	var unlearned: Callable = func(row: Dictionary) -> bool: return not DETAIL.is_learned(row,catalog)
	var original: Dictionary = preload("res://scripts/shop/source523_skill_books.gd").original_book_skill_ids()
	# 1. 교본: merchant row and the level it lacks.
	var book: Dictionary = _pick(func(row: Dictionary) -> bool: return unlearned.call(row) and BOOKS.is_book(row) and str(catalog.reason(row,true)).begins_with("Lv."))
	if check(not book.is_empty(), "an unlearned under-level 교본 skill"):
		var texts: PackedStringArray = await _original_detail(book,"book")
		check(texts.has("획득처") and texts.has("마법 상인") and texts.has("조건") and texts.has(str(catalog.reason(book,true))), "교본: where it is sold and the unmet level "+str(texts))
	# 2. An original merchant book.
	var native: Dictionary = _pick(func(row: Dictionary) -> bool: return unlearned.call(row) and original.has(str(row.id)))
	if check(not native.is_empty(), "an unlearned skill of an original merchant book"):
		var texts: PackedStringArray = await _original_detail(native,"original_book")
		check(texts.has("획득처") and texts.has("마법 상인"), "original book: sold by the 마법 상인 "+str(texts))
	# 3. Equipment skills have no known shop: no invented route.
	var worn: Dictionary = _pick(func(row: Dictionary) -> bool: return unlearned.call(row) and row.has("equipment_spell523"))
	if not worn.is_empty(): check(not (await _original_detail(worn,"equipment")).has("획득처"), "an equipment skill names no merchant")
	# 4. Learned: no learning rows; the back key closes only the detail; drag.
	var learned: Dictionary = _pick(func(row: Dictionary) -> bool: return catalog.owned(row) and world._quickslot_registration_error("skill",str(row.id)).is_empty())
	if check(not learned.is_empty(), "a learned skill that registers"):
		var texts: PackedStringArray = await _original_detail(learned,"learned")
		check(not texts.is_empty() and not texts.has("획득처") and not texts.has("조건"), "a learned skill has no learning rows "+str(texts))
		if await _open_by_touch(learned):
			for pressed: bool in [true,false]:
				var key := InputEventKey.new()
				key.keycode = KEY_ESCAPE; key.pressed = pressed
				root.push_input(key,true)
			await frames(2)
			check(not window.detail_is_open() and window.is_open() and window.selected() == str(learned.id), "the back key returns to the list")
		check(float(metrics.get("learned",{}).get("scroll",0.0)) < 0.0, "that list was scrolled, not at its top")
		await _drag_to_slot(learned)
	# 5. A class book only the workspace sells still reaches its purchase.
	world.level = 90
	world.gold = 100000000
	world._update_hud()
	var fixed: Dictionary = _pick(func(row: Dictionary) -> bool: return WINDOW._purchase_only_in_workspace(row,catalog) and str(catalog.reason(row,true)).is_empty())
	if check(not fixed.is_empty(), "a fixed-price class book this knight can buy") and await _open_by_touch(fixed):
		var view: Variant = hud.skills_view
		if check(hud.workspace.visible and not window.detail_is_open() and is_instance_valid(view) and str(view.selected.get("id","")) == str(fixed.id), "상세 보기 opens the workspace on "+str(fixed.name)):
			metrics["fixed_book"] = last_open
			await frames(8)
			await _shot("fixed_book")
			var gold: int = world.gold
			await tap(center(view.book_button))
			await frames(3)
			check(int(world.inventory.get(fixed.book_name,0)) == 1 and int(world.gold) == gold-int(fixed.book_cost), "스킬북 구입 by touch buys "+str(fixed.book_name))
		hud._go_back()
		await frames(3)
		check(window.is_open() and window.selected() == str(fixed.id) and not hud.workspace.visible, "뒤로 returns to the original list")
	hud._close_workspace()
	_census(catalog)

func _drag_to_slot(record: Dictionary) -> void:
	for index: int in world.quickslots.size(): world.quickslots[index] = {}
	world.ui_preferences.edited_quickslots[world.job_class] = true
	world._publish_player_hud(false)
	await frames(2)
	var from: Vector2 = await _slot_point(str(record.id))
	var to: Vector2 = center(hud.original_quickslot_control(2))
	touch(from,true)
	await process_frame
	var last: Vector2 = from
	for at: Vector2 in [from-Vector2(65,0),from.lerp(to,0.5),to]:
		var move := InputEventScreenDrag.new()
		move.index = 0; move.position = at; move.relative = at-last
		root.push_input(move,true)
		last = at
		await process_frame
	touch(to,false)
	await frames(4)
	var slot: Dictionary = world.quickslots[hud.quickslot_index(2)]
	check(str(slot.get("skill_id",slot.get("id",""))) in [str(record.id),str(record.name)], "dragging a learned skill still registers it: "+str(slot))

## Every skill of every class with an original 523 spell: rows within the limit and the authored width.
func _census(catalog: Object) -> void:
	var counts: Dictionary = {"skills":0,"merchant":0,"workspace":0,"cut":0,"cut_before":0}
	var wide: Array = []
	var seen: Dictionary = {}
	for record: Dictionary in catalog.records:
		var id: String = str(record.id)
		if seen.has(id) or not catalog.original_chain_bound(record): continue
		seen[id] = true
		var skill: Dictionary = catalog.resolve(record)
		if skill.is_empty(): skill = record
		var learning: Array = DETAIL.learning_rows(record,catalog)
		var rows: Array = DETAIL.readout(record,skill,learning)
		counts.skills += 1
		if not learning.is_empty() and learning[0][0] == "획득처": counts.merchant += 1
		if WINDOW._purchase_only_in_workspace(record,catalog): counts.workspace += 1
		if rows.size() == DETAIL.MAX_ROWS: counts.cut += 1
		if DETAIL.readout(record,skill).size() == DETAIL.MAX_ROWS: counts.cut_before += 1
		if rows.size() > DETAIL.MAX_ROWS or learning.any(func(row: Array) -> bool: return str(row[1]).length() > DETAIL.ROW_LETTERS): wide.append(record.name)
	metrics["census"] = counts
	check(wide.is_empty(), "every skill stays within the authored rows: "+str(wide))

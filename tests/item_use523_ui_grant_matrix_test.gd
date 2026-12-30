extends SceneTree
## Item use through the player's own UI path (user report 2026-11-28 "스킬들,
## 아이템들 사용 안 되는 게 많아 … 정상 사용 기준이야"). For one original
## item of each use rule:
##  - grant: the catalog "선택 아이템 1개 임시 지급" button (pressed twice for
##    stackables); the phone pack has no full drop catalog, so this is the
##    name-quantity grant that issues a receipted stack,
##  - bag: a real ScreenTouch on the original bag slot shows 사용/장착, a
##    second touch uses or equips it, any confirmation/selection is accepted,
##  - effect: consumed with a visible result (buff, HP/MP, reward, points,
##    card, equipment, window),
##  - quick slot: registration and a quick-slot press use the second unit,
##  - old save form: a plain name balance (no receipt) of the same item.
## Items routed to the unbound original events window (진영전·사과 상자,
## 드래곤의 용옥) were silent on touch; they now say why and stay in the bag,
## and ComplexReward boxes with an exact native selection rule open it.
## Without the pinned 523 tables only the rules run. user:// is restored.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SLOTS = preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const RUNTIME = preload("res://scripts/unconfirmed523/runtime.gd")
const NATIVE_STACK = preload("res://scripts/loot/current523_native_stack.gd")
const REUSABLE = preload("res://scripts/quests/quest_reusable523.gd")
const LAYOUT = preload("res://scripts/ui/reference_layout.gd")
const QUICK = preload("res://scripts/ui/original_ui/source_main_quickslot_bindings.gd")
const USE_REFUSAL = preload("res://scripts/ui/use_refusal_text.gd")
## A refusal on the screen is the original client sentence, not the owner's
## internal reason (hud.show_message → use_refusal_text.gd, phone report
## 2026-11-30): "저장 실패 …" / "… 상자 보존" read UIErrorTextData_Korean 451.
static func shown(reason: String) -> String:
	return USE_REFUSAL.scoped(reason, "item")
const REUSABLE_BUFFS = [196204, 295544, 302461]
## [id, rule, expected bag result, quick-slot second unit, old plain save form]
## expected: consume (one used, visible effect) / equip / window / msg:<text>
## Each rule uses an item the grant button can issue: a record of the pinned
## catalog archive (world.catalog_item_by_source_id) that is not a deleted
## item (removed_items523.gd, user decision 2026-12-08). Replaced 2026-12-10:
## #371161 지배석 특별 제작 상자, #339713 블랙 프라이데이 선택 상자,
## #217112 드래곤의 고급 다이아몬드 and #273043 최상급 변신 픽업팩 are deleted
## items; #180382 민트 초콜릿(MP), #125602 카시오페아의 축복 주문서,
## #367732 무기 수련의 서 and #301122 [미스터리 성물 카드] 희귀 are original
## "(이벤트)" items that item_label_exclusions523 leaves out on purpose, so they
## have no catalog record. Each replacement has the same original category /
## use rule.
const CASES = [
	[4241, "hp", "consume", "consume", true], # 강력 체력 회복제
	[248238, "mp", "consume", "consume", false], # 마나 즉시 회복 물약 (각인) (source_mp_dice)
	[248198, "buff", "consume", "", true], # 전투 강화의 주문서
	[6451, "buff_scroll", "consume", "", false], # 메티스의 축복 주문서 (Scroll, source_timed_buff)
	[323843, "bag", "consume", "consume", true], # 일반 지배석 상자 (각인) (LuckyBag)
	[340503, "selection_bag", "consume", "consume", false], # [+5] 축복받은 … 선택 상자
	[155163, "select_reward", "consume", "consume", false], # 판도라의 선물 선택 상자 (SelectReward)
	[197121, "card", "consume", "", true], # [변신 카드] 천상의 수호 기사
	[120072, "skill_book", "consume", "", false], # [기사] 기술서 (그랜드 마스터: 카운터)
	[117304, "bless_points", "consume", "consume", true], # 축복의 성수(대)
	[549, "ain", "consume", "consume", false], # 드래곤의 다이아몬드 (EinasadRecharager)
	[168713, "mastery", "consume", "consume", false], # 무기 수련의 서 한손검 (MasteryPointRecharger)
	[267921, "fusion_points", "consume", "consume", false], # 성물 카드 합성 포인트 주문서
	[328198, "exact_experience", "consume", "consume", false], # 승리의 열매
	[4151, "elixir", "consume", "", false], # 엘릭서 (stat choice)
	[303201, "draw_ticket", "window", "", false], # 최상급 변신 픽업팩(클래식) (LinMarketProduct)
	[244698, "mystery_card", "window", "", false], # [미스터리 성물 카드] 희귀 (ScrollBuffCardRetry)
	[198031, "element_remove", "window", "", false], # 속성 제거 주문서
	[226872, "earring", "equip", "", false], # 성령의 귀걸이
	[571, "cloak", "equip", "", false], # 거대 여왕 개미의 금빛 날개
	[188314, "weapon", "equip", "", false], # 광대의 단검
	[323733, "domination_stone", "equip", "", false], # 지옥의 지배석
	[167424, "complex_selection", "consume", "", false], # 신성한 영웅 방어구 선택 상자 (ComplexReward)
	[178292, "events_box", "msg:" + RUNTIME.BOX_UNAVAILABLE, "", false], # 진심으로 사과드립니다(2차)
	[132834, "events_box", "msg:" + RUNTIME.BOX_UNAVAILABLE, "", false], # 진영전 계급 보상 상자 (대장)
	[181194, "jade_grail", "msg:" + RUNTIME.WINDOW_UNAVAILABLE, "", false], # 드래곤의 용옥 10일
]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var w: Node
var hud: Node
var bag: Control
var base: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("ITEM_USE_UI_MATRIX_FAIL ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 4) -> void:
	for frame: int in count: await process_frame

func rules() -> void:
	var runtime: String = FileAccess.get_file_as_string("res://scripts/unconfirmed523/runtime.gd")
	check(runtime.contains("var box: bool = category in [78,10381,10394]"), "ComplexReward boxes with a native rule are left to the bag owner")
	check(runtime.contains("world.hud.show_message(BOX_UNAVAILABLE if box else WINDOW_UNAVAILABLE)"), "an events-window item says why when that window is unavailable")
	check(RUNTIME.BOX_UNAVAILABLE.ends_with("상자 보존") and RUNTIME.WINDOW_UNAVAILABLE.ends_with("아이템 보존"), "the reasons keep the item")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world.contains('or supply.stage(self,[grant],{"kind":"twilight_debug_catalog"}).get("ok",false):'), "the catalog test grant issues a receipted stack without the full drop catalog")
	var hud_text: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains('playtest_grant_button = UI.button("선택 아이템 1개 임시 지급",_request_playtest_catalog_grant'), "the grant button requests the selected catalog item")
	var tap: String = FileAccess.get_file_as_string("res://scripts/ui/pointer_transfer.gd")
	check(tap.contains("if native:hud.original_inventory_activate_selected(reference)"), "the second touch on an armed original slot uses the item")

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

func tap(at: Vector2) -> void:
	touch(at, true); await process_frame
	touch(at, false); await frames(4)

func close_popups() -> void:
	hud.set("card_reveal_stage", null)
	for child: Node in hud.get_children():
		if str(child.name).begins_with("CardRevealLayer") or str(child.name).begins_with("EnhancementRevealLayer"):
			hud.remove_child(child); child.free()
	if hud.has_meta("patch523_reward_choice"):
		var choice: Variant = hud.get_meta("patch523_reward_choice")
		if is_instance_valid(choice): choice.queue_free()
		hud.remove_meta("patch523_reward_choice")
	for popup: Node in root.find_children("*", "AcceptDialog", true, false):
		if (popup as Window).visible: (popup as Window).hide(); popup.queue_free()
	for dialog: Node in hud.get_node("Root").get_children():
		if dialog.name == "TwilightConfirmation" and dialog.has_method("dismiss"): dialog.dismiss()

func open_bag() -> bool:
	# Since 2c01decc (2026-12-19, #1888) the original bag stays open below
	# a window opened after it and closes only by its X, so an open bag may
	# lie under the previous case's window (its slots then belong to that
	# window). Close it by its X and open it again on top.
	close_popups()
	if hud.original_inventory_is_open():
		hud.original_main_ui_controller.close_inventory()
		await frames(2)
	if hud.workspace != null and hud.workspace.visible and hud.has_method("_close_workspace"): hud._close_workspace()
	hud.toggle_inventory()
	await frames(6)
	return hud.original_inventory_is_open()

func reset() -> void:
	close_popups()
	# Ledgers that name the removed physical stacks go back with them.
	w.consumable_service.import_state(base.consumable.duplicate(true))
	w.card_draw_fusion.import_state(base.cards.duplicate(true))
	w.growth.state = base.growth.duplicate(true)
	w.inventory = {}; w.item_instances = {}; w.item_use_cooldowns = {}; w.active_item_buffs = {}
	for slot: String in w.equipped_items.keys(): w.equipped_items.erase(slot)
	w.patch523_owner_state_problem = ""; w.quest_service.save_blocked = false
	w.hp = maxi(1, w._effective_max_hp() / 2); w.mp = maxi(1, w._effective_max_mp() / 2)
	for i: int in w.quickslots.size(): w.quickslots[i] = {}
	# Keep the deliberately cleared slots empty when the isolated save is read.
	w.ui_preferences.edited_quickslots[w.job_class] = true
	hud.message_label.text = ""
	w._update_hud(); hud.refresh_inventory(w.inventory)

func state() -> Dictionary:
	var equipped: Dictionary = {}
	for slot: String in w.equipped_items.keys(): equipped[slot] = str((w.equipped_items[slot] as Dictionary).get("instance_id", ""))
	var path: String = w.save_path()
	if w.background_save_pending(): w._finish_background_save(true)
	return {"gold":w.gold,"inv":w.inventory.duplicate(true),"hp":w.hp,"mp":w.mp,"buffs":w.active_item_buffs.keys(),"equipped":equipped,
		"active":str(hud.active_section),"reveal":hud.is_card_reveal_busy(),"save":FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""}

const DROP_POPUP=preload("res://scripts/ui/original_ui/source_main_drop_popup.gd")

func touch_button(found: Dictionary, label: String) -> bool:
	var node: Node=found.player.source_nodes.get(found.offset) if found.get("ok",false) else null
	var area: Control=node.get_meta("source_button")._input_area if is_instance_valid(node) and node.has_meta("source_button") else null
	if not check(is_instance_valid(area) and area.is_visible_in_tree(),"original control "+label):return false
	await tap(area.get_global_transform_with_canvas()*(area.size*0.5))
	return true

func quantity_one(popup: RefCounted, id: int, before: Dictionary) -> bool:
	if not check(popup!=null and popup.is_open() and popup.count()==1,"#%d original one-unit keypad" % id):return false
	if not check(w.inventory==before.inv and w.gold==before.gold,"#%d no debit or grant before quantity confirmation" % id):return false
	if not await touch_button(DROP_POPUP.NamedTree.locate(popup._scene,popup._out,"Btn_Select"),"Btn_Select"):return false
	return check(not popup.is_open(),"#%d quantity accepted" % id)

# The true result of claim_entity can mean 'open the next modal'. Verify
# the whole bag including the extra guaranteed row of ComplexReward.
func select_one(choice: Node, rows: Array, id: int, name: String, before: Dictionary, log: Array) -> void:
	var ctl: Node=hud.original_main_ui_controller
	var model: RefCounted=ctl.feature_window("reward_select")
	if not check(model!=null and model.is_open() and not rows.is_empty() and not model._row_buttons.is_empty(),"#%d original choice" % id):return
	var row: Dictionary=rows[0]
	var rewards: Array=choice.pending.get("fixed_rewards",[]).duplicate(true)
	check(rewards.size()==int(id==167424),"#%d fixed row count" % id)
	rewards.append({"item_class_id":row.item_class_id,"amount":row.amount,"bless_raw":row.blessing})
	var expected: Dictionary=before.inv.duplicate()
	if not check(expected.get(name)==2 and choice.pending.get("quantity_offer",{}).get("maximum")==2,"#%d two held on this receipt" % id):return
	expected[name]=1
	for reward: Dictionary in rewards:
		var original_id: int=NATIVE_STACK.PERIOD.canonical(int(reward.item_class_id))
		var item: Dictionary=w.source_item_definition(original_id)
		var variant: Dictionary=NATIVE_STACK.D.variant_item(item.get("native_record",{}),int(reward.bless_raw))
		if not check(not variant.is_empty() and int(reward.amount)>0,"#%d original reward identity" % id):return
		expected[variant.name]=int(expected.get(variant.name,0))+int(reward.amount)
	var area: Control=model._row_buttons[0]._input_area
	await tap(area.get_global_transform_with_canvas()*(area.size*0.5))
	if not check(model.chosen==0 and model._rows[0].entity_id==row.entity_id,"#%d first reward selected" % id):return
	if not await touch_button(model._locate(model.input_scene(),model._out,"Btn_OK"),"Btn_OK"):return
	# The chooser's own quantity row stood at one box: no second keypad.
	for frame: int in 4:await process_frame
	var popup: RefCounted=ctl.drop_confirm_popup()
	if not check(not model.is_open() and (popup==null or not popup.is_open()),"#%d one box, taken by the chooser itself" % id):return
	log.append("quantity:1")
	var exact: bool=w.inventory==expected and w.gold==before.gold
	check(exact,"#%d one box for exactly one copy of each original row" % id)
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"box.matrix","id":id,"choice":row.item_class_id,"rows":rewards.size(),"left":w.inventory.get(name,0),"exact":exact}))

## Accept a confirmation, a stat/target choice or claim the first original reward.
func accept(log: Array, id: int=0, name: String="", before: Dictionary={}) -> void:
	for round: int in 3:
		var found: bool = false
		for dialog: Node in hud.get_node("Root").get_children():
			if dialog.name == "TwilightConfirmation" and not dialog.is_queued_for_deletion() and dialog.has_method("_accept"):
				log.append("confirm"); dialog.call("_accept"); found = true; break
		for popup: Node in root.find_children("*", "AcceptDialog", true, false):
			var dialog_window: AcceptDialog = popup as AcceptDialog
			if dialog_window.visible and not dialog_window.is_queued_for_deletion():
				log.append("choice"); dialog_window.confirmed.emit(); dialog_window.hide(); found = true; break
		if not found: break
		await frames(2)
	if id==4151 and hud.original_main_ui_controller.feature_window_is_open("stat_points"):
		# The bag opens the original 스 탯 page: one stat, then 스탯 결정.
		var page: RefCounted = hud.original_main_ui_controller.feature_window("stat_points")
		var used_before: int = w.consumable_service.elixirs_used
		page._step("CON",1)
		check(w.consumable_service.elixirs_used == used_before and page.staged == {"CON":1},"#%d nothing is spent before 스탯 결정" % id)
		page._decide()
		log.append("stat")
		page._close_requested()
		await frames(2)
		return
	var choice: Variant = hud.get_meta("patch523_reward_choice") if hud.has_meta("patch523_reward_choice") else null
	if id==323843:
		await quantity_one(hud.original_main_ui_controller.drop_confirm_popup(),id,before)
		return
	if id in [340503,155163,167424]:
		if check(is_instance_valid(choice),"#%d reward selection opened" % id):
			await select_one(choice,choice.original_rows(),id,name,before,log)
		return
	if is_instance_valid(choice) and choice.has_method("original_rows"):
		var rows: Array = choice.call("original_rows")
		log.append("select:%d" % rows.size())
		if not rows.is_empty(): log.append("claim:" + str(choice.call("claim_entity", int(rows[0].entity_id))))

func reference(name: String) -> String:
	for entry: Dictionary in bag._inventory_entries():
		var ref: String = str(entry.get("reference", ""))
		if ref.get_slice("@@@", 0) == name and not (ref.contains("@@@") and w._is_instance_equipped(ref.get_slice("@@@", 1))): return ref
	return ""

func slot_point(ref: String) -> Vector2:
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	for attempt: int in 40:
		if view._hits.has(ref):
			var control: Control = view._hits[ref].control
			var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
			if str(hud.original_inventory_hit_at(point).get("reference", "")) == ref: return point
		var step := InputEventScreenDrag.new()
		step.index = 0; step.relative = Vector2(0, -60)
		view._forward_scroll_input(step)
		await process_frame
	return Vector2.INF

func marker(ref: String) -> String:
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	if not view._hits.has(ref): return "<no slot>"
	var node: Variant = view._hits[ref].native_slot_scene.get("source_nodes").get(SLOTS.ACTION)
	if not is_instance_valid(node) or not (node as Node2D).is_visible_in_tree(): return ""
	return str(node.get_meta("source_text").original_options.get("text", "")) if node.has_meta("source_text") else ""

func outcome(name: String, before: Dictionary, after: Dictionary, message: String) -> Dictionary:
	var used: int = int(before.inv.get(name, 0)) - int(after.inv.get(name, 0))
	var gained: bool = false
	for key: Variant in after.inv:
		if key != name and int(after.inv[key]) > int(before.inv.get(key, 0)): gained = true
	var effect: bool = gained or after.hp != before.hp or after.mp != before.mp or after.buffs != before.buffs or after.save != before.save or after.reveal
	return {"used":used,"effect":effect,"equipped":after.equipped != before.equipped,"window":after.active != before.active or after.reveal,"message":message.left(80)}

func meets(result: Dictionary, expected: String) -> bool:
	match expected:
		"consume": return result.used == 1 and result.effect
		"equip": return result.equipped
		"window": return result.window or (result.used == 1 and result.effect)
	return expected.begins_with("msg:") and result.message == expected.trim_prefix("msg:") and result.used == 0

func use_from_bag(name: String, id: int=0) -> Dictionary:
	if not await open_bag(): return {"error":"bag"}
	hud.refresh_inventory(w.inventory); await frames(2)
	var ref: String = reference(name)
	var at: Vector2 = await slot_point(ref) if not ref.is_empty() else Vector2.INF
	if not at.is_finite(): return {"error":"slot"}
	hud.message_label.text = ""; w.item_use_cooldowns = {}
	var before: Dictionary = state()
	await tap(at)
	var shown: String = marker(ref)
	if shown.is_empty(): return {"error":"no marker","marker":shown}
	await tap(at)
	var message: String = str(hud.message_label.text)
	var log: Array = []
	await frames(3); await accept(log,id,name,before); await frames(3)
	var result: Dictionary = outcome(name, before, state(), message)
	result["marker"] = shown; result["dialogs"] = log
	return result

func use_from_quick(name: String) -> Dictionary:
	close_popups()
	var ref: String = reference(name)
	if ref.is_empty(): return {"error":"no unit"}
	var reason: String = w._quickslot_registration_error("item", ref)
	if not reason.is_empty(): return {"error":reason}
	hud._emit_quickslot_assignment(0, "item", ref)
	await frames(2)
	hud.message_label.text = ""; w.item_use_cooldowns = {}
	var before: Dictionary = state()
	hud.quickslot_pressed.emit(0)
	var message: String = str(hud.message_label.text)
	var log: Array = []
	await frames(3); await accept(log); await frames(3)
	return outcome(name, before, state(), message)

func grant_button(id: int, presses: int) -> String:
	var record: Dictionary = w._catalog_item_from_source_id("m523:item:" + str(id))
	if record.is_empty(): return ""
	hud.catalog_category = "아이템"; hud.selected_catalog_record = record
	# The button's own handler (the button exists once the catalog panel is built).
	var button: Variant = hud.get("playtest_grant_button")
	for press: int in presses:
		if is_instance_valid(button): (button as Button).pressed.emit()
		else: hud._request_playtest_catalog_grant()
	w._update_hud(); hud.refresh_inventory(w.inventory)
	return str(record.name)

func reusable_mp(id: int) -> void:
	reset()
	w.max_mp = 2000
	w.mp = 0
	var name: String = grant_button(id, 1)
	if not check(not name.is_empty() and int(w.inventory.get(name, 0)) == 1, "#%d issued once to the bag" % id): return
	if not await open_bag(): return
	var ref: String = reference(name)
	var uid: String = ref.get_slice("@@@", 1)
	var owned: Dictionary = NATIVE_STACK.proof(w, uid)
	if not check(owned.get("receipt", {}).get("item_class_id") == id, "#%d exact physical potion" % id): return
	w.mp = 0
	w._save_game(true)
	var before: String = FileAccess.get_sha256(w.save_path())
	var rng: int = w.rng.state
	w.equipment_collections.test_save_writer = func(_path: String, _payload: Dictionary) -> Error: return ERR_CANT_CREATE
	var denied: Dictionary = await use_from_bag(name)
	w.equipment_collections.test_save_writer = Callable()
	var said: String = str(denied.get("message", ""))
	check((said.contains("저장 실패") or said == USE_REFUSAL.original(USE_REFUSAL.ITEM)) and w.mp == 0 and w.rng.state == rng \
		and FileAccess.get_sha256(w.save_path()) == before and NATIVE_STACK.proof(w, uid) == owned,
		"#%d failed write preserves exact stock, MP, RNG and save: %s" % [id, denied])

	var used: Dictionary = await use_from_bag(name)
	var interval: String = REUSABLE.interval_key(owned.record)
	var short_key: String = "m523:item:%d" % id
	check(w.mp == 1000 and w.item_use_cooldowns.get(interval) == 1800.0 and w.item_use_cooldowns.get(short_key) == 1.0,
		"#%d bag applies original MP and separate delay and interval: %s" % [id, used])
	check(NATIVE_STACK.proof(w, uid) == owned and int(w.inventory.get(name, 0)) == 1 and w.rng.state == rng,
		"#%d bag use keeps the original quantity and RNG" % id)

	hud.toggle_inventory()
	await frames(3)
	var quick: Control = hud.original_quickslot_control(0)
	if not check(is_instance_valid(quick), "original quickslot receives a real touch"): return
	var slot: int = hud.quickslot_index(0)
	hud._emit_quickslot_assignment(slot, "item", ref)
	await frames(2)
	if not check(w.quickslots[slot] is Dictionary and w._quickslot_item_reference(w.quickslots[slot]) == ref,
		"#%d quickslot registers that physical potion · %s" % [id, hud.message_label.text]): return
	w._save_game(true)
	w._load_game(true)
	await frames(3)
	check(NATIVE_STACK.proof(w, uid).get("remaining") == 1 and w.item_use_cooldowns.get(interval) == 1800.0
		and w._quickslot_item_reference(w.quickslots[slot]) == ref
		and w.mp == mini(1000, w._effective_max_mp()), "#%d reloaded MP, stock, slot and interval" % id)

	quick = hud.original_quickslot_control(0)
	if not check(is_instance_valid(quick), "original quickslot remains visible after reload"): return
	var at: Vector2 = quick.get_global_transform_with_canvas() * (quick.size * 0.5)
	w.max_mp = 2000
	w.mp = 0
	w._tick_item_buffs(1.0)
	before = FileAccess.get_sha256(w.save_path())
	await tap(at)
	check(w.mp == 0 and w.item_use_cooldowns.get(interval) == 1799.0 and FileAccess.get_sha256(w.save_path()) == before,
		"#%d actual quickslot touch is refused during the long cooldown" % id)
	w._tick_item_buffs(1799.0)
	await tap(at)
	var history: Dictionary = w.consumable_service.export_state().get("source_reusable_item_uses", {}).get("native_stack:" + uid, {})
	check(w.mp == 1000 and NATIVE_STACK.proof(w, uid).get("remaining") == 1 and history.get("uses") == 2
		and history.get("quantity_consumed") == 0, "#%d actual quickslot touch restores MP once after expiry: %s" % [id, hud.message_label.text])

func reusable_mp_legacy() -> void:
	reset()
	var record: Dictionary = w._catalog_item_from_source_id("m523:item:203422")
	if not check(not record.is_empty(), "legacy potion retains the registered original item"): return
	var name: String = str(record.name)
	var ledger_key: String = "native:" + str(record.sourceId)
	var state: Dictionary = w.consumable_service.export_state()
	state["source_reusable_item_uses"] = {ledger_key: {
		"schema":1, "uses":2, "quantity_consumed":0, "item_pack_sha256":REUSABLE.PIN,
		"proof":{"kind":"native_catalog", "key":ledger_key, "item_class_id":203422,
			"bless":1, "source_id":str(record.sourceId)}, "extension":{"keep":true}}}
	w.consumable_service.import_state(state)
	w.inventory[name] = 1
	w.max_mp = 2000
	w.mp = 0
	w._save_game(true)
	w._load_game(true)
	await frames(3)
	w.max_mp = 2000
	var result: Dictionary = await use_from_bag(name)
	var history: Dictionary = w.consumable_service.export_state().get("source_reusable_item_uses", {}).get(ledger_key, {})
	check(w.mp == 1000 and int(w.inventory.get(name, 0)) == 1 and w.item_instances.is_empty(),
		"old name balance restores MP without changing ownership: %s" % result)
	check(history.get("uses") == 3 and history.get("item_pack_sha256") == REUSABLE.PIN
		and history.get("extension") == {"keep":true}, "historical source proof and unknown fields are preserved")

func _buff_stats() -> Array[int]:
	return [w._melee_damage_stat(), w._melee_accuracy_stat(), w._ranged_damage_stat(),
		w._ranged_accuracy_stat(), w._spell_power_stat(), w._magic_accuracy_stat(), w._effective_defense()]

func _reusable_buff_applied(name: String, id: int, before: Array[int]) -> bool:
	var armor := id == 302461
	var buff: Dictionary = w.active_item_buffs.get(name, {})
	if buff.get("source_item_class_id") != id or buff.get("duration") != 1800.0 \
		or buff.get("source_buff_class", {}).get("ID") != (5 if armor else 223) \
		or buff.get("source_buff_class", {}).get("IsImmuneToDead") != (not armor):
		return false
	var after := _buff_stats()
	for i: int in range(after.size()):
		if after[i] - before[i] != (3 if armor == (i == 6) else 0): return false
	return true

func _original_scroll_icon(slot_scene: Node, offset: int, id: int) -> bool:
	if not is_instance_valid(slot_scene): return false
	var bound: Dictionary = slot_scene.bound_source_scene(offset)
	if not bound.get("ok", false): return false
	var member: String = "Fx_Item_Scroll_Infinity_BlessedArmor.csb" if id == 302461 else "Fx_Item_Scroll_Infinity_WeaponEnchant.csb"
	if bound.evidence.get("member") != "UI/CsbFile/icon/" + member: return false
	for sprite: Node in bound.player.find_children("*", "Sprite2D", true, false):
		if sprite.is_visible_in_tree() and sprite.texture != null: return true
	return false

func _swipe(from: Vector2, to: Vector2, hold: bool) -> void:
	touch(from, true)
	# A flick arrives within one frame: a slow frame after the press would make
	# it a hold (LAYOUT.DETAIL_HOLD_SECONDS).
	if hold: await create_timer(LAYOUT.TOUCH_HOLD_SECONDS + 0.2).timeout
	for step: int in range(1, 9):
		var event := InputEventScreenDrag.new()
		event.index = 0; event.position = from.lerp(to, float(step) / 8.0); event.relative = (to - from) / 8.0
		root.push_input(event, true)
		if hold: await process_frame
	touch(to, false)
	await frames(8)

func reusable_buff(id: int) -> void:
	reset()
	var name := grant_button(id, 1)
	if not check(int(w.inventory.get(name, 0)) == 1 and await open_bag(), "#%d physical grant and source bag" % id): return
	var ref := reference(name)
	var uid := ref.get_slice("@@@", 1)
	var owned: Dictionary = NATIVE_STACK.proof(w, uid)
	if not check(owned.get("receipt", {}).get("item_class_id") == id, "#%d exact stack receipt" % id): return
	var journal: Dictionary = w.consumable_service.export_state()
	var stats := _buff_stats()
	var rng: int = w.rng.state
	if not check(w._save_game(true) == OK, "#%d before-use save" % id): return
	var save: String = FileAccess.get_sha256(w.save_path())
	w.equipment_collections.test_save_writer = func(_path: String, _payload: Dictionary) -> Error: return ERR_CANT_CREATE
	var denied := await use_from_bag(name)
	w.equipment_collections.test_save_writer = Callable()
	# A timed buff is checked and committed in memory; the coalesced play save
	# writes it (current523_native_stack checked_only, user decision
	# 2026-11-21 option A: no full save per consumable use). A failing writer
	# therefore leaves the file, the stock and the journal as they were, and
	# nothing of the use survives a reload of that file.
	check(denied.get("marker") == "사용" and denied.get("used") == 0 and w.rng.state == rng \
		and NATIVE_STACK.proof(w, uid) == owned and w.consumable_service.export_state() == journal \
		and FileAccess.get_sha256(w.save_path()) == save, "#%d failed write preserves save, stock and stats: %s" % [id, denied])
	w._load_game(true)
	await frames(4)
	check(w.active_item_buffs.is_empty() and _buff_stats() == stats and NATIVE_STACK.proof(w, uid) == owned,
		"#%d reloading the unwritten save keeps no buff and the same stock" % id)
	var used := await use_from_bag(name)
	var key := "m523:item:%d" % id
	var bag_used: bool = used.get("marker") == "사용" and used.get("used") == 0 and _reusable_buff_applied(name, id, stats)
	check(bag_used and w.item_use_cooldowns.get(key) == 0.5 and NATIVE_STACK.proof(w, uid) == owned \
		and w.consumable_service.export_state() == journal and w.rng.state == rng, "#%d 30-minute bag use without debit: %s" % [id, used])
	hud.original_main_ui_controller.close_item_tooltip()
	var point := await slot_point(ref)
	if not check(point.is_finite(), "#%d bag slot stays reachable for dragging" % id): return
	var visible := 6
	var quick: Control = hud.original_quickslot_control(visible)
	if not check(is_instance_valid(quick) and quick != hud.v20_quickslot_buttons[visible],
		"#%d source quickslot is mounted: %s" % [id, hud.original_main_ui_controller._quickslot_result.get("code", "")]): return
	var require_icons := "--require-reusable-icons" in OS.get_cmdline_user_args()
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	var bag_icon := _original_scroll_icon(view._hits[ref].native_slot_scene, SLOTS.ICON, id)
	if require_icons: check(bag_icon, "#%d original icon scene has visible textures in the bag" % id)
	await _swipe(point, quick.get_global_transform_with_canvas() * (quick.size * 0.5), true)
	var slot: int = hud.quickslot_index(visible)
	var registered: bool = w._quickslot_item_reference(w.quickslots[slot]) == ref
	evidence[str(id)] = {"bag":bag_used,"registered":registered,"bag_icon":bag_icon}
	if not check(registered, "#%d touch drag registers the exact receipt · %s" % [id, hud.message_label.text]): return
	if hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(3)
	var quick_view: RefCounted = hud.original_main_ui_controller._quickslot_view
	var quick_icon := _original_scroll_icon(quick_view._hits[visible].native_slot_scene, QUICK.ICON, id)
	if require_icons: check(quick_icon, "#%d original icon scene has visible textures in the quickslot" % id)
	w._tick_item_buffs(0.25)
	if not check(w._save_game(true) == OK, "#%d active buff and slot save" % id): return
	w._load_game(true)
	await frames(4)
	check(_reusable_buff_applied(name, id, stats) and w.active_item_buffs.get(name, {}).get("remaining") == 1799.75 \
		and w.item_use_cooldowns.get(key) == 0.25 and NATIVE_STACK.proof(w, uid).get("remaining") == 1 \
		and w._quickslot_item_reference(w.quickslots[slot]) == ref, "#%d load restores buff, cooldown and owned slot" % id)
	quick = hud.original_quickslot_control(visible)
	var at: Vector2 = quick.get_global_transform_with_canvas() * (quick.size * 0.5)
	save = FileAccess.get_sha256(w.save_path())
	await tap(at)
	check(str(hud.message_label.text).contains("재사용") and FileAccess.get_sha256(w.save_path()) == save, "#%d manual quickslot respects the 0.5-second delay" % id)
	w._tick_item_buffs(1799.75)
	check(_buff_stats() == stats, "#%d expiry restores the previous combat stats" % id)
	await tap(at)
	var quick_used: bool = _reusable_buff_applied(name, id, stats) and NATIVE_STACK.proof(w, uid).get("remaining") == 1 \
		and not w.consumable_service.export_state().get(NATIVE_STACK.USES, {}).has(uid)
	check(quick_used, "#%d actual quickslot touch reapplies the effect and keeps the item" % id)
	evidence[str(id)].merge({"quick":quick_used,"quick_icon":quick_icon}, true)

func reusable_buffs_auto() -> void:
	reset()
	w.self_mode_enabled = false
	var names := [grant_button(295544, 1), grant_button(302461, 1)]
	if not check(await open_bag(), "AUTO original bag opens"): return
	await frames(4)
	for i: int in range(names.size()):
		var visible: int = 6 + i
		var ref := reference(names[i])
		var from := await slot_point(ref)
		var slot: Control = hud.original_quickslot_control(visible)
		if not check(from.is_finite() and is_instance_valid(slot), "AUTO source bag and quickslot controls"): return
		await _swipe(from, slot.get_global_transform_with_canvas() * (slot.size * 0.5), true)
	if hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(4)
	for i: int in range(names.size()):
		var visible: int = 6 + i
		var slot: Control = hud.original_quickslot_control(visible)
		var point: Vector2 = slot.get_global_transform_with_canvas() * (slot.size * 0.5)
		await _swipe(point, point + Vector2(1, LAYOUT.AUTO_PULL_DISTANCE + 2), false)
		if not check(w.quickslots[hud.quickslot_index(visible)].get("auto") == true, "down swipe enables reusable scroll AUTO"): return
	var stats := _buff_stats()
	w.auto_item_clock = 0.0
	check(w._run_auto_item_quickslots(0.25) and _reusable_buff_applied(names[0], 295544, stats)
		and w.active_item_buffs.size() == 1, "AUTO publishes only the first successful reusable buff in one interval")
	stats = _buff_stats()
	check(w._run_auto_item_quickslots(0.25) and _reusable_buff_applied(names[1], 302461, stats)
		and w.active_item_buffs.size() == 2, "the other buff applies in the next AUTO interval")
	var active: Dictionary = w.active_item_buffs
	check(not w._run_auto_item_quickslots(0.25) and is_same(w.active_item_buffs, active)
		and w.inventory.get(names[0]) == 1 and w.inventory.get(names[1]) == 1, "AUTO waits with both original quantities held")
	w._tick_item_buffs(1800.0)
	check(w._run_auto_item_quickslots(0.25) and w.active_item_buffs.has(names[0])
		and w.active_item_buffs.size() == 1, "AUTO reuses the first scroll only after expiry")

func reusable_buff_legacy() -> void:
	reset()
	var record: Dictionary = w._catalog_item_from_source_id("m523:item:295544")
	var name: String = str(record.get("name", ""))
	if not check(not name.is_empty(), "old-save scroll has an exact registered original ID"): return
	w.inventory[name] = 1
	if not check(w._save_game(true) == OK, "old name-only stock written to isolated save"): return
	w._load_game(true)
	await frames(3)
	var stats := _buff_stats()
	var result := await use_from_bag(name)
	var ref := reference(name)
	var original: Dictionary = NATIVE_STACK.proof(w, ref.get_slice("@@@", 1))
	check(_reusable_buff_applied(name, 295544, stats) and w.inventory.get(name) == 1
		and original.get("remaining") == 1 and original.get("receipt", {}).get("item_class_id") == 295544,
		"old save reaches the exact scroll effect with no stock change: %s" % result)

func runtime() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2048, 919)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main map entry"): return
	hud = w.hud; bag = hud.lineage_inventory_ui
	w.field_population.set_process(false); w.player.set_physics_process(false)
	w._clear_monsters(); w._clear_drops()
	w.level = 85; w.gold = 100000000
	base = {"consumable":w.consumable_service.export_state().duplicate(true),"cards":w.card_draw_fusion.export_state().duplicate(true),"growth":w.growth.state.duplicate(true)}
	await frames(20)
	if not check(is_instance_valid(hud.get("original_main_ui_controller")) and await open_bag(), "the original bag opens"): return
	var args := OS.get_cmdline_user_args()
	if "--reusable-buffs-only" not in args:
		var maximum: int = w.max_mp
		for id: int in REUSABLE.MP_IDS:
			await reusable_mp(id)
		await reusable_mp_legacy()
		w.max_mp = maximum
	if "--reusable-mp-only" not in args:
		for id: int in REUSABLE_BUFFS:
			await reusable_buff(id)
		await reusable_buffs_auto()
		await reusable_buff_legacy()
	var table: Dictionary = {}
	var cases: Array = CASES
	if "--reusable-mp-only" in args: cases = []
	for case: Array in cases:
		var id: int = case[0]
		if "--reusable-buffs-only" in args and id not in [248198, 323843, 167424]: continue
		var expected: String = case[2]
		if expected.begins_with("msg:"): expected = "msg:" + shown(expected.trim_prefix("msg:"))
		reset()
		var equip: bool = expected == "equip"
		var name: String = grant_button(id, 1 if equip else 2)
		if not check(not name.is_empty() and int(w.inventory.get(name, 0)) >= (1 if equip else 2), "#%d %s: the grant button puts it in the bag" % [id, case[1]]): continue
		var first: Dictionary = await use_from_bag(name,id)
		var ok: bool = check(meets(first, expected), "#%d %s: bag touch → %s (%s)" % [id, case[1], expected, JSON.stringify(first)])
		var row: Dictionary = {"bag":ok}
		if str(case[3]) != "":
			var quick: Dictionary = await use_from_quick(name)
			row["quick"] = check(meets(quick, str(case[3])), "#%d %s: quick slot → %s (%s)" % [id, case[1], case[3], JSON.stringify(quick)])
		if case[4]:
			reset()
			w.inventory[name] = 2; w._sync_item_instances(); w._save_game(true)
			var plain: Dictionary = await use_from_bag(name,id)
			row["old_save"] = check(meets(plain, expected), "#%d %s: old name balance → %s (%s)" % [id, case[1], expected, JSON.stringify(plain)])
		table[str(id)] = row
	evidence["cases"] = table
	reset()
	w.queue_free()
	await frames(4)
	restore_user("user://")

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("ITEM_USE_UI_MATRIX_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "item use UI grant matrix on actual Main")))
	quit(0 if failures.is_empty() else 1)

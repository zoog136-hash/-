extends "res://tests/audited_held_item_uses_main_test.gd"

const SAVED_FILE = preload("res://tests/support/saved_file.gd")
const GACHA = preload("res://scripts/crafting/patch523_gacha_craft.gd")
const UNLOCK = preload("res://scripts/cards/native_doll_unlock_item.gd")
const REUSABLE = preload("res://scripts/quests/quest_reusable523.gd")
const TRAVEL = preload("res://scripts/loot/source523_item_effects.gd")
const QUICK = preload("res://scripts/ui/original_ui/source_main_quickslot_bindings.gd")
## The eight original craft book callers (craft523_gacha_test pins the same).
## 137734 / 155213 / 207454 / 225028 / 241892 of the older thirteen are removed
## by the 523 item removal (사용자 결정 2026-12-08, docs/ITEMS523_REMOVAL.md).
const IDS := [754, 98094, 122804, 138263, 142922, 145734, 155812, 160443]
const REMOVED_IDS := [137734, 155213, 207454, 225028, 241892]
const BUFFS := {
	196194: {"buff": 237, "duration": 600, "values": {"move_speed": 10, "attack_speed": 10, "cast_speed": 10}, "stage": 3},
	295534: {"buff": 237, "duration": 600, "values": {"move_speed": 10, "attack_speed": 10, "cast_speed": 10}, "stage": 3},
	350473: {"buff": 237, "duration": 600, "values": {"move_speed": 10, "attack_speed": 10, "cast_speed": 10}, "stage": 3},
	328773: {"buff": 11111, "duration": 1800, "values": {"move_speed": 25, "attack_speed": 25, "cast_speed": 25}, "stage": 1},
	255224: {"buff": 72352, "duration": 1800, "values": {"def": 3, "damage_reduction": 2, "mr": 3}, "stage": 0},
	297848: {"buff": 296, "duration": 360, "values": {"strFlat": 1, "dexFlat": 1, "intFlat": 1}, "stage": 0},
}
var outcomes: Dictionary = {}


func run() -> void:
	check(REUSABLE.native_timed_buff_spec({}, {}, 196194).is_empty(), "reusable potion needs its exact original input")
	check(not UNLOCK.unlocked({}), "a blank character has no subslot permission")
	var args := OS.get_cmdline_user_args()
	if "--runtime" in args: root.size = Vector2i(2048, 919)
	if "--runtime" in args and check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") \
			and not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "fresh disposable profile") and await start_main():
		world._clear_drops()
		world._clear_monsters()
		world.inventory = {}
		world.item_instances = {}
		world.equipped_items = world._empty_equipment_slots()
		world.level = 100
		world.gold = 100000000
		await _inspect_books()
		await _inspect_unlock()
		await _exercise_reusable_buffs()
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("AUDITED_REMAINING_ITEMS_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "outcomes": outcomes}, "--runtime" in args, "books, unlock and reusable buffs on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)


func _open_clean_bag() -> void:
	if not hud.original_inventory_is_open() or hud.active_section != "inventory":
		hud._close_workspace()
		hud.toggle_inventory()
		await process_frame
	if hud.original_inventory_is_open():
		hud.refresh_inventory(world.inventory)
		await process_frame


func _icon(reference: String, id: int) -> bool:
	if not BUFFS.has(id): return super._icon(reference, id)
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	return _animated_icon(view._hits.get(reference, {}).get("native_slot_scene"), SLOTS.ICON, id)


func _animated_icon(slot_scene: Node, offset: int, id: int) -> bool:
	if not is_instance_valid(slot_scene): return false
	var item: Dictionary = IMAGES.describe_item_class(id)
	var bound: Dictionary = slot_scene.bound_source_scene(offset)
	if not bound.get("ok", false) or item.get("reason") != "unsupported_csb": return false
	var evidence: Dictionary = bound.evidence
	if evidence.get("member") != item.provenance.get("path") or item.provenance.get("icon_id") != SOURCE.row("ItemClass", id).get("IconID") \
			or str(evidence.get("source_sha256", "")).length() != 64 or evidence.playback.get("clip") != "normal" \
			or not evidence.playback.get("playing", false) or not evidence.playback.get("repeat", false):
		return false
	for sprite: Sprite2D in bound.player.find_children("*", "Sprite2D", true, false):
		if sprite.is_visible_in_tree() and sprite.texture != null: return true
	return false


func _inspect_books() -> void:
	check(GACHA.callers() == IDS and REMOVED_IDS.all(func(id: int) -> bool: return GACHA.spec(id).is_empty()), "the eight exact original craft book callers; the removed five stay out")
	# #1525: using a book from the bag opens the original 비법서 제작 window
	# (UI/ComposeScene.csb) on that stack when the UI pack carries it; a UI
	# pack without its members refuses the use and keeps everything.
	var ctl: Variant = hud.get("original_main_ui_controller")
	var window_ready: bool = hud.requires_original_inventory_ui() and is_instance_valid(ctl) and ctl.feature_window_available("gacha_craft")
	outcomes["gacha_window"] = "original" if window_ready else "members_missing"
	var stock: Array = []
	for id: int in IDS:
		stock.append({"item_class_id": id, "amount": 1, "bless_raw": 1, "enchant": 0})
	if not check(INV.commit(world, stock, {"kind": "qa_exact_craft_book_bag"}), "physical craft book stock via the supplier"): return
	var prior_hash: String = FileAccess.get_sha256(world.save_path())
	var prior_rng: int = world.rng.state
	var prior_gold: int = world.gold
	for id: int in IDS:
		var reference: String = ref_for(id)
		if not check(not reference.is_empty() and quantity(reference) == 1, "exact book owned #%d" % id): continue
		await _open_clean_bag()
		if not await _touch_book(reference, id): continue
		var message: String = hud.message_label.text
		var status: Dictionary = hud.original_main_ui_status.get("gacha_craft_window", {})
		var rule: Dictionary = GACHA.spec(id)
		outcomes[id] = {"message": message, "source_view": status.get("code", ""), "owned": quantity(reference),
			"gacha": rule.get("gacha_id"), "material": rule.get("material_id"), "cost": rule.get("cost")}
		if window_ready:
			var window: RefCounted = ctl.feature_window("gacha_craft")
			check(window != null and window.is_open() and int(window.book_id) == id and str(window.book_uid) == reference.get_slice("@@@", 1),
				"the bag use opens the original craft view on this exact book #%d" % id)
			if window != null: window.close()
		else:
			# The HUD names the missing pack member since #1525.
			check(status.get("code") in ["source_window_member_missing", "source_gacha_craft_window_unavailable"] and message.contains("비법서"), "selected original pack refuses the unavailable craft view #%d" % id)
		check(quantity(reference) == 1 and world.gold == prior_gold and world.rng.state == prior_rng \
			and FileAccess.get_sha256(world.save_path()) == prior_hash, "opening or refusing the view preserves book, gold, RNG and durable state #%d" % id)


func _inspect_unlock() -> void:
	var id: int = UNLOCK.ITEM
	var grants: Array = [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0}]
	if not check(INV.commit(world, grants + grants, {"kind": "qa_exact_doll_unlock_stock"}), "two original independently receipted doll unlocks"): return
	var evidence: Dictionary = {}
	outcomes[id] = evidence
	var reference: String = ref_for(id)
	var uid: String = reference.get_slice("@@@", 1)
	var other: String = ""
	for own_id: String in world.item_instances:
		if world.item_instances[own_id].get("name","") == reference.get_slice("@@@",0) and own_id != uid:
			other = reference.get_slice("@@@", 0) + "@@@" + own_id
			break
	if not check(not reference.is_empty() and quantity(reference) == 1, "exact physical stock for doll unlock"): return
	check(quantity(other) == 1 and UNLOCK.source_rules_valid(), "pinned grant and a same-name second receipt")
	world.level = 94
	await _open_clean_bag()
	await _touch_book(reference, id)
	evidence["level_94"] = hud.message_label.text
	check(hud.message_label.text.contains("95레벨") and quantity(reference) == 1 \
		and not world.option_awakening.subslot_view(false).unlocked, "level 94 cannot debit or unlock")
	world.level = 95
	if not check(world._save_game(true) == OK, "save before unlock failure"): return
	var before: String = SAVED_FILE.text(world.save_path())
	world._set_item_locked(reference, true)
	await _touch_book(reference, id)
	check(quantity(reference) == 1 and quantity(other) == 1 and not world.option_awakening.subslot_view(false).unlocked, "locked exact receipt and alternate stack are both kept")
	world._set_item_locked(reference, false)
	staged_write.clear()
	world.equipment_collections.test_save_writer = reject_write
	await _touch_book(reference, id)
	world.equipment_collections.test_save_writer = Callable()
	evidence["on_failure"] = hud.message_label.text
	check(staged_write.get("card_option_awakening", {}).get(UNLOCK.FIELD) == UNLOCK.marker() \
		and staged_write.get("consumable_state", {}).get(STACK.USES, {}).has(uid) and quantity(reference) == 1 \
		and quantity(other) == 1 and not world.option_awakening.subslot_view(false).unlocked \
		and SAVED_FILE.text(world.save_path()) == before, "staged native debit and permission both roll back on write rejection")
	await _reload()
	await _open_clean_bag()
	await _touch_book(reference, id)
	evidence["level_95"] = hud.message_label.text
	var owner_ledger: Dictionary = disk().get("consumable_state", {}).get(STACK.USES, {})
	check(world.option_awakening.subslot_view(false).unlocked and quantity(reference) == 0 and quantity(other) == 1 \
		and int(owner_ledger.get(uid, {}).get("used_quantity", -1)) == 1, "retry debits exactly the chosen receipt and unlocks the original extra slot")
	await _reload()
	check(world.option_awakening.subslot_view(false).unlocked and quantity(reference) == 0 and quantity(other) == 1, "subslot permission and remaining stock survive Main reconnect")
	before = FileAccess.get_sha256(world.save_path())
	await _touch_book(other, id)
	# Phone report 2026-11-30 (use_refusal_text.gd): the player reads the
	# original client sentence for the owner's "already unlocked" reason.
	var already: Array[String] = [REFUSAL.item("이미 에바의 부름을 습득했습니다 · 아이템 보존"), REFUSAL.item("이미 추가 인형 해금됨 · 아이템 보존")]
	check(hud.message_label.text in already and world.option_awakening.subslot_view(false).unlocked and quantity(other) == 1 and FileAccess.get_sha256(world.save_path()) == before, "repeated unlock preserves the second receipt: " + hud.message_label.text)


## Decision A: flush the coalesced play save window (as
## native_growth_adena_potions_main_test does) before a reload.
func flush_play_save() -> void:
	world._tick_automatic_save(world.DEFERRED_SAVE_SECONDS + 1.0)
	if world.general_save_pending: world._commit_general_save()
	world._finish_background_save(true)


func _reload() -> void:
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	await process_frame


func _active_buff(id: int) -> Dictionary:
	for item: Dictionary in world.active_item_buffs.values():
		if int(item.get("source_item_class_id", 0)) == id: return item
	return {}


func _buff_applied(id: int, wanted: Dictionary) -> bool:
	var value: Dictionary = _active_buff(id)
	if value.get("source_buff_class", {}).get("ID") != wanted.buff or int(value.get("duration", -1)) != wanted.duration:
		return false
	if int(value.get("run_sprite_stage", 0)) != wanted.stage: return false
	for stat: String in wanted.values:
		if not is_equal_approx(float(value.get(stat, -100)), float(wanted.values[stat])): return false
	return true


func _exercise_reusable_buffs() -> void:
	var stock: Array = []
	for id: int in BUFFS:
		stock.append({"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0})
	if not check(INV.commit(world, stock, {"kind":"qa_exact_reusable_buff_stock"}), "six original receipts through the normal supplier"): return
	for id: int in BUFFS:
		await _exercise_reusable_buff(id)
	await _legacy_reusable_acceleration()


func _exercise_reusable_buff(id: int) -> void:
	var reference: String = ref_for(id)
	var uid: String = reference.get_slice("@@@", 1)
	if not check(not reference.is_empty() and quantity(reference) == 1, "exact reusable stock #%d" % id): return
	var owned: Dictionary = STACK.proof(world, uid)
	var choice: Dictionary = BUFFS[id]
	var effect: Dictionary = STACK.profile(owned.record)
	check(effect.get("kind") == "buff" and effect.get("reusable", false), "sole infinite amount rule is admitted #%d" % id)
	if choice.stage > 0:
		# Buffs have no forbidden areas (user decision 2026-12-08).
		check(not effect.get("spec", {}).has("forbidden_territory_class_ids") and int(effect.get("spec", {}).get("acceleration_stage", 0)) == choice.stage, "acceleration stage kept without a use-area restriction #%d" % id)
	world.active_item_buffs = {}
	world.item_use_cooldowns = {}
	world.quickslots = []
	world._normalize_quickslots()
	world.self_mode_enabled = false
	if not check(world._save_game(true) == OK, "baseline save for reusable buff #%d" % id): return
	var prior: String = FileAccess.get_sha256(world.save_path())
	var rng: int = world.rng.state
	var ledger: Dictionary = world.consumable_service.export_state().get(STACK.USES, {}).duplicate(true)
	await _open_clean_bag()
	staged_write.clear()
	world.equipment_collections.test_save_writer = reject_write
	await _touch_book(reference, id)
	# Decision A (2026-11-21, timed buff items since 6bf9a32b8 2026-11-30): the
	# use is committed in memory and the play save window writes it; that
	# write is the one the failing writer refuses.
	flush_play_save()
	world.equipment_collections.test_save_writer = Callable()
	check(not staged_write.get("active_item_buffs", {}).is_empty() \
		and STACK.proof(world, uid) == owned and world.rng.state == rng and FileAccess.get_sha256(world.save_path()) == prior,
		"write failure leaves no buff, no receipt change and no RNG change #%d" % id)
	await _reload()
	check(_active_buff(id).is_empty() and STACK.proof(world, uid) == owned, "reload after the refused write keeps the receipt and no buff #%d" % id)
	await _touch_book(reference, id)
	var applied: Dictionary = _active_buff(id)
	var message: String = hud.message_label.text
	check(_buff_applied(id, choice) and is_equal_approx(float(applied.get("remaining",0)),float(choice.duration)), "actual bag use applies exact effect and duration #%d %s %s" % [id, message, str(applied.keys())])
	check(quantity(reference) == 1 and world.consumable_service.export_state().get(STACK.USES, {}) == ledger \
		and world.rng.state == rng, "reusable buff consumes neither receipt, ledger quantity nor RNG #%d" % id)
	flush_play_save()
	await _reload()
	check(_buff_applied(id, choice) and quantity(reference) == 1, "timed buff and same inventory survive reconnect #%d" % id)
	var slot: int = hud.quickslot_index(5)
	hud.quickslot_assignment_requested.emit(slot, "item", reference)
	await pull_down(5)
	check(world.quickslots[slot].get("auto", false), "real quickslot down gesture registers reusable buff #%d" % id)
	var quick_view: RefCounted = hud.original_main_ui_controller._quickslot_view
	check(_animated_icon(quick_view._hits.get(5, {}).get("native_slot_scene"), QUICK.ICON, id), "quickslot plays the same exact original icon #%d" % id)
	world._tick_item_buffs(1.0, false)
	prior = FileAccess.get_sha256(world.save_path())
	poll()
	check(float(_active_buff(id).get("remaining", -1)) == float(choice.duration)-1.0 \
		and FileAccess.get_sha256(world.save_path()) == prior, "auto use waits until effect expires #%d" % id)
	world._tick_item_buffs(choice.duration, false)
	check(_active_buff(id).is_empty(), "original timed effect expires #%d" % id)
	poll()
	check(_buff_applied(id, choice) and quantity(reference) == 1, "quickslot automatically reapplies on expiry without debit #%d" % id)
	outcomes[id] = {"message":message, "remaining_stock":quantity(reference), "buff":applied.get("source_buff_class", {}).get("ID"),
		"duration":applied.get("duration"), "auto_applied":_buff_applied(id, choice)}


func _legacy_reusable_acceleration() -> void:
	var id: int = 196194
	var reference: String = ref_for(id)
	if reference.is_empty(): return
	var key: String = reference.get_slice("@@@", 0)
	var old: Dictionary = disk()
	old.item_instances.erase(reference.get_slice("@@@", 1))
	old["active_item_buffs"] = {}
	old["item_use_cooldowns"] = {}
	if not check(WRITER.write(world.save_path(), old) == OK, "prepare old exact ID-bearing reusable balance"): return
	await _reload()
	await _open_clean_bag()
	if not await _touch_book(key, id): return
	check(_buff_applied(id, BUFFS[id]) and int(world.inventory.get(key, 0)) == 1 \
		and quantity(ref_for(id)) == 1, "legacy acceleration uses the native reusable owner and keeps the unit")

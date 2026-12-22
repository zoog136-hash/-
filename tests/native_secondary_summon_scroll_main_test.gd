extends "res://tests/audited_held_item_uses_main_test.gd"

const SCROLL = preload("res://scripts/cards/native_secondary_summon_scroll.gd")
const DOLL_SLOT = preload("res://scripts/cards/native_doll_subslot.gd")
const RELIC_SLOT = preload("res://scripts/cards/native_relic_subslot.gd")
const SUPPLY = preload("res://scripts/cards/native_awakening_supply.gd")
const SAVE_TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const HALPHAS_BOX := 328264
const AURAKIA_BOX := 346921
const EVA_CALL := 346901
const EVA_REVELATION := 365748

var exercised: Array[int] = []


func run() -> void:
	var timer: Dictionary = SCROLL.timer(SCROLL.DOLL, "")
	check(SCROLL.valid_timer(timer, SCROLL.DOLL, "") and timer.expires_utc == 0, "dormant secondary doll timer")
	check(not SCROLL.valid_timer(timer, SCROLL.RELIC, "") and not SCROLL.valid_timer(timer, SCROLL.DOLL, "wrong"),
		"timer cannot move to another deck or identity")
	timer.expires_utc = 0.5
	check(not SCROLL.valid_timer(timer, SCROLL.DOLL, ""), "reject fractional save deadlines")
	var options: Dictionary = {SCROLL.TIMERS[SCROLL.DOLL]: SCROLL.timer(SCROLL.DOLL, "")}
	check(ACCOUNT.private_fields({"card_option_awakening":options}).get("card_option_awakening") == options,
		"account storage keeps the deadline with the character")
	if "--runtime" in OS.get_cmdline_user_args() or "--old-profile" in OS.get_cmdline_user_args():
		await _exercise_runtime("--old-profile" in OS.get_cmdline_user_args())
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("NATIVE_SECONDARY_SUMMON_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "exercised":exercised}, "--runtime" in OS.get_cmdline_user_args() or "--old-profile" in OS.get_cmdline_user_args(), "secondary summon scroll on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)


func _exercise_runtime(old_profile: bool) -> void:
	if not check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") \
			and FileAccess.file_exists(ACCOUNT.DEFAULT_PATH) == old_profile, "isolated expected save profile"): return
	if not check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA and IMAGES.selection_status().get("ready",false),
			"original 523 definition and image pack"): return
	for id: int in [SCROLL.DOLL, SCROLL.RELIC]:
		check(SCROLL.spec(id) == {"seconds":1800,"overlap_ms":5000}, "exact timed source definition " + str(id))
	check(SCROLL.spec(421).is_empty() and SCROLL.spec(844).is_empty(), "primary summon scrolls are out of scope")
	root.size = Vector2i(2048,919)
	if not await start_main(): return
	if old_profile:
		check(world.quest_service.claimed.has("m523:quest:92794") and world.level == 95,
			"previous main's saved original level-95 reward loaded")
	else:
		# The level test supplies only the recorded predecessor. The game must
		# create the reward, physical receipt and derived contents itself.
		world.quest_service.claimed["m523:quest:85598"] = true
		if not _earn(["m523:quest:92794"], 95, HALPHAS_BOX, 365984): return
		if not await _open_box(HALPHAS_BOX, EVA_CALL, SCROLL.DOLL): return
	if not await _exercise_scroll(EVA_CALL, SCROLL.DOLL, false): return
	if old_profile:
		world.option_awakening.progress.erase(SCROLL.TIMERS[SCROLL.DOLL])
		check(world._save_game(true) == OK, "untimed selection fixture writes an older slot state")
		world._load_game(true)
		check(_active(false) and not world.option_awakening.progress.has(SCROLL.TIMERS[SCROLL.DOLL]), "older untimed selection stays active after reload")
		return
	if not _earn(["m523:quest:96201"], 96, AURAKIA_BOX, 394871): return
	if not await _open_box(AURAKIA_BOX, EVA_REVELATION, SCROLL.RELIC): return
	await _exercise_scroll(EVA_REVELATION, SCROLL.RELIC, true)


func _held(item_id: int) -> String:
	for uid: String in world.item_instances:
		var row: Dictionary = world.item_instances[uid]
		if row.get("record", {}).get("source_item_class_id") == item_id: return str(row.name) + "@@@" + uid
	return ""


func _physical(reference: String) -> Dictionary:
	return world.item_instances.get(reference.get_slice("@@@",1),{})


func _same_saved_stock(reference: String, item_id: int, before: Dictionary) -> bool:
	var uid: String = reference.get_slice("@@@",1)
	var current: Dictionary = _physical(reference)
	var relic: bool = item_id == SCROLL.RELIC
	var proof: Dictionary = SUPPLY.proof(world,uid,item_id) if relic else STACK.proof(world,uid)
	var stamp: String = "source_awakening_supply" if relic else STACK.RECEIPT
	# The existing writer compacts verbose grant origins. Compare the exact
	# retained receipt using the same save projection, plus UID and quantity.
	var saved: Dictionary = SAVE_TRIM.entry(before)
	return int(proof.get("quantity" if relic else "remaining",0)) == 1 and current.get("name") == before.get("name") \
		and current.get("record",{}).get("source_item_class_id") == item_id and current.has(stamp) and saved.has(stamp) \
		and JSON.parse_string(JSON.stringify(current[stamp])) == JSON.parse_string(JSON.stringify(saved[stamp]))


func _earn(quests: Array[String], level: int, item_id: int, reward_id: int) -> bool:
	world.level = level - 1
	check(not world.quest_auto.complete(world,quests) and _held(item_id).is_empty(), "no reward below level " + str(level))
	world.level = level
	if not check(world.quest_auto.complete(world,quests), "Main level reward owner claims " + quests[0]): return false
	var uid: String = _held(item_id).get_slice("@@@",1)
	if item_id == AURAKIA_BOX: # Awakening supply keeps the held quest form and receipt.
		var receipt: Dictionary = _physical(_held(item_id)).get("quest_reward_receipt",{})
		check(receipt.get("quest_id") == quests[0] and receipt.get("reward_id") == reward_id and receipt.get("quantity") == 1 \
			and SUPPLY.proof(world,uid,item_id).get("quantity") == 1, "original acquisition receipt " + str(reward_id))
	else:
		# An ordinary original stack: the quest ledger keeps the reward row and
		# the box has a plain receipt (user decision 2026-12-05, _resolve_bag_stack).
		var paid: Array = world.quest_service.export_state().get("item_grants",{}).get(quests[0],[]).filter(
			func(row: Dictionary) -> bool: return row.get("item_class_id") == item_id)
		check(paid.size() == 1 and paid[0].get("reward_id") == reward_id and paid[0].get("quantity") == 1 and paid[0].get("bless_raw") == 1,
			"original acquisition receipt " + str(reward_id))
		var proof: Dictionary = STACK.proof(world,uid)
		check(proof.get("remaining") == 1 and proof.receipt.get("item_class_id") == item_id and proof.receipt.get("granted_quantity") == 1 \
			and proof.receipt.get("origin") == {"kind":SAVE_TRIM.GRANT_KIND}, "one proven physical box " + str(item_id))
	check(not world.quest_auto.complete(world,quests), "repeated achievement does not issue a new box")
	return true


func _open_box(item_id: int, unlock_id: int, scroll_id: int) -> bool:
	var reference: String = _held(item_id)
	if not check(not reference.is_empty(), "held level achievement box " + str(item_id)): return false
	var sha: String = FileAccess.get_sha256(world.save_path())
	var snapshot: Dictionary = _physical(reference).duplicate(true)
	var rng: int = world.rng.state
	staged_write.clear()
	world.equipment_collections.test_save_writer = reject_write
	world._update_hud()
	await bag_use(reference)
	world.equipment_collections.test_save_writer = Callable()
	check(_icon(reference,item_id), "original box icon " + str(item_id))
	check(not staged_write.is_empty() and _physical(reference) == snapshot and _held(unlock_id).is_empty() and _held(scroll_id).is_empty() \
		and world.rng.state == rng and FileAccess.get_sha256(world.save_path()) == sha, "rejected box save preserves the reward and both outputs")
	world._load_game(true)
	world._update_hud()
	rng = world.rng.state
	await bag_use(reference)
	var unlock: String = _held(unlock_id)
	var scroll: String = _held(scroll_id)
	var ok: bool = check(_held(item_id).is_empty() and not unlock.is_empty() and not scroll.is_empty() and world.rng.state == rng \
		and world.inventory.get(unlock.get_slice("@@@",0)) == 1 and world.inventory.get(scroll.get_slice("@@@",0)) == 1,
		"one box pays its two guaranteed exact outputs %d: %s" % [item_id, hud.message_label.text])
	if ok: exercised.append(item_id)
	return ok


func _choose(relic: bool) -> String:
	var category: String = "성물" if relic else "마법인형"
	var options: Dictionary = world.option_awakening.core.catalog[category]
	var rule: GDScript = RELIC_SLOT if relic else DOLL_SLOT
	world.card_collections.set_source_server_context({"source_snapshot":"base508","ServiceRegionCode":"KR","WorldNo":1})
	world.option_awakening._sync_native_context()
	if not relic:
		var primary: String = "source:m508:2:28"
		if not check(options.has(primary), "known original primary doll is installed"): return ""
		world.card_draw_fusion.owned[category][primary] = true
		world.equipped_catalog[category] = options[primary]
		world._invalidate_equipment_static()
	for identity: String in options:
		var row: Dictionary = RELIC_SLOT.definition(identity) if relic else DOLL_SLOT.subslot_row(identity)
		if row.is_empty(): continue
		world.card_draw_fusion.owned[category][identity] = true
		if rule.eligibility(world.option_awakening,identity,world.level,world.active_skill_buffs).ok \
				and not rule.effects(world.option_awakening,identity).get("stats",{}).is_empty(): return identity
	return ""


func _active(relic: bool) -> bool:
	return not world.option_awakening.active_subslot_identity(relic).is_empty()


func _has_summon_bonus(origin: String) -> bool:
	for row: Dictionary in world.option_awakening.bonus_records():
		if row.get("origin") == origin and row.size() > 2: return true
	return false


func _exercise_scroll(unlock_id: int, item_id: int, relic: bool) -> bool:
	var reference: String = _held(item_id)
	var unlock: String = _held(unlock_id)
	if not check(not reference.is_empty() and not unlock.is_empty(), "earned scroll and unlock item present " + str(item_id)): return false
	var snapshot: Dictionary = _physical(reference).duplicate(true)
	var timer_key: String = SCROLL.TIMERS[item_id]
	var sha: String = FileAccess.get_sha256(world.save_path())
	world._update_hud()
	await bag_use(reference)
	check(_icon(reference,item_id) and _physical(reference) == snapshot and not _active(relic) \
		and FileAccess.get_sha256(world.save_path()) == sha, "original scroll icon and no summon before unlocking and selecting " + str(item_id))
	var requirement: int = 96 if relic else 95
	if not relic:
		var unlock_snapshot: Dictionary = _physical(unlock).duplicate(true)
		world.level = requirement - 1
		await bag_use(unlock)
		check(_physical(unlock) == unlock_snapshot, "doll unlock's level guard")
		world.level = requirement
	check(_icon(unlock,unlock_id), "original unlock icon " + str(unlock_id))
	await bag_use(unlock)
	if not check(_held(unlock_id).is_empty() and world.option_awakening.progress.has(timer_key), "unlock pays once and keeps the scroll inactive"): return false
	exercised.append(unlock_id)
	var identity: String = _choose(relic)
	if not check(not identity.is_empty(), "verified eligible secondary card"): return false
	var bonus_origin: String = ("relic_subslot11:" if relic else "subslot11:") + identity
	# A locked scroll prevents implicit use on selection. The actual HUD choice
	# still saves, so a bag tap can start the selected summon when unlocked.
	world._set_item_locked(reference,true)
	if relic: hud.secondary_relic_requested.emit(identity)
	else: hud.secondary_doll_requested.emit(identity)
	# An unlocked doll slot summons without a scroll, untimed; the relic slot
	# needs its scroll (option_awakening_runtime._stage_summon_selection).
	if not check(world.option_awakening.progress.get(SCROLL.IDENTITIES[item_id]) == identity and _active(relic) == (not relic) \
			and world.option_awakening.progress.has(timer_key) == relic and _has_summon_bonus(bonus_origin) == (not relic) \
			and _physical(reference) == snapshot, "HUD selection persists while its exact scroll is locked"): return false
	check(not world.option_awakening.source_scroll_supported(reference.get_slice("@@@",0),item_id,reference.get_slice("@@@",1)),
		"selected locked scroll is unavailable to auto use")
	world._set_item_locked(reference,false)
	var before: Dictionary = world.option_awakening.export_state()
	var stock_before: Dictionary = world.inventory.duplicate(true)
	var rng: int = world.rng.state
	sha = FileAccess.get_sha256(world.save_path())
	staged_write.clear()
	world.equipment_collections.test_save_writer = reject_write
	await bag_use(reference)
	world.equipment_collections.test_save_writer = Callable()
	check(not staged_write.is_empty() and world.option_awakening.export_state() == before and world.inventory == stock_before and _physical(reference) == snapshot \
		and FileAccess.get_sha256(world.save_path()) == sha and world.rng.state == rng, "failed summon save preserves selection, stock, RNG and file")
	var started: int = int(Time.get_unix_time_from_system())
	await bag_use(reference)
	var deadline: int = int(world.option_awakening.progress[timer_key].expires_utc)
	if not check(_active(relic) and deadline >= started + 1800 and deadline <= int(Time.get_unix_time_from_system()) + 1800 \
			and _physical(reference) == snapshot and world.inventory == stock_before \
			and hud.message_label.text.contains("30분 소환"), "bag tap starts 30 minutes and retains the exact scroll"): return false
	check(_has_summon_bonus(bonus_origin), "the chosen source card's additional effects are active")
	if hud.original_inventory_is_open():
		hud.toggle_inventory()
		await process_frame
	var slot: int = hud.quickslot_index(5)
	hud.quickslot_assignment_requested.emit(slot,"item",reference)
	var control: Control = hud.original_quickslot_control(5)
	if not check(is_instance_valid(control), "actual quickslot exact bound item visible"): return false
	await process_frame
	var revision: int = int(world.option_awakening.progress.revision)
	var point: Vector2 = center(control)
	touch(point,true)
	touch(point,false)
	await process_frame
	check(int(world.option_awakening.progress.revision) == revision + 1 and _physical(reference) == snapshot,
		"quickslot touch renews the exact scroll without a debit")
	deadline = int(world.option_awakening.progress[timer_key].expires_utc)
	await pull_down(5)
	check(world.quickslots[slot].get("auto",false), "actual quickslot swipe enables auto renewal")
	poll()
	check(world.option_awakening.progress[timer_key].expires_utc == deadline, "poll outside the original five-second overlap does not renew")
	check(world._save_game(true) == OK, "flush normal quickslot preference save before relogin")
	world._load_game(true)
	check(_active(relic) and world.option_awakening.progress[timer_key].expires_utc == deadline \
		and _held(item_id) == reference and _same_saved_stock(reference,item_id,snapshot) and world.quickslots[slot].get("auto",false),
		"reload preserves exact deadline, receipt and quickslot state")
	world.option_awakening.progress[timer_key].expires_utc = int(Time.get_unix_time_from_system()) - 1
	world.option_awakening.refresh_summon_timers()
	check(not _active(relic) and not _has_summon_bonus(bonus_origin) \
		and world.hp <= world._effective_max_hp() and world.mp <= world._effective_max_mp(), "expiry removes the summon and caps")
	check(world._save_game(true) == OK, "expired state writes")
	world._load_game(true)
	check(not _active(relic) and _same_saved_stock(reference,item_id,snapshot), "expired state persists on login")
	poll()
	check(_active(relic) and _same_saved_stock(reference,item_id,snapshot), "auto renews the expired effect with no debit")
	exercised.append(item_id)
	return true

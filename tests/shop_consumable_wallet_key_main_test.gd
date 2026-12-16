extends SceneTree
## User decision 2026-12-08 (relayed by the coordinator): "안 겹쳐지는
## 아이템이 없게" - no item may live under two bag keys.
## ① Shop consumables kept a TWILIGHT bare key beside the 523 key of the same
##    ItemClass: 회복제 233/236/237, the NPC consumables (귀환/순간이동/잊혀진
##    귀환 주문서, 마나 회복 물약, the three foods), the cash-package
##    빛나는 장비 보호 주문서 #166044 and the owned draw tickets. Existing
##    bare stacks move to "<name> · 원본#<id>" on load (receipted, marker
##    recorded, idempotent) with quickslots and the HUD potion slot; new shop
##    and box grants go to the 523 key; the moved potion is still drunk by
##    AUTO from its quickslot; moved items are used through their 523 key.
## ② 마법인형 제작 코인 #3252 is owned only in its wallet: an old "[화폐]"
##    key with its physical pickup entry joins the wallet on load, a dropped
##    coin is picked up into the wallet, and the 네메시스 card craft quote
##    counts the wallet and its staged debit pays from the wallet. (The craft
##    commit itself stays behind the original-presentation gate,
##    source_card_operation_presentation.available() == false.)
## Actual Main WITH the original 523 pack (--source523-pack=<root>).
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const MIG = preload("res://scripts/loot/legacy_item_migration523.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const ACQUISITION = preload("res://scripts/cards/native_card_acquisition.gd")
const RETURN = preload("res://scripts/quickslots/regional_return.gd")
const ORIGIN = {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
const POTION: int = 233
const WALLET: String = "마법인형 제작 코인"
const COIN_KEY: String = "[화폐] 마법인형 제작 코인"
## bare key (as the shop/box/ticket owners granted it) -> ItemClass, amount held.
const BARE: Dictionary = {
	"체력 회복제 (각인)":[233, 40], "강력 체력 회복제 (각인)":[236, 5], "고급 체력 회복제 (각인)":[237, 4],
	"귀환 주문서 (각인)":[239, 3], "순간이동 주문서 (각인)":[313, 4], "마나 회복 물약 (각인)":[385, 6],
	"힘센 한우 스테이크 (각인)":[855, 2], "날쌘 연어 찜 (각인)":[856, 1], "영리한 칠면조 구이 (각인)":[857, 1],
	"잊혀진 귀환 주문서 (각인)":[126424, 1], "빛나는 장비 보호 주문서":[166044, 2],
	"상급 마법인형 뽑기권":[166744, 1], "상급 성물 뽑기권":[254088, 1], "상급 변신 뽑기 하프팩":[342064, 1], "신비한 변신 뽑기 하프팩":[352054, 1]}
## 523 potions already held beside the bare 체력 회복제 (각인) 40.
const HELD_523_POTIONS: int = 60
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: _run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_CONSUMABLE_WALLET_KEY_FAIL ", label)
	return ok

func finish(skipped: bool = false) -> void:
	print("SHOP_CONSUMABLE_WALLET_KEY_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence, "skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func native_name(w: Node, id: int) -> String:
	return str(w._catalog_item_from_source_id("m523:item:%d" % id).get("name", ""))

## Every bag key of this item (bare or 523) with its count.
func keys_of(w: Node, bare: String) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in w.inventory:
		var name_value: String = str(key)
		if name_value == bare or name_value.begins_with(bare + " · 원본#"): out[name_value] = int(w.inventory[key])
	return out

func coin_physicals(w: Node) -> Array:
	var out: Array = []
	for uid: Variant in w.item_instances:
		var entry: Variant = w.item_instances[uid]
		if entry is Dictionary and str(entry.get("name", "")) in [COIN_KEY, WALLET]: out.append(str(uid))
	return out

## Real frames of the world loop; monsters and AI users held still.
func run_frames(w: Node, seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		for mob: Node in w.monsters_root.get_children():
			if mob is TwilightMonster:
				mob.set_physics_process(false); mob.set_process(false); (mob as TwilightMonster).attack_power = 0
		if w.ai_users.has_method("clear_actors") and w.ai_users.get("actors") is Array and not (w.ai_users.actors as Array).is_empty(): w.ai_users.clear_actors()
		await process_frame

func _run() -> void:
	if SOURCE.not_installed():
		print("SHOP_CONSUMABLE_WALLET_KEY SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); w.save_timer = -100000
	if not ck(QA.enter_game(w), "actual Main entry"):
		finish(); return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.set_auto_enabled(false)
	if w.ai_users.has_method("clear_actors"): w.ai_users.clear_actors()
	w._clear_monsters()
	if w.death_recovery.blocked(): w.death_recovery.resurrect()
	await _migration(w)
	await _auto_and_use(w)
	_new_grants(w)
	await _coin(w)
	ck(w.patch523_owner_state_problem.is_empty(), "bag ownership validates at the end: " + str(w.patch523_owner_state_problem))
	ck(w._save_game(true) == OK, "the final state saves")
	w.queue_free()
	await process_frame
	finish()

## ① + ② on load: the save holds the bare keys exactly as the older build left them.
func _migration(w: Node) -> void:
	var names: Dictionary = MIG.name_index(w)
	var mappings: Dictionary = {}
	for bare: String in BARE:
		var id: int = int(BARE[bare][0])
		var record: Dictionary = w._catalog_item_from_source_id("m523:item:%d" % id)
		ck(record.get("source_m_native_item", false) and int(record.get("source_item_class_id", 0)) == id and str(record.get("name", "")) == "%s · 원본#%d" % [bare, id], "the original catalog contains the exact target of old key %s: #%d" % [bare, id])
		# 2026-12-10 removed local consumable/return rows. Old saved keys still
		# migrate by the real resolver's exact-name path when no bridge exists.
		var mapping: Dictionary = MIG.resolve(w, names, bare)
		mappings[bare] = mapping
		ck(int(mapping.get("id", 0)) == id, "the load migration maps old key %s to #%d: %s" % [bare, id, JSON.stringify(mapping)])
	evidence["migration_targets"] = mappings
	w.inventory = {}; w.item_instances = {}
	var staged: Dictionary = INVENTORY.stage(w, [{"item_class_id":POTION, "amount":HELD_523_POTIONS, "bless_raw":1, "enchant":0}], ORIGIN)
	if not ck(staged.get("ok", false), "523 potions through the original supply owner " + str(staged.get("error", ""))): return
	w.inventory = staged.overrides.inventory; w.item_instances = staged.overrides.item_instances
	var marker: Dictionary = {"schema":MIG.SCHEMA, "migrated_count":0, "unmatched_count":0, "migrated":[], "unmatched":[], "deleted":[], "backup":""}
	w.legacy_item_marker = marker.duplicate(true)
	for index: int in w.quickslots.size(): w.quickslots[index] = {}
	if not ck(w._save_game(true) == OK and w.quickslots.size() >= 3, "a clean save to edit"): return
	var path: String = w.save_path()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not ck(data is Dictionary, "readable save"): return
	for bare: String in BARE: data.inventory[bare] = int(BARE[bare][1])
	# ② the floor pickup's "[화폐]" key with its physical quantity entry, beside the wallet.
	data.inventory[COIN_KEY] = 150
	data.inventory[WALLET] = 1000
	data.item_instances["990001"] = {"name":COIN_KEY, "level":0, "record":ACQUISITION.record(3252), ACQUISITION.QUANTITY:150}
	var slots: Array = data.quickslots
	slots[0] = {"kind":"item", "id":"체력 회복제 (각인)", "auto":true}
	slots[1] = {"kind":"item", "id":"마나 회복 물약 (각인)"}
	slots[2] = {"kind":"item", "id":COIN_KEY}
	data.quickslots = slots
	data.ui_preferences[w.HUD_POTION_KEY] = "체력 회복제 (각인)"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data)); file.close()
	w.inventory = {}; w.item_instances = {}
	w._load_game(true)
	w._refresh_inventory_hud(true)
	var after: Dictionary = {}
	for bare: String in BARE: after[bare] = keys_of(w, bare)
	evidence["after_load"] = after
	for bare: String in BARE:
		var id: int = int(BARE[bare][0])
		var target: String = native_name(w, id)
		var expected: int = int(BARE[bare][1]) + (HELD_523_POTIONS if id == POTION else 0)
		ck(keys_of(w, bare) == {target: expected}, "%s joins %s: %s" % [bare, target, JSON.stringify(keys_of(w, bare))])
		var receipted: int = 0
		for uid: Variant in w.item_instances:
			var entry: Variant = w.item_instances[uid]
			if entry is Dictionary and entry.get("name") == target and entry.has(STACK.RECEIPT): receipted += int(entry.get(STACK.QUANTITY, 0))
		ck(receipted == expected, "%s is a receipted physical stack of %d (%d)" % [target, expected, receipted])
	ck(not w.inventory.has(COIN_KEY) and int(w.inventory.get(WALLET, 0)) == 1150 and coin_physicals(w).is_empty(), "the [화폐] coin key and its physical pickup entry join the wallet: %s %s" % [str(w.inventory.get(WALLET, 0)), str(coin_physicals(w))])
	var potion: String = native_name(w, POTION)
	evidence["quickslots"] = [w.quickslots[0], w.quickslots[1], w.quickslots[2]]
	ck(str(w.quickslots[0].get("id", "")) == potion and bool(w.quickslots[0].get("auto", false)), "the AUTO potion quickslot follows the item: " + str(w.quickslots[0]))
	ck(str(w.quickslots[1].get("id", "")) == native_name(w, 385), "the mana potion quickslot follows the item: " + str(w.quickslots[1]))
	ck(str(w.quickslots[2].get("id", "")) == WALLET, "the coin quickslot follows the wallet: " + str(w.quickslots[2]))
	ck(str(w.ui_preferences.get(w.HUD_POTION_KEY, "")) == potion, "the HUD potion slot follows the item: " + str(w.ui_preferences.get(w.HUD_POTION_KEY, "")))
	var passes: Array = w.legacy_item_marker.get("source_id_twins", []) if w.legacy_item_marker.get("source_id_twins") is Array else []
	var rules: Dictionary = {}
	for row: Variant in (passes.back().get("migrated", []) if not passes.is_empty() else []): rules[str(row.get("from", ""))] = str(row.get("rule", ""))
	evidence["marker_rules"] = rules
	var backup: String = str(passes.back().get("backup", "")) if not passes.is_empty() else ""
	ck(rules.get("체력 회복제 (각인)") == "shop_consumable_523" and rules.get("빛나는 장비 보호 주문서") == "shop_consumable_523" and rules.get(COIN_KEY) == "coin_wallet", "the save marker records the move: " + JSON.stringify(rules))
	ck(not backup.is_empty() and FileAccess.file_exists(path.get_base_dir().path_join(backup)), "the loaded save is kept byte for byte: " + backup)
	ck(w.patch523_owner_state_problem.is_empty(), "bag ownership validates after the move: " + str(w.patch523_owner_state_problem))
	ck(w._save_game(true) == OK, "the moved bag saves")
	# Idempotent: a second load changes nothing and records no new pass.
	var bag: Dictionary = w.inventory.duplicate(true)
	var count: int = passes.size()
	w._load_game(true)
	var again: Array = w.legacy_item_marker.get("source_id_twins", []) if w.legacy_item_marker.get("source_id_twins") is Array else []
	var changed: Dictionary = {}
	for key: Variant in bag.keys() + w.inventory.keys():
		if int(bag.get(key, -1)) != int(w.inventory.get(key, -1)): changed[str(key)] = [bag.get(key, null), w.inventory.get(key, null)]
	evidence["second_load_changed"] = changed
	ck(changed.is_empty() and again.size() == count, "a second load is a no-op (%d -> %d passes, changed %s)" % [count, again.size(), JSON.stringify(changed)])

## The moved potion is drunk by AUTO from its quickslot; moved items are used
## through their 523 key.
func _auto_and_use(w: Node) -> void:
	var potion: String = native_name(w, POTION)
	if w.death_recovery.blocked(): w.death_recovery.resurrect()
	w._clear_monsters()
	w.set_consumable_auto_settings({})
	var entries: Array = w._auto_item_entries(w.get_consumable_auto_settings())
	ck(not entries.is_empty() and str(entries[0].get("id", "")) == potion and bool(entries[0].get("auto", false)), "AUTO reads the moved quickslot first: " + str(entries[0] if not entries.is_empty() else {}))
	var top: int = w._effective_max_hp()
	w.hp = top
	await run_frames(w, 2.0)
	w.item_use_cooldowns.erase(w.HP_POTION_COOLDOWN_KEY)
	var before: int = int(w.inventory.get(potion, 0))
	w.hp = maxi(1, int(top * 0.07))
	await run_frames(w, 2.2)
	evidence["auto"] = {"before":before, "after":int(w.inventory.get(potion, 0)), "hp":w.hp, "max":top}
	ck(int(w.inventory.get(potion, 0)) < before and w.hp > int(top * 0.07), "below the threshold the moved potion is drunk by the world loop: " + str(evidence.auto))
	w.hp = top
	for id: int in [385, 855, 166744]:
		var key: String = native_name(w, id)
		var held: int = int(w.inventory.get(key, 0))
		w._activate_inventory_impl(key, false)
		for unused: int in 30: await process_frame
		var label: Variant = w.hud.get("message_label")
		evidence["use_%d" % id] = {"before":held, "after":int(w.inventory.get(key, 0)), "message":label.text if label is Label else ""}
		ck(int(w.inventory.get(key, 0)) == held - 1, "the moved %s is used through its 523 key: %s" % [key, str(evidence["use_%d" % id])])
		if w.hud.has_method("_close_workspace"): w.hud._close_workspace()
		# The draw ticket opens the card reveal: close it like a tap would.
		if is_instance_valid(w.hud.get("card_reveal_stage")): w.hud.card_reveal_stage.queue_free(); await process_frame

## ① new grants: shop goods and box contents of these items are the 523 item.
func _new_grants(w: Node) -> void:
	var runtime = w.source_shop
	if not ck(runtime != null and runtime.catalog != null and runtime.catalog.available(), "the original shop model is loaded"): return
	var shop: Dictionary = {}
	for bare: String in BARE:
		var id: int = int(BARE[bare][0])
		var resolved: Dictionary = runtime._resolve(runtime._token(4, id, 1), true, w.inventory, int(w.gold))
		shop[bare] = str(resolved.get("binding", {}).get("name", resolved.get("reason", "")))
		ck(resolved.get("ok", false) and shop[bare] == native_name(w, id), "a shop grant of #%d is the 523 item: %s" % [id, shop[bare]])
		if CASH.is_package(id): continue
		var boxed: Dictionary = CASH.resolve(w, id)
		ck(str(boxed.get("name", "")) == native_name(w, id) and boxed.get("kind") in ["exact_native", "native"], "a box content #%d opens as the 523 item: %s %s" % [id, str(boxed.get("kind", "")), str(boxed.get("name", ""))])
		if id in [239, 126424]:
			var contract: Dictionary = RETURN.stack_identity(str(boxed.get("name", "")), boxed.get("record", {}))
			ck(int(contract.get("item_class_id", 0)) == id, "the box's original return stack reaches its existing consumer: #%d" % id)
	evidence["shop"] = shop
	# One real NPC purchase of 체력 회복제 (각인) into the bag.
	w.gold = 100000000
	var bare: String = "체력 회복제 (각인)"
	var bought: Dictionary = {}
	for row: Dictionary in runtime.catalog.rows("MerchantGoods"):
		if int(row.get("ItemClassID", 0)) != POTION or int(row.get("DialogActionTypeID", 0)) != 1: continue
		var quote: Dictionary = runtime.quote_merchant(int(row.ID), 1)
		if not quote.get("ok", false): continue
		var before: Dictionary = keys_of(w, bare)
		bought = runtime.buy_merchant(int(row.ID), 1, RUNTIME.Delivery.BAG)
		evidence["purchase"] = {"offer":int(row.ID), "quote":str(quote.get("name", "")), "ok":bought.get("ok", false), "before":before, "after":keys_of(w, bare), "reason":str(bought.get("reason", bought.get("error", "")))}
		var expected: int = int(before.get(native_name(w, POTION), 0)) + int(row.get("Amount", 1))
		ck(bought.get("ok", false) and keys_of(w, bare) == {native_name(w, POTION): expected}, "an NPC purchase of 체력 회복제 (각인) grows only the 523 key: " + JSON.stringify(evidence.purchase))
		break
	ck(not bought.is_empty(), "an NPC sale row of #233 can be quoted")

## ② the dropped coin joins the wallet; the craft counts and pays from it.
func _coin(w: Node) -> void:
	var wallet_before: int = int(w.inventory.get(WALLET, 0))
	var record: Dictionary = w._catalog_item_from_source_id("m523:item:3252").duplicate(true)
	ck(str(record.get("name", "")) == COIN_KEY, "the 523 coin row is " + str(record.get("name", "")))
	record["source_m_drop_proof"] = {"source_item_class_id":3252, "bless_raw":1, "required_quest_id":0, "bless_state":"normal"}
	record["source_m_item_id"] = 3252
	var view: Button = w.ground_loot.spawn(str(record.name), w.player.global_position, 150, "", {"item_record":record})
	w.item_use_cooldowns.clear()
	# A floor item can be taken once it has been visible MIN_VISIBLE_MS.
	await run_frames(w, float(w.ground_loot.MIN_VISIBLE_MS) / 1000.0 + 0.3)
	var picked: bool = w._collect_ground_drop_timed(view) if w.ground_loot.valid_view(view) else int(w.inventory.get(WALLET, 0)) > wallet_before
	var label: Variant = w.hud.get("message_label")
	evidence["coin_pickup"] = {"picked":picked, "message":label.text if label is Label else "", "weight":[w._inventory_total_weight(), w._carrying_capacity()], "stunned":w.player.is_stunned(), "reveal":w.hud.original_gacha_reveal_open(), "wallet":int(w.inventory.get(WALLET, 0)), "coin_key":w.inventory.get(COIN_KEY, 0), "physicals":coin_physicals(w)}
	ck(picked and int(w.inventory.get(WALLET, 0)) == wallet_before + 150 and not w.inventory.has(COIN_KEY) and coin_physicals(w).is_empty(), "a dropped coin is picked up into the wallet only: " + str(evidence.coin_pickup))
	var funded: int = ACQUISITION.REQUIRED + 5
	w.inventory[WALLET] = funded
	var quote: Dictionary = w.option_awakening.nemesis_craft_view()
	evidence["craft_view"] = {"available_coins":quote.available_coins, "required":quote.required_coins, "can_craft":quote.can_craft, "conditions":quote.conditions_verified}
	ck(int(quote.available_coins) == funded and int(quote.required_coins) == ACQUISITION.REQUIRED, "the 네메시스 craft quote sees the wallet: " + str(evidence.craft_view))
	var bag: Dictionary = w.inventory.duplicate(true)
	var staged: Dictionary = w.option_awakening.stage_native_nemesis_craft()
	var ticket: String = str(preload("res://scripts/cards/native_awakening_supply.gd").record(370562).get("name", ""))
	var payload: Dictionary = staged.get("payload", {})
	evidence["craft_stage"] = {"ok":staged.get("ok", false), "error":str(staged.get("error", "")), "wallet_after":payload.get("inventory", {}).get(WALLET, 0), "ticket":payload.get("inventory", {}).get(ticket, 0), "consumed":staged.get("consumed", [])}
	ck(staged.get("ok", false) and int(payload.inventory.get(WALLET, 0)) == 5 and int(payload.inventory.get(ticket, 0)) == int(w.inventory.get(ticket, 0)) + 1 and payload.item_instances.has(str(staged.ticket_instance_id)), "the craft debit pays 3,000,000 from the wallet for one ticket: " + str(evidence.craft_stage))
	ck(w.inventory == bag, "staging the craft changes nothing in the world")
	w.inventory[WALLET] = ACQUISITION.REQUIRED - 1
	var short: Dictionary = w.option_awakening.stage_native_nemesis_craft()
	ck(not short.get("ok", true) and short.get("code") == "source_currency", "one coin short is refused: " + str(short.get("error", "")))
	w.inventory[WALLET] = funded
	var committed: Dictionary = w.option_awakening.craft_nemesis()
	evidence["craft_commit"] = str(committed.get("code", ""))
	ck(not committed.get("ok", true) and committed.get("code") == "source_presentation_unregistered" and int(w.inventory.get(WALLET, 0)) == funded, "the craft commit stays behind the original-presentation gate with the wallet kept")

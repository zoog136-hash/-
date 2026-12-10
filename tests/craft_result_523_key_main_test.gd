extends SceneTree
## User decision 2026-12-08 (relayed by the coordinator): "안 겹치는 아이템이
## 없게" - no item may live under two bag keys. General craft results (제작
## window: world.crafting.recipes, w._patch523_craft_requested) that ARE a
## registered 523 ItemClass go to that item's exact 523 key with the
## supplier's receipt (exact523_grant_key.craft_output); existing bare-key
## stacks move on load (legacy_item_migration523, rule awakening_supply_523).
## Actual Main WITH the original 523 pack (--source523-pack=<root>):
## ① audit of every recipe output: which ones name a 523 item by a bare key,
##   and that each of them now has a 523-key route (none left unrouted);
## ② patch523:258482 with 3,000,000 coins in the wallet -> one ticket under
##   "[마법인형 카드] 네메시스 · 원본#370562" (receipted, used by its owner);
## ③ a craft-material recipe still consumes its 523-key stack;
## ④ a bare-key stack migrates on load with its quickslot and lock, the
##   marker records the rule, the loaded file is kept byte for byte, and a
##   second load is a no-op.
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const MIG = preload("res://scripts/loot/legacy_item_migration523.gd")
const EXACT = preload("res://scripts/loot/exact523_grant_key.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const SUPPLY = preload("res://scripts/cards/native_awakening_supply.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const RECIPE: String = "patch523:258482"
const TICKET: int = 370562
const BARE: String = "[마법인형 카드] 네메시스"
const COINS: int = 3000000
const MATERIAL_RECIPE: String = "patch523:38344"
const MATERIAL_ID: int = 98454
const RESULT_ID: int = 75194
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: _run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CRAFT_RESULT_523_KEY_FAIL ", label)
	return ok

func finish(skipped: bool = false) -> void:
	print("CRAFT_RESULT_523_KEY_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence, "skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func key523() -> String:
	return SUPPLY.key(SUPPLY.record(TICKET))

## Every bag key of the ticket (bare or 523) with its count.
func ticket_keys(w: Node) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in w.inventory:
		if str(key) == BARE or str(key).begins_with(BARE + " · 원본#"): out[str(key)] = int(w.inventory[key])
	return out

## Receipted supplier quantity under the 523 key (locks ignored).
func proven(w: Node, id: int) -> int:
	var total: int = 0
	for uid: Variant in w.item_instances:
		var owned: Dictionary = SUPPLY.proof(w, str(uid), id)
		if owned.get("ok", false): total += int(owned.quantity)
	return total

func _run() -> void:
	if SOURCE.not_installed():
		print("CRAFT_RESULT_523_KEY SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if not ck(QA.enter_game(w), "actual Main entry"):
		finish(); return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled = false
	if w.death_recovery.blocked(): w.death_recovery.resurrect()
	_audit(w)
	await _craft(w)
	_migration(w)
	await _material(w)
	ck(w.patch523_owner_state_problem.is_empty(), "bag ownership validates at the end: " + str(w.patch523_owner_state_problem))
	w.queue_free()
	await process_frame
	finish()

## ① every output of every recipe the craft window lists.
func _audit(w: Node) -> void:
	var classes: Dictionary = {}
	var bare_523: Array = []
	var unrouted: Array = []
	var own_owner: Dictionary = {}
	var recipes_523: Dictionary = {}
	var listed: int = 0
	var native_rows: int = 0
	for raw: Variant in w.crafting.recipes:
		listed += 1
		var id: String = str(raw)
		if not id.begins_with("patch523:"):
			var local: String = str(w.crafting.recipes[raw].get("result", {}).get("item", ""))
			if EXACT.item_class_id(w, local) > 0 or MIG.supply_twin_id(w, local) > 0: unrouted.append([id, local, "local recipe"])
			classes["local"] = int(classes.get("local", 0)) + 1
			continue
		native_rows += 1
		var recipe: Dictionary = w.patch523_equipment.recipes.get(id, {})
		var outputs: Array = [recipe.get("result", {})] + recipe.get("outcomes", []) + recipe.get("bonus_outputs", [])
		for output: Variant in outputs:
			if not output is Dictionary or output.is_empty() or output.get("empty_result", false): continue
			var item: String = str(output.get("item", ""))
			var sid: int = int(str(output.get("source_id", "0")))
			var kind: String
			if output.get("physical", false): kind = "physical_523_key" if item.contains(" · 원본#") else "physical_other"
			elif output.get("wallet_currency", false) or output.has("inventory_key"): kind = "wallet"
			elif item.contains(" · 원본#"): kind = "523_key"
			else:
				# Is there a distinct 523 key for this ItemClass?
				var other: String = ""
				if sid in SUPPLY.IDS and INVENTORY.coin_wallet(sid).is_empty() and not SUPPLY.record(sid).is_empty(): other = SUPPLY.key(SUPPLY.record(sid))
				var native: Dictionary = w._catalog_item_from_source_id("m523:item:%d" % sid)
				if other.is_empty() and native.get("source_m_native_item") == true and str(native.get("name", "")).contains(" · 원본#"): other = str(native.name)
				if other.is_empty() or other == item:
					kind = "bare_own_owner"
					own_owner[item] = str(w._find_catalog_item_record(item).get("type", ""))
				else:
					kind = "bare_523_item"
					var routed: bool = MIG.supply_twin_id(w, item, {}, sid) == sid or EXACT.item_class_id(w, item, {}, sid) == sid
					bare_523.append([id, item, sid, other, routed])
					if not routed: unrouted.append([id, item, other])
			classes[kind] = int(classes.get(kind, 0)) + 1
			if kind in ["523_key", "physical_523_key", "bare_523_item"]: recipes_523[id] = true
	evidence["audit"] = {"listed":listed, "patch523":native_rows, "outputs":classes, "recipes_with_523_result":recipes_523.size(), "bare_523_results":bare_523, "unrouted":unrouted, "bare_own_owner":own_owner}
	# Floor = the 1,328 crafts the original tables admit without any TWILIGHT
	# approximation (#1472 · craft523_approx_rest_test). The real tables
	# compile 1,379 recipes since the approximation blocks (#1472, 사용자 규칙
	# 2026-12-08) and the item removal (docs/ITEMS523_REMOVAL.md, #1463);
	# 72b2934c records the same 1,379 on the original-only rules model.
	ck(listed >= 1328 and native_rows == listed, "the craft window lists the original recipes (%d/%d)" % [native_rows, listed])
	ck(not bare_523.is_empty() and bare_523.any(func(row: Array) -> bool: return row[0] == RECIPE), "the audit finds %s as a bare-key 523 result: %s" % [RECIPE, JSON.stringify(bare_523)])
	ck(unrouted.is_empty(), "every bare-key 523 result has a 523-key route: " + JSON.stringify(unrouted))
	# Which bare catalog names the supplier rule reads as its items (the load
	# migration moves exactly these): 네메시스 must be one, coins never.
	var twins: Dictionary = {}
	for sid: int in SUPPLY.IDS:
		var row: Dictionary = w._catalog_item_from_source_id("m523:item:%d" % sid)
		var row_name: String = str(row.get("name", ""))
		if MIG.supply_twin_id(w, row_name, {}, sid) == sid: twins[row_name] = SUPPLY.key(SUPPLY.record(sid))
	evidence["supply_twins"] = twins
	ck(twins.get(BARE, "") == key523() and not twins.values().any(func(k: String) -> bool: return k.contains("코인")), "the supplier rule reads %s as #%d and never a coin: %s" % [BARE, TICKET, JSON.stringify(twins)])
	# The bare keys that stay are their own owner's key (no other 523 key exists).
	for item: String in own_owner:
		ck(own_owner[item] == "문양 재료", "%s stays with its own owner (%s)" % [item, own_owner[item]])

## ② the 네메시스 general craft: one ticket under the 523 key.
func _craft(w: Node) -> void:
	var wallet: String = INVENTORY.coin_wallet(3252)
	w.inventory = {}; w.item_instances = {}
	w.inventory[wallet] = COINS
	if not ck(w._save_game(true) == OK, "clean bag save"): return
	var quote: Dictionary = w._craft_quote(RECIPE, 1)
	ck(quote.get("ok", false), "3,000,000 coins in the wallet quote the craft: " + str(quote.get("reason", "")))
	w._patch523_craft_requested(RECIPE, 1)
	for i: int in 3: await process_frame
	var key: String = key523()
	var uid: String = ""
	for raw: Variant in w.item_instances:
		if str(w.item_instances[raw].get("name", "")) == key: uid = str(raw)
	evidence["craft"] = {"keys":ticket_keys(w), "wallet":int(w.inventory.get(wallet, 0)), "proven":proven(w, TICKET), "physical_id":uid, "log":w.crafting_log.back() if not w.crafting_log.is_empty() else {}}
	ck(ticket_keys(w) == {key: 1}, "the craft made one ticket under %s only: %s" % [key, JSON.stringify(ticket_keys(w))])
	ck(int(w.inventory.get(wallet, 0)) == 0, "the craft took 3,000,000 coins from the wallet")
	ck(proven(w, TICKET) == 1 and SUPPLY.available(w, TICKET) == 1, "the ticket carries the supplier's receipt")
	ck(not uid.is_empty() and w.option_awakening.quickslot_item_supported(key, uid, w.item_instances[uid].record), "the ticket's use owner accepts it")
	ck(w.patch523_owner_state_problem.is_empty(), "bag ownership validates after the craft: " + str(w.patch523_owner_state_problem))
	# Reload: the crafted ticket stays on its key (no migration needed).
	w._load_game(true)
	ck(ticket_keys(w) == {key: 1} and proven(w, TICKET) == 1, "the crafted ticket survives a reload: " + JSON.stringify(ticket_keys(w)))
	var used: Dictionary = w.option_awakening.use_source_awakening_item(key)
	evidence["use"] = used
	ck(used.get("ok", false) and ticket_keys(w).is_empty(), "the crafted ticket is used by its owner: " + str(used))

## ③ a craft-material recipe still consumes its 523-key stack: patch523:38344
## takes 변신/마법인형/성물 각성서 조각 · 원본#98454 ×6 (a receipted native
## stack) and gives 영웅 각성서 (각인) · 원본#75194 (the awakening supplier's
## typed key, the owner this change routes 네메시스 to).
func _material(w: Node) -> void:
	var recipe: Dictionary = w.patch523_equipment.recipes.get(MATERIAL_RECIPE, {})
	var inputs: Array = []
	for material: Variant in recipe.get("materials", []): inputs.append([str(material.item), str(material.source_id), int(material.quantity), material.get("physical", false)])
	var result: String = str(recipe.get("result", {}).get("item", ""))
	evidence["material_recipe"] = {"inputs":inputs, "result":result, "adena":recipe.get("adena", 0)}
	if not ck(inputs.size() == 1 and int(inputs[0][1]) == MATERIAL_ID and str(inputs[0][0]).ends_with(" · 원본#%d" % MATERIAL_ID) and result == SUPPLY.key(SUPPLY.record(RESULT_ID)), "%s consumes the 523 key #%d into %s: %s" % [MATERIAL_RECIPE, MATERIAL_ID, result, JSON.stringify(inputs)]): return
	var key: String = str(inputs[0][0])
	var need: int = int(inputs[0][2])
	w.inventory = {}; w.item_instances = {}
	w.gold = 100000000
	var granted: Dictionary = INVENTORY.stage(w, [{"item_class_id":MATERIAL_ID, "amount":need + 2, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog"})
	if not ck(granted.get("ok", false), "the input through the original supply owner: " + str(granted.get("error", ""))): return
	w.inventory = granted.overrides.inventory; w.item_instances = granted.overrides.item_instances
	if not ck(w._save_game(true) == OK, "material bag save"): return
	var before: int = int(w.inventory.get(key, 0))
	var quote: Dictionary = w._craft_quote(MATERIAL_RECIPE, 1)
	ck(quote.get("ok", false), "the recipe quotes from the 523-key stack: " + str(quote.get("reason", "")))
	w._patch523_craft_requested(MATERIAL_RECIPE, 1)
	for i: int in 3: await process_frame
	evidence["material_craft"] = {"before":before, "after":int(w.inventory.get(key, 0)), "receipted_after":receipted(w, key), "result":[result, int(w.inventory.get(result, 0)), proven(w, RESULT_ID)]}
	ck(int(w.inventory.get(key, 0)) == before - need and receipted(w, key) == before - need, "the craft consumed %d of the receipted %s: %s" % [need, key, str(evidence.material_craft)])
	# (A crafted 각성서 is the supplier key's plain crafted count, which the
	# awakening pool spends first: patch523_rules.awakening_pool "plain".)
	ck(int(w.inventory.get(result, 0)) == 1 and result.ends_with(" · 원본#%d" % RESULT_ID), "its result lands on the supplier's 523 key: " + result)
	ck(w.patch523_owner_state_problem.is_empty(), "bag ownership validates after the material craft: " + str(w.patch523_owner_state_problem))

func receipted(w: Node, key: String) -> int:
	var total: int = 0
	for uid: Variant in w.item_instances:
		var entry: Variant = w.item_instances[uid]
		if entry is Dictionary and str(entry.get("name", "")) == key and entry.has(STACK.RECEIPT): total += int(entry.get(STACK.QUANTITY, 0))
	return total

## ④ an older craft's bare-key stack moves on load.
func _migration(w: Node) -> void:
	ck(MIG.supply_twin_id(w, BARE) == TICKET and MIG.native_twin_id(w, BARE) == TICKET and MIG.is_legacy(w, BARE), "the bare key %s is the supplier item #%d" % [BARE, TICKET])
	var key: String = key523()
	w.inventory = {}; w.item_instances = {}
	# One ticket already on the 523 key beside the old bare stack.
	var staged: Dictionary = SUPPLY.stage_grant(SUPPLY.record(TICKET), 1, {}, {"kind":"twilight_debug_catalog"})
	if not ck(staged.get("ok", false), "a 523-key ticket through the supplier"): return
	w.item_instances = staged.item_instances; w.inventory[key] = 1
	w.legacy_item_marker = {"schema":MIG.SCHEMA, "migrated_count":0, "unmatched_count":0, "migrated":[], "unmatched":[], "deleted":[], "backup":""}
	for index: int in w.quickslots.size(): w.quickslots[index] = {}
	if not ck(w._save_game(true) == OK and w.quickslots.size() >= 1, "a clean save to edit"): return
	var path: String = w.save_path()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not ck(data is Dictionary, "readable save"): return
	# Exactly what the general craft wrote before this change: a bare count.
	data.inventory[BARE] = 2
	var slots: Array = data.quickslots
	slots[0] = {"kind":"item", "id":BARE}
	data.quickslots = slots
	var locks: Dictionary = data.ui_preferences.get("item_locks", {}) if data.ui_preferences.get("item_locks") is Dictionary else {}
	locks[BARE] = true
	data.ui_preferences["item_locks"] = locks
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data)); file.close()
	var loaded_sha: String = FileAccess.get_sha256(path)
	w.inventory = {}; w.item_instances = {}
	w._load_game(true)
	evidence["after_load"] = {"keys":ticket_keys(w), "proven":proven(w, TICKET), "quickslot":w.quickslots[0], "locked":w._item_locked(key), "bare_locked":w._item_locked(BARE)}
	ck(ticket_keys(w) == {key: 3}, "the bare stack joins %s: %s" % [key, JSON.stringify(ticket_keys(w))])
	ck(proven(w, TICKET) == 3, "all 3 tickets carry the supplier's receipt (%d)" % proven(w, TICKET))
	ck(str(w.quickslots[0].get("id", "")) == key, "the quickslot follows the item: " + str(w.quickslots[0]))
	ck(w._item_locked(key) and not w._item_locked(BARE), "the lock follows the item")
	var passes: Array = w.legacy_item_marker.get("source_id_twins", []) if w.legacy_item_marker.get("source_id_twins") is Array else []
	var rows: Array = passes.back().get("migrated", []) if not passes.is_empty() else []
	evidence["marker"] = rows
	var rule: String = ""
	for row: Variant in rows:
		if str(row.get("from", "")) == BARE: rule = str(row.get("rule", "")) + "->" + str(row.get("to", ""))
	ck(rule == "awakening_supply_523->" + key, "the save marker records the move: " + rule)
	var backup: String = str(passes.back().get("backup", "")) if not passes.is_empty() else ""
	var backup_path: String = path.get_base_dir().path_join(backup)
	ck(not backup.is_empty() and FileAccess.file_exists(backup_path) and FileAccess.get_sha256(backup_path) == loaded_sha, "the loaded save is kept byte for byte: " + backup)
	ck(w.patch523_owner_state_problem.is_empty(), "bag ownership validates after the move: " + str(w.patch523_owner_state_problem))
	ck(w._save_game(true) == OK, "the moved bag saves")
	var bag: Dictionary = w.inventory.duplicate(true)
	var count: int = passes.size()
	w._load_game(true)
	var again: Array = w.legacy_item_marker.get("source_id_twins", []) if w.legacy_item_marker.get("source_id_twins") is Array else []
	var changed: Dictionary = {}
	for k: Variant in bag.keys() + w.inventory.keys():
		if int(bag.get(k, -1)) != int(w.inventory.get(k, -1)): changed[str(k)] = [bag.get(k, null), w.inventory.get(k, null)]
	evidence["second_load_changed"] = changed
	ck(changed.is_empty() and again.size() == count, "a second load is a no-op (%d -> %d passes, changed %s)" % [count, again.size(), JSON.stringify(changed)])

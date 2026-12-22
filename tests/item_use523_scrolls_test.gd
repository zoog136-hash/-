extends SceneTree
## 주문서 (강화·귀환) 사용 (user report 2026-11-21 "아직 아이템 구현 안 돼서
## 사용 안 되는 거 많아"). The item-use audit (tests/item_use_audit523.gd)
## found every original 523 enchant scroll (무기·갑옷·장신구 마법 주문서 …)
## and 귀환 주문서 obtained from a box, drop or craft refused in the bag:
## "원본 표에 이 아이템의 사용 규칙이 없거나 … 보관용". Those receipted
## stacks have no native rule, while the name-keyed owner that the 523 shop's
## plain stacks use (World._scroll_kind → enhancement window, regional_return
## → 귀환) does. The receipted stack is now handed to the plain stack
## (ledger: remaining units discarded with TWILIGHT_plain_stack_handoff) and
## that owner runs.
## Since the native enhancement owner (World._open_owned_native_enhancement) an
## enchant scroll keeps its physical receipt: opening the window converts
## nothing and a roll debits that stack. Only 귀환 is still handed over.
## Without the pinned 523 tables only the ledger rule runs. With them every
## scroll of the kind is checked for its owner; with --runtime each one is
## used from the bag (and an enchant scroll enhances a +0 target) in Main. A
## scroll whose original group or stage does not fit a +0 target is refused and
## kept, and then used on an item and stage of its own original group.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const RUNTIME = preload("res://scripts/loot/retired_runtime_items523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const RETURN = preload("res://scripts/quickslots/regional_return.gd")
## Original ItemCategory IDs of ScrollEnchant (52) / ScrollTeleport (5).
const CATEGORIES = [52, 5]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)

func _initialize() -> void: call_deferred("run")

func rules() -> void:
	var owned: Dictionary = {"receipt":{"granted_quantity":5},"used":1,"remaining":4}
	var row: Dictionary = STACK.ledger_row(owned, 1, 0, 4, "TWILIGHT_plain_stack_handoff")
	check(row == {"receipt":{"granted_quantity":5},"used_quantity":1,"remaining_quantity":0,"discarded_quantity":4,"discard_reason":"TWILIGHT_plain_stack_handoff"}, "a handoff keeps used units and discards the remaining ones")
	check(STACK.ledger_row(owned, 1, 0, 4).discard_reason == "TWILIGHT_existing_ground_lifetime", "the ground lifetime row is unchanged")
	check(STACK.DISCARD_REASONS.has("TWILIGHT_plain_stack_handoff") and STACK.DISCARD_REASONS.has("TWILIGHT_existing_ground_lifetime"), "both discard reasons are accepted by the ledger check")
	var text: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	check(text.contains("if effect.is_empty() and plain_owner(world,item_name,record):") and text.find("plain_owner(world,item_name,record)") < text.find('supply_profile(record).get("kind")=="storage":return _failure('), "the plain owner runs before the storage refusal")

func targets(world: Node) -> Dictionary:
	# +0 targets of each enhancement kind, from the original table.
	var found: Dictionary = {}
	for id: int in [27, 248, 249, 230, 349, 378, 287, 290, 374]:
		var record: Dictionary = D.variant_item(D.definition_id(str(id)).get("native_record", {}), 1)
		if record.is_empty(): continue
		var kind: String = str(world._enhancement_kind_for_record(record))
		if not kind.is_empty() and not found.has(kind): found[kind] = id
	return found

func scroll_ids() -> Array:
	var ids: Array = []
	for row: Dictionary in SOURCE.rows("ItemClass"):
		if row.get("TestItem", true) != false or int(row.get("ID", 0)) <= 0: continue
		if int(row.get("CategoryID", 0)) not in CATEGORIES: continue
		ids.append(int(row.ID))
	return ids

## Equipment and stages an enchant scroll is for, from the original tables:
## its scroll groups -> probability groups -> equipment groups and stages.
var equipment_by_group: Dictionary = {}
func bonus_values(id: int, types: Array) -> Array:
	var values: Array = []
	for link: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		var type: int = int(bonus.get("BonusTypeID", 0))
		if type in types and (type != 8352 or int(bonus.get("BonusApplicationTargetID", 0)) == 1): values.append(int(bonus.Value))
	return values

func fitting_targets(scroll_id: int) -> Array:
	if equipment_by_group.is_empty():
		var bonus_group: Dictionary = {}
		for bonus: Dictionary in SOURCE.rows("Bonus"):
			if int(bonus.get("BonusTypeID", 0)) == 2032: bonus_group[int(bonus.ID)] = int(bonus.Value)
		for link: Dictionary in SOURCE.rows("ItemBonus"):
			var group: int = int(bonus_group.get(int(link.BonusID), 0))
			if group <= 0: continue
			if not equipment_by_group.has(group): equipment_by_group[group] = []
			equipment_by_group[group].append(int(link.ItemClassID))
	var scroll_groups: Array = bonus_values(scroll_id, [2022, 8352])
	var found: Array = []
	for mapping: Dictionary in SOURCE.rows("ItemEnchantScrollGroupMapping"):
		if int(mapping.ItemEnchantScrollGroupID) not in scroll_groups: continue
		var probability: int = int(mapping.ItemEnchantProbabilityGroupID)
		var levels: Array = []
		for row: Dictionary in SOURCE.rows("ItemEnchantProbabilityView"):
			if int(row.ItemEnchantProbabilityGroupID) == probability and int(row.ServerLimitSetID) == 0 and int(row.EnchantLevel) not in levels: levels.append(int(row.EnchantLevel))
		levels.sort()
		if levels.is_empty(): continue
		for equip: Dictionary in SOURCE.rows("ItemEnchantEquipGroupMapping"):
			if int(equip.ItemEnchantProbabilityGroupID) != probability: continue
			var items: Array = equipment_by_group.get(int(equip.ItemEnchantEquipGroupID), [])
			for item_id: int in items.slice(0, 40): found.append({"id":item_id, "levels":levels})
	return found

var baseline: Dictionary = {}
func stage(world: Node, grants: Array) -> bool:
	var staged: Dictionary = INV.stage(world, grants, {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not staged.get("ok", false) or world._save_game(true, staged.overrides) != OK: return false
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	return true

func key_for(world: Node, id: int) -> String:
	for key: Variant in world.inventory:
		if str(key).ends_with("#" + str(id)) or str(world._find_catalog_item_record(str(key)).get("source_item_class_id", 0)) == str(id): return str(key)
	return ""

func close_windows(world: Node) -> void:
	# The result screen only presents the rolled result; close it for the next scroll.
	var reveal: Variant = world.hud.get("enhancement_reveal")
	if is_instance_valid(reveal):
		var layer: Node = (reveal as Node).get_parent() if (reveal as Node).get_parent() is CanvasLayer else reveal
		world.hud.set("enhancement_reveal", null)
		layer.get_parent().remove_child(layer); layer.queue_free()
	world.hud._close_workspace() # also the original enchant window and its presentation
	world.hud.active_section = ""

func instance_of(world: Node, id: int) -> String:
	for uid: Variant in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id: return str(uid)
	return ""

## The scroll's receipted stack and the target after opening and one attempt.
func enchant(world: Node, id: int, target_id: int, level: int, cost: int = 1) -> Dictionary:
	var out: Dictionary = {"target":target_id,"level":level}
	var scroll_uid: String = instance_of(world, id)
	var target_uid: String = instance_of(world, target_id)
	if scroll_uid.is_empty() or target_uid.is_empty(): return out
	var name: String = str(world.item_instances[scroll_uid].name)
	var target_name: String = str(world.item_instances[target_uid].name)
	world.item_instances[target_uid]["level"] = level
	world.gold = 100000000
	world.hud.message_label.text = ""
	world._on_inventory_item_activated(name)
	out["message"] = world.hud.message_label.text
	out["window"] = world.hud.active_section in ["enhance","patch523_equipment"]
	var opened: Dictionary = STACK.proof(world, scroll_uid)
	out["receipt_kept"] = int(opened.get("used", -1)) == 0 and int(opened.get("remaining", -1)) == cost + 1
	world._attempt_enhancement(name, target_name + "@@@" + target_uid)
	out["after"] = world.hud.message_label.text
	out["left"] = int(world.inventory.get(name, 0))
	var rolled: Dictionary = STACK.proof(world, scroll_uid)
	out["debited"] = int(rolled.get("used", -1)) == cost and int(rolled.get("remaining", -1)) == 1
	out["untouched"] = rolled == opened and int(world.item_instances.get(target_uid, {}).get("level", -1)) == level and world.gold == 100000000
	close_windows(world)
	return out

func use_scroll(world: Node, id: int, target_ids: Dictionary) -> Dictionary:
	world.inventory = {}; world.item_instances = {}; world.item_use_cooldowns = {}
	for slot: String in world.equipped_items.keys(): world.equipped_items.erase(slot)
	world.consumable_service.import_state(baseline.duplicate(true))
	world._save_game(true)
	# No travel lock from the map entry (portal cooldown, auto hunting).
	world.portal_cooldown = 0.0; world.player.auto_enabled = false; world.player.movement_locked = false
	world.hud.message_label.text = ""
	var record: Dictionary = D.variant_item(D.definition_id(str(id)).get("native_record", {}), 1)
	if record.is_empty(): return {"ok":false,"reason":"no record"}
	var name: String = str(record.name)
	var kind: String = str(world._scroll_kind(name))
	var grants: Array = [{"item_class_id":id,"amount":2,"bless_raw":1,"enchant":0}]
	var target_kind: String = kind
	if kind == "source":
		for candidate: String in ["weapon","armor","accessory"]:
			if target_ids.has(candidate): target_kind = candidate; break
	if not kind.is_empty() and target_ids.has(target_kind): grants.append({"item_class_id":int(target_ids[target_kind]),"amount":1,"bless_raw":1,"enchant":0})
	if not stage(world, grants): return {"ok":false,"reason":"stage"}
	var outcome: Dictionary = {"name":name,"kind":kind}
	if kind.is_empty():
		# A return needs the original Aden play mode (user rule 2026-12-08), and
		# the return before this one loads its Land.
		await QA.wait_for_aden_source(self, world)
		world._on_inventory_item_activated(name)
		var message: String = world.hud.message_label.text
		outcome["message"] = message
		var handed: bool = true
		for entry: Variant in world.item_instances.values():
			if entry is Dictionary and entry.get("name") == name and entry.has(STACK.RECEIPT): handed = false
		# One scroll is read: a return (an infinite one keeps its count) or the
		# scroll's own region rule (잊혀진 귀환 주문서).
		outcome["left"] = int(world.inventory.get(name, 0))
		outcome["ok"] = handed and (outcome.left == 1 or message.contains("귀환했습니다") or message.contains("에서만 사용할 수 있습니다"))
		close_windows(world)
	else:
		var tried: Dictionary = enchant(world, id, int(target_ids.get(target_kind, 0)), 0)
		outcome["tried"] = tried
		outcome["ok"] = tried.get("window", false) and tried.get("receipt_kept", false) and tried.get("left") == 1 and tried.get("debited", false)
		# A scroll of another stage or scroll group (장인의 주문서, 갑옷 …) opens
		# no window, is refused by its own original rule and is kept whole.
		var after: String = str(tried.get("after", ""))
		var refused: bool = tried.get("left") == 2 and tried.get("receipt_kept", false) and tried.get("untouched", false) and not tried.get("window", true) \
			and str(tried.get("message", "")) == "이 주문서에 맞는 보유 장비와 강화 단계가 없습니다" and (after.begins_with("원본 강화 확률 확인 불가") or after.begins_with("원본 장비·주문서 그룹"))
		if refused:
			outcome["rule_refusal"] = true
			# The same scroll works on an item and stage of its own group.
			var fitted: Dictionary = use_fitting(world, id, name)
			outcome["fitted"] = fitted
			outcome["ok"] = fitted.get("window", false) and fitted.get("receipt_kept", false) and fitted.get("left") == 1 and fitted.get("debited", false)
	outcome["problem"] = str(world.patch523_owner_state_problem)
	world.patch523_owner_state_problem = ""
	return outcome

func use_fitting(world: Node, id: int, name: String) -> Dictionary:
	var scroll: Dictionary = D.variant_item(D.definition_id(str(id)).get("native_record", {}), 1)
	var candidates: Array = fitting_targets(id)
	for candidate: Dictionary in candidates:
		var record: Dictionary = D.variant_item(D.definition_id(str(candidate.id)).get("native_record", {}), 1)
		if record.is_empty(): continue
		for level: int in candidate.levels:
			var rule: Dictionary = world._source_enhancement_rule(record, level, world._scroll_mode(name), name, {}, scroll)
			if float(rule.get("success", 0.0)) <= 0.0: continue
			world.inventory = {}; world.item_instances = {}
			world.consumable_service.import_state(baseline.duplicate(true))
			# Some scrolls are spent several at a time (original cost row).
			var cost: int = int(rule.get("count", 1))
			if not stage(world, [{"item_class_id":id,"amount":cost + 1,"bless_raw":1,"enchant":0},{"item_class_id":int(candidate.id),"amount":1,"bless_raw":1,"enchant":0}]): break
			return enchant(world, id, int(candidate.id), level, cost)
	return {"reason":"no fitting equipment among %d" % candidates.size()}

func runtime(ids: Array) -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	var save_path: String = world.save_path()
	var had_save: bool = FileAccess.file_exists(save_path)
	var original_save: PackedByteArray = FileAccess.get_file_as_bytes(save_path) if had_save else PackedByteArray()
	world.field_population.set_process(false); world.player.set_physics_process(false)
	world._clear_monsters(); world._clear_drops()
	world.level = 85
	baseline = world.consumable_service.export_state()
	var target_ids: Dictionary = targets(world)
	evidence["targets"] = target_ids
	var used: Dictionary = {}; var refused: Dictionary = {}
	var skipped: Dictionary = {}
	var returns: Dictionary = {}
	for id: Variant in ids:
		var name: String = str(D.variant_item(D.definition_id(str(id)).get("native_record", {}), 1).get("name", ""))
		if not STACK.plain_owner(world, name, world._find_catalog_item_record(name)):
			var why: String = "no_record" if name.is_empty() else ("removed" if RUNTIME.item(id) else "other_owner")
			if not skipped.has(why): skipped[why] = []
			skipped[why].append(id)
			continue
		var outcome: Dictionary = await use_scroll(world, int(id), target_ids)
		if str(outcome.get("kind", "")).is_empty(): returns[str(id)] = {"left":outcome.get("left"),"message":outcome.get("message")}
		if outcome.get("ok", false) and str(outcome.get("problem","")).is_empty(): used[str(id)] = "fitted" if outcome.get("rule_refusal", false) else outcome.get("kind","return")
		else: refused[str(id)] = outcome
	check(refused.is_empty(), "every enchant/return scroll is used from the bag: " + JSON.stringify(refused).left(6000))
	check(used.size() >= 20, "the original enchant and return scrolls were used")
	var fitted: int = 0
	for key: String in used:
		if used[key] == "fitted": fitted += 1
	evidence["runtime"] = {"used":used.size(),"used_on_fitting_stage":fitted,"refused":refused.size()}
	evidence["skipped"] = {"no_record":skipped.get("no_record",[]).size(),"removed":skipped.get("removed",[]).size(),"other_owner":skipped.get("other_owner",[])}
	evidence["used_ids"] = used
	evidence["returns"] = returns
	check(fitted >= 15 and used.size() - fitted - returns.size() >= 2 and returns.size() == 4, "enchant scrolls on +0, on their own stage and the four return scrolls were covered: %d %d %d" % [used.size() - fitted - returns.size(), fitted, returns.size()])
	world.queue_free()
	await process_frame
	if had_save:
		var file := FileAccess.open(save_path, FileAccess.WRITE)
		if file != null: file.store_buffer(original_save); file.close()
	elif FileAccess.file_exists(save_path): DirAccess.remove_absolute(save_path)

func run() -> void:
	rules()
	if not SOURCE.not_installed():
		var ids: Array = scroll_ids()
		evidence["scrolls"] = ids.size()
		check(ids.size() > 0, "original enchant/teleport scrolls are listed")
		if "--runtime" in OS.get_cmdline_user_args(): await runtime(ids)
	print("ITEM_USE523_SCROLLS_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed() and "--runtime" in OS.get_cmdline_user_args(), "original enchant/teleport scrolls and their runtime", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)

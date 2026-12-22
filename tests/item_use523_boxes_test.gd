extends SceneTree
## 상자·선택상자 사용 (user report 2026-11-21 "아직 아이템 구현 안 돼서 사용
## 안 되는 거 많아"). The item-use audit (tests/item_use_audit523.gd) found
## every original 523 LuckyBag / SelectReward box silent in the bag: the
## events window owner (unconfirmed523.try_use) claimed all owned category
## 78/10381 items before the native box owner, and a selection box only
## printed "원본 UI에서 보상을 선택하세요" because World never opened the
## selection window. Now a box with a native use rule opens from the bag and
## a selection box opens patch523_reward_choice; UIShowFilter (a 0/1 display
## flag) no longer blocks a selection box.
## Without the pinned 523 tables only the projection rule runs. With them
## every box of the kind is checked for its route; with --runtime boxes are
## opened from the bag in actual Main (all of them with --all, else up to
## --per of each kind; --from/--to split --all across runs).
## Boxes the game no longer supplies are not opened: "(이벤트)" labels (user
## decision 2026-12-02, #1139, item_label_exclusions523.gd) and dated-deletion
## / 공성 items (2026-12-08/10, removed_items523.gd, docs/ITEMS523_REMOVAL.md).
## Their refusal by that rule is checked on their own sample instead. A box
## still supplied whose reward pool has such an item stays closed and kept
## (#1139: "상자 보존"; a random pool never drops or renormalizes a reward).
const PROJECTION = preload("res://scripts/loot/current523_native_item_projection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const LABELS = preload("res://scripts/ui/source523_item_identity.gd")
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const USE = preload("res://scripts/loot/patch523_item_use.gd")
const BOX_KINDS = ["guaranteed_bag","source_weighted_bag","mixed_rewards_bag","source_selectable_reward","source_selectable_bag"]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)

func _initialize() -> void: call_deferred("run")

func arg(name: String, fallback: String) -> String:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--" + name + "="): return raw.trim_prefix("--" + name + "=")
	return fallback

func rules() -> void:
	var row: Dictionary = {"ID":1.0,"IsPossession":false,"bonus_type":{"Name":"UIShowFilter"},"unit":{"Name":"Value"},"bonus":{"ID":2.0,"BonusApplicationTypeID":0.0,"BonusApplicationTargetID":0.0,"Value":1.0}}
	var reference: Dictionary = {"ID":3.0,"IsPossession":false,"bonus_type":{"Name":"SelectRewardClassID"},"unit":{"Name":"RewardID"},"bonus":{"ID":4.0,"BonusApplicationTypeID":0.0,"BonusApplicationTargetID":0.0,"Value":9.0}}
	var item: Dictionary = {"ID":9.0,"TargettingTypeID":1.0,"ServiceRegionCode":""}
	var category: Dictionary = {"IsConsumable":true}
	var allowed: Dictionary = PROJECTION.consume_metadata([reference,row],item,category,{"SelectRewardClassID":"RewardID","UIShowFilter":"Value"},false)
	check(allowed.blocked_reasons.is_empty(), "a selection box's UIShowFilter display flag is accepted")
	var other: Dictionary = PROJECTION.consume_metadata([reference,row],item,category,{"SelectRewardClassID":"RewardID"},false)
	check(other.blocked_reasons.has("unsupported_item_bonus:UIShowFilter"), "outside selection boxes the flag rule is unchanged")
	var text: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_item_projection.gd")
	check(text.contains('{"SelectRewardClassID":"RewardID","UIShowFilter":"Value"}'), "selectable_reward passes UIShowFilter as a display flag")
	var world_text: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world_text.contains('native_stack.get("requires_original_selection",false) and consumable_service.open_owned_original_selection(item_name,native_stack)'), "the bag opens the selection window for a selection box")
	var events_text: String = FileAccess.get_file_as_string("res://scripts/unconfirmed523/runtime.gd")
	check(events_text.contains('in ["bag","selection"]: return false'), "the events owner leaves native boxes to the bag")

func box_ids() -> Dictionary:
	var by_kind: Dictionary = {}
	for row: Dictionary in SOURCE.rows("ItemClass"):
		if row.get("TestItem", true) != false or int(row.get("ID", 0)) <= 0: continue
		var summary: Dictionary = D.definition_id(str(int(row.ID)))
		if summary.is_empty(): continue
		var record: Dictionary = D.variant_item(summary.get("native_record", {}), 1)
		var spec: Dictionary = FIELDS.full(record).get("source_use_spec", {}) if not record.is_empty() else {}
		if str(spec.get("kind", "")) not in BOX_KINDS: continue
		var key: String = str(spec.kind) + ":" + str(spec.get("activation_status", ""))
		if not by_kind.has(key): by_kind[key] = []
		by_kind[key].append({"id":int(row.ID),"category":int(row.get("CategoryID",0)),"profile":str(STACK.profile(record).get("kind","")),"removed_rewards":removed_rewards(spec),"highest":int(row.get("LevelLimitMax",0))})
	return by_kind

## The classes of each reward the box must give but the game removed. A
## selection box only leaves a removed choice out of its window.
func removed_rewards(spec: Dictionary) -> Array:
	var classes: Array = []
	var selectable: bool = str(spec.kind).begins_with("source_selectable")
	for reward: Dictionary in spec.get("fixed_rewards" if selectable else "rewards", []):
		if reward.get("entity_type_id") == 0 and int(reward.get("probability_raw", 0)) <= 0: continue
		var id: int = int(reward.get("item_class_id", 0))
		var labelled: bool = RETIRED.DISPLAY_IDS.item(id) or RETIRED.DISPLAY_IDS.item(reward.get("approx_substituted_from"))
		if labelled or (not reward.has("approx_card") and (RETIRED.item(id) or RETIRED.item(PERIOD.canonical(id)))): classes.append(reward.get("class_ids", []))
	return classes

func table(by_kind: Dictionary) -> void:
	var counts: Dictionary = {}
	for key: String in by_kind:
		counts[key] = by_kind[key].size()
		if not key.ends_with(":unrestricted"): continue
		var wrong: Array = []
		for entry: Dictionary in by_kind[key]:
			var expected: String = "selection" if key.begins_with("source_selectable") else "bag"
			if entry.profile != expected: wrong.append(entry.id)
		check(wrong.is_empty(), "every usable %s box has the native %s use owner: %s" % [key, "selection" if key.begins_with("source_selectable") else "bag", str(wrong.slice(0, 10))])
	evidence["boxes"] = counts

## The original label that documents why the game removed this item.
func removal_reason(id: int) -> String:
	if RETIRED.DISPLAY_IDS.item(id): return "label" if RETIRED.display_name(LABELS.original_name(id)) else ""
	var text: String = RETIRED.MARKET._item_text(id)
	if not RETIRED.REMOVED.item(id) or RETIRED.MARKET.kept_now(id): return ""
	if text.contains("삭제"): return "dated"
	return "siege" if text.contains("[공성전]") or text.contains("공성 포인트") else ""

## A removed box: no grant, and a stack an old save still holds
## ("이름 · 원본#ID") is refused with the same sentence and kept.
func removed_box(world: Node, id: int) -> Dictionary:
	world.inventory = {}; world.item_instances = {}; world.item_use_cooldowns = {}
	var grant: Dictionary = {"item_class_id":id,"amount":2,"bless_raw":1,"enchant":0}
	var supplied: bool = INV.quote_grant(world, grant).get("error") != RETIRED.REASON or INV.commit(world, [grant], {"kind":"twilight_debug_catalog"}) or not world.inventory.is_empty()
	var held: String = LABELS.original_name(id) + " · 원본#%d" % id
	world.inventory = {held: 2}
	world.hud.message_label.text = ""
	world._on_inventory_item_activated(held)
	var message: String = world.hud.message_label.text
	var kept: bool = world.inventory == {held: 2} and not world.hud.has_meta("patch523_reward_choice")
	var reason: String = removal_reason(id)
	return {"ok":not supplied and kept and message == RETIRED.REASON and reason != "","reason":reason,"supplied":supplied,"kept":kept,"message":message}

func use_box(world: Node, id: int) -> Dictionary:
	world.inventory = {}; world.item_instances = {}; world.item_use_cooldowns = {}
	world.consumable_service.import_state(baseline.duplicate(true))
	world.level = 85
	var staged: Dictionary = INV.stage(world, [{"item_class_id":id,"amount":2,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not staged.get("ok", false): return {"ok":false,"reason":"stage:" + str(staged.get("error",""))}
	if world._save_game(true, staged.overrides) != OK: return {"ok":false,"reason":"save"}
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	var name: String = ""
	for key: Variant in world.inventory: name = str(key)
	world.hud.message_label.text = ""
	# An original LevelLimitMax below 85 (실렌의 장비 상자: 74) refuses the box
	# at 85; it opens at its own highest level.
	var highest: int = int(SOURCE.row("ItemClass", id).get("LevelLimitMax", 0))
	if highest > 0 and highest < world.level:
		world._on_inventory_item_activated(name)
		if int(world.inventory.get(name, 0)) != 2 or not world.hud.message_label.text.contains("레벨"): return {"ok":false,"reason":"level limit","message":world.hud.message_label.text}
		level_refused += 1
		world.level = highest
		world.hud.message_label.text = ""
	world._on_inventory_item_activated(name)
	var message: String = world.hud.message_label.text
	var choice: Variant = world.hud.get_meta("patch523_reward_choice") if world.hud.has_meta("patch523_reward_choice") else null
	var chosen: bool = false
	if is_instance_valid(choice):
		var rows: Array = choice.call("original_rows")
		if not rows.is_empty(): chosen = bool(choice.call("claim_entity", int(rows[0].entity_id)))
		if is_instance_valid(choice): choice.free()
		if world.hud.has_meta("patch523_reward_choice"): world.hud.remove_meta("patch523_reward_choice")
	var left: int = int(world.inventory.get(name, 0))
	var rewards: int = 0
	for key: Variant in world.inventory:
		if str(key) != name: rewards += int(world.inventory[key])
	var problem: String = str(world.patch523_owner_state_problem)
	world.patch523_owner_state_problem = ""
	return {"ok":left == 1,"left":left,"rewards":rewards,"chosen":chosen,"message":message if message != "" else world.hud.message_label.text,"problem":problem}

func supply_quotes(world: Node) -> void:
	var inventory: Dictionary = world.inventory.duplicate(true)
	var instances: Dictionary = world.item_instances.duplicate(true)
	var gold: int = world.gold
	var roll: int = world.rng.state
	for id: int in [26, 233, 2802, 3631, 75184, 117304, 117544]:
		var grant := {"item_class_id":id,"amount":2,"bless_raw":1,"enchant":0}
		var staged: Dictionary = INV.stage(world,[grant],{"kind":"box_quote_regression"})
		check(staged.get("ok",false) and INV.quote_grant(world,grant) == {"ok":true},
			"preflight and issuance agree for original reward #%d: %s" % [id,str(staged.get("error",""))])
	for grant: Dictionary in [
		{"item_class_id":2802,"amount":65537,"bless_raw":1,"enchant":0},
		{"item_class_id":233,"amount":1.5,"bless_raw":1,"enchant":0},
		{"item_class_id":3631,"amount":1,"bless_raw":2,"enchant":0},
		{"item_class_id":117304,"amount":1,"bless_raw":2,"enchant":0},
		{"item_class_id":117544,"amount":1,"bless_raw":1,"enchant":1},
		{"item_class_id":0,"amount":1,"bless_raw":1,"enchant":0},
	]:
		var staged: Dictionary = INV.stage(world,[grant],{"kind":"box_quote_regression"})
		check(not staged.get("ok",true) and INV.quote_grant(world,grant) == staged,
			"preflight preserves the grant denial: %s" % str(grant))
	check(world.inventory == inventory and world.item_instances == instances and world.gold == gold and world.rng.state == roll,
		"preflight does not change bag, ownership, gold or gameplay RNG")

var baseline: Dictionary = {}
var level_refused: int = 0
func runtime(by_kind: Dictionary) -> void:
	var save_path: String = ""
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	save_path = world.save_path()
	var had_save: bool = FileAccess.file_exists(save_path)
	var original_save: PackedByteArray = FileAccess.get_file_as_bytes(save_path) if had_save else PackedByteArray()
	world.field_population.set_process(false); world.player.set_physics_process(false)
	world._clear_monsters(); world._clear_drops()
	world.level = 85
	supply_quotes(world)
	baseline = world.consumable_service.export_state()
	var all: bool = "--all" in OS.get_cmdline_user_args()
	var per: int = int(arg("per", "6"))
	var ids: Array = []
	var kinds: Dictionary = {}
	var groups: Dictionary = {}
	var closed: Dictionary = {}
	var class_id: int = STACK.current_class(world)
	for key: String in by_kind:
		if not key.ends_with(":unrestricted"): continue
		# Supplied and removed boxes are sampled apart, so removals never thin
		# out the opened ones.
		var supplied: Array = []; var emptied: Array = []; var removed: Array = []
		for entry: Dictionary in by_kind[key]:
			if RETIRED.item(entry.id): removed.append(entry)
			elif entry.removed_rewards.any(func(classes: Array) -> bool: return USE.class_matches(classes, class_id)):
				emptied.append(entry); closed[entry.id] = true
			else: supplied.append(entry)
		check(supplied.size() >= per, "enough %s boxes are still supplied: %d" % [key, supplied.size()])
		groups[key] = {"supplied":supplied.size(),"with_removed_reward":emptied.size(),"removed":removed.size()}
		for list: Array in [supplied, emptied, removed]:
			var count: int = list.size() if all else mini(per, list.size())
			for index: int in range(count):
				var id: int = int(list[index * list.size() / count].id)
				ids.append(id); kinds[id] = key
		# And one box per kind that its original highest level closes at 85.
		var limited: Array = supplied.filter(func(entry: Dictionary) -> bool: return entry.highest > 0 and entry.highest < 85 and entry.id not in ids)
		if not limited.is_empty(): ids.append(limited[0].id); kinds[limited[0].id] = key
	ids.sort()
	var from: int = int(arg("from", "0")); var to: int = mini(int(arg("to", str(ids.size()))), ids.size())
	var opened: int = 0
	var refused: Dictionary = {}
	var opened_kinds: Dictionary = {}
	var removals: Dictionary = {}
	var removal_errors: Dictionary = {}
	var kept_closed: int = 0
	var closed_errors: Dictionary = {}
	for index: int in range(from, to):
		var id: int = int(ids[index])
		if RETIRED.item(id):
			var refusal: Dictionary = removed_box(world, id)
			if refusal.ok: removals[refusal.reason] = int(removals.get(refusal.reason, 0)) + 1
			else: removal_errors[str(id)] = refusal
			continue
		var outcome: Dictionary = use_box(world, id)
		if closed.has(id):
			if outcome.get("left", 0) == 2 and outcome.get("rewards", 0) == 0 and str(outcome.message).begins_with(RETIRED.REASON): kept_closed += 1
			else: closed_errors[str(id)] = outcome
			continue
		if outcome.ok:
			opened += 1
			opened_kinds[kinds[id]] = int(opened_kinds.get(kinds[id], 0)) + 1
		else: refused[str(id)] = outcome
	check(removal_errors.is_empty(), "every removed box is refused for its documented reason and kept: " + JSON.stringify(removal_errors).left(1500))
	check(closed_errors.is_empty(), "a box with a removed reward says so, is kept and gives nothing: " + JSON.stringify(closed_errors).left(1500))
	if from == 0 and to == ids.size():
		check(kept_closed > 0 and level_refused > 0, "closed boxes and an original level limit are covered: %d, %d" % [kept_closed, level_refused])
		check(removals.get("label", 0) > 0 and removals.get("dated", 0) > 0, "both removal decisions are covered: " + JSON.stringify(removals))
		for key: String in by_kind:
			if key.ends_with(":unrestricted"): check(int(opened_kinds.get(key, 0)) > 0, "a supplied %s box is opened" % key)
	# A box whose class has no reward for the knight is refused by its own
	# original class rule; every other refusal is a failure.
	var other: Dictionary = {}
	for key: String in refused:
		if not str(refused[key].get("message","")).contains("직업"): other[key] = refused[key]
	check(other.is_empty(), "every opened box consumes one and grants its rewards: " + JSON.stringify(other).left(1500))
	evidence["runtime"] = {"tried":to - from,"opened":opened,"opened_kinds":opened_kinds,"groups":groups,"removed":removals,"kept_closed":kept_closed,"level_refused_first":level_refused,"class_refused":refused.size() - other.size(),"range":[from, to],"total":ids.size()}
	world.queue_free()
	await process_frame
	if had_save:
		var file := FileAccess.open(save_path, FileAccess.WRITE)
		if file != null: file.store_buffer(original_save); file.close()
	elif FileAccess.file_exists(save_path): DirAccess.remove_absolute(save_path)

func run() -> void:
	rules()
	if not SOURCE.not_installed():
		var by_kind: Dictionary = box_ids()
		table(by_kind)
		if "--runtime" in OS.get_cmdline_user_args(): await runtime(by_kind)
	print("ITEM_USE523_BOXES_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed() and "--runtime" in OS.get_cmdline_user_args(), "original box tables and runtime", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## A held title (ItemBonus ItemPossessionAppellationID) whose original buff is a
## PvP reduction ignore, a Stun resistance, HP, ranged evasion or a blessing
## saving showed its name but gave none of them: the rows went to `unmapped`
## although world._active_item_buff_total's readers exist. Actual Main with the
## original pack: hold real emblems, exchange real hits, save and reopen.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const POSSESSION = preload("res://scripts/loot/item_possession523.gd")
const VIEW = preload("res://scripts/ui/original_ui/source_main_character_view.gd")
const TwilightAiUser = preload("res://scripts/ai_users/ai_user_actor.gd")
## original row -> [buff key, divisor, live items that hold it]
const ROWS: Dictionary = {
	"PiercePVPDamageReduction:0:0":["pvp_reduction_ignore", 1, 33], "SpecialResistance:2:6":["stun_resistance", 10000, 4],
	"HPPlus:0:0":["hp_flat", 1, 13], "RangeEvasion:0:0":["ranged_evasion", 1, 26], "EinasadSavingPercent:0:0":["ain_saving_pct", 10000, 10]}
const RAW := 100000
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var actor: TwilightAiUser
var npc: TwilightMonster
## buff key -> [{id, title, live}]; live = the item can still be received
var holders: Dictionary = {}
var pack_ran: bool = false

class OpenField extends PlayableField:
	func _init() -> void:
		bounds = Rect2(0, 0, 4000, 4000)
		data = {"map_id":"item_appellation_test", "map_name":"검증 필드"}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p)
	func point_clear(_p: Vector2, _padding: float = 24.0) -> bool: return true
	func is_safe(_p: Vector2) -> bool: return false
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true
	func path(_from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([to])
	func region_at(_p: Vector2) -> Dictionary: return {"id":"field", "type":"combat"}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ITEM_APPELLATION_EFFECTS_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func enter() -> bool:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(6)
	if not check(QA.enter_game(world), "character ready"): return false
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	return true

func run() -> void:
	if PRESENCE.definitions():
		if await enter():
			pack_ran = true
			original_rows()
			opponents()
			for key: String in holders: hold(key)
			var kept: Dictionary = one_title()
			world.queue_free()
			await frames(6)
			if await enter(): reopened(kept)
		if is_instance_valid(world): world.queue_free()
		await frames()
	print("ITEM_APPELLATION_EFFECTS_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "held titles on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Every non-test item with a title: the five rows arrive in their original
## unit, and no item gives the same number a second time as a carry row.
func original_rows() -> void:
	var counts: Dictionary = {}
	var union: Dictionary = {}
	var left: Dictionary = {}
	for row: Array in ROWS.values(): holders[row[0]] = []
	for link: Dictionary in SOURCE.rows("ItemBonus"):
		var named: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		if str(SOURCE.row("BonusType", int(named.get("BonusTypeID", 0))).get("Name", "")) != "ItemPossessionAppellationID": continue
		var id: int = int(link.ItemClassID)
		if SOURCE.row("ItemClass", id).get("TestItem") != false: continue
		var title: Dictionary = world.item_appellation523.title(int(named.Value))
		if title.is_empty(): continue
		for kind: String in title.unmapped: left[kind] = true
		var expected: Dictionary = {}
		for source: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", int(title.buff_id)):
			var bonus: Dictionary = SOURCE.row("Bonus", int(source.BonusID))
			var spec: Array = ROWS.get("%s:%d:%d" % [SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name, int(bonus.BonusApplicationTypeID), int(bonus.BonusApplicationTargetID)], [])
			if not spec.is_empty(): expected[spec[0]] = float(expected.get(spec[0], 0.0)) + float(bonus.Value) / float(spec[1])
		if expected.is_empty(): continue
		union[id] = true
		var carried: Dictionary = POSSESSION.carry_rows(id)
		for key: String in expected:
			counts[key] = int(counts.get(key, 0)) + 1
			check(is_equal_approx(float(title.values.get(key, 0)), float(expected[key])), "#%d %s %s: %s of %s" % [id, title.name, key, title.values.get(key, 0), expected[key]])
			check(not carried.has(key), "#%d gives %s only through its title" % [id, key])
			holders[key].append({"id":id, "title":title, "live":not RETIRED.item(id)})
	for row: Array in ROWS.values(): check(int(counts.get(row[0], 0)) == int(row[2]), "original items of %s: %s" % [row[0], counts])
	check(union.size() == 86, "86 items hold one of the five: %d" % union.size())
	for kind: String in ["SpecialResistance:2:7", "SpecialResistance:2:8", "MeleeEvasion"]: check(left.has(kind), "still without a receiver: " + kind)
	evidence["items"] = counts
	evidence["receivable"] = holders.keys().map(func(key: String) -> String: return "%s %d" % [key, holders[key].filter(func(item: Dictionary) -> bool: return item.live).size()])
	evidence["unmapped"] = left.keys()

func opponents() -> void:
	if world.current523_aden_play_active: world.close_current523_aden_play(false)
	world.field_map = OpenField.new()
	world.player.global_position = Vector2(1600, 1600)
	world.ai_users.state.reset()
	world.ai_users.on_map_changed()
	actor = world.ai_users.actors.values()[0]
	actor.global_position = world.player.global_position + Vector2(30, 0)
	npc = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(npc)
	npc.setup({"name":"검증 대상", "lv":1, "hp":100000000, "atk":1000, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	npc.set_process(false)
	npc.set_physics_process(false)
	npc.global_position = world.player.global_position + Vector2(-30, 0)

func grant(id: int) -> void:
	var staged: Dictionary = SUPPLY.stage(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "received #%d %s" % [id, staged.get("error", "")]): return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	refresh()

func drop(id: int) -> void:
	for uid: String in world.item_instances.keys():
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) != id: continue
		world.inventory.erase(str(world.item_instances[uid].name))
		world.item_instances.erase(uid)
	refresh()

## The owners look at the bag at most once a second.
func refresh() -> void:
	world.item_appellation523._checked_ms = -100000
	world.item_possession523._carry_ms = -100000

## HP the target loses to one real 1000-damage hit.
func dealt(target: TwilightMonster) -> int:
	world.rng.seed = 20261222
	target.max_hp = 100000000; target.hp = target.max_hp
	if target == actor:
		actor.damage_reduction = 0; actor.pvp_reduction = 100
	world._deal_successful_player_hit(target, 1000, false, "melee")
	return target.max_hp - target.hp

func numbers() -> Dictionary:
	npc.ranged_accuracy = -world._effective_ac() - 70
	return {"pvp_reduction_ignore":world._pvp_stat("pvp_reduction_ignore"), "stun_resistance":world._stun_resistance_stat(), "hp_flat":world._effective_max_hp(),
		"ranged_evasion":world._effective_er(), "ain_saving_pct":world._blessing_consumption_reduction_percent(),
		"ai":dealt(actor), "npc":dealt(npc), "npc_hits":world._pve_damage_after_item_buffs(RAW, 0.0, "melee", false),
		"npc_chance":snappedf(world._monster_hit_chance(npc, "ranged") * 100.0, 0.001)}

func first(key: String) -> Dictionary:
	for item: Dictionary in holders[key]:
		if item.live: return item
	return holders[key][0]

func hold(key: String) -> void:
	if not check(not holders[key].is_empty(), "an item with " + key): return
	var item: Dictionary = first(key)
	var before: Dictionary = numbers()
	if item.live: grant(int(item.id))
	else:
		# The HP and Stun titles are only on event items this game removed
		# (removed_items523.gd): their title is made active without the item.
		world.item_appellation523._active = item.title
		world.item_appellation523._checked_ms = Time.get_ticks_msec() + 600000
	var active: Dictionary = world.item_appellation523.active()
	check(active.get("id") == item.title.id, "#%d makes its title active: %s" % [item.id, active.get("name", "")])
	var after: Dictionary = numbers()
	evidence[key] = [int(item.id), str(item.title.name), item.title.values, before, after]
	for row: Array in ROWS.values():
		check(is_equal_approx(float(after[row[0]]) - float(before[row[0]]), float(item.title.values.get(row[0], 0))), "#%d %s: %s -> %s" % [item.id, row[0], before[row[0]], after[row[0]]])
	check(int(after.ai) - int(before.ai) == int(item.title.values.get("pvp_reduction_ignore", 0)), "a real hit on an AI user: %d -> %d" % [before.ai, after.ai])
	check(after.npc == before.npc, "a real hit on a monster is the same: %d -> %d" % [before.npc, after.npc])
	if key == "pvp_reduction_ignore":
		check(after.npc_hits == before.npc_hits and after.npc_chance == before.npc_chance, "monster combat never reads the PvP row: %s -> %s" % [before, after])
	if key == "ranged_evasion":
		check(float(after.npc_chance) < float(before.npc_chance), "a ranged monster hits less often: %s -> %s" % [before.npc_chance, after.npc_chance])
	var shown: Array = VIEW.nickname_rows(world).filter(func(row: Dictionary) -> bool: return row.kind == "held")
	check(shown.size() == 1 and not item.title.values.has(str(shown[0].buff[0] if not shown[0].buff.is_empty() else key)), "the 호칭 row names its effect in Korean: " + str(shown))
	drop(int(item.id))
	check(numbers() == before, "without #%d nothing is left" % item.id)

## Two held titles never add up: the higher Appellation.Priority alone counts.
func one_title() -> Dictionary:
	var low: Dictionary = first("pvp_reduction_ignore")
	var high: Dictionary = holders.ranged_evasion[-1]
	check(int(high.title.priority) > int(low.title.priority), "two priorities")
	var before: Dictionary = numbers()
	grant(int(low.id))
	grant(int(high.id))
	var both: Dictionary = numbers()
	check(both.ranged_evasion == int(before.ranged_evasion) + int(high.title.values.ranged_evasion) and both.pvp_reduction_ignore == before.pvp_reduction_ignore, "only %s counts beside %s" % [high.title.name, low.title.name])
	drop(int(high.id))
	var alone: Dictionary = numbers()
	check(alone.pvp_reduction_ignore == before.pvp_reduction_ignore + float(low.title.values.get("pvp_reduction_ignore", 0)) and alone.ranged_evasion == before.ranged_evasion, "then %s takes over" % low.title.name)
	check(world._save_game(true) == OK, "saved")
	return {"title":low.title, "pvp":alone.pvp_reduction_ignore}

func reopened(kept: Dictionary) -> void:
	refresh()
	check(world.item_appellation523.active().get("id") == kept.title.id and world._pvp_stat("pvp_reduction_ignore") == kept.pvp, "the held title works after a restart")

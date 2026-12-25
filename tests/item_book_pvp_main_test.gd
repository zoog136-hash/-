extends SceneTree
## 아이템 컬렉션 (original ItemBook) PvP rewards were listed as 미적용 and added
## nothing, although equipment_collection_stats and world._pvp_stat accept
## their codes; a guide-data (legacy) collection even lost its working PvP
## bonus once it was linked to the original one. Actual Main with the original
## pack: register real items, exchange real hits with an AI user and with a
## monster, save, and open the save in a new Main.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const TwilightAiUser = preload("res://scripts/ai_users/ai_user_actor.gd")
const Runtime = preload("res://scripts/collections/item_book523_runtime.gd")
const Service = preload("res://scripts/collections/equipment_collection_service.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const ORIGIN = {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}
## Original BonusType -> [_pvp_stat key, listed rows, rows that can still be registered]
const CONNECTED: Dictionary = {
	"PVPDamageReduction":["pvp_damage_reduction", 26, 20], "PVPDamageReductionPercent":["pvp_damage_reduction_pct", 12, 7],
	"PVPMeleeAdditionDamage":["pvp_melee_damage", 23, 23], "PVPRangeAdditionDamage":["pvp_ranged_damage", 22, 22],
	"PVPMagicAdditionDamage":["pvp_magic_damage", 8, 8], "PiercePVPDamageReduction":["pvp_reduction_ignore", 8, 8]}
## Their own readers are measured in rules523_collect_main_test.
const OTHER: Dictionary = {"PVPPierceDamageReductionPercent":4, "IgnorePVPDamageReductionPercent":2, "PVPMeleeEvasion":1, "PVPRangeEvasion":1}
const LEGACY_CODES: Dictionary = {"pvp_damage_reduction:flat":"PVPDamageReduction", "pvp_damage_reduction_rate:percent":"PVPDamageReductionPercent",
	"pvp_melee_damage:flat":"PVPMeleeAdditionDamage", "pvp_ranged_damage:flat":"PVPRangeAdditionDamage", "pvp_magic_damage:flat":"PVPMagicAdditionDamage",
	"pvp_ignore_damage_reduction:flat":"PiercePVPDamageReduction"}
const KINDS: Array[String] = ["melee", "ranged", "magic"]
const RAW := 100000
var world: Node
var book: RefCounted
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var npc: TwilightMonster
var pack_ran: bool = false

class OpenField extends PlayableField:
	func _init() -> void:
		bounds = Rect2(0, 0, 4000, 4000)
		data = {"map_id":"pvp_item_book_test", "map_name":"검증 필드"}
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
		printerr("ITEM_BOOK_PVP_FAIL: ", label)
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
	book = world.item_book523
	return check(book.ready() and world.equipment_collections.problem.is_empty(), "original collections are loaded")

func leave() -> void:
	world.queue_free()
	await frames(6)

func run() -> void:
	if PRESENCE.definitions():
		if await enter():
			pack_ran = true
			original_rows()
			legacy_values()
			clean()
			var actor: TwilightAiUser = fighter()
			npc = monster()
			register_each(actor)
			everything()
			clean()
			var saved: Dictionary = save_old()
			await leave()
			if await enter(): reopened(saved)
		if is_instance_valid(world): await leave()
	print("ITEM_BOOK_PVP_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "PvP rewards of the item collection on actual Main")))
	quit(0 if failures.is_empty() else 1)

func pvp() -> Dictionary:
	var out: Dictionary = {}
	for row: Array in CONNECTED.values(): out[row[0]] = world._pvp_stat(row[0])
	return out

## Neither record: every following number starts from the character alone.
func clean() -> void:
	world.equipment_collections.progress = Service.fresh_state()
	book.import_state(null)
	book.prepare()
	book._refresh_stats()

## Every listed row of a connected type is applied in its original unit without
## the 미적용 note; a row without a reader keeps the note.
func original_rows() -> void:
	var listed: Dictionary = {}
	var open: Dictionary = {}
	for cid: String in book.source.order:
		for line: Dictionary in book.detail({"id":cid, "cards":[]}).effects:
			var type: String = str(line.type)
			listed[type] = int(listed.get(type, 0)) + 1
			if cid in book.source.active_order: open[type] = int(open.get(type, 0)) + 1
			var noted: bool = str(line.display).ends_with(" (미적용)")
			if not CONNECTED.has(type):
				if OTHER.has(type) or noted != Runtime.stat_key(line).is_empty(): check(not noted and not Runtime.stat_key(line).is_empty(), "applied: " + str(line.display))
				continue
			var percent: bool = type.ends_with("Percent")
			var expected: float = float(line.bonus.Value) / (10000.0 if percent else 1.0)
			check(not noted and str(line.display).ends_with(("+%d%%" if percent else "+%d") % int(expected)), "shown as applied: %s %s" % [cid, line.display])
			check(float(line.value) == expected and expected <= 6.0, "original unit: %s %s" % [cid, line.display])
	for type: String in CONNECTED: check(int(listed.get(type, 0)) == CONNECTED[type][1] and int(open.get(type, 0)) == CONNECTED[type][2], "original rows of %s: %s / %s" % [type, listed.get(type), open.get(type)])
	for type: String in OTHER: check(int(listed.get(type, 0)) == OTHER[type], "original rows of %s: %s" % [type, listed.get(type)])

## The saved record of one complete guide-data collection ({} = its items are
## not in the original catalog).
func legacy_record(row: Dictionary) -> Dictionary:
	var legacy: RefCounted = world.equipment_collections
	if not legacy.availability(str(row.id)).get("ok", false): return {}
	var out: Dictionary = Service.fresh_state()
	out.progress[row.id] = {}
	for need: Dictionary in row.requirements:
		var ids: Array = []
		for copy: int in int(need.quantity):
			var uid: String = str(900000 + out.receipts.size())
			ids.append(uid)
			out.receipts[uid] = {"instance_id":uid, "source_id":legacy._normalized_names[str(need.name)][0], "original_name":str(need.name), "canonical_name":str(need.name),
				"enchant":need.enchant, "collection_id":str(row.id), "slot_id":str(need.slot_id)}
		out.progress[row.id][need.slot_id] = ids
	return out

## Each guide-data collection with a PvP bonus: legacy only, linked, and linked
## with the original one complete. An equal original row keeps the value, once.
func legacy_values() -> void:
	var legacy: RefCounted = world.equipment_collections
	var kept: Dictionary = {}
	var replaced: Array[String] = []
	var unlinked: Array[String] = []
	for row: Dictionary in legacy.definitions():
		var wanted: Dictionary = {}
		for effect: Dictionary in row.effects:
			var code: String = str(effect.key) + ":" + str(effect.unit)
			if LEGACY_CODES.has(code): wanted[LEGACY_CODES[code]] = float(effect.value)
		if wanted.is_empty(): continue
		var record: Dictionary = legacy_record(row)
		if record.is_empty(): continue
		clean()
		var base: Dictionary = pvp()
		legacy.progress = record
		check(legacy.core.complete(record, str(row.id)), "guide-data record is complete: " + str(row.name))
		book._refresh_stats()
		var alone: Dictionary = pvp()
		for type: String in wanted: check(float(alone[CONNECTED[type][0]]) - float(base[CONNECTED[type][0]]) == wanted[type], "legacy only: %s %s" % [row.name, type])
		# The first use after a load links the record.
		book.import_state(null)
		book.prepare()
		var linked: Dictionary = pvp()
		var originals: Array = book.state.legacy_links.keys().filter(func(cid: String) -> bool: return book.complete(cid))
		if originals.is_empty():
			check(linked == alone, "an incomplete original collection leaves the legacy value: %s" % row.name)
			unlinked.append("%s, linked cards %d" % [row.name, book.state.legacy_links.size()])
			continue
		var given: Dictionary = {}
		for cid: String in originals:
			for line: Dictionary in book.source.effects_of(cid):
				if CONNECTED.has(line.type): given[line.type] = float(given.get(line.type, 0.0)) + float(line.value)
		for type: String in CONNECTED:
			var stat: String = CONNECTED[type][0]
			check(float(linked[stat]) - float(base[stat]) == float(given.get(type, 0.0)), "linked, the original row counts once: %s %s %s -> %s" % [row.name, type, base[stat], linked[stat]])
			if wanted.has(type) and wanted[type] == given.get(type, 0.0): kept["%s %s" % [originals[0], type]] = wanted[type]
		if given.is_empty(): replaced.append(str(row.name))
		# Both sides hold it now: a recount and another registration add nothing.
		book._refresh_stats()
		check(pvp() == linked and book.link_legacy() == 0, "a recount adds nothing: " + str(row.name))
		var card: String = str(book.state.legacy_links[originals[0]].keys()[0])
		check(book.quote(originals[0], card).get("code") in ["registered", "retired_material"], "a linked card cannot be registered again: " + str(row.name))
		# The player's own items completed the original one before any link.
		var owned: Dictionary = Runtime.fresh()
		for cid: String in originals:
			owned.registered[cid] = {}
			for own_card: Dictionary in book.source.collection(cid).cards: owned.registered[cid][str(own_card.id)] = {}
		book.import_state(owned)
		legacy.refresh_item_book_totals()
		var both: Dictionary = pvp()
		var counted: Dictionary = base.duplicate()
		for cid: String in book.source.order:
			if not book.complete(cid): continue
			for line: Dictionary in book.source.effects_of(cid):
				if CONNECTED.has(line.type): counted[CONNECTED[line.type][0]] += float(line.value)
		check(both == counted and legacy.suppressed_by_item_book.has(str(row.id)), "both completed, counted once: %s %s -> %s" % [row.name, counted, both])
	evidence["legacy_kept"] = kept
	evidence["legacy_other_bonus"] = replaced
	evidence["legacy_not_complete"] = unlinked
	# The last eight are named with a small L in the original table (35841,
	# 37262, 37312, 37322): unlinked, both collections would count.
	check(unlinked.is_empty() and kept.size() == 27, "every PvP value that the original row repeats is linked: %d, %s" % [kept.size(), unlinked])

func fighter() -> TwilightAiUser:
	if world.current523_aden_play_active: world.close_current523_aden_play(false)
	world.field_map = OpenField.new()
	world.player.global_position = Vector2(1600, 1600)
	world.ai_users.state.reset()
	world.ai_users.on_map_changed()
	var actor: TwilightAiUser = world.ai_users.actors.values()[0]
	actor.global_position = world.player.global_position + Vector2(30, 0)
	return actor

func monster() -> TwilightMonster:
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"검증 대상", "lv":1, "hp":100000000, "atk":1000, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	actor.set_process(false)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + Vector2(-30, 0)
	return actor

## HP the target loses to one real hit of the player.
func dealt(actor: TwilightMonster, kind: String) -> int:
	world.rng.seed = 20261222
	actor.max_hp = 100000000; actor.hp = actor.max_hp
	if actor is TwilightAiUser:
		actor.damage_reduction = 0; actor.pvp_reduction = 100
	world._deal_successful_player_hit(actor, 1000, false, kind)
	return actor.max_hp - actor.hp

## HP the player loses to one real strike.
func suffered(actor: TwilightMonster) -> int:
	world.rng.seed = 20261222
	world.hp = 1000000
	actor.melee_accuracy = 100000
	if actor is TwilightAiUser:
		actor.attack_power = RAW; actor.pvp_damage = 0
		world.ai_users._strike_player(actor, "melee")
	else: world._on_player_hit(actor, RAW, "melee")
	return 1000000 - int(world.hp)

func hits(actor: TwilightMonster) -> Dictionary:
	var out: Dictionary = {"suffered":suffered(actor)}
	for kind: String in KINDS:
		out[kind] = dealt(actor, kind)
		out["guard_" + kind] = world._pve_damage_after_item_buffs(RAW, 0.0, kind, actor is TwilightAiUser)
	return out

## The open collection with this reward and no other than PvP ones, with the
## fewest rewards, then the fewest cards.
func pick(type: String) -> Dictionary:
	var best: Dictionary = {}
	for cid: String in book.source.active_order:
		var effects: Array = book.source.effects_of(cid)
		if book.complete(cid) or not effects.any(func(line: Dictionary) -> bool: return line.type == type) or effects.any(func(line: Dictionary) -> bool: return not CONNECTED.has(line.type)): continue
		var row: Dictionary = book.source.registration(cid)
		if best.is_empty() or [effects.size(), row.cards.size()] < [best.effect_links.size(), best.cards.size()]: best = row
	return best

func register(cid: String, card: Dictionary) -> void:
	var option: Dictionary = card.items[0]
	var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":int(option.item_class_id), "amount":int(option.amount), "bless_raw":int(option.bless), "enchant":int(option.enchant)}], ORIGIN)
	if not check(staged.get("ok", false), "an item for the card: " + str(staged.get("error", ""))): return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	book._bag_valid = false
	var offer: Dictionary = book.quote(cid, str(card.id))
	var done: Dictionary = book.execute(cid, str(card.id), int(offer.get("revision", -1)))
	check(done.get("ok", false), "registered by consuming it: %s %s" % [offer.get("message", ""), done.get("message", "")])

## One collection per type, completed with real items.
func register_each(actor: TwilightAiUser) -> void:
	for type: String in CONNECTED:
		var row: Dictionary = pick(type)
		if not check(not row.is_empty(), "a collection gives " + type): continue
		var cid: String = str(row.id)
		var gains: Dictionary = {}
		for line: Dictionary in book.source.effects_of(cid): gains[CONNECTED[line.type][0]] = float(line.value)
		for card: Dictionary in row.cards.slice(0, -1): register(cid, card)
		var before: Dictionary = pvp()
		var ai: Dictionary = hits(actor)
		var beast: Dictionary = hits(npc)
		register(cid, row.cards[-1])
		check(book.complete(cid), "complete: " + str(row.name))
		var after: Dictionary = pvp()
		var ai_after: Dictionary = hits(actor)
		evidence[type] = [cid, str(row.name), gains, ai, ai_after]
		for stat: String in after: check(is_equal_approx(float(after[stat]) - float(before[stat]), float(gains.get(stat, 0.0))), "%s changes %s: %s -> %s" % [type, stat, before[stat], after[stat]])
		check(hits(npc) == beast, "monster combat is unchanged by %s: %s -> %s" % [type, beast, hits(npc)])
		for kind: String in KINDS:
			var more: float = float(gains.get("pvp_reduction_ignore", 0.0)) + float(gains.get("pvp_" + kind + "_damage", 0.0))
			check(int(ai_after[kind]) - int(ai[kind]) == int(more), "%s, a real %s hit on an AI user: %d -> %d" % [type, kind, ai[kind], ai_after[kind]])
			var guard: int = int(ai["guard_" + kind])
			if type == "PVPDamageReduction": guard = int(round(float(guard) - float(gains.pvp_damage_reduction) * (100.0 - float(before.pvp_damage_reduction_pct)) / 100.0))
			elif type == "PVPDamageReductionPercent": guard = int(round(float(guard) * (100.0 - float(after.pvp_damage_reduction_pct)) / (100.0 - float(before.pvp_damage_reduction_pct))))
			check(int(ai_after["guard_" + kind]) == guard, "%s, %s damage taken from an AI user: %d -> %d, expected %d" % [type, kind, ai["guard_" + kind], ai_after["guard_" + kind], guard])
		if type.begins_with("PVPDamageReduction"): check(int(ai_after.suffered) < int(ai.suffered), "a real AI strike is weaker: %d -> %d" % [ai.suffered, ai_after.suffered])
		else: check(ai_after.suffered == ai.suffered, "the AI's strike is unchanged")

## Every listed collection complete: the sums are the rows' own values, and
## monster combat is the same with and without the PvP part.
func everything() -> void:
	clean()
	var base: Dictionary = pvp()
	var sums: Dictionary = {}
	for cid: String in book.source.order:
		book.state.registered[cid] = {}
		for card: Dictionary in book.source.collection(cid).cards: book.state.registered[cid][str(card.id)] = {}
		for effect: Dictionary in book.source.effects_of(cid):
			if CONNECTED.has(effect.type): sums[effect.type] = float(sums.get(effect.type, 0.0)) + float(effect.value)
	book._refresh_stats()
	var all: Dictionary = pvp()
	for type: String in CONNECTED: check(is_equal_approx(float(all[CONNECTED[type][0]]) - float(base[CONNECTED[type][0]]), sums[type]), "all complete, %s adds its rows once: %s" % [type, sums[type]])
	evidence["all"] = sums
	var beast: Dictionary = hits(npc)
	var totals: Dictionary = world.equipment_collections.totals
	for code: String in totals.keys():
		if code.begins_with("pvp_"): totals.erase(code)
	world._invalidate_equipment_static()
	check(hits(npc) == beast, "all complete, monster combat never reads the PvP part")

## A save written before the link: a complete guide-data collection, and one
## original collection of another reward registered.
func save_old() -> Dictionary:
	world.hp = world._effective_max_hp()
	for row: Dictionary in world.equipment_collections.definitions():
		if row.effects.size() == 1 and str(row.effects[0].key) == "pvp_damage_reduction" and row.effects[0].unit == "flat":
			var record: Dictionary = legacy_record(row)
			if record.is_empty(): continue
			world.equipment_collections.progress = record
			break
	var own: Dictionary = pick("PVPMagicAdditionDamage")
	register(str(own.id), own.cards[0])
	for card: Dictionary in own.cards.slice(1): register(str(own.id), card)
	book._refresh_stats()
	var values: Dictionary = pvp()
	check(book.state.legacy_links.is_empty() and values.pvp_damage_reduction >= 1.0, "the save holds an unlinked guide-data collection: " + str(values))
	check(world._save_game(true) == OK, "saved")
	return {"values":values, "state":book.export_state()}

func reopened(saved: Dictionary) -> void:
	check(JSON.stringify(book.state.registered) == JSON.stringify(JSON.parse_string(JSON.stringify(saved.state.registered))), "the registered cards survive the restart")
	check(not book.state.legacy_links.is_empty() and not world.equipment_collections.suppressed_by_item_book.is_empty(), "the load links the guide-data collection to the complete original one")
	check(pvp() == saved.values, "both rewards count exactly once after the restart: %s -> %s" % [saved.values, pvp()])
	var totals: Dictionary = world.equipment_collections.totals.duplicate()
	book._refresh_stats()
	check(world.equipment_collections.totals == totals, "the load that links already has the totals of a recount: %s -> %s" % [totals, world.equipment_collections.totals])
	evidence["reopened"] = pvp()

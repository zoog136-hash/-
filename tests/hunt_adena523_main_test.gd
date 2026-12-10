extends SceneTree
## Hunting adena (user decision 2026-12-10). Only NPCs whose original
## NpcItemDropView lists ItemClass 26 give adena on kill; the amount is one
## rule over NpcClass.Level (data/config/hunt_adena523.json) with the
## blessing/equipment/growth multipliers applied. Before, original NPCs had
## gold_reward 0 (multipliers did nothing) and adena came only as a 1-coin
## ground drop. A new character starts with 0 adena (was 100,000,000).
##   godot --headless --path . --script res://tests/hunt_adena523_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HUNT = preload("res://scripts/loot/hunt_adena523.gd")
const BASE_NPC = preload("res://scripts/lineagem_base508.gd")
const LEVEL: int = 50
# Original NPC with no ItemClass 26 row (also the equipment drop host test NPC).
const NO_ADENA_NPC: int = 93032
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("HUNT_ADENA523_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	# The rule itself needs no pack.
	var table: Dictionary = {}
	for level: int in [1, 30, 50, 70, 85]: table[str(level)] = [HUNT.rule_amount(level, false), HUNT.rule_amount(level, true)]
	evidence["rule"] = table
	check(HUNT.rule_amount(50, false) == 150 and HUNT.rule_amount(50, true) == 1500 and HUNT.rule_amount(1, false) == 3, "rule: 3 x level, boss x10 (%s)" % str(table))
	check(HUNT.rule_amount(0, false) == 0, "no level, no adena")
	var ran: bool = not SOURCE.not_installed()
	if ran: await _runtime()
	print("HUNT_ADENA523_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "hunting adena on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _expected(w: Node, base: int) -> int:
	var growth: float = 1.0
	if not w.active_item_buffs.is_empty(): growth += clampf(w._active_item_buff_total("source_npc_adena_drop_pct"), 0.0, 20.0) / 100.0
	return maxi(0, int(round(float(base) * w.ain_service.adena_rate() * (1.0 + clampf(w._equipped_numeric_sum("adena_drop_pct"), 0.0, 500.0) / 100.0) * growth)))

func _ground_adena(w: Node) -> int:
	var count: int = 0
	for drop: Variant in w._ground_drops_snapshot():
		if drop is Dictionary and str(drop.get("item_name", "")) == "아데나": count += 1
	return count

func _runtime() -> void:
	# A release (phone) build starts a new character with 0 adena; debug runs
	# keep developer funds (608e5d502). Preview the release rule while Main's
	# fields initialise, then restore the debug screens.
	var flags: Script = preload("res://scripts/boot/build_flags.gd")
	flags.release_screens_preview = true
	var w: Node = load("res://Main.tscn").instantiate()
	flags.release_screens_preview = false
	root.add_child(w)
	for i: int in 1500:
		if bool(w.get("current523_aden_play_active")): break
		await process_frame
	if not check(QA.enter_game(w), "actual Main entry"): return
	w.save_timer = -100000
	evidence["start_gold"] = int(w.gold)
	check(int(w.gold) == 0, "a new character in a release build starts with 0 adena (%d)" % int(w.gold))
	# A new character starts in a village without monsters. Build original
	# actors the way a spawn does (base508 record + explicit spawn NpcLevel
	# -> Monster.setup -> current523 projection) and kill them on actual Main.
	var with_adena: TwilightMonster = null
	var tried: int = 0
	for row: Dictionary in SOURCE.related("NpcItemDropView", "ItemClassID", 26):
		if int(row.get("RequiredQuestID", -1)) != 0: continue
		tried += 1
		if tried > 200: break
		var m: TwilightMonster = _actor(w, int(row.NpcClassID), LEVEL)
		if m != null and HUNT.lists_adena(m.loot_source_identity): with_adena = m; break
		if m != null: m.queue_free()
	var without_adena: TwilightMonster = _actor(w, NO_ADENA_NPC, LEVEL)
	if not check(with_adena != null, "an admitted original NPC whose rows list adena"): return
	var boss: bool = with_adena.rolls_boss_drops()
	var base: int = HUNT.base_amount(with_adena.loot_source_identity, with_adena.monster_level, boss)
	evidence["adena_npc"] = {"id":with_adena.source_m_npc_id, "level":with_adena.monster_level, "boss":boss, "base":base}
	check(with_adena.monster_level == LEVEL and base == HUNT.rule_amount(LEVEL, boss) and base > 0, "base follows the spawn NpcLevel %d (%d)" % [with_adena.monster_level, base])
	var expected: int = _expected(w, base)
	var before: int = int(w.gold)
	var ground_before: int = _ground_adena(w)
	with_adena.dead = true
	w._on_monster_died(with_adena)
	evidence["paid"] = int(w.gold) - before
	check(int(w.gold) - before == expected, "kill pays rule x multipliers (%d, expected %d)" % [int(w.gold) - before, expected])
	check(_ground_adena(w) == ground_before, "no separate 1-coin adena ground drop")
	if check(without_adena != null and HUNT.DROPS.native(without_adena.loot_source_identity) and not HUNT.lists_adena(without_adena.loot_source_identity), "admitted original NPC #%d without an adena row" % NO_ADENA_NPC):
		evidence["no_adena_npc"] = int(without_adena.loot_source_identity.get("source_npc_id", -1))
		before = int(w.gold)
		without_adena.dead = true
		w._on_monster_died(without_adena)
		check(int(w.gold) == before, "an NPC without an original adena row pays 0 (%d)" % (int(w.gold) - before))
	w.queue_free()
	await process_frame

func _actor(w: Node, npc_id: int, level: int) -> TwilightMonster:
	# Same steps Monster.setup takes for an original spawn: base508 record with
	# the spawn NpcLevel, current523 projection/admission by Main's catalog,
	# then the drop identity. The village map refuses a field spawn, so the
	# actor is placed without Monster.setup and killed through Main.
	var catalog: Variant = w.patch523_npc_spells.catalog if w.get("patch523_npc_spells") != null else null
	if catalog == null: return null
	var record: Dictionary = catalog.project_actor_record(BASE_NPC.npc_record(npc_id, {"source_m_spawn_npc_level":level}))
	var identity: Dictionary = HUNT.DROPS.identity(record, catalog)
	if record.get("source_m_definition_snapshot") != "patch523" or identity.get("current_source_admitted") != true: return null
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	w.monsters_root.add_child(actor)
	actor.set_process(false)
	actor.set_physics_process(false)
	actor.global_position = w.player.global_position + Vector2(400, 0)
	actor.monster_name = "hunt-adena-fixture-%d" % npc_id
	actor.source_m_npc_id = npc_id
	actor.source_m_original = record.source_m_original.duplicate(true)
	actor.loot_source_identity = identity
	actor.monster_level = int(record.get("lv", 1))
	actor.gold_reward = 0
	actor.exp_reward = 0
	actor.drop_items.clear()
	return actor

extends SceneTree
## The use scope of the bag and the quick slots turns an owner's refusal into
## a player sentence (use_refusal_text.gd). A started 30-minute doll ended its
## line in "보존", so it read as a refusal: "해당 아이템을 사용할 수 없습니다."
## Actual Main with the original pack, through the bag's own input path.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const DOLL_SLOT = preload("res://scripts/cards/native_doll_subslot.gd")
const ARROW := 337
const UNLOCK := 346901
const SCROLL := 346891
const BRAVE := 335
const WEAPON_SCROLL := 355153
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("USE_SUCCESS_TEXT_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, "요정"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			world.level = 95
			pack_ran = true
			check(INV.commit(world, [ARROW, UNLOCK, SCROLL, BRAVE, WEAPON_SCROLL].map(func(id: int) -> Dictionary: return {"item_class_id":id, "amount":3 if id in [ARROW, BRAVE] else 1, "bless_raw":1, "enchant":0}), {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "items granted: " + world.hud.message_label.text)
			await unarmed()
			await arrows()
			await doll()
			await outranked()
		world.queue_free()
		for i: int in 4: await process_frame
	print("USE_SUCCESS_TEXT_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "item use messages on actual Main")))
	quit(0 if failures.is_empty() else 1)

func held(id: int) -> String:
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id: return str(world.item_instances[uid].name) + "@@@" + uid
	return ""

## A tap on 사용 in the bag; what the screen then says.
func use(id: int) -> String:
	world.item_use_cooldowns = {}
	world.hud.message_label.text = ""
	await world._activate_inventory_input(held(id))
	evidence[str(id) + "/" + str(evidence.size())] = world.hud.message_label.text
	return world.hud.message_label.text

## The scroll needs a weapon: say that, not that the item cannot be used.
func unarmed() -> void:
	var worn: Dictionary = world.equipped_items.get("weapon", {})
	world.equipped_items["weapon"] = {}
	world._invalidate_equipment_static()
	var before: Dictionary = world.inventory.duplicate()
	var said: String = await use(WEAPON_SCROLL)
	check(world.inventory == before and said == "필요 장비를 착용하지 않았습니다.", "the scroll waits for a weapon: " + said)
	world.equipped_items["weapon"] = worn
	world._invalidate_equipment_static()

func arrows() -> void:
	var name: String = held(ARROW).get_slice("@@@", 0)
	if world.equipped_ammo == name: await use(ARROW)
	var said: String = await use(ARROW)
	check(world.equipped_ammo == name, "the arrows are worn")
	check(said.ends_with(" 착용") and said.contains("화살"), "and the screen says so: " + said)
	said = await use(ARROW)
	check(world.equipped_ammo.is_empty() and said.contains("착용 해제"), "taken off: " + said)

func doll() -> void:
	await use(UNLOCK)
	var awakening: RefCounted = world.option_awakening
	world.card_collections.set_source_server_context({"source_snapshot":"base508", "ServiceRegionCode":"KR", "WorldNo":1})
	awakening._sync_native_context()
	var options: Dictionary = awakening.core.catalog["마법인형"]
	var primary: String = "source:m508:2:28"
	world.card_draw_fusion.owned["마법인형"][primary] = true
	world.equipped_catalog["마법인형"] = options[primary]
	world._invalidate_equipment_static()
	var chosen: String = ""
	for identity: String in options:
		if DOLL_SLOT.subslot_row(identity).is_empty(): continue
		world.card_draw_fusion.owned["마법인형"][identity] = true
		if DOLL_SLOT.eligibility(awakening, identity, world.level, world.active_skill_buffs).ok: chosen = identity; break
	world.hud.secondary_doll_requested.emit(chosen)
	if not check(not chosen.is_empty() and not awakening.active_subslot_identity(false).is_empty(), "a second doll is chosen"): return
	var said: String = await use(SCROLL)
	check(int(awakening.progress.get("native_doll_summon_time", {}).get("expires_utc", 0)) > int(Time.get_unix_time_from_system()) + 1700, "the scroll starts 30 minutes")
	check(said == "추가 마법인형 30분 소환", "and the screen says so: " + said)

## A refusal keeps its own original sentence, not the generic one.
func outranked() -> void:
	world.job_class = "광전사"
	world.level = 90
	world.original_skills.catalog.learned[str(world.original_skills.catalog.record_for("퀵 스피드").id)] = 1
	world._invalidate_equipment_static()
	var before: Dictionary = world.inventory.duplicate()
	var said: String = await use(BRAVE)
	check(world.inventory == before and said == "우선순위가 높은 버프가 이미 적용 중입니다.", "the outranked potion is kept, in the original words: " + said)

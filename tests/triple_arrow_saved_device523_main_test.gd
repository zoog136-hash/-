extends SceneTree
## Device 523.1710 report (2026-12-11 "트리플 애로우 동작 여전히 안 해, MP도 안 써"):
## the phone's saved state (13:24Z save), through save → reload of actual Main.
## The device wears the shop ammo "상급 오리하루콘 화살 (각인)" (no plain "화살"
## stack): normal attacks spend it, but the repeat asked for "화살" ×3, so
## every try_repeat was refused by its material quote and no cast or MP
## followed while the toggle (source523_toggles) and the slot's AUTO read ON.
##   godot --headless --path <repo> --script res://tests/triple_arrow_saved_device523_main_test.gd [-- --source523-pack=<root>]
## Main A: Elf Lv.69 (water school), bow, learned lm_b9f1605d690c64f7, quick
## slot {"kind":"skill","skill_id":lm_…,"id":"트리플 애로우","auto":false} and
## 실드 auto=true, 신화 요정 (BuffCard 11152), saved. Main B (reload): the HUD
## quickslot tap switches it ON; auto combat casts it every 0.5 s for 15 MP.
## Saved ON, Main C (reload): still ON and casting without a tap. The slot's
## AUTO pull (auto=true) switches it the same way.
const QA := preload("res://tests/qa_class_selection.gd")
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
const PACK := preload("res://scripts/boot/source523_pack.gd")
const HOST := preload("res://scripts/maps/current523_host.gd")
const TRIPLE := "lm_b9f1605d690c64f7"
const MYTHIC_ELF_CARD := 11152
const DEVICE_AMMO := "상급 오리하루콘 화살 (각인)"
const SLOT := 6
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}
var world: TwilightWorld

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("TRIPLE_ARROW_SAVED_DEVICE523_FAIL ", note)
	return ok

func main_world() -> TwilightWorld:
	var next: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(next)
	next.save_timer = -100000.0
	return next

func boot() -> bool:
	world = main_world()
	var entered: bool = QA.enter_game(world, "요정")
	await QA.wait_for_aden_source(self, world)
	for i: int in 6: await process_frame
	if world.get("field_population") != null: world.field_population.set_process(false)
	for mob: Node in world.monsters_root.get_children(): mob.queue_free()
	await process_frame
	# Every reload creates a new field/player. Saved ON is tested where the
	# source field permits casting, without changing the toggle or its costs.
	if PRESENCE.definitions() and not world.original_skills.catalog.source523.profiles.is_empty():
		world.player.set_auto_enabled(false)
		var ground: Dictionary = await POSITIONS.prepare_casting(world, [Vector2(120,0)])
		if not metrics.has("casting_ground_by_boot"): metrics["casting_ground_by_boot"] = []
		metrics.casting_ground_by_boot.append(ground)
		if not check(ground.get("ok",false), "clear casting ground after this Main boot: " + str(ground)): return false
	return entered

func close() -> void:
	world.player.set_auto_enabled(false)
	world.queue_free()
	for i: int in 3: await process_frame

func first_weapon(type: String) -> Dictionary:
	for item: Variant in world.catalog_db.get("아이템", []):
		if not item is Dictionary or str(item.get("slot", "")) != "weapon" or bool(item.get("source_test_item", false)): continue
		if world._normalized_weapon_type(str(item.get("type", ""))) == type: return item
	return {}

func spawn() -> TwilightMonster:
	var target: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"자이언트 크로커다일","hp":1000000000,"ac":0,"atk":0,"speed":0}, world.player, world, null)
	target.hp = 1000000000
	target.set_physics_process(false)
	target.global_position = world.player.global_position + Vector2(120, 0)
	return target

## Auto combat for `seconds`: casts ("1/3타" lines), MP spent, normal attacks.
func observe(target: TwilightMonster, seconds: float) -> Dictionary:
	world.selected_monster = target
	world.hud.log_history.clear()
	var lines: Array = []
	var mp_spent: int = 0
	var last_mp: int = world.mp
	var frames: int = int(seconds * 60)
	var record: Dictionary = world.original_skills.catalog.record_for(TRIPLE)
	var on_frames: int = 0
	world.player.set_auto_enabled(true)
	for f: int in frames:
		await physics_frame
		if world.mp < last_mp: mp_spent += last_mp - world.mp
		last_mp = world.mp
		lines.append_array(world.hud.log_history)
		world.hud.log_history.clear()
		if world.original_skills.progression.is_on(record): on_frames += 1
	world.player.set_auto_enabled(false)
	for f: int in 90: await physics_frame
	var casts: int = 0
	var normal: int = 0
	for line: String in lines:
		if line.begins_with("트리플 애로우 · ") and line.contains(" 1/3타"): casts += 1
		if line.contains(" 원거리 피해 · 사거리"): normal += 1
	return {"casts":casts, "mp_spent":mp_spent, "normal":normal, "on_frames":on_frames, "frames":frames, "sample":lines.slice(0, 6), "cast_state":POSITIONS.casting_state(world)}

func device_state() -> Dictionary:
	var record: Dictionary = world.original_skills.catalog.record_for(TRIPLE)
	return {"job":world.job_class, "level":world.level, "school":world.original_skills.catalog.schools.get("요정", ""),
		"learned":int(world.original_skills.catalog.learned.get(TRIPLE, 0)), "enabled":world.original_skills.catalog.enabled(record),
		"on":world.original_skills.progression.is_on(record), "slot":world.quickslots[SLOT] if world.quickslots.size() > SLOT else null,
		"shown_slot":world.effective_quickslots()[SLOT] if world.quickslots.size() > SLOT else null, "ammo":str(world.equipped_ammo),
		"transform":int(world.equipped_catalog.get("변신", {}).get("source_card_id", -1)), "weapon":str(world.equipped_items.get("weapon", {}).get("name", "")),
		"mp":world.mp, "max_mp":world._effective_max_mp(), "saved_max_mp":world.max_mp, "range_cells":world._current_attack_range_cells(),
		"repeat_refusal":str(world.original_skills.progression.get("last_repeat_refusal")), "repeat_items":world.original_skills.progression.repeat_skill(record).get("items", {}), "cast_state":POSITIONS.casting_state(world)}

func run() -> void:
	var base: String = ""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): base = value.trim_prefix("--source523-pack=")
	if not base.is_empty():
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
		HOST.refresh()
	var booted: bool = await boot()
	check(booted, "actual Main entry (A)")
	var installed: bool = PRESENCE.definitions() and not world.original_skills.catalog.source523.profiles.is_empty()
	metrics["installed"] = installed
	if installed and booted: await device_path()
	else: await close()
	print("TRIPLE_ARROW_SAVED_DEVICE523_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "metrics":metrics}, installed, "saved device 트리플 애로우 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func device_path() -> void:
	# --- Main A: the phone's state, saved.
	var catalog = world.original_skills.catalog
	world.level = 76
	catalog.learned[TRIPLE] = 1
	for name: String in ["텔레포트", "에너지 볼트", "블러드 투 소울", "라이트", "실드"]:
		var other: Dictionary = catalog.record_for(name)
		if not other.is_empty(): catalog.learned[str(other.id)] = 1
	var shield: Dictionary = catalog.record_for("실드")
	# The device's bow 가이아의 격노 (원본#461), else the first bow.
	var bow: Dictionary = {}
	for item: Variant in world.catalog_db.get("아이템", []):
		if item is Dictionary and str(item.get("name", "")).begins_with("가이아의 격노"): bow = item; break
	metrics["device_bow"] = not bow.is_empty()
	if bow.is_empty(): bow = first_weapon("활")
	if not check(not bow.is_empty(), "catalog bow"): await close(); return
	world._equip_or_acquire_item(bow)
	# The device's arrows: the worn shop ammo only, no plain "화살" stack.
	check(not world._find_catalog_item_record(DEVICE_AMMO).is_empty(), "catalog has " + DEVICE_AMMO)
	world.inventory["화살"] = 0
	world.inventory[DEVICE_AMMO] = 5000
	world.equipped_ammo = DEVICE_AMMO
	world.ammo_unequipped = false
	world.quickslots[SLOT] = {"kind":"skill", "skill_id":TRIPLE, "id":"트리플 애로우", "auto":true}
	if not shield.is_empty(): world.quickslots[1] = {"kind":"skill", "skill_id":str(shield.id), "id":"실드", "auto":true}
	# Saved ON (original_combat_state.source523_toggles), with no 94182 buff entry.
	world.original_skills.progression.on[TRIPLE] = true
	var card: Dictionary = {}
	for value: Variant in world.catalog_db.get("변신", []):
		if value is Dictionary and int(value.get("source_card_id", -1)) == MYTHIC_ELF_CARD: card = value; break
	if check(not card.is_empty(), "original 신화 요정 card"):
		var owned: Dictionary = world.card_draw_fusion.owned.get("변신", {})
		owned[world.CARD_DRAW_FUSION.card_id(card)] = true
		world.card_draw_fusion.owned["변신"] = owned
		check(world._select_catalog_card("변신", card), "신화 요정 selected")
	# The save's stale max_mp 744 under mp 840 (screen 840/2434).
	world.max_mp = 744
	world.mp = 840
	metrics["a_saved"] = device_state()
	check(world._save_game(true) == OK, "Main A saves the device state")
	await close()
	# --- Main B: reload the device save; auto combat with the toggle saved ON.
	if not check(await boot(), "actual Main reload (B)"):
		await close(); return
	metrics["b_loaded"] = device_state()
	check(bool(metrics.b_loaded.on) and int(metrics.b_loaded.learned) == 1 and int(metrics.b_loaded.transform) == MYTHIC_ELF_CARD and str(world.equipped_ammo) == DEVICE_AMMO, "reload keeps ON, the lm id, 신화 요정 and the worn " + DEVICE_AMMO)
	check(bool(world.effective_quickslots()[SLOT].get("auto", false)), "the slot's AUTO shows ON")
	var target: TwilightMonster = spawn()
	var ammo_before: int = int(world.inventory.get(DEVICE_AMMO, 0))
	var saved_on: Dictionary = await observe(target, 8.0)
	saved_on["ammo_spent"] = ammo_before - int(world.inventory.get(DEVICE_AMMO, 0))
	metrics["b_saved_on"] = saved_on
	check(int(saved_on.casts) >= 14, "saved ON: 트리플 애로우 every 0.5 s with the worn shop arrows (%d casts, %d normal)" % [int(saved_on.casts), int(saved_on.normal)])
	check(int(saved_on.mp_spent) > 0 and absi(int(saved_on.mp_spent) - 15 * int(saved_on.casts)) <= 15, "15 MP per cast (%d MP, %d casts)" % [int(saved_on.mp_spent), int(saved_on.casts)])
	check(int(saved_on.ammo_spent) >= 3 * int(saved_on.casts), "each cast spends 3 of the worn arrows (%d for %d casts)" % [int(saved_on.ammo_spent), int(saved_on.casts)])
	# HUD tap OFF and ON again during auto combat, then the AUTO pull off/on.
	world.player.set_auto_enabled(true)
	world.hud.quickslot_pressed.emit(SLOT)
	for f: int in 4: await process_frame
	var off_after_tap: bool = not world.original_skills.progression.is_on(world.original_skills.catalog.record_for(TRIPLE))
	# A player's next tap comes after the last cast's 0.3 s global cooldown.
	for f: int in 30: await physics_frame
	world.hud.quickslot_pressed.emit(SLOT)
	for f: int in 30: await physics_frame
	world._on_quickslot_edit_requested("auto_off", SLOT, -1)
	for f: int in 30: await physics_frame
	world._on_quickslot_edit_requested("auto_on", SLOT, -1)
	metrics["b_tap_and_pull"] = {"off_after_tap":off_after_tap, "message":str(world.hud.message_label.text), "state":device_state()}
	check(off_after_tap and bool(metrics.b_tap_and_pull.state.on), "tap OFF/ON and the AUTO pull keep the real toggle state")
	world.mp = world._effective_max_mp()
	var cycled: Dictionary = await observe(target, 4.0)
	metrics["b_after_cycle"] = cycled
	check(int(cycled.casts) >= 6 and int(cycled.mp_spent) > 0, "after the tap and AUTO cycle it keeps casting (%d casts, %d MP)" % [int(cycled.casts), int(cycled.mp_spent)])
	await close()

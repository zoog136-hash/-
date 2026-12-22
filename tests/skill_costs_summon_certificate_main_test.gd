extends SceneTree
## Actual Main at 2000x897 with the original pack:
## - 총사's 멀티 샷 / 데스샷 said "총알이 부족합니다" with shop bullets worn, and
##   래피드 샷 asked for a weapon type "총" that no weapon has
## - a summon paid for with materials was gone after every reload
## - 구호 증서 in the bag was never accepted for the experience recovery
## - the starting quick slots held 라이트, a passive that always refuses
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const SHOP_AMMO = preload("res://scripts/shop/source523_ammo.gd")
const RIFLE := 96364
const CERTIFICATE := 895
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SKILL_COSTS_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func start() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	hud = world.hud
	await frames(6)
	world.save_timer = -100000
	world.player.set_physics_process(false)
	world.field_population.set_process(false)

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		await start()
		if check(QA.enter_game(world, "총사"), "a 총사 is ready"):
			pack_ran = true
			world.set_process(false)
			passive_slots()
			gunner()
			await certificate()
			await summon()
		world.queue_free()
		await frames()
	print("SKILL_COSTS_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "skills, summon and certificate on actual Main")))
	quit(0 if failures.is_empty() else 1)

func grant(id: int, amount: int) -> bool:
	return check(INV.commit(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "#%d x%d held: %s" % [id, amount, hud.message_label.text])

func row(name: String) -> Dictionary:
	for record: Dictionary in world.original_skills.catalog.records: if str(record.get("name", "")) == name: return record
	return {}

func learn(name: String) -> Dictionary:
	var record: Dictionary = row(name)
	if not check(not record.is_empty(), name + " is known"): return {}
	world.original_skills.catalog.learned[str(record.id)] = 1
	world.original_skills.catalog.revision += 1
	return record

func passive_slots() -> void:
	var passive: Array = []
	for entry: Variant in world._quickbar_job_skills():
		if str(world.original_skills.catalog.resolve(entry).get("activation", "")) == "passive": passive.append(str(entry.name))
	check(passive.is_empty(), "the starting quick slots are filled from skills that can be cast, not " + str(passive))

func gunner() -> void:
	world.level = 85
	if not grant(RIFLE, 1): return
	var uid: String = ""
	for id: String in world.item_instances: if int(world.item_instances[id].get("record", {}).get("source_item_class_id", 0)) == RIFLE: uid = id
	world._equip_or_acquire_item(world.item_instances[uid].record, false, uid)
	if not check(world._current_weapon_type() == "라이플", "a rifle is worn: %s (%s)" % [world._current_weapon_type(), hud.message_label.text]): return
	var bullet: String = ""
	for id: String in SHOP_AMMO._items():
		var spec: Dictionary = SHOP_AMMO._items()[id]
		if str(spec.family) == "총알" and not SHOP_AMMO.definition(world._find_catalog_item_record(str(spec.name))).is_empty(): bullet = str(spec.name); break
	if not check(not bullet.is_empty(), "the shop sells bullets"): return
	world.inventory[bullet] = 50
	world.equipped_ammo = bullet
	world.mark_ownership_changed()
	world.max_mp = 3000
	world.mp = 3000
	check(world._current_ammo_name() == bullet, "the shop bullets are worn: " + world._current_ammo_name())
	var service: Object = world.original_skills
	for name: String in ["멀티 샷", "데스샷", "래피드 샷"]:
		var record: Dictionary = learn(name)
		if record.is_empty(): continue
		check(service.catalog.enabled(record), name + " can be used with a rifle")
		var skill: Dictionary = service.catalog.resolve(record)
		var needed: int = int(skill.get("items", {}).get("총알", 0))
		skill.items = {"총알":maxi(1, needed)}
		var held: int = int(world.inventory[bullet])
		var plan: Dictionary = service.material_plan(skill)
		evidence[name] = plan.get("spent", {})
		check(str(plan.reason).is_empty() and int(plan.spent.get(bullet, 0)) == int(skill.items["총알"]), "%s is paid with the worn bullets: %s %s" % [name, plan.reason, plan.spent])
		if service.spend(skill): check(int(world.inventory[bullet]) == held - int(skill.items["총알"]), "%s takes them once: %d -> %d" % [name, held, int(world.inventory[bullet])])
	world.equipped_ammo = ""
	check(not str(service.material_plan({"items":{"총알":2}}).reason).is_empty() , "bullets that are not worn are not spent")

func certificate() -> void:
	var service: Object = world.death_recovery
	if not grant(CERTIFICATE, 3): return
	world.level = 85
	world.experience = 0
	for round: int in 3:
		var entry: Dictionary = {"id":str(service.state.next_id), "map":"field", "cause":"시험", "at":service.now(), "level":world.level, "exp":1000, "cost":1000, "exp_claimed":false, "item_claimed":true, "revived":true, "item":{}}
		service.state.next_id = int(service.state.next_id) + 1
		service.state.records.append(entry)
	service.state.last_time = service.now()
	for round: int in 2:
		var free: Dictionary = service.quote(str(service.state.records[round].id), "exp", "free")
		check(service.recover(free).get("ok", false), "free recovery %d: %s" % [round + 1, free.get("message", "")])
	var held: int = units(CERTIFICATE)
	var experience: int = world.experience
	var quote: Dictionary = service.quote(str(service.state.records[2].id), "exp", "certificate")
	if not check(quote.get("ok", false), "the held 구호 증서 is accepted: " + str(quote.get("message", ""))): return
	var done: Dictionary = service.recover(quote)
	check(done.get("ok", false) and units(CERTIFICATE) == held - int(quote.cost) and world.experience == experience + 1000, "one certificate restores the experience once: %d -> %d, %d -> %d (%s)" % [held, units(CERTIFICATE), experience, world.experience, done.get("message", "")])
	check(not service.recover(quote).get("ok", false) and units(CERTIFICATE) == held - int(quote.cost), "the same request does nothing twice")

func units(id: int) -> int:
	var sum: int = 0
	for name: Variant in world.inventory: if str(name).ends_with("원본#%d" % id): sum += int(world.inventory[name])
	return sum

func summon() -> void:
	# The saved state of a running summon, as a cast leaves it.
	world.job_class = "요정"
	var record: Dictionary = {}
	for candidate: Dictionary in world.original_skills.catalog.records:
		if str(candidate.get("mode", "")) != "summon" or str(candidate.get("class", "")) != "요정": continue
		world.original_skills.catalog.learned[str(candidate.id)] = 1
		world.original_skills.catalog.revision += 1
		if world.original_skills.catalog.enabled(candidate): record = candidate; break
	if not check(not record.is_empty(), "요정 has a summon"): return
	var skill: Dictionary = world.original_skills.catalog.resolve(record)
	if not check(world.original_skills.summons.spawn(skill) and world.original_skills.summons.active(), "%s is summoned" % record.name): return
	await frames()
	check(world._save_game(true) == OK, "saved with the summon")
	var left: float = world.original_skills.summons.remaining
	world.queue_free()
	await frames()
	await start()
	for wait: int in 1500:
		await process_frame
		if world.current523_aden_play_active: break
	await frames(30)
	check(world.current523_aden_play_active, "the original field is open again")
	check(world.original_skills.summons.active() and absf(world.original_skills.summons.remaining - left) < 120.0, "the summon is still there after the reload: %s of %s s" % [world.original_skills.summons.remaining, left])

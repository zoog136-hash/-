extends SceneTree
## 오프라인 보상 on actual Main with the original pack (user request 2027-01-01):
## what the last ten minutes of AUTO hunting record, what the time away pays and
## takes, and that closing, a failed write, a reload or a full bag neither
## doubles nor loses anything. The numbers come from offline_reward523.json.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_option_window.gd")
const KEY := "offline_reward523"
const MONSTER := 322
const POTION := 233
const MATERIAL := 236
const HOUR := 3600
var world: Node
var offline: RefCounted
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("OFFLINE_REWARD523_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

const CASES := ["recording", "refusals", "reward", "a_day", "potions_end", "arrows_end", "blessing_end", "timed_dungeon", "rare_grades", "most_kills", "rare_without_blessing", "background_play", "saves", "full_bag", "gaps", "characters", "screens", "cost"]
func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		await frames(6)
		if check(QA.enter_game(world, "기사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			world._clear_monsters()
			world.level = 60
			world.exp_need = world.EXP_PROGRESSION.required_for_level(60, world.exp_need)
			world.max_hp = 1000000
			world.hp = 1000000
			offline = world.offline_reward
			pack_ran = true
			var only: PackedStringArray = []
			for argument: String in OS.get_cmdline_user_args():
				if argument.begins_with("--cases="): only = argument.trim_prefix("--cases=").split(",")
			for name: String in CASES:
				if only.is_empty() or name in only:
					await fresh()
					await call(name)
		world._finish_background_save(true)
		world.queue_free()
		await frames()
	print("OFFLINE_REWARD523_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "the offline reward on actual Main")))
	quit(0 if failures.is_empty() else 1)

# --- shared -------------------------------------------------------------------

func fresh() -> void:
	if not world.current523_aden_source_active() or world.field_map.is_safe(world.player.global_position):
		world.set_process(true)
		await QA.wait_for_aden_source(self, world)
		world.set_process(false)
		var waive: Array = world.MAP523_ARRIVAL_WAIVE + world.CURRENT523_ADEN_PLAY.WALK_IN_WAIVE
		var moved: Dictionary = world.content523_enter_land(4, [33265, 32412, 33269, 32416], waive)
		check(moved.ok, "the field is entered: %s" % moved.reason)
	offline.import_state(null)
	offline._settled = true
	offline.record.hunting = false
	world.player.auto_enabled = true
	world.hp = 1000000
	world.experience = 0
	bless(50000)

func bless(points: int) -> void:
	world.ain_service.blessing = points
	world.ain_service.spend_remainder = 0.0
	world.ain_service.last_regen_at = int(Time.get_unix_time_from_system())

## Play time as the frames bring it.
func play(seconds: int) -> void:
	for second: int in seconds: offline.tick(1.0)

func name_of(id: int) -> String: return str(D.variant_item(D.definition_id(str(id)).get("native_record", {}), 1).get("name", ""))

func grant(id: int, amount: int) -> String:
	var staged: Dictionary = INV.stage(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if check(staged.get("ok", false), "#%d granted: %s" % [id, staged.get("error", "")]):
		world.inventory = staged.overrides.inventory
		world.item_instances = staged.overrides.item_instances
	return name_of(id)

func set_held(id: int, amount: int) -> String:
	var name: String = name_of(id)
	if int(world.inventory.get(name, 0)) > amount: check(offline._debit(name, int(world.inventory[name]) - amount), name + " taken")
	elif int(world.inventory.get(name, 0)) < amount: grant(id, amount - int(world.inventory.get(name, 0)))
	return name

func held(id: int) -> int: return int(world.inventory.get(name_of(id), 0))

func kill(npc_id: int = MONSTER, boss: bool = false) -> int:
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"검증 대상", "lv":1, "hp":1000, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":int(SOURCE.row("NpcClass", npc_id).Exp), "boss":boss}, world.player, world, null)
	actor.is_boss = boss
	actor.source_m_npc_id = npc_id
	actor.set_process(false)
	actor.set_physics_process(false)
	var before: int = world.experience
	actor.dead = true
	world._on_monster_died(actor)
	actor.queue_free()
	return world.experience - before

## An original drop of this kind on the floor, picked up.
func collect(entry: Dictionary, amount: int, batch: String) -> void:
	var drop: Button = world._spawn_ground_drop(str(entry.item_name), world.player.global_position, amount, batch, D.ground_metadata(entry))
	await create_timer(1.5).timeout
	check(drop != null and world._collect_ground_drop(drop), "%s picked up: %s" % [entry.item_name, world.hud.message_label.text])

func drop_identity(npc_id: int = MONSTER) -> Dictionary:
	var record: Dictionary = world.BASE508.npc_record(npc_id, {"atk":8, "speed":70.0, "drop":[]})
	var projected: Variant = world.patch523_npc_spells.catalog.project_actor_record(record)
	return D.identity(projected if projected is Dictionary else record, world.patch523_npc_spells.catalog)

func common_drop() -> Dictionary:
	var groups: Dictionary = LOOT.ADDED_DROPS.extend(LOOT.REWARD_ROW_DROPS.candidates_for_roll(drop_identity(), world.loot_catalog, true), drop_identity(), world.loot_catalog)
	for i: int in 200000:
		for entry: Dictionary in LOOT.roll_patch523(groups, false, world.rng):
			if not offline._rare(offline.item_key(entry.item_record)) and not D.equipment(entry.item_record) and not world.HUNT_ADENA.is_adena_drop(entry): return entry
	return {}

## In the background for `away` seconds, then the frames until it is settled.
func background(away: int) -> void:
	world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	offline.mark.at = int(Time.get_unix_time_from_system()) - away
	offline.set("_alive", offline.mark.at)
	world.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	offline._shown = true
	for i: int in 5000:
		if offline._settled: break
		offline.tick(1.0)

## A plain sample: `seconds` of hunting with these sums.
func hunted(seconds: int, sums: Dictionary, counts: Dictionary = {}) -> void:
	play(seconds)
	for key: String in sums: offline.record.add(key, sums[key])
	for kind: String in counts:
		for name: String in counts[kind]: offline.record.count(kind, name, counts[kind][name])

func settle(away: int) -> bool:
	offline.export_state()
	return offline.settle(int(offline.mark.at) + away)

func near(value: float, due: float, by: float = 1.0) -> bool: return absf(value - due) <= by

# --- what is recorded ------------------------------------------------------------

func recording() -> void:
	play(2)
	var gold: int = world.gold
	var earned: int = kill() + kill()
	var sample: Dictionary = offline.record.sample()
	check(sample.kills == 2 and int(sample.exp) == earned and earned > 0 and int(sample.gold) == world.gold - gold, "two kills: %s" % [sample])
	check(near(sample.ord * world.ain_service.experience_rate() + sample.abs, sample.exp, 2.0), "the experience splits into its rates: %s" % [sample])
	kill(MONSTER, true)
	check(offline.record.sample().kills == 2 and int(offline.record.sample().exp) == earned, "a boss is not recorded")
	var batch: String = world.ground_loot.begin_hunt_batch()
	var entry: Dictionary = common_drop()
	await collect(entry, 3, batch)
	await collect(entry, 2, "")
	offline._boss_batches[batch] = true
	await collect(entry, 4, batch)
	check(offline.record.sample().items == {offline.item_key(entry.item_record):3}, "only the monster's drop: %s" % [offline.record.sample().items])
	# AUTO drinks from the quick slot at low HP.
	var potion: String = set_held(POTION, 50)
	var slots: Array = world.quickslots.duplicate(true)
	for i: int in world.quickslots.size(): world.quickslots[i] = {}
	world.quickslots[0] = {"kind":"item", "id":potion, "auto":true}
	world.item_use_cooldowns = {}
	world.hp = 1000
	for i: int in 5: if held(POTION) == 50: world._run_auto_item_quickslots(1.0)
	world.quickslots = slots
	world.hp = 1000000
	check(offline.record.sample().hp == {potion:1}, "a potion is recorded")
	# Away from AUTO or in a village nothing is added, the time still passes.
	world.player.auto_enabled = false
	play(3)
	kill()
	sample = offline.record.sample()
	check(sample.kills == 2 and sample.played == 5.0 and sample.hunted == 2.0, "AUTO off: %s" % [sample])
	# Ten minutes stay.
	world.player.auto_enabled = true
	play(800)
	sample = offline.record.sample()
	check(offline.record.slots.size() == 10 and sample.played <= 600.0 and sample.played >= 540.0 and sample.kills == 0, "the window is ten minutes: %s" % [sample.played])
	# The power-save screen counts a stretch of its own, bosses too.
	offline.begin_tally()
	var due: int = kill() + kill(MONSTER, true)
	await collect(entry, 2, world.ground_loot.begin_hunt_batch())
	var tally: Dictionary = offline.tally()
	check(tally.experience == due and tally.gold > 0 and tally.revision == 3 and tally.items == [{"item_class_id":int(offline.item_key(entry.item_record).get_slice(":", 0)), "name":offline.display_name(offline.item_key(entry.item_record)), "quantity":2}] and not tally.items[0].name.is_empty(), "a tally since a moment: %s" % [tally])
	offline.end_tally()
	kill()
	check(offline.tally().experience == 0, "no tally after its end")

# --- who gets one -------------------------------------------------------------------

func refusals() -> void:
	var cases: Array = [
		["59 seconds of hunting", func() -> void: hunted(59, {"exp":1000, "gold":1000}), 2 * HOUR],
		["nine minutes away", func() -> void: hunted(120, {"exp":1000}), 9 * 60],
		["the clock went back", func() -> void: hunted(120, {"exp":1000}), -HOUR],
		["AUTO was off", func() -> void:
			hunted(120, {"exp":1000})
			world.player.auto_enabled = false, 2 * HOUR],
		["dead", func() -> void:
			hunted(120, {"exp":1000})
			world.hp = 0, 2 * HOUR],
		["switched off", func() -> void:
			hunted(120, {"exp":1000})
			Prefs.store(Prefs.OFFLINE_REWARD_KEY, "off"), 2 * HOUR],
	]
	for entry: Array in cases:
		await fresh()
		entry[1].call()
		check(not settle(entry[2]) and offline.pending.is_empty(), "no reward: " + str(entry[0]))
		Prefs.store(Prefs.OFFLINE_REWARD_KEY, "on")
	await fresh()
	hunted(120, {"exp":1000})
	check(settle(600) and not offline.pending.is_empty(), "ten minutes are enough")
	# A village: the record's own question.
	await fresh()
	var point: Vector2 = world.player.global_position
	var safe: Variant = safe_point()
	if check(safe != null, "the field has a safe place"):
		world.player.global_position = safe
		check(not offline.hunting_now(), "no hunting in a safe place")
		world.player.global_position = point
	check(offline.hunting_now(), "hunting on the field")

func safe_point() -> Variant:
	var bounds: Rect2 = world.field_map.bounds if "bounds" in world.field_map else Rect2(Vector2.ZERO, Vector2(world.field_map.world_size))
	for x: int in 120:
		for y: int in 120:
			var point: Vector2 = bounds.position + bounds.size * Vector2(x, y) / 120.0
			if world.field_map.is_safe(point): return point
	return null

# --- the amounts ----------------------------------------------------------------------

func reward() -> void:
	# 퓨어 엘릭서 and 다이아 come from the sample, which the hunt's own lower
	# rates (hunt_drop_rates523) have already thinned: not from the rolls.
	check(not offline._rare("4141:1") and not offline._rare(offline.DIAMOND), "퓨어 엘릭서 and 다이아 are counted, not rolled")
	hunted(600, {"exp":600000, "ord":80000, "gold":60000, "coin":20000, "blessing":100}, {"items":{"%d:1" % MATERIAL:60}})
	check(settle(2 * HOUR), "two hours away")
	var paid: Dictionary = offline.pending
	# 1000 a second * 50 % * 7200 s.
	check(near(paid.exp, 3600000) and near(paid.gold, 360000) and paid.items.get("%d:1" % MATERIAL) in [359, 360, 361] and paid.seconds == 7200, "half of the rate for two hours: %s" % [paid])
	check(near(50000 - world.ain_service.blessing, 600), "the blessing is used at the same rate: %d" % world.ain_service.blessing)
	check(offline.record.slots.is_empty(), "the record is used up")
	await fresh()
	hunted(600, {"exp":600000})
	var longest: int = int(offline.rule("maximum_away_hours")) * HOUR
	check(settle(longest + 16 * HOUR) and offline.pending.seconds == longest and near(offline.pending.exp, 500.0 * longest), "more than the longest time pays the longest: %s" % [offline.pending])
	# Half of the window in a village pays half of the rate.
	await fresh()
	hunted(300, {"exp":300000})
	world.player.auto_enabled = false
	play(299)
	world.player.auto_enabled = true
	play(1)
	check(settle(2 * HOUR) and near(offline.pending.exp, 1800000), "time without hunting lowers the rate: %s" % [offline.pending])
	# Not taken, then away again.
	hunted(600, {"exp":600000})
	check(settle(2 * HOUR) and near(offline.pending.exp, 5400000) and offline.pending.seconds == 4 * HOUR, "a waiting reward grows: %s" % [offline.pending])
	var before: int = world.experience
	var level: int = world.level
	var need: int = world.exp_need
	var due: int = int(offline.pending.exp)
	check(offline.claim().ok and offline.pending.is_empty(), "taken")
	check(world.level > level or world.experience == before + due, "the experience is paid: level %d -> %d, %d" % [level, world.level, world.experience])
	# The level comes by the game's own rule.
	await fresh()
	level = world.level
	need = world.exp_need
	hunted(600, {"exp":float(need)})
	check(settle(2 * HOUR) and offline.claim().ok and world.level > level, "a level up from the reward: %d -> %d" % [level, world.level])
	check(offline.claim().ok == false, "nothing is paid twice")

## User decision 2027-01-02: up to 24 hours.
func a_day() -> void:
	check(int(offline.rule("maximum_away_hours")) == 24, "a day at most")
	for hours: Array in [[20, 20], [30, 24]]:
		await fresh()
		hunted(600, {"exp":600000, "gold":60000}, {"items":{"%d:1" % MATERIAL:600}})
		var due: int = int(hours[1]) * HOUR
		check(settle(int(hours[0]) * HOUR) and offline.pending.seconds == due and near(offline.pending.exp, 500.0 * due) and near(offline.pending.gold, 50.0 * due) and near(offline.pending.items.get("%d:1" % MATERIAL, 0), 0.5 * due), "%d hours away pay %d: %s" % [hours[0], hours[1], offline.pending])
	# 0.05 potions a second away: 1,800 last ten hours of the thirty.
	await fresh()
	var potion: String = set_held(POTION, 1800)
	hunted(600, {"exp":600000}, {"hp":{potion:60}})
	check(settle(30 * HOUR) and near(offline.pending.seconds, 10 * HOUR) and offline.pending.stopped == "물약 소진" and near(offline.pending.exp, 500.0 * 10 * HOUR, 600) and held(POTION) <= 1, "the potions end it after ten hours: %s, %d left" % [offline.pending, held(POTION)])
	check(world._save_game(true) == OK, "and the bag is whole")

func potions_end() -> void:
	var potion: String = set_held(POTION, 30)
	hunted(600, {"exp":600000}, {"hp":{potion:60}})
	# 0.05 potions a second away: thirty last 600 s.
	check(settle(2 * HOUR) and near(offline.pending.seconds, 600) and offline.pending.stopped == "물약 소진" and near(offline.pending.exp, 300000, 600), "the hunt ends with the potions: %s" % [offline.pending])
	check(held(POTION) <= 1 and near(int(offline.pending.hp.get(potion, 0)), 30), "they are used: %d left" % held(POTION))
	check(world._save_game(true) == OK, "and the bag is whole")
	await fresh()
	set_held(POTION, 1000)
	hunted(600, {"exp":600000}, {"hp":{potion:60}})
	check(settle(2 * HOUR) and offline.pending.stopped == "" and near(held(POTION), 1000 - 360), "enough potions: %d left" % held(POTION))

## Arrows are counted by what the real shots take out of the bag.
func arrows_end() -> void:
	# The arrows of the original merchant: units counted under their name.
	var bow: String = grant(int(world.source_shop.catalog.merchant_offer(2602).goods.ItemClassID), 1)
	var arrows: String = str(world.source_shop.quote_merchant(2011).name)
	world.inventory[arrows] = 43
	var job: String = world.job_class
	world.job_class = "요정"
	for name: String in [bow, arrows]:
		var uids: Array = world.item_instances.keys().filter(func(uid: String) -> bool: return world.item_instances[uid].get("name") == name)
		world._on_inventory_item_activated(name + "@@@" + str(uids[0]) if not uids.is_empty() else name)
		await frames()
	play(1)
	check(world._current_ammo_name() == arrows and range(3).all(func(_shot: int) -> bool: return world._consume_weapon_ammo()) and int(world.inventory.get(arrows, 0)) == 40, "three arrows are shot: %s" % [[world._current_ammo_name(), arrows, int(world.inventory.get(arrows, 0)), world.hud.message_label.text]])
	play(59)
	check(offline.record.sample().ammo == {arrows:3}, "three are recorded: %s" % [offline.record.sample().ammo])
	# 0.025 a second away: forty last 1600 s.
	check(settle(2 * HOUR) and near(offline.pending.seconds, 1600) and offline.pending.stopped == "화살 소진" and int(world.inventory.get(arrows, 0)) <= 1, "the hunt ends with the arrows: %s, %d left" % [offline.pending, int(world.inventory.get(arrows, 0))])
	check(world._save_game(true) == OK, "and the bag is whole")
	# A skill that pays an original stack of a material with its arrows.
	grant(254, 5)
	world.inventory[arrows] = 3000
	check(world.original_skills.spend({"id":"test", "mp":0, "items":{"화살":2, "마력의 돌":1}}) and offline.record.sample().ammo == {arrows:2}, "nor does a material hide them: %s" % [offline.record.sample().ammo])
	# 엘리멘탈 웨폰 shoots on without arrows.
	await fresh()
	world.inventory[arrows] = 60
	hunted(600, {"exp":600000}, {"ammo":{arrows:600}})
	var runtime: Object = world.original_skills.local_runtime
	var learned: Variant = world.original_skills.catalog.learned.get(runtime.ELEMENTAL_WEAPON)
	world.original_skills.catalog.learned[runtime.ELEMENTAL_WEAPON] = 1
	world._elemental_weapon()
	runtime._elemental_weapon = {"arrow":{}, "element":"water"}
	offline.export_state()
	check(offline.settle(int(offline.mark.at) + 2 * HOUR) and offline.pending.seconds == 7200 and offline.pending.stopped == "" and int(world.inventory.get(arrows, 0)) == 0, "the hunt goes on without arrows: %s" % [offline.pending])
	if learned == null: world.original_skills.catalog.learned.erase(runtime.ELEMENTAL_WEAPON)
	else: world.original_skills.catalog.learned[runtime.ELEMENTAL_WEAPON] = learned
	runtime._elemental_weapon_key = []
	runtime._elemental_weapon = {}
	# One kind is gone: the other is used in its place.
	await fresh()
	var others: String = str(world.source_shop.quote_merchant(10161).name)
	world.inventory[arrows] = 0
	world.inventory[others] = 5000
	hunted(600, {"exp":600000}, {"ammo":{arrows:70, others:50}})
	check(settle(8 * HOUR) and near(int(world.inventory[others]), 5000 - 2880), "both kinds come from the one that is left: %d" % world.inventory[others])
	world.inventory[others] = 0
	# Back from the background: what the reward took is no shot of the next
	# second, nor are arrows that leave the bag in another way.
	await fresh()
	world.inventory[arrows] = 3000
	play(60)
	check(world._consume_weapon_ammo(), "one more shot")
	check(world._spend_skill_mp({"mp":0, "ammo_per_hit":1, "hits":2}) and offline.record.sample().ammo == {arrows:3}, "a skill's arrows are shots: %s" % [offline.record.sample().ammo])
	check(world.original_skills.spend({"id":"test", "mp":0, "items":{"화살":4}}) and offline.record.sample().ammo == {arrows:7}, "an original skill's too: %s" % [offline.record.sample().ammo])
	play(1)
	background(2 * HOUR)
	var left: int = int(world.inventory.get(arrows, 0))
	play(3)
	world.inventory[arrows] = left - 500
	play(3)
	check(left < 2999 and offline.record.sample().ammo.is_empty(), "no shot was made since: %d left, %s" % [left, offline.record.sample().ammo])
	world.job_class = job

func blessing_end() -> void:
	# The rates of an empty gauge, and those under 드래곤의 보호.
	bless(0)
	world.ain_service.dragon_orb_expires_at = 0
	var dry: Array = [world.ain_service.experience_rate(), world.ain_service.adena_rate()]
	world.ain_service.dragon_orb_expires_at = int(Time.get_unix_time_from_system()) + HOUR
	var kept: Array = [world.ain_service.experience_rate(), world.ain_service.adena_rate()]
	world.ain_service.dragon_orb_expires_at = 0
	hunted(600, {"exp":600000, "ord":80000, "gold":60000, "coin":20000, "blessing":600}, {"items":{"%d:1" % MATERIAL:600}})
	bless(1800)
	# 0.5 a second: one hour of two with the blessing.
	check(settle(2 * HOUR) and world.ain_service.blessing == 0, "the blessing runs out")
	var due: float = 600000 * 3 + 80000 * dry[0] * 3
	var coins: float = 60000 * 3 + 20000 * dry[1] * 3
	check(near(offline.pending.exp, due, 2) and near(offline.pending.gold, coins, 2), "the rest at the rates without it: %s, due %s %s" % [offline.pending, due, coins])
	check(offline._drops_dry(offline.DIAMOND), "다이아 needs no blessing")
	# 드래곤의 보호 ends 90 minutes after the game closed: an hour with the
	# blessing, half an hour with it alone, half an hour with nothing.
	await fresh()
	hunted(600, {"exp":600000, "ord":80000, "gold":60000, "coin":20000, "blessing":600})
	bless(1800)
	world.ain_service.dragon_orb_expires_at = int(Time.get_unix_time_from_system()) + HOUR * 3 / 2
	check(settle(2 * HOUR), "settled")
	due = 600000 * 3 + 80000 * 1.5 * (kept[0] + dry[0])
	coins = 60000 * 3 + 20000 * 1.5 * (kept[1] + dry[1])
	check(kept[0] > dry[0] and near(offline.pending.exp, due, 200) and near(offline.pending.gold, coins, 50), "each part at its rates: %s, due %s %s" % [offline.pending, due, coins])
	# A hunt that had nothing but 드래곤의 보호, which ends after an hour.
	await fresh()
	bless(0)
	hunted(600, {"exp":80000 * kept[0], "ord":80000, "kills":10, "open":10})
	world.ain_service.dragon_orb_expires_at = int(Time.get_unix_time_from_system()) + HOUR
	check(settle(2 * HOUR), "settled")
	due = 80000 * 3 * (kept[0] + dry[0])
	check(near(offline.pending.exp, due, 200), "only as long as it lasts: %s, due %s" % [offline.pending, due])
	# The same when the gauge has filled a little by the return.
	await fresh()
	bless(0)
	hunted(600, {"exp":80000 * kept[0], "ord":80000, "kills":10, "open":10})
	world.ain_service.dragon_orb_expires_at = int(Time.get_unix_time_from_system()) + HOUR
	offline.export_state()
	bless(100)
	check(offline.settle(int(offline.mark.at) + 2 * HOUR) and near(offline.pending.exp, due, 200), "the gauge of the closing counts: %s, due %s" % [offline.pending, due])
	world.ain_service.dragon_orb_expires_at = 0
	# A short hunt whose kills cost no whole point yet, with the gauge filled.
	await fresh()
	hunted(600, {"exp":600000, "ord":80000, "kills":1, "open":1})
	check(settle(2 * HOUR) and near(offline.pending.exp, 3600000), "a filled gauge is no empty one: %s" % [offline.pending])

func timed_dungeon() -> void:
	var play_state: Dictionary = world.dungeon_play.state
	var next: Dictionary = play_state.duplicate(true)
	var group: String = str(next.pools.keys()[0]) if not next.pools.is_empty() else "1"
	next.pools[group] = {"base":1000, "bonus":500, "period":0}
	next.active = {"kind":"special", "status":"active", "id":"test", "stage_id":0, "groups":[int(group)], "last":int(Time.get_unix_time_from_system())}
	world.dungeon_play.state = next
	hunted(600, {"exp":600000})
	check(settle(2 * HOUR) and offline.pending.seconds == 1500 and near(offline.pending.exp, 750000) and offline.pending.stopped == "던전 이용 시간 소진", "only the time that is left: %s" % [offline.pending])
	var pool: Dictionary = world.dungeon_play.state.pools[group]
	check(pool.base == 0 and pool.bonus == 0, "and it is used: %s" % [pool])
	# One second is left; by the time of the settling the run has ended.
	for filled: bool in [false, true]:
		await fresh()
		next = next.duplicate(true)
		next.pools[group] = {"base":1, "bonus":0, "period":0}
		next.active = {"kind":"special", "status":"active", "id":"test", "stage_id":0, "groups":[int(group)], "last":int(Time.get_unix_time_from_system())}
		world.dungeon_play.state = next
		hunted(600, {"exp":600000})
		offline.export_state()
		next = next.duplicate(true)
		next.active = {}
		next.pools[group] = {"base":3600, "bonus":0, "period":1} if filled else {"base":0, "bonus":0, "period":0}
		world.dungeon_play.state = next
		offline.settle(int(offline.mark.at) + 8 * HOUR)
		check(int(offline.pending.get("seconds", 0)) <= 1 and int(world.dungeon_play.state.pools[group].base) == (3600 if filled else 0), "the time left when the game closed: %s" % [offline.pending])
	world.dungeon_play.state = play_state

## 영웅 and up come from the monsters' own rolls, never from the sample.
func rare_grades() -> void:
	var rare: String = ""
	for row: Dictionary in SOURCE.rows("ItemClass"):
		if offline._grade_value(int(row.ID)) >= 4: rare = str(int(row.ID)); break
	check(offline._rare(rare + ":1") and not offline._rare("%d:1" % MATERIAL), "the grade decides")
	var identity: Dictionary = drop_identity()
	check(D.native(identity), "the monster has its drop identity")
	hunted(600, {"exp":1}, {"npc":{str(MONSTER):600}})
	offline.record.identities[str(MONSTER)] = identity
	offline.export_state()
	# In the background for longer than is paid, its save refused. The clock goes
	# on while the frames settle it: past the bound the time is exact.
	var longest_away: int = int(offline.rule("maximum_away_hours")) * HOUR
	offline.mark = {}
	world.source_save_blocked = true
	world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	world.source_save_blocked = false
	offline.mark.at = int(Time.get_unix_time_from_system()) - longest_away - HOUR
	offline.set("_alive", offline.mark.at)
	# As a start does it: over frames, then one save and the window.
	world.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	offline._shown = true
	var turns: int = 0
	var longest: int = 0
	while not offline._settled and turns < 5000:
		var started: int = Time.get_ticks_usec()
		offline.tick(1.0)
		if offline._settled: break
		longest = maxi(longest, Time.get_ticks_usec() - started)
		turns += 1
	evidence["rare_frames"] = [turns, longest]
	check(offline._settled and offline.pending.get("seconds") == longest_away, "the longest time is settled: %s" % [offline.pending])
	var items: Dictionary = offline.pending.get("items", {})
	evidence["rare"] = items
	check(not items.is_empty(), "%d kills bring a rare one" % (longest_away / 2))
	check(items.keys().all(func(key: String) -> bool: return offline._rare(key)), "only rare grades: %s" % [items])

## A fast hunt of a whole day reaches the bound of the rolls: the frames go on.
func most_kills() -> void:
	var most: int = int(offline.rule("rare_kills_maximum"))
	hunted(600, {"exp":1, "kills":1000, "open":1000}, {"npc":{str(MONSTER):1000}})
	offline.record.identities[str(MONSTER)] = drop_identity()
	offline.export_state()
	var plan: Dictionary = offline._plan(int(offline.mark.at) + 24 * HOUR)
	var job: Dictionary = offline._rare_rolls(plan, int(offline.mark.at) + 24 * HOUR)
	check(near(1000.0 * plan.factor, 72000, 2) and job.queue.size() == 1 and int(job.queue[0].kills) == most, "no more than %d rolls: %s" % [most, job.queue.map(func(row: Dictionary) -> int: return row.kills)])
	var turns: int = 0
	var longest: int = 0
	var begun: int = Time.get_ticks_usec()
	var done: bool = false
	while not done and turns < 20000:
		var started: int = Time.get_ticks_usec()
		done = offline._roll(job, offline.ROLL_BUDGET_USEC)
		longest = maxi(longest, Time.get_ticks_usec() - started)
		turns += 1
	evidence["most_kills"] = {"kills":most, "frames":turns, "longest_us":longest, "total_ms":(Time.get_ticks_usec() - begun) / 1000, "kinds":job.items.size()}
	check(done and job.queue.is_empty(), "all are rolled: %s" % [evidence.most_kills])
	offline.record.clear()

## Without the blessing the real kills drop only what needs none; the rolls for
## the time away do the same.
func rare_without_blessing() -> void:
	var needing: Array = []
	for points: int in [0, 50000]:
		var found: Dictionary = {}
		for npc: int in [63022, 71904, 18161]:
			await fresh()
			bless(points)
			if points == 0: world.ain_service.dragon_orb_expires_at = 0
			play(60)
			for i: int in 3: kill(npc)
			offline.record.count("npc", str(npc), 597)
			offline.record.identities[str(npc)] = drop_identity(npc)
			for turn: int in 3:
				var slots: Array[Dictionary] = offline.record.slots.duplicate(true)
				var identities: Dictionary = offline.record.identities.duplicate(true)
				settle(2 * HOUR)
				offline.record.slots = slots
				offline.record.identities = identities
			found.merge(offline.pending.get("items", {}))
		needing = found.keys().filter(func(key: String) -> bool: return offline._rare(key) and not offline._drops_dry(key))
		evidence["rare_at_%d" % points] = [found.size(), needing.size()]
		check(needing.is_empty() if points == 0 else not needing.is_empty(), "blessing %d: %s" % [points, needing])

# --- saves ------------------------------------------------------------------------------

func reload() -> void:
	world._load_game(true)
	offline = world.offline_reward

func saves() -> void:
	set_held(MATERIAL, 0)
	var potion: String = set_held(POTION, 400)
	hunted(600, {"exp":600000, "gold":60000}, {"hp":{potion:60}, "items":{"%d:1" % MATERIAL:60}})
	check(world._save_game(true) == OK, "saved while hunting")
	# The game is killed here. Twice the next start is killed before its save.
	for turn: int in 2:
		reload()
		check(offline.mark.get("hunting") == true and offline.pending.is_empty() and near(offline.record.sample().exp, 600000) and held(POTION) == 400, "start %d finds the record: %s" % [turn, offline.mark])
		check(offline.settle(int(offline.mark.at) + 2 * HOUR) and near(offline.pending.exp, 3600000), "start %d settles" % turn)
	offline._settled = true
	check(world._save_game_durable(true) == OK, "the settled state is saved")
	var left: int = held(POTION)
	var waiting: Dictionary = offline.pending.duplicate(true)
	# Killed with the window open.
	reload()
	check(near(offline.pending.exp, waiting.exp, 0) and offline.pending.items == waiting.items and held(POTION) == left and left < 400, "the reward waits after a restart, the potions are used once: %d" % held(POTION))
	check(not offline.settle(int(offline.mark.at) + 2 * HOUR), "the same time is not settled again")
	# A disk that refuses the write.
	var path: String = world.save_path()
	var gold: int = world.gold
	var materials: int = held(MATERIAL)
	offline._settled = true
	world.source_save_blocked = true
	var refused: Dictionary = offline.claim()
	world.source_save_blocked = false
	check(not refused.ok and world.gold == gold and held(MATERIAL) == materials and offline.pending.items == waiting.items, "a failed write pays nothing and keeps the reward: %s" % [refused])
	var level: int = world.level
	check(offline.claim().ok and world.gold == gold + int(waiting.gold) and held(MATERIAL) == materials + int(waiting.items.values()[0]) and world.level >= level, "taken: %s" % [[path, world.hud.message_label.text, gold, world.gold, held(MATERIAL), materials, waiting, offline.pending]])
	# Killed right after the claim's own write.
	reload()
	check(offline.pending.is_empty() and world.gold == gold + int(waiting.gold) and held(MATERIAL) == materials + int(waiting.items.values()[0]) and not offline.claim().ok, "after a restart it is paid once")
	# An old save has no record; a damaged one is bounded.
	offline.import_state(null)
	check(offline.pending.is_empty() and not offline.settle(int(Time.get_unix_time_from_system()) + 9 * HOUR), "an old save has nothing to pay")
	offline.import_state({"record":{"slots":[3, {"exp":-5, "items":{"a":"b"}}]}, "mark":4, "pending":{"exp":-1}})
	check(offline.pending.is_empty() and offline.mark.is_empty() and offline.record.sample().exp == 0.0, "a damaged record is empty")
	for at: Variant in [null, [], {}, "x", NAN]:
		offline.import_state({"record":{}, "mark":{"at":at, "hunting":true, "place":""}, "pending":{}})
		check(offline.mark.is_empty() and not offline.settle(int(Time.get_unix_time_from_system()) + 9 * HOUR), "a damaged time has nothing to pay: %s" % [at])
	offline._settled = true
	check(world._save_game(true) == OK, "and the game saves")

func full_bag() -> void:
	hunted(600, {"exp":600, "gold":600}, {"items":{"%d:1" % MATERIAL:60}})
	check(settle(2 * HOUR), "settled")
	var key: String = "%d:1" % MATERIAL
	offline.pending.items[key] = 100000000
	var before: int = held(MATERIAL)
	var gold: int = world.gold
	var paid: int = int(offline.pending.gold)
	var result: Dictionary = offline.claim()
	var took: int = held(MATERIAL) - before
	check(result.ok and took > 0 and offline.pending.items == {key:100000000 - took} and offline.pending.gold == 0 and offline.pending.exp == 0 and world.gold == gold + paid, "what fits is taken, the rest waits: %d, %s" % [took, offline.pending])
	reload()
	check(offline.pending.items.get(key) == 100000000 - took and held(MATERIAL) == before + took, "also after a restart")
	result = offline.claim()
	check(not result.ok and str(result.message).contains("받지 못했습니다") and held(MATERIAL) == before + took and not offline.pending.is_empty() and world.gold == gold + paid, "a full bag takes nothing more: %s" % [result])
	# The next reward joins it, and its experience and adena are shown.
	var rest: Dictionary = offline.pending.duplicate(true)
	await fresh()
	offline.pending = rest
	hunted(600, {"exp":600, "gold":600})
	check(settle(2 * HOUR) and offline.pending.exp == 3600 and offline.pending.seconds == 7200, "a new reward joins: %s" % [offline.pending])
	var window: RefCounted = load("res://scripts/ui/original_ui/source_main_offline_reward_window.gd").new()
	window._owner = weakref(offline)
	check(str(window.lines()).contains("EXP +3,600") and str(window.lines()).contains("아데나 +3,600"), "and is shown: %s" % [window.lines()])
	offline.pending = {}
	offline._debit(name_of(MATERIAL), took)

## The frames went on in the background: that time was played, not away.
func background_play() -> void:
	hunted(600, {"exp":600000})
	world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	offline.mark.at = int(Time.get_unix_time_from_system()) - 3 * HOUR
	play(2)
	world.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	play(2)
	check(offline.pending.is_empty(), "played time is not paid again: %s" % [offline.pending])

## What the review of the first version found besides.
func gaps() -> void:
	# Locked arrows: shots ask no lock of them, so the time away does not either.
	var arrows: String = str(world.source_shop.quote_merchant(2011).name)
	world.inventory[arrows] = 1000
	world.ui_preferences["item_locks"] = {arrows:true}
	check(world._item_locked(arrows), "the arrows are locked")
	hunted(600, {"exp":600000}, {"ammo":{arrows:60}})
	check(settle(2 * HOUR) and offline.pending.seconds == 7200 and near(int(world.inventory[arrows]), 640), "locked arrows are shot: %s, %d" % [offline.pending, world.inventory[arrows]])
	await fresh()
	var potion: String = set_held(POTION, 100)
	world.ui_preferences["item_locks"] = {potion:true}
	hunted(600, {"exp":600000}, {"hp":{potion:60}})
	check(settle(2 * HOUR) and held(POTION) == 100 and offline.pending.seconds == 0 and offline.pending.stopped == "물약 소진" and offline.pending.exp == 0, "locked potions stay, and the window says why nothing came: %s" % [offline.pending])
	world.ui_preferences["item_locks"] = {}
	check(offline.claim().ok and offline.pending.is_empty(), "and it closes")
	# Coins of a wallet the character has need no free slot.
	await fresh()
	var bag: Object = world.hud.lineage_inventory_ui
	var capacity: int = world._merchant_free_slots()
	var fillers: Array = []
	world.inventory["변신 제작 코인"] = 5
	world.inventory.erase("마법인형 제작 코인")
	while world._merchant_free_slots() > 0 and fillers.size() < 600:
		fillers.append("시험 물건 %d" % fillers.size())
		world.inventory[fillers[-1]] = 1
	check(world._merchant_free_slots() == 0, "no slot is free: %d of %d, %s" % [world._merchant_free_slots(), capacity, bag != null])
	offline.pending = {"seconds":60, "place":"", "stopped":"", "exp":1, "gold":1, "blessing":0, "items":{"3242:1":3, "3252:1":2}, "hp":{}, "ammo":{}, "used":{}}
	offline.claim()
	check(int(world.inventory["변신 제작 코인"]) == 8 and offline.pending.get("items", {}) == {"3252:1":2}, "the held coin comes, the new one waits: %s, %s" % [world.inventory["변신 제작 코인"], offline.pending])
	for name: String in fillers: world.inventory.erase(name)
	# An item that cannot be given now waits.
	await fresh()
	offline.pending = {"seconds":60, "place":"", "stopped":"", "exp":1, "gold":1, "blessing":0, "items":{"999999999:1":5}, "hp":{}, "ammo":{}, "used":{}}
	offline.claim()
	check(offline.pending.get("items", {}) == {"999999999:1":5}, "nothing is thrown away: %s" % [offline.pending])
	# Taken while hunting: the hunt's own mark is in that save.
	await fresh()
	hunted(120, {"exp":1000})
	offline.pending = {"seconds":60, "place":"", "stopped":"", "exp":1, "gold":1, "blessing":0, "items":{}, "hp":{}, "ammo":{}, "used":{}}
	check(offline.claim().ok, "taken while hunting")
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(state[KEY].mark.hunting == true and state[KEY].pending.is_empty(), "the hunt goes on: %s" % [state[KEY].mark])
	# The same before a new time away is settled: it is still owed after a restart.
	offline.pending = {"seconds":60, "place":"", "stopped":"", "exp":1, "gold":1, "blessing":0, "items":{}, "hp":{}, "ammo":{}, "used":{}}
	offline.mark.at = int(Time.get_unix_time_from_system()) - 6 * HOUR
	offline._settled = false
	var away: int = int(offline.mark.at)
	check(offline.claim().ok, "the older one is taken first")
	state = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(int(state[KEY].mark.at) == away and state[KEY].mark.hunting == true, "the new time away is kept: %s" % [state[KEY].mark])
	offline._settled = true
	# Another version played on with this save: its state is newer than the mark.
	offline.import_state(state[KEY], state)
	check(offline.mark.get("hunting") == true, "its own save is known")
	var newer: Dictionary = state.duplicate()
	newer.experience = float(state.experience) + 5.0
	offline.import_state(state[KEY], newer)
	check(offline.mark.is_empty(), "a mark of an older state is not")
	# Damaged minutes.
	for slot: Dictionary in [{"hunted":600, "exp":1000}, {"played":0, "hunted":600, "exp":1000}, {"played":60, "hunted":6000, "exp":1e18, "items":{"1:1":1e15}}]:
		await fresh()
		offline.record.import_state({"slots":[slot]})
		offline.record.hunting = true
		offline._note_mark()
		offline.settle(int(offline.mark.at) + 8 * HOUR)
		var got: int = int(offline.pending.get("exp", 0))
		check(got >= 0 and got <= 24 * 10 * 1000000000000 and (slot.get("played", 0) > 0 or offline.pending.is_empty()), "a damaged minute is harmless: %s" % [offline.pending])
	# Monsters that left the ten minutes leave the record too.
	await fresh()
	play(1)
	offline.record.count("npc", "5", 1)
	offline.record.identities["5"] = {"kind":"x"}
	play(700)
	check(offline.record.identities.is_empty(), "an old monster is forgotten: %s" % [offline.record.identities])

## Two characters of one account: choosing another one ends its old mark.
func characters() -> void:
	var store: RefCounted = ACCOUNT.new()
	store.path = "user://offline_reward523_accounts.json"
	var classes: RefCounted = load("res://scripts/characters/class_catalog.gd").new()
	if not check(classes.configure() and store.open().get("ok", false), "a new account"): return
	var ids: Array = []
	for name: String in ["가시험", "나시험"]: ids.append(str(store.create_character(name, 1, 1, classes).get("id", "")))
	var session: Dictionary = ACCOUNT.session
	var hunting: Dictionary = {"schema":1, "record":{}, "mark":{"at":5, "hunting":true, "place":""}, "pending":{}}
	check(store.select_character(ids[0]).ok, "the first is played")
	store._loaded[ACCOUNT.KEY].characters[1].state[KEY] = hunting.duplicate(true)
	check(store.select_character(ids[1]).ok and store._loaded[KEY].mark.is_empty(), "the other one's old mark is gone: %s" % [store._loaded.get(KEY)])
	store._loaded[KEY] = hunting.duplicate(true)
	store._loaded[ACCOUNT.KEY].characters[1].state[KEY] = hunting.duplicate(true)
	check(store.select_character(ids[1]).ok and store._loaded[KEY].mark.hunting == true, "the same one's stays")
	ACCOUNT.session = session
	DirAccess.remove_absolute(store.path)

# --- the window and the setting ------------------------------------------------------------

func shot(name: String) -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			await frames(20)
			root.get_texture().get_image().save_png(argument.trim_prefix("--shots=") + "/" + name + ".png")

func screens() -> void:
	set_held(MATERIAL, 0)
	var potion: String = set_held(POTION, 600)
	hunted(600, {"exp":60000, "gold":60000, "blessing":30}, {"hp":{potion:60}, "items":{"%d:1" % MATERIAL:10, offline.DIAMOND:30}})
	# Closed for three hours while hunting, then started again: the window
	# comes by itself after the loading.
	offline.export_state()
	offline.mark.at = int(Time.get_unix_time_from_system()) - 3 * HOUR
	offline._settled = false
	check(world._save_game(true) == OK, "saved")
	world._load_game(true)
	world.set_process(true)
	for i: int in 1200:
		await process_frame
		if offline._shown: break
	world.set_process(false)
	check(offline._shown and not offline.pending.is_empty(), "the reward comes with the start: %s" % [offline.pending])
	var window: Object = world.hud.original_main_ui_controller._feature_windows.get("offline_reward")
	evidence["window"] = window != null
	await shot("offline_window")
	if window != null:
		var rows: Array = window.lines()
		evidence["lines"] = rows
		check(rows[0][1].contains("3시간 0분") and str(rows).contains("EXP +") and str(rows).contains("다이아 +") and str(rows).contains("회복제"), "the rows: %s" % [rows])
		var gold: int = world.gold
		check(window._claim().ok and world.gold > gold and offline.pending.is_empty() and not window.is_open(), "받기 pays and closes")
	# 환경 설정 > 자동 사냥.
	offline.pending = {"seconds":600, "place":"", "stopped":"", "exp":10, "gold":10, "blessing":0, "items":{}, "hp":{}, "ammo":{}, "used":{}}
	check(Prefs.UNTOUCHED[Prefs.OFFLINE_REWARD_KEY] == "on", "on by default")
	evidence["option"] = world.hud.original_main_ui_controller.try_open_feature_window("options", [])
	await frames(6)
	var option: Object = world.hud.original_main_ui_controller._feature_windows.get("options")
	if option != null:
		option._tab_requested("control")
		for key: String in option._scrolls: option._scroll_to(key, option._scrolls[key].min)
		await shot("offline_option")
		option.choose(Prefs.OFFLINE_REWARD_KEY, "off")
		check(not offline.enabled(), "Off switches it off")
		option.choose(Prefs.OFFLINE_REWARD_KEY, "on")
		check(offline.enabled(), "On switches it on")
	await shot("offline_option_on")
	offline.pending = {}

func cost() -> void:
	play(2)
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(actor)
	actor.source_m_npc_id = MONSTER
	var started: int = Time.get_ticks_usec()
	for i: int in 1000: offline.add_kill(actor, 10, 1.0, 1.0, 10, 1.0, 1)
	evidence["add_kill_us"] = (Time.get_ticks_usec() - started) / 1000.0
	started = Time.get_ticks_usec()
	for i: int in 1000: offline.tick(0.016)
	evidence["tick_us"] = (Time.get_ticks_usec() - started) / 1000.0
	started = Time.get_ticks_usec()
	for i: int in 100: offline.export_state()
	evidence["export_us"] = (Time.get_ticks_usec() - started) / 100.0
	actor.queue_free()

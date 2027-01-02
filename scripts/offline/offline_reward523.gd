extends RefCounted
## 오프라인 보상 (사용자 요청 2027-01-01 "최근10분간 플레이 기준으로 오프라인 보상").
## Not an original rule: every number is in data/config/offline_reward523.json.
##
## The save carries the last minutes of AUTO hunting (hunt_record523.gd) and
## `mark`: when it was written and whether the character was hunting then. The
## next start turns the time since that save into one reward (settle), which
## waits in `pending` until the player takes it (claim).
## - settle() changes live state only: the record is emptied, potions, arrows,
##   blessing and dungeon time are taken and `pending` is filled. The next save
##   has all of it or none of it, so nothing is paid or taken twice.
## - claim() writes the goods and what is left of `pending` in one save.
const RECORD = preload("res://scripts/offline/hunt_record523.gd")
const RULES_PATH := "res://data/config/offline_reward523.json"
const SAVE_KEY: String = RECORD.SAVE_KEY
const SCHEMA: int = 1
const PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const ITEMS = preload("res://scripts/loot/patch523_monster_drops.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
const PICKUP_RULES = preload("res://scripts/loot/loot_pickup_rules.gd")
const ZERO_BLESSING = preload("res://scripts/loot/zero_blessing_drop523.gd")
const BLESSING_RULES = preload("res://scripts/einasad/einasad523_rules.gd")
const NATIVE = preload("res://scripts/unconfirmed523/runtime.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const ITEM_GRADE = preload("res://scripts/loot/current523_item_grade.gd")
const LAND_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const ROLL_BUDGET_USEC: int = 4000
const QUEST_CONSUME = preload("res://scripts/quests/quest_reward_consumption.gd")
const DIAMOND := "wallet:다이아"
const WINDOW := "offline_reward"

static var _rules: Dictionary = {}
var world: Node
var record: RefCounted = RECORD.new()
## {at, hunting, place} as the last save wrote it; kept until settle() used it.
var mark: Dictionary = {}
## {seconds, place, exp, gold, items, hp, ammo, used, blessing, stopped}; {} for none.
var pending: Dictionary = {}
var _settled: bool = true
## The rare drops of the time away while they are rolled over some frames.
var _rolls: Dictionary = {}
var _shown: bool = false
## Of the last second of hunting: a save on a 523 Land holds the field the
## character came from while it is written, so the map is not asked then.
var _place: String = ""
var _second: float = 0.0
## When play last went on, in device time: frames may run on for a while after
## the app went to the background, and that time was played, not away.
var _alive: int = 0
var _suspended: bool = false
## The app came back and it is not known yet whether the time away is settled.
var _returned: bool = false
var _boss_batches: Dictionary = {}

static func rule(key: String) -> float:
	if _rules.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH))
		if parsed is Dictionary: _rules = parsed
	return float(_rules.get(key, 0))

static func enabled() -> bool: return PREFS.enabled(PREFS.OFFLINE_REWARD_KEY, true)

func configure(owner: Node) -> void:
	world = owner
	record.window = int(rule("window_minutes"))

# --- while playing -----------------------------------------------------------

## AUTO hunting on a field: not dead, not in a village, a siege, a raid's own
## fight or an 오림 run.
func hunting_now() -> bool:
	return is_instance_valid(world.player) and world.player.auto_enabled and int(world.hp) > 0 and not world.death_recovery.blocked() \
		and world.field_map != null and not world.field_map.is_safe(world.player.global_position) \
		and world.ai_users.battle() == null and str(world.dungeon_play.state.active.get("kind", "")) != "orim"

func tick(delta: float) -> void:
	if not _rolls.is_empty(): _roll_on(ROLL_BUDGET_USEC)
	_second += minf(delta, 1.0)
	if _second < 1.0: return
	var seconds: float = _second
	_second = 0.0
	var now: int = int(Time.get_unix_time_from_system())
	if not _suspended or absi(now - _alive) <= 5: _alive = now
	if not _settled or (not pending.is_empty() and not _shown): _welcome()
	if not _settled: return # The record still is the one of the time away.
	record.pass_time(seconds, hunting_now())
	if record.hunting: _place = str(world.field_map.region_at(world.player.global_position).get("name", ""))

func add_kill(monster: TwilightMonster, experience: int, ordinary: float, absolute: float, gold: int, coin: float, blessing: int, all_drops: bool = true) -> void:
	_tell(experience, gold)
	if not record.hunting or _boss(monster): return
	record.add("kills", 1)
	if all_drops: record.add("open", 1)
	record.add("exp", experience)
	record.add("ord", ordinary)
	record.add("abs", absolute)
	record.add("gold", gold)
	record.add("coin", coin)
	record.add("blessing", blessing)
	var npc: String = str(int(monster.source_m_npc_id))
	record.count("npc", npc, 1)
	if not record.identities.has(npc): record.identities[npc] = monster.loot_source_identity.duplicate(true)

static func _boss(monster: TwilightMonster) -> bool:
	return monster.is_boss or monster.rolls_boss_drops() or monster.shows_boss_marker() or monster.local_power or not monster.drop_factors.is_empty()

## The floor items of this kill are a boss's: they are picked up, not counted.
func note_drops(monster: TwilightMonster, batch: String) -> void:
	if batch.is_empty() or not _boss(monster): return
	if _boss_batches.size() > 200: _boss_batches.clear()
	_boss_batches[batch] = true

func add_pickup(drop: Dictionary) -> void:
	if (not record.hunting and not _tallying) or drop.get("player_dropped", false) or str(drop.get("hunt_batch", "")).is_empty(): return
	var key: String = item_key(drop.get("item_record", {}))
	_tell(0, 0, key, int(drop.quantity))
	if record.hunting and not _boss_batches.has(str(drop.hunt_batch)) and not key.is_empty() and not _rare(key): record.count("items", key, int(drop.quantity))

# --- what was earned since a moment (the power-save screen) ------------------------

var _tallying: bool = false
var _tally: Dictionary = {}

## Counts from now on what kills pay and what is picked up of them: here with
## the bosses, the rare grades and the kills by hand. Nothing of it is saved.
func begin_tally() -> void:
	_tallying = true
	_tally = {"experience":0, "gold":0, "items":{}, "revision":0}

func end_tally() -> void:
	_tallying = false
	_tally = {}

## {experience, gold, items:[{item_class_id, name, quantity}], revision}: the
## items in the order they came, revision grows with every change. 다이아 has
## item_class_id 0.
func tally() -> Dictionary:
	if not _tallying: return {"experience":0, "gold":0, "items":[], "revision":0}
	var rows: Array = []
	for key: String in _tally.items:
		var id: int = 0 if key == DIAMOND else int(key.get_slice(":", 0))
		rows.append({"item_class_id":id, "name":display_name(key), "quantity":_tally.items[key]})
	return {"experience":_tally.experience, "gold":_tally.gold, "items":rows, "revision":_tally.revision}

func _tell(experience: int, gold: int, key: String = "", quantity: int = 0) -> void:
	if not _tallying or (experience == 0 and gold == 0 and key.is_empty()): return
	_tally.experience += experience
	_tally.gold += gold
	if not key.is_empty(): _tally.items[key] = int(_tally.items.get(key, 0)) + quantity
	_tally.revision += 1

static func display_name(key: String) -> String:
	if key == DIAMOND: return "다이아"
	return str({2:"축복받은 ", 3:"저주받은 "}.get(int(key.get_slice(":", 1)), "")) + IDENTITY.display_name({"source_item_class_id":int(key.get_slice(":", 0))}, "")

## "<ItemClass ID>:<bless>", the 다이아 wallet, or "" for a thing without an
## original ID.
static func item_key(item: Variant) -> String:
	if not item is Dictionary: return ""
	if item.get("slot") == "currency" and item.get("name") == "다이아": return DIAMOND
	var id: int = NATIVE.native_id(item)
	return "%d:%d" % [id, int(NATIVE_FIELDS.field(item, "source_bless_raw", 1))] if id > 0 else ""

## 영웅 and up: ten minutes say nothing about them, so they are not sampled
## (_rare_drops rolls them by the monsters' own rates).
static func _rare(key: String) -> bool:
	return key != DIAMOND and _grade_value(int(key.get_slice(":", 0))) >= int(rule("rare_grade_value"))

static func _grade_value(id: int) -> int:
	return int(ITEM_GRADE.row(int(LAND_ROWS.row("ItemClass", id).get("GradeID", 0))).get("GradeValue", 0))

## Shots paid for with this many arrows of one name, at the place that pays.
func add_shot(name: String, amount: int) -> void:
	record.count("ammo", name, amount)

## AUTO drank or read one: an HP potion, whose end stops the hunt, or another.
func add_used(name: String, amount: int, heals: bool) -> void:
	record.count("hp" if heals else "used", name, amount)

# --- the save ------------------------------------------------------------------

func export_state() -> Dictionary:
	# Until the time away is settled the old mark is the only proof of it.
	if _settled and world != null: _note_mark()
	return {"schema":SCHEMA, "record":record.export_state(), "mark":mark.duplicate(), "pending":pending.duplicate(true)}

## Written into every save: the state the mark belongs to. A save that another
## version of the game went on with has an old mark with a newer state.
const BOUND: Array[String] = ["level", "experience", "gold", "hp", "mp"]

static func bind_mark(data: Dictionary) -> void:
	data[SAVE_KEY].mark["with"] = BOUND.map(func(key: String) -> float: return float(data[key]))

static func _bound(value: Dictionary, saved: Dictionary) -> bool:
	var with: Variant = value.get("with")
	if not with is Array or with.size() != BOUND.size(): return false
	for index: int in BOUND.size():
		if not _number(with[index]) or not _number(saved.get(BOUND[index])) or float(with[index]) != float(saved[BOUND[index]]): return false
	return true

## `saved`: the whole save it is read from.
func import_state(value: Variant, saved: Dictionary = {}) -> void:
	record.import_state(value.get("record") if value is Dictionary else null)
	mark = value.mark.duplicate(true) if value is Dictionary and _sound_mark(value.get("mark")) and (saved.is_empty() or _bound(value.mark, saved)) else {}
	pending = value.pending.duplicate(true) if value is Dictionary and pending_problem(value.get("pending")).is_empty() else {}
	for key: String in pending:
		if pending[key] is float: pending[key] = int(pending[key])
		elif pending[key] is Dictionary:
			for name: String in pending[key]: pending[key][name] = int(pending[key][name])
	_settled = false
	_returned = false
	_rolls = {}
	_shown = false
	_second = 0.0
	_boss_batches.clear()

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) < 9.0e15

static func _sound_mark(value: Variant) -> bool:
	if not value is Dictionary or not _number(value.get("at")) or not value.get("hunting") is bool or not value.get("place") is String: return false
	if not value.get("free_shots", false) is bool or not _number(value.get("orb_until", 0)) or not _number(value.get("gauge", 0)): return false
	var dungeon: Variant = value.get("dungeon", {})
	if not dungeon is Dictionary: return false
	return dungeon.is_empty() or (_number(dungeon.get("left")) and dungeon.get("periods") is Dictionary and dungeon.periods.values().all(_number))

static func pending_problem(value: Variant) -> String:
	if not value is Dictionary: return "형식"
	if value.is_empty(): return ""
	for key: String in ["seconds", "exp", "gold", "blessing"]:
		if not _number(value.get(key)) or float(value[key]) < 0.0: return key
	for key: String in ["place", "stopped"]:
		if not value.get(key) is String: return key
	for key: String in ["items", "hp", "ammo", "used"]:
		if not value.get(key) is Dictionary: return key
		for name: Variant in value[key]:
			if not name is String or not _number(value[key][name]) or float(value[key][name]) < 1.0: return key
	return ""

# --- back again ------------------------------------------------------------------

## The app goes to the background: its time starts here, also when the save of
## this moment fails.
func suspended() -> void:
	_suspended = true
	_alive = int(Time.get_unix_time_from_system())
	if _settled: _note_mark()

func _note_mark() -> void:
	mark = {"at":int(Time.get_unix_time_from_system()), "hunting":record.hunting and is_instance_valid(world.player) and world.player.auto_enabled and int(world.hp) > 0 and not world.death_recovery.blocked(), "place":_place, "dungeon":_dungeon_left(), "free_shots":world._elemental_weapon().has("arrow"), "gauge":int(world.ain_service.blessing),
		"orb_until":int(world.ain_service.dragon_orb_expires_at) if world.ain_service.source_jade_level_override != 0 else 0}

## The app was suspended, not closed: the same question with the mark in memory.
func resumed() -> void:
	# A settled mark is of this run: what was played since it is not away.
	if _settled and not mark.is_empty(): mark.at = maxi(int(mark.at), _alive)
	_suspended = false
	_settled = false
	_returned = true
	_rolls = {}
	_shown = false
	record.hunting = false

## A running 스케줄 waits while this is true (a second at most): the time away may
## stop it (_welcome). A dead player is revived first.
func settling() -> bool:
	return _returned and not _settled and not world.death_recovery.blocked()

func _welcome() -> void:
	if not world._boot_loading_finished or world.MAP_LOADING.busy(world) or world.death_recovery.blocked(): return
	if not _settled:
		if not _rolls.is_empty(): return
		var now: int = int(Time.get_unix_time_from_system())
		var plan: Dictionary = _plan(now)
		# 사용자 결정 2027-01-02: a 스케줄 that was away stops as soon as there is
		# something to settle, before it goes home, buys or pays for a ground. One
		# the player starts while the rare drops are rolled is a new one.
		if _returned and not plan.is_empty(): world.inventory_automation.maintenance.schedule_stop_away()
		_returned = false
		if not plan.has("sample"): _finish(settle(now))
		else: _rolls = _rare_rolls(plan, now)
		return
	if pending.is_empty() or _shown: return
	_shown = true
	open_window()

func _roll_on(budget_usec: int) -> void:
	if not _roll(_rolls, budget_usec): return
	var done: Dictionary = _rolls
	_rolls = {}
	_finish(settle(int(done.now), done))

func _finish(settled: bool) -> void:
	_settled = true
	# A failed write is tried again with the next one: the live state is whole.
	if settled:
		world._save_game_durable(true)
		world.hud.refresh_inventory(world.inventory)
		world._update_hud("offline_reward.settle")
	# A reward paid right before the game ended: its levels come now.
	if int(world.experience) >= int(world.exp_need): world._check_level_up()

func open_window() -> bool:
	if pending.is_empty(): return false
	var ui: Variant = world.hud.get("original_main_ui_controller")
	if is_instance_valid(ui) and ui.has_method("try_open_feature_window") and ui.try_open_feature_window(WINDOW, [self]).get("ok", false): return true
	# Without the original window parts the reward is still paid.
	var result: Dictionary = claim()
	world.hud.show_message(str(result.message))
	return bool(result.ok)

## What the time since the mark comes to, or {} for no reward. Changes nothing.
func _plan(now: int) -> Dictionary:
	var away: float = float(now - int(mark.get("at", now)))
	if not enabled() or mark.get("hunting") != true or away < rule("minimum_away_minutes") * 60.0: return {}
	var sample: Dictionary = record.sample()
	if float(sample.hunted) < rule("minimum_hunt_seconds"): return {}
	var limit: float = minf(away, rule("maximum_away_hours") * 3600.0)
	# What one second away earns and uses of what the sample earned and used:
	# the seconds of the sample without hunting lower it.
	var share: float = rule("efficiency_percent") / 100.0 / float(sample.played)
	var seconds: float = limit
	var stopped: String = ""
	# The time that was left at the mark: by now the run may have ended.
	var dungeon: Dictionary = mark.get("dungeon", {})
	if not dungeon.is_empty():
		var left: float = float(dungeon.left)
		if left < seconds: seconds = left; stopped = "던전 이용 시간 소진"
	for kind: Array in [["hp", "물약 소진"], ["ammo", "화살 소진"]]:
		# 엘리멘탈 웨폰 shoots on without arrows: those that are there are used.
		if kind[0] == "ammo" and mark.get("free_shots", false): continue
		var per_second: float = 0.0
		var held: int = 0
		for name: String in sample[kind[0]]:
			per_second += float(sample[kind[0]][name]) * share
			held += _held(name, kind[0] == "ammo")
		if per_second > 0.0 and float(held) / per_second < seconds: seconds = float(held) / per_second; stopped = str(kind[1])
	# Nothing left to hunt with: the window says so.
	if seconds < 1.0: return {"stopped":stopped} if stopped in ["물약 소진", "화살 소진"] else {}
	var factor: float = share * seconds
	# The time away in order: as the sample was, then with 드래곤의 보호 alone,
	# then with an empty gauge.
	var orb: float = clampf(float(mark.get("orb_until", 0)) - float(mark.at), 0.0, seconds) * share
	var blessed: float = factor
	var blessing: float = float(sample.blessing) * factor
	if blessing > float(world.ain_service.blessing):
		blessed = float(world.ain_service.blessing) / float(sample.blessing)
		blessing = float(world.ain_service.blessing)
	elif float(sample.blessing) <= 0.0 and float(sample.open) > 0.0 and float(mark.get("gauge", 0)) <= 0.0: blessed = minf(factor, orb)
	return {"sample":sample, "seconds":seconds, "stopped":stopped, "dungeon":dungeon, "factor":factor, "blessed":blessed, "orb":clampf(orb - blessed, 0.0, factor - blessed), "blessing":blessing}

## Turns the time since the mark into `pending`. True when something was settled.
## `rolled`: the finished _rare_rolls() of the same moment.
func settle(now: int, rolled: Dictionary = {}) -> bool:
	var plan: Dictionary = _plan(now)
	if plan.is_empty(): return false
	if not plan.has("sample"):
		record.clear()
		_join({"seconds":0, "place":str(mark.get("place", "")), "stopped":plan.stopped, "exp":0, "gold":0, "blessing":0, "items":{}, "hp":{}, "ammo":{}, "used":{}})
		return true
	if rolled.is_empty():
		rolled = _rare_rolls(plan, now)
		_roll(rolled)
	var sample: Dictionary = plan.sample
	var factor: float = plan.factor
	var blessed: float = plan.blessed
	var orb: float = plan.orb
	var dry: float = factor - blessed - orb
	var with_orb: Array = _rates(1)
	var without: Array = _rates(0)
	var reward: Dictionary = {"seconds":int(plan.seconds), "place":str(mark.get("place", "")), "stopped":plan.stopped,
		"exp":int(float(sample.exp) * blessed + float(sample.ord) * (float(with_orb[0]) * orb + float(without[0]) * dry) + float(sample.abs) * (orb + dry)),
		"gold":int(float(sample.gold) * blessed + float(sample.coin) * (float(with_orb[1]) * orb + float(without[1]) * dry)),
		"blessing":_whole(plan.blessing), "items":rolled.items, "hp":{}, "ammo":{}, "used":{}}
	for key: String in sample.items:
		var amount: int = _whole(float(sample.items[key]) * (factor if _drops_dry(key) else blessed + orb))
		if amount > 0: reward.items[key] = amount
	# Taken here, in the same live state as `pending`.
	for kind: String in ["hp", "ammo", "used"]: reward[kind] = _take(sample[kind], factor, kind)
	world.ain_service.blessing = maxi(0, int(world.ain_service.blessing) - int(reward.blessing))
	if not plan.dungeon.is_empty(): _take_dungeon_time(plan.dungeon.periods, int(ceilf(plan.seconds)))
	record.clear()
	_join(reward)
	return true

## A reward that was not taken yet grows by the new one.
func _join(reward: Dictionary) -> void:
	if pending.is_empty():
		pending = reward
		return
	# What is left of a reward taken in part has no more than its items.
	if pending.get("paid", false):
		pending.erase("paid")
		pending.seconds = 0
	for key: String in ["seconds", "exp", "gold", "blessing"]: pending[key] = int(pending.get(key, 0)) + int(reward[key])
	for key: String in ["items", "hp", "ammo", "used"]:
		for name: String in reward[key]: pending[key][name] = int(pending[key].get(name, 0)) + int(reward[key][name])
	pending.place = reward.place
	pending.stopped = reward.stopped

func _whole(amount: float) -> int:
	return int(amount) + int(world.rng.randf() < amount - floorf(amount))

## The experience and adena rates of an empty blessing gauge: 0, or 1 under
## 드래곤의 보호.
static func _rates(stage: int) -> Array:
	var rates: Array = [BLESSING_RULES.experience_multiplier(stage), BLESSING_RULES.adena_multiplier(stage)]
	return [rates[0] if float(rates[0]) > 0.0 else [1.0, 4.0][stage], rates[1] if float(rates[1]) > 0.0 else [1.0, 1.5][stage]]

static func _drops_dry(key: String) -> bool:
	if key == DIAMOND: return true
	var id: int = int(key.get_slice(":", 0))
	return not ZERO_BLESSING.readable(id) or ZERO_BLESSING.drops(id)

## The monsters of the sample, as many as the time away would have killed, each
## with its own drop roll; only the rare grades of it are kept. _roll() works
## through them, for `budget_usec` or to the end: true when all are done.
func _rare_rolls(plan: Dictionary, now: int) -> Dictionary:
	var queue: Array = []
	# The kills that could drop everything: those of the sample that had the
	# blessing for it, and only as long as the blessing or 드래곤의 보호 lasts.
	var open: float = float(plan.sample.open) / maxf(1.0, float(plan.sample.kills)) * (float(plan.blessed) + float(plan.orb)) / float(plan.factor)
	var most: int = int(rule("rare_kills_maximum"))
	for npc: String in plan.sample.npc:
		if not ITEMS.native(record.identities.get(npc, {})): continue
		var kills: int = mini(_whole(float(plan.sample.npc[npc]) * float(plan.factor)), most)
		most -= kills
		if kills > 0: queue.append({"identity":record.identities[npc], "kills":kills, "open":float(kills) * open})
	var filters := PICKUP_RULES.new()
	filters.refresh()
	return {"now":now, "queue":queue, "index":0, "groups":null, "filters":filters, "items":{}}

func _roll(job: Dictionary, budget_usec: int = 0) -> bool:
	var until: int = Time.get_ticks_usec() + budget_usec
	while not job.queue.is_empty():
		var row: Dictionary = job.queue[-1]
		var provider := func() -> Dictionary:
			if job.groups == null:
				LOOT.LOCAL_CARDS.admit(row.identity)
				job.groups = LOOT.ADDED_DROPS.extend(LOOT.REWARD_ROW_DROPS.candidates_for_roll(row.identity, world.loot_catalog, true), row.identity, world.loot_catalog)
			return job.groups
		while int(job.index) < int(row.kills):
			for entry: Dictionary in LOOT.roll_patch523_lazy(provider, false, world.rng):
				var key: String = item_key(entry.get("item_record", {}))
				if key.is_empty() or not _rare(key) or not job.filters.allows(entry.item_record, true) or RETIRED.record(entry.item_record): continue
				if float(job.index) >= float(row.open) and not _drops_dry(key): continue
				job.items[key] = int(job.items.get(key, 0)) + maxi(1, int(entry.get("quantity", 1)))
			job.index += 1
			if budget_usec > 0 and Time.get_ticks_usec() >= until: return false
		job.queue.pop_back()
		job.index = 0
		job.groups = null
	return true

# --- what the time away used ---------------------------------------------------------

## What the bag can spend of one name: {stacks:[[uid, owned]], plain, total}.
## Stacks have the receipt of a grant or of a quest reward; `plain` are units an
## older save counts under the name only. Locked ones stay.
## Shots ask no lock of arrows that are only a number (world._ammo_worn).
func _stock(name: String, shots: bool = false) -> Dictionary:
	var result: Dictionary = {"stacks":[], "plain":0, "total":0}
	var count: int = int(world.inventory.get(name, 0))
	var locked: bool = world._item_locked(name)
	if count <= 0 or (locked and not shots): return result
	var claimed: int = 0
	for uid: String in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if not entry is Dictionary or entry.get("name") != name: continue
		var owned: Dictionary = _stack().material_owned(world, uid)
		if owned.is_empty(): owned = _stack().ammo_owned(world, uid)
		# An entry this check cannot read leaves no nameless remainder.
		claimed = count if owned.is_empty() else claimed + int(owned.remaining)
		if owned.is_empty() or str(owned.inventory_key) != name or locked or world._item_locked(name, uid): continue
		result.stacks.append([uid, owned])
		result.total += int(owned.remaining)
	result.plain = maxi(0, count - claimed)
	result.total += result.plain
	return result

func _held(name: String, shots: bool = false) -> int: return int(_stock(name, shots).total)

static func _stack() -> Script: return load("res://scripts/loot/current523_native_stack.gd")

## Takes `counts` * factor from the bag and returns what was taken. HP potions
## stand in for each other, and so do arrows: the next kind is used when one is gone.
func _take(counts: Dictionary, factor: float, kind: String) -> Dictionary:
	var taken: Dictionary = {}
	var short: int = 0
	for name: String in counts:
		var wanted: int = _whole(float(counts[name]) * factor)
		var amount: int = mini(wanted, _held(name, kind == "ammo"))
		short += wanted - amount
		if amount > 0: taken[name] = amount
	if kind in ["hp", "ammo"]:
		for name: String in counts:
			var more: int = mini(short, _held(name, kind == "ammo") - int(taken.get(name, 0)))
			if more <= 0: continue
			taken[name] = int(taken.get(name, 0)) + more
			short -= more
	for name: String in taken.keys():
		if not _debit(name, int(taken[name]), kind == "ammo"): taken.erase(name)
	return taken

## The game's own debit of owned stacks, adopted into the live state.
func _debit(name: String, amount: int, shots: bool = false) -> bool:
	var stock: Dictionary = _stock(name, shots)
	if int(stock.total) < amount: return false
	var requests: Array = []
	var left: int = amount
	for stack: Array in stock.stacks:
		var part: int = mini(left, int(stack[1].remaining))
		if part <= 0: break
		requests.append({"physical_id":stack[0], "quantity":part, "expected_quantity":stack[1].remaining, "expected_remaining":int(stack[1].remaining) - part,
			("quest_reward_receipt" if stack[1].ownership_kind == "quest" else _stack().RECEIPT):stack[1].receipt.duplicate(true)})
		left -= part
	if not requests.is_empty():
		var paid: Dictionary = _stack().stage_owned_debits(world, requests)
		if not paid.get("ok", false): return false
		var next: Dictionary = paid.overrides
		if not paid.quest_step.is_empty() and not QUEST_CONSUME.matches_payload(world, paid.quest_step, next): return false
		if next.has("quest_state") and not world.quest_service.import_state(next.quest_state): return false
		# As the last shot of a worn stack: nothing is worn any more.
		var worn: Variant = next.consumable_state.get(_stack().AMMO_EQUIPPED, {})
		if worn is Dictionary and not worn.is_empty() and not next.item_instances.has(str(worn.get("physical_id", ""))):
			next.consumable_state[_stack().AMMO_EQUIPPED] = {}
			world.equipped_ammo = ""
			world.ammo_unequipped = true
		world.inventory = next.inventory
		world.item_instances = next.item_instances
		world.consumable_service.import_state(next.consumable_state)
	if left > 0:
		world.mark_ownership_changed()
		world.inventory[name] = int(world.inventory[name]) - left
		if int(world.inventory[name]) <= 0: world.inventory.erase(name)
	return true

## {left, periods:{pool: period}} of a running dungeon with a time limit, else {}.
func _dungeon_left() -> Dictionary:
	var run: Dictionary = world.dungeon_play.state.active
	if str(run.get("kind", "")) != "special" or str(run.get("status", "")) != "active": return {}
	var periods: Dictionary = {}
	for id: Variant in run.groups: periods[str(int(id))] = int(world.dungeon_play.state.pools[str(int(id))].period)
	return {"left":world.dungeon_play.special_left(), "periods":periods}

## As dungeon_play.account_special takes it: the period's time first. Time that
## was filled again since belongs to the new period and stays. The run itself
## skips the time away by its own step rule (_tick_special).
func _take_dungeon_time(periods: Dictionary, seconds: int) -> void:
	var next: Dictionary = world.dungeon_play.state.duplicate()
	next.pools = next.pools.duplicate()
	for id: String in periods:
		if not next.pools.has(id) or int(next.pools[id].period) != int(periods[id]): continue
		var pool: Dictionary = next.pools[id].duplicate()
		var from_base: int = mini(seconds, int(pool.base))
		pool.base = int(pool.base) - from_base
		pool.bonus = maxi(0, int(pool.bonus) - (seconds - from_base))
		next.pools[id] = pool
	world.dungeon_play.state = next

# --- taking the reward -----------------------------------------------------------------

## Pays what fits into the bag and keeps the rest of the items. {ok, message, left}
func claim() -> Dictionary:
	if pending.is_empty(): return {"ok":false, "message":"받을 오프라인 보상이 없습니다", "left":0}
	if world.death_recovery.blocked(): return {"ok":false, "message":"지금은 받을 수 없습니다. 잠시 뒤 다시 눌러 주세요.", "left":pending.items.size()}
	var room: int = world._pickup_weight_room()
	var slots: int = world._merchant_free_slots()
	var grants: Array = []
	var diamonds: int = 0
	var left: Dictionary = {}
	for key: String in pending.items:
		var amount: int = int(pending.items[key])
		if key == DIAMOND:
			diamonds = amount
			continue
		var grant: Dictionary = {"item_class_id":int(key.get_slice(":", 0)), "amount":amount, "bless_raw":int(key.get_slice(":", 1)), "enchant":0}
		# A retired item is dropped. One that cannot be given now waits.
		var item: Dictionary = ITEMS.variant_item(ITEMS.definition_id(key.get_slice(":", 0)).get("native_record", {}), int(grant.bless_raw))
		if RETIRED.record(item): continue
		if not INVENTORY.quote_grant(world, grant).get("ok", false):
			left[key] = amount
			continue
		var unit: int = world.carried_weight.unit(str(item.get("name", "")), world.item_weight_index)
		var fits: int = amount if unit <= 0 else clampi(room / unit, 0, amount)
		var single: bool = ITEMS.equipment(item)
		# A coin goes to its wallet: that name holds the slot, or needs none.
		var wallet: String = INVENTORY.coin_wallet(INVENTORY.kept_id(int(grant.item_class_id)))
		var held_as: String = wallet if not wallet.is_empty() else str(item.get("name", ""))
		var takes_slot: bool = int(world.inventory.get(held_as, 0)) <= 0 and not held_as in world.inventory_automation.maintenance.WALLET_ONLY
		if slots >= 0:
			if single: fits = mini(fits, slots)
			elif slots == 0 and takes_slot: fits = 0
		if fits < amount: left[key] = amount - fits
		if fits <= 0: continue
		grant.amount = fits
		grants.append(grant)
		room -= unit * fits
		if slots > 0: slots -= fits if single else int(takes_slot)
	if grants.is_empty() and diamonds == 0 and not left.is_empty() and int(pending.exp) == 0 and int(pending.gold) == 0:
		return {"ok":false, "message":"가방에 넣을 수 없어 받지 못했습니다. 무게와 칸을 비운 뒤 다시 받으세요.", "left":left.size()}
	var overrides: Dictionary = {}
	var acquired: Dictionary = {}
	if not grants.is_empty():
		var staged: Dictionary = INVENTORY.stage(world, grants, {"kind":"twilight_offline_reward"})
		if not staged.get("ok", false): return {"ok":false, "message":"보상을 지급하지 못했습니다. 보상은 그대로 남아 있습니다.", "left":pending.items.size()}
		overrides = staged.overrides
		acquired = staged.get("acquired_classes", {})
	if diamonds > 0:
		if not overrides.has("inventory"): overrides["inventory"] = world.inventory.duplicate(true)
		overrides.inventory["다이아"] = int(overrides.inventory.get("다이아", 0)) + diamonds
	overrides["gold"] = int(overrides.get("gold", world.gold)) + int(pending.gold)
	var rest: Dictionary = {}
	if not left.is_empty():
		rest = pending.duplicate(true)
		rest.merge({"items":left, "exp":0, "gold":0, "hp":{}, "ammo":{}, "used":{}, "blessing":0, "paid":true}, true)
	var before: Dictionary = pending
	# Experience is the character's own, as after a kill: the save takes the
	# live value (owner_boundary523 gives the staged one to quests and items).
	world.experience = int(world.experience) + int(before.exp)
	overrides[SAVE_KEY] = export_state().merged({"pending":rest}, true)
	if world._save_game_durable(true, overrides) != OK:
		world.experience = int(world.experience) - int(before.exp)
		return {"ok":false, "message":"저장하지 못해 보상을 받지 않았습니다. 보상은 그대로 남아 있습니다.", "left":pending.items.size()}
	pending = rest
	if overrides.has("inventory"): world.inventory = overrides.inventory
	if overrides.has("item_instances"): world.item_instances = overrides.item_instances
	world.gold = int(overrides.gold)
	INVENTORY.note_committed_acquisitions(world, acquired)
	# The levels themselves are the game's own, and have their own save.
	world._check_level_up()
	world._request_play_save()
	world.hud.refresh_inventory(world.inventory)
	world._update_hud("offline_reward.claim")
	world.hud.append_log("오프라인 보상 · EXP %d · 아데나 %d" % [int(before.exp), int(before.gold)])
	return {"ok":true, "message":"오프라인 보상을 받았습니다" if left.is_empty() else "가방이 가득 차 일부만 받았습니다. 비운 뒤 다시 받으세요.", "left":left.size()}

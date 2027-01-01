extends RefCounted
## The game's own rules for the bosses of the 오만의 탑, 신념의 탑, 월드 던전 and
## 마스터 던전 (user decision 2026-12-31): half the HP in the two towers, more
## drops in the world and master dungeons, the world dungeons' bosses back every
## Monday and Thursday at 05:00 Korea time and the master dungeons' once a week.
## Every number stands in data/monsters/dungeon_boss_rules.json.
## A dungeon's Lands are the original CompetitionDungeonLand rows of its
## category (274 world, 284 master); 오만의 탑 정상 has no such row and is named
## in the file. A rule names respawn_weekdays with respawn_clock, or respawn_days;
## one with neither keeps the ordinary boss timer. original_hours false leaves
## out the weekly hours the original gives a boss (라스타바드, Sunday 16:00~17:00);
## true brings them back. A hidden monster whose last
## form is an original boss (오만의 탑 정상, 격돌의 탑, 지배의 탑 정상) returns like
## one; the hidden 감시자 of a tower floor keep their hour.
## Not meant: ordinary monsters, field bosses, 기르타스 and clan raids, and the
## bosses an item summons (dungeons/summoned_boss523.gd).
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PATH: String = "res://data/monsters/dungeon_boss_rules.json"
const SUMMONED: String = "summoned_boss"
const DAY: int = 86400
const WEEK: int = 7 * DAY
const WEEKDAYS: Array[String] = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
static var _rules: Dictionary = {}
static var _kinds: Dictionary = {}
static var _generation: int = -1

static func rules() -> Dictionary:
	if _rules.is_empty():
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if read is Dictionary: _rules = read
	return _rules

static func _lists(rule: Dictionary, field: String, land: int) -> bool:
	return rule.get(field, []).any(func(value: Variant) -> bool: return int(value) == land)

static func tower(land: int) -> bool:
	return _lists(rules().get("tower", {}), "lands", land)

## "world", "master" or "" for a Land.
static func kind(land: int) -> String:
	if land < 0: return ""
	if _generation != SOURCE.cache_generation():
		_kinds = {}
		_generation = SOURCE.cache_generation()
	if not _kinds.has(land):
		var found: String = _read_kind(land)
		if SOURCE.not_installed(): return found
		_kinds[land] = found
	return _kinds[land]

static func _read_kind(land: int) -> String:
	var categories: Array = []
	if not SOURCE.not_installed():
		for link: Dictionary in SOURCE.related("CompetitionDungeonLand", "LandID", land):
			categories.append(int(SOURCE.row("CompetitionDungeon", int(link.CompetitionDungeonID)).get("DungeonCategoryID", 0)))
	for name: String in ["world", "master"]:
		var rule: Dictionary = rules().get(name, {})
		if int(rule.get("category", -1)) in categories or _lists(rule, "more_lands", land): return name
	return ""

## The drop factors of a boss of this Land, {} = as ever: every chance times
## "chance", the drop roll "rolls" times with each item once (loot_drop.gd
## roll_distinct), 아데나 and 다이아 times "quantity".
static func drops(land: int) -> Dictionary:
	var rule: Dictionary = rules().get(kind(land), {})
	if rule.is_empty(): return {}
	return {"chance":maxf(1.0, float(rule.get("drop_chance", 1))), "quantity":maxi(1, int(rule.get("drop_quantity", 1))), "rolls":maxi(1, int(rule.get("drop_rolls", 1)))}

## The most units one rolled drop can hold on the floor: until 2027-01-01 a pile
## held its item that many times, and such piles may still lie in a save.
static func max_quantity() -> int:
	return maxi(1, maxi(int(rules().get("world", {}).get("drop_quantity", 1)), int(rules().get("master", {}).get("drop_quantity", 1))))

static func respawn_days(land: int) -> int:
	return maxi(0, int(rules().get(kind(land), {}).get("respawn_days", 0)))

## Seconds of the Korean week (Sunday 00:00 = 0) at which the bosses of this
## Land return; [] = not on fixed days.
static func respawn_moments(land: int) -> Array:
	var rule: Dictionary = rules().get(kind(land), {})
	var clock: PackedStringArray = str(rule.get("respawn_clock", "00:00")).split(":")
	var moments: Array = []
	for day: String in rule.get("respawn_weekdays", []): moments.append(WEEKDAYS.find(day) * DAY + int(clock[0]) * 3600 + int(clock[1]) * 60)
	return moments

## Korea has no summer time; the device's own time zone plays no part
## (1970-01-01 was a Thursday).
static func week_second(at: float) -> int:
	return posmod(floori(at) + 9 * 3600 + 4 * DAY, WEEK)

## A spawn region of a boss (or of a hidden monster that becomes one) of this Land.
static func stage(land: int, region: Dictionary) -> void:
	var days: int = respawn_days(land)
	var moments: Array = respawn_moments(land)
	if days == 0 and moments.is_empty(): return
	if moments.is_empty():
		region.respawn_days = days
		region.respawn_time = float(days * DAY)
	else: region.respawn_moments = moments
	# The boss director keeps the wait; the slot only asks it again.
	if region.has("source_respawn_seconds"): region.source_respawn_seconds = [60.0, 61.0]

## Whether a staged region keeps the weekly hours of its original pack.
static func keeps_hours(land: int, region: Dictionary) -> bool:
	if not region.has("respawn_moments") and not region.has("respawn_days"): return true
	return bool(rules().get(kind(land), {}).get("original_hours", true))

const DAY_NAMES: Array[String] = ["일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일"]
## "이곳의 보스는 월요일·목요일 05:00에 나타납니다." while every boss of the Land
## waits for its fixed days; "" otherwise.
static func return_words(map_id: String, regions: Array, director: TwilightBossDirector, now: float) -> String:
	var days: Array[String] = []
	var clock: int = 0
	for region: Dictionary in regions:
		if str(region.get("mode", "")) != "boss": continue
		var state: Dictionary = director.states.get(director.key(map_id, region), {})
		if not region.has("respawn_moments") or str(state.get("phase", "")) != "cooldown" or now >= float(state.get("ready_at", 0.0)): return ""
		for moment: int in region.respawn_moments:
			clock = moment % DAY
			if not days.has(DAY_NAMES[moment / DAY]): days.append(DAY_NAMES[moment / DAY])
	return "" if days.is_empty() else "이곳의 보스는 %s %02d:%02d에 나타납니다." % ["·".join(days), clock / 3600, clock % 3600 / 60]

## When a boss that died at `at` is back: at the next fixed moment of the week,
## or after its days. One with weekly hours comes back with
## the same hours of a later week: seven days after its death they are over.
static func back_at(region: Dictionary, at: float) -> float:
	var second: int = week_second(at)
	var wait: int = 0
	for moment: Variant in region.get("respawn_moments", []):
		var left: int = posmod(int(moment) - second - 1, WEEK) + 1
		wait = left if wait == 0 else mini(wait, left)
	if wait > 0: return float(floori(at) + wait)
	var windows: Array = region.get("source_open_windows", [])
	var days: int = int(region.get("respawn_days", 0))
	if days == 0 or windows.is_empty(): return at + maxf(1.0, float(region.get("respawn_time", DAY)))
	var since: int = WEEK
	for window: Array in windows:
		since = mini(since, posmod(second - ((int(window[0]) - 1) * DAY + int(window[1]) * 60), WEEK))
	return float(floori(at) - since + days * DAY)

## AI users leave these bosses to the player (user decision 2027-01-01): whoever
## has the raised drops of `apply`, read once at its spawn.
static func spared_by_ai_users(monster: TwilightMonster) -> bool:
	return not monster.drop_factors.is_empty()

## On a spawned actor, before the hunt balance. `boss`: it carries the boss mark;
## `later`: a form a beaten hidden monster has changed into (감시자), not the
## 좀비된 기사 that an ordinary egg of 신념의 탑 2층 becomes.
static func apply(monster: TwilightMonster, land: int, region: Dictionary, boss: bool, later: bool) -> void:
	if region.has(SUMMONED): return
	if not boss and not later: return
	monster.drop_factors = drops(land)
	if tower(land): monster.set_hp_share(clampf(float(rules().get("tower", {}).get("hp_share", 1.0)), 0.01, 1.0))

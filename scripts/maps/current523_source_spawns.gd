extends RefCounted
## Monster regions for a current523 source field, built from the verified
## cumulative523 world-links Land shard (Territories / NpcSpawnPackTerritory /
## NpcSpawnPackNpcClassView). Kind and area come from the original definitions.
## Count is an explicit TWILIGHT density policy (the original tables have no
## instance counts or positions). Respawn follows the game's existing rules:
## normal lives use the host Aden 60-120 s window with no visible respawn
## (data/monsters/source3_map_spawns.json), bosses use the device wall-clock
## timer of data/monsters/renewed_map_spawn_rules.json (Aden 8 h, others 24 h).
## Each region requests one exact source key; the existing roster, admission
## gate and visual owner still decide whether an actor can be created.
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
const POLICY = preload("res://scripts/monsters/patch523_spawn_policy.gd")
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const MAP_CONTEXT = preload("res://scripts/maps/current523_map_runtime_context.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const FORMS = preload("res://scripts/monsters/npc_second_form523.gd")
const HOTSPOTS = preload("res://scripts/maps/field_hotspots523.gd")
const PLACEMENT_POLICY: String = "TWILIGHT_CURRENT523_TERRITORY_DENSITY_V1"
## One actor per this many source cells of a territory, per spawn relation.
const CELLS_PER_ACTOR: int = 800
const MIN_PER_RELATION: int = 1
const MAX_PER_RELATION: int = 6
const MAX_PER_VIEW: int = 4
const MAX_TERRITORY_CELLS: int = 200000
## Same window as the host Aden source3 rows; release() picks [min, max-1].
const NORMAL_RESPAWN_WINDOW: Array = [60.0, 120.0]
const BOSS_RULES_PATH: String = "res://data/monsters/renewed_map_spawn_rules.json"
const ADEN_LAND_ID: int = 4
## Territory labels whose packs belong to quests, PvP or scheduled content.
const EXCLUDED_TERRITORY_TAGS: Array[String] = ["[QUEST]", "[퀘스트]", "[메인]", "[깃발전]", "[스케줄]", "[이벤트]"]
## Attackable but not field-hunting targets: town people, guards, ambient slimes,
## siege, party-escort, gatekeeper and companion actors.
const NON_HUNT_CATEGORIES: Array[String] = ["Citizen", "Guard", "Slime", "SiegeNpc", "PartyNpc", "PartyImportantNpc", "LastavardGateKeeper", "Companion"]

## [알비노] 암흑룡의 실험실 and 상급 실험실, whose monsters are the stages of one
## encounter: only those of ALBINO_LAB stand there, in its order.
const DUNGEON_BOSS = preload("res://scripts/monsters/dungeon_boss_rules523.gd")
const ALBINO_LAB = preload("res://scripts/dungeons/albino_lab523.gd")

## Existing boss timer rule: "aden_world" for Aden, "other_maps" elsewhere.
static func boss_respawn_seconds(land_id: int) -> float:
	var rules: Variant = JSON.parse_string(FileAccess.get_file_as_string(BOSS_RULES_PATH)) if FileAccess.file_exists(BOSS_RULES_PATH) else null
	var table: Dictionary = rules.get("boss_respawn_seconds", {}) if rules is Dictionary else {}
	var value: float = float(table.get("aden_world" if land_id == ADEN_LAND_ID else "other_maps", 0))
	return value if value >= 1.0 else (28800.0 if land_id == ADEN_LAND_ID else 86400.0)

## Land identity of a current523 source field: native Land.ID + exact AssetPath.
static func land_identity(field: Object) -> Dictionary:
	if field == null or not bool(field.get_meta("current523_source_field", false)): return {}
	var land_id: int = int(field.data.get("source_land_id", -1))
	var asset: String = str(field.get("source_asset")) if field.get("source_asset") != null else ""
	if asset.is_empty() and land_id == 4: asset = "Aden/"
	if land_id < 0 or asset.is_empty(): return {}
	return {"land_id": land_id, "asset_path": asset}

## Verified Land shard from the installed definition pack, or null.
static func catalog_for(field: Object) -> RefCounted:
	var identity: Dictionary = land_identity(field)
	var options: Dictionary = POLICY.settings()
	if identity.is_empty() or str(options.get("root", "")).is_empty(): return null
	var candidate: RefCounted = LINKS.shared_land(str(options.root), int(identity.land_id), str(identity.asset_path), str(options.sha))
	if candidate == null:
		push_warning("current523 출현 정의를 읽지 못했습니다: " + LINKS.shared_problem)
		return null
	return candidate

static func _excluded_territory(territory: Dictionary) -> String:
	if territory.get("IsVillage") == true: return "village"
	var title: String = str(territory.get("Name", ""))
	for tag: String in EXCLUDED_TERRITORY_TAGS:
		if title.contains(tag): return "territory_tag"
	return ""

## What the original brings into a siege by its own hand stands in the spawn
## tables like any monster: the heroes and legions of the 공성 병기 (which
## TWILIGHT has not) and the scripted guards of 기란 성's flower beds.
static func siege_only(npc: Dictionary) -> bool:
	return str(npc.get("Name","")).begins_with("[공성전]")

static func _enemy(categories: Array, npc: Dictionary) -> bool:
	if npc.is_empty() or npc.get("TestNPC") != false: return false
	# Most Aden field monsters ("rn bugbear", "rn orc", wild boar ...) carry
	# Exp 0 in the original NpcClass, so Exp 0 alone does not mean ambient:
	# excluding it left the Aden fields empty (2026-11-14 device report).
	# Exp 0 classes stay out only when they are passive (Tendency below 2,
	# e.g. orc village peasants) or carry a bracketed content label
	# ([공성전], [전조현상], [드랍정보] ... staged or scripted actors).
	# A labelled Exp 0 class is still a fight when it is a first form that
	# changes into its second (야히1, 발록1, 기란감옥 죄수: the reward is on the
	# second), or an original boss with a UIBossNpcClass row (사신 그림 리퍼).
	if int(npc.get("Exp", 0)) <= 0 and not _unrewarded_fight(npc) and (int(npc.get("Tendency", 0)) < 2 or str(npc.get("Name", "")).contains("[")): return false
	var category: Dictionary = POLICY.row_with_id(categories, int(npc.get("Category", -1)))
	# The ten 보스 소환석 share the ambient slimes' category.
	if FORMS.STONE_FORMS.has(int(npc.get("ID", -1))): return category.get("IsAttackable") == true
	return category.get("IsAttackable") == true and not NON_HUNT_CATEGORIES.has(str(category.get("Name", "")))

## A hidden monster that turns into something special: alone in its pack (the
## guardian of an 오만의 탑 floor → 감시자 리퍼, of a 신념의 탑 floor → 감시자),
## or changing into an original boss (오만의 탑 정상 → 감시자 리퍼 → 히든 보스).
## The tables give neither its number nor its return. TWILIGHT approximation:
## one of each per place, back an hour after its last form died (kept with the
## boss timers, so leaving the map does not bring it back); the ordinary density
## would keep four on a floor and return them within a minute.
const HIDDEN_RESPAWN_SECONDS: float = 3600.0
static func _hidden_monster(npc_id: int, pack_kinds: int) -> bool:
	var form: int = FORMS.next_form(npc_id)
	if form == 0: return false
	return pack_kinds == 1 or _brings_boss(npc_id)

## One of its later forms is an original boss.
static func _brings_boss(npc_id: int) -> bool:
	var form: int = FORMS.next_form(npc_id)
	for _step: int in FORMS.MAX_CHAIN:
		if form == 0: return false
		if ui_boss(form): return true
		form = FORMS.next_form(form)
	return false

## Bosses with an UIBossNpcClass row and Exp 0 that another system places: the
## clan raids (clan523_raid). The five 나그바스 guardians (타임어택) are always
## there, back after the boss timer (user decision 2026-12-24).
const PLACED_ELSEWHERE: Array[String] = ["[혈맹레이드]", "[이벤트]"]
static func _unrewarded_fight(npc: Dictionary) -> bool:
	var id: int = int(npc.get("ID", -1))
	if FORMS.next_form(id) > 0: return true
	if not ui_boss(id): return false
	for label: String in PLACED_ELSEWHERE:
		if str(npc.get("Name", "")).contains(label): return false
	return true

## Field bosses from the current original only: the NpcClass name carries the
## original "[필드보스" label. A territory's label does not make every kind in it
## a boss: "[필드보스][상아탑] 감시자데몬 7층" also holds the ordinary 파사즈
## (18603, 행운 몬스터), 8층 the 레서 데몬 (18613); its boss has a
## UIBossNpcClass row of its own. No old base508 catalog is consulted.
static func _boss(npc: Dictionary, _territory: Dictionary = {}) -> bool:
	var title: String = str(npc.get("Name", ""))
	return title.contains("[필드보스") or title.contains("[필드 보스")

static var _ui_bosses: Dictionary = {}
static var _ui_bosses_generation: int = -1
## The original boss list: an NpcClass with a UIBossNpcClass row (685 classes,
## the boss name card and overhead). Only 92 of them carry the "[필드보스"
## name label the spawn used to read, so e.g. the 오만의 탑 floor bosses
## ([오만보스][1층] ...) spawned as ordinary monsters (60-120 s respawn,
## normal drops, no boss mark).
static func ui_boss(npc_id: int) -> bool:
	if npc_id < 0: return false
	if _ui_bosses_generation != DEF.cache_generation():
		_ui_bosses = {}
		_ui_bosses_generation = DEF.cache_generation()
		if not DEF.not_installed():
			for row: Dictionary in DEF.rows("UIBossNpcClass"): _ui_bosses[int(row.get("NpcClassID", -1))] = true
	return _ui_bosses.has(npc_id)

## Fixed (walkless) bosses the spawn tables place (2026-12-07 user decision
## "보스는 보스 드랍으로 처리"; tests/stationary_boss_combat_test.gd). Their
## NpcClass rows carry no "[필드보스" label, so they used to spawn as ordinary
## monsters (60-120 s respawn, normal drop rolls, no boss mark). Every one is
## an original boss row: HighPrioritySelectable (the original boss target
## priority), and 47734/47744/71684/89102 also have a UIBossNpcClass name card.
## They spawn as field bosses: one life per boss class, the wall-clock boss
## timer of boss_respawn_seconds (the original tables declare no respawn
## period for them, so the same rule as every other field boss of a non-Aden
## Land: 24 h), the boss mark, and boss drop rolls on their drop rows.
## `drop_npc`: the NpcClass whose original NpcItemDropView rows are rolled.
## Five use their own rows. 63981 ([튜토리얼][광전사] 기르타스의 분신) has no
## drop rows at all: TWILIGHT approximation, it rolls the rows of 64802
## ([이벤트] 기르타스의 분신, same body Sprite 5620, same name, 73 rows), the
## closest original drop group of that boss.
const STATIONARY_BOSSES: Dictionary = {
	47734: {"drop_npc": 47734},  # [시간의 균열][티칼][보스] 제브 레퀴(남), 38 rows
	47744: {"drop_npc": 47744},  # [시간의 균열][티칼][보스] 제브 레퀴(여), 38 rows
	63981: {"drop_npc": 64802, "approximation": "TWILIGHT approximation: no original drop rows; [이벤트] 기르타스의 분신 (64802) rows"},
	64852: {"drop_npc": 64852},  # [기르타스] 기르타스, 69 rows
	71684: {"drop_npc": 71684},  # [신념의 탑] 교만의 왕자 데우스, 37 rows
	89102: {"drop_npc": 89102},  # [공허의 사원][보스] 공허의 기르타스, 39 rows
}

## The four 군왕 of the 기르타스 레이드: bosses by the raid's own constants
## (KirtasConstant 171-201), without a boss label or name card.
const RAID_KINGS: Array[int] = [64762, 64772, 64782, 64792]

## A spawned boss: a field boss ([필드보스 label) or a fixed boss above.
static func spawn_boss(npc: Dictionary, _territory: Dictionary) -> bool:
	return RAID_KINGS.has(int(npc.get("ID", -1))) or _boss(npc) or ui_boss(int(npc.get("ID", -1))) or STATIONARY_BOSSES.has(int(npc.get("ID", -1)))

## The NpcClass whose drop rows a spawned boss rolls (its own id when no
## substitute is declared).
static func boss_drop_npc(npc_id: int) -> int:
	return int(STATIONARY_BOSSES.get(npc_id, {}).get("drop_npc", npc_id))

## Weekly open windows of a pack held only by NpcSpawnPackSchedulePeriod
## (WeeklyOpenTimeGroupID → WeeklyOpenTimeGroupSet → WeeklyOpenTimeEntity, KR
## rows): [[WeekTypeID, start minute, DurationMinutes], ...] and whether its
## actors leave when the window closes (NaturallyDisappear). {} keeps the pack
## held: group 0 (no open time: 454 packs, a trigger the tables do not
## carry), WorldBossRaidView packs, a day/night pack that also has a schedule,
## or no KR window. A pack held only by DaynightSpawnPack is always open.
## WeekTypeID 1 is Sunday … 7 Saturday: the most common multi-day set is
## (2,3,4,5,6), the weekdays (20 groups), and (1..7) the whole week.
static func weekly_schedule(catalog: RefCounted, pack_id: int) -> Dictionary:
	return weekly_schedule_from_conditions(catalog.pack_conditions(pack_id))

## Admission already resolved this pack's conditions for its server gate.
static func weekly_schedule_from_conditions(conditions: Dictionary) -> Dictionary:
	if not (conditions.get("WorldBossRaidView", []) as Array).is_empty(): return {}
	var daynight: bool = not (conditions.get("DaynightSpawnPack", []) as Array).is_empty()
	var periods: Array = conditions.get("NpcSpawnPackSchedulePeriod", [])
	if periods.is_empty(): return {"windows": ALL_WEEK.duplicate(true), "disappear": false, "daynight": true} if daynight else {}
	if daynight: return {}
	var disappear: bool = false
	for row: Dictionary in periods:
		if int(row.get("WeeklyOpenTimeGroupID", 0)) == 0: return {}
		disappear = disappear or bool(row.get("NaturallyDisappear", false))
	var windows: Array = []
	for entity: Dictionary in conditions.get("weekly", {}).get("entities", []):
		var day: int = int(entity.get("WeekTypeID", 0))
		var duration: int = int(entity.get("DurationMinutes", 0))
		if str(entity.get("ServiceRegionCode", "")) != "KR" or day < 1 or day > 7 or duration < 1: continue
		windows.append([day, int(entity.get("Hours", 0)) * 60 + int(entity.get("Minutes", 0)), duration])
	if windows.is_empty(): return {}
	return {"windows": windows, "disappear": disappear}

## The 43 DaynightSpawnPack packs (어둠의 수련 던전 1~4층 and its two passages in
## 아덴) name the [낮] classes only. Each floor kind has a [밤] twin
## (NpcAttribute 671) that the same pack spawns at night, see source_night_key.
const ALL_WEEK: Array = [[1, 0, WEEK_MINUTES]]
const WEEK_MINUTES: int = 7 * 1440
## Minute of the KST week (Sunday 00:00 = 0) at a unix time.
static func week_minute(unix_time: int) -> int:
	var t: Dictionary = Time.get_datetime_dict_from_unix_time(unix_time + 9 * 3600)
	return int(t.weekday) * 1440 + int(t.hour) * 60 + int(t.minute)

## 0 while a window is open, else seconds until the next one opens (-1: never).
static func seconds_until_open(windows: Array, unix_time: int) -> int:
	var now: int = week_minute(unix_time)
	var best: int = -1
	for window: Array in windows:
		var start: int = (int(window[0]) - 1) * 1440 + int(window[1])
		var since: int = posmod(now - start, WEEK_MINUTES)
		if since < int(window[2]): return 0
		var wait: int = (WEEK_MINUTES - since) * 60 - (unix_time % 60)
		if best < 0 or wait < best: best = wait
	return best

const WEEK_DAYS: Array[String] = ["일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일"]
## "이곳의 보스는 일요일 16:00~17:00에 나타납니다." for the spawn regions of a
## Land with bosses that all keep weekly hours and none of them now; "" otherwise.
## The twelve 라던 언데드 Lands had such hours until dungeon_boss_rules523.
static func boss_hours(regions: Array, unix_time: int) -> String:
	var hours: Array[String] = []
	for region: Dictionary in regions:
		if str(region.get("mode", "")) != "boss": continue
		var windows: Array = region.get("source_open_windows", [])
		if windows.is_empty() or seconds_until_open(windows, unix_time) == 0: return ""
		for window: Array in windows:
			var from: int = int(window[1])
			var to: int = (from + int(window[2])) % 1440
			var line: String = "%s %02d:%02d~%02d:%02d" % [WEEK_DAYS[int(window[0]) - 1], from / 60, from % 60, to / 60, to % 60]
			if not hours.has(line): hours.append(line)
	return "이곳의 보스는 %s에 나타납니다." % ", ".join(hours) if not hours.is_empty() else ""

## A spawn view with ServerLimitSetID 0 belongs to every server; another set
## spawns when its ServerLimit rows name the offline Korean world 1 profile
## (current523_map_runtime_context.OFFLINE_PROFILE), the same server the town
## NPCs (source523_town_npc_inputs.local_server_set) and the item paths
## (current523_server_profile) resolve. Before, every such view was dropped.
static func local_server_set(local_sets: Dictionary, set_id: int) -> bool:
	return set_id == 0 or local_sets.has(set_id) or set_id in preload("res://scripts/monsters/spawn_server_sets523.gd").OPENED

static func context_key(npc_id: int, view_id: int, link_id: int) -> String:
	# Stable encounter tuple format shared with the roster/admission gate.
	return "lineagem_base508:npc:%d:spawn:%d:territory:%d" % [npc_id, view_id, link_id]

## Only authored repeat territories explicitly named 폭젠. A named land,
## an event, a guide's compass direction or a density estimate isn't a pin.
## Keep both existing ceilings. Reserve the entire increment once per
## source location or do nothing, including when the field is clipped.
static func hotspot_bonus(land: int, territory: Dictionary, box: Rect2i, scheduled: bool, normal_views: int, base: int, used: Dictionary) -> int:
	if not land in [4,48774,49324,49362,49721,51084,51242] or scheduled or normal_views<2:return 0
	var label: String=str(territory.get("Name",""))
	if not label.contains("폭젠") or not _excluded_territory(territory).is_empty():return 0
	for tag: String in ["이벤트","공성","보스","퀘스트","일회","웨이브","시련","소환","테스트","파티","전용","길드","정예부대"]:
		if label.contains(tag):return 0
	if base<1 or mini(box.size.x,box.size.y)<6 or used.has(box):return 0
	if box.position!=Vector2i(int(territory.StartX),int(territory.StartY)) or box.end!=Vector2i(int(territory.EndX)+1,int(territory.EndY)+1):return 0
	var spare: int=mini(MAX_PER_RELATION,normal_views*MAX_PER_VIEW)-base
	if spare<4:return 0
	var extra: int=5 if spare>=5 and box.get_area()>=600 else 4
	used[box]=[int(territory.ID),base,extra]
	return extra

## Only a verified generic Aden landing may use the controller's single entry.
## catalog_for() has already checked the world-links selection on this visit.
## The immutable program constants (including density and hotspot rules) live
## exactly as long as this controller. Check the configurable inputs as well.
static func _return_scope(field: Object, catalog: RefCounted, seconds: float) -> Array:
	if int(catalog.land.get("ID",-1))!=ADEN_LAND_ID or not field.get_meta("current523_generic_field",false):return []
	var terrain:=str(field.get("catalog_sha256"))
	var source:=DEF.verified_key()
	if terrain.is_empty() or source.is_empty() or catalog.manifest_sha256.is_empty():return []
	var selection:=SELECTION.SOURCE.options()
	if not selection.ok:return []
	var path:=str(selection.options.manifest_path)
	var sha:=str(selection.options.manifest_sha256)
	if not SELECTION.BANK.BANK_INDEX.ready(path,sha,SELECTION.BANK.MAX_MANIFEST_JSON):return []
	return [field.data.map_id,land_identity(field),field.get("source_bounds"),terrain,
		catalog.root,catalog.manifest_sha256,source,DEF.cache_generation(),path,sha,seconds,HOTSPOTS.signature(),
		MAP_CONTEXT.OFFLINE_PROFILE.ServiceRegionCode,MAP_CONTEXT.OFFLINE_PROFILE.WorldNo]

## Gives `slots` actors of one relation to its pack's normal views. The tables
## have no weight or count column, but 1,613 packs name one kind in more rows
## than another: every row is one share, so a kind in two rows gets two
## (TWILIGHT approximation). A kind the Land does not have yet comes first (the
## one with the fewest places before the others), then the row used least so far
## in all places with the same list, then the kind placed least in the Land.
## The start used to be the relation ID, which steps by 10: lists of 4, 5, 6 ...
## kinds always began on the same ones and the rest never appeared, e.g. 18
## kinds of 공허의 사원. `placed` lives for one apply(); the result depends on
## the original rows only, not on the save, the clock or the player.
static func share_out(normal: Array, slots: int, per_view: int, placed: Dictionary, counts: Dictionary) -> void:
	if normal.is_empty(): return
	normal.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [int(a.NpcClassID), int(a.ID)] < [int(b.NpcClassID), int(b.ID)])
	var kinds: Array = normal.map(func(view: Dictionary) -> String: return "%d:%d" % [int(view.NpcClassID), int(view.get("NpcLevel", 0))])
	var shared: Array = placed.get_or_add("|".join(kinds), [])
	if shared.is_empty():
		shared.resize(normal.size())
		shared.fill(0)
	var land: Dictionary = placed.get_or_add("", {})
	var places: Dictionary = placed.get("places", {})
	for _slot: int in slots:
		var best: int = -1
		var least: Array = []
		for index: int in normal.size():
			if int(counts.get(int(normal[index].ID), 0)) >= per_view: continue
			var everywhere: int = int(land.get(int(normal[index].NpcClassID), 0))
			var rank: Array = [mini(everywhere, 1), 0 if everywhere > 0 else int(places.get(int(normal[index].NpcClassID), 0)), shared[index], everywhere]
			if best >= 0 and rank >= least: continue
			best = index
			least = rank
		if best < 0: return
		var view: Dictionary = normal[best]
		shared[best] += 1
		land[int(view.NpcClassID)] = int(land.get(int(view.NpcClassID), 0)) + 1
		counts[int(view.ID)] = int(counts.get(int(view.ID), 0)) + 1

## NpcClassID -> number of places in the Land whose pack names it.
static func kind_places(catalog: RefCounted) -> Dictionary:
	var packs: Dictionary = {}
	for relation: Dictionary in catalog.shard.spawn_relations:
		packs[int(relation.NpcSpawnPackID)] = int(packs.get(int(relation.NpcSpawnPackID), 0)) + 1
	var out: Dictionary = {}
	for pack_id: int in packs:
		for view: Dictionary in catalog.views_by_pack.get(pack_id, []):
			out[int(view.NpcClassID)] = int(out.get(int(view.NpcClassID), 0)) + int(packs[pack_id])
	return out

## Rebuilds the field's monster regions. Returns a summary for the HUD notice.
static func apply(field: Object, catalog: RefCounted = null, memo: Variant = null) -> Dictionary:
	var summary: Dictionary = {"ok": false, "regions": 0, "bosses": 0, "slots": 0, "relations": 0, "skipped": {}, "placement_policy": PLACEMENT_POLICY}
	if field == null: summary.reason = "no_field"; return summary
	field.data.monster_spawn = []
	var remember: bool = catalog==null and memo is Dictionary and int(field.data.get("source_land_id",-1))==ADEN_LAND_ID
	if catalog == null: catalog = catalog_for(field)
	if catalog == null or not catalog.loaded:
		summary.reason = "definition_pack_unavailable"
		field.set_meta("current523_spawn_summary", summary)
		return summary
	var boss_seconds: float = boss_respawn_seconds(int(catalog.land.get("ID", -1)))
	var scope: Array = _return_scope(field,catalog,boss_seconds) if remember else []
	if not scope.is_empty() and memo.get("scope")==scope:
		# The population owns all subsequent edits. Its summary is also
		# extended with live metrics by the controller after this call.
		memo.reuses=int(memo.get("reuses",0))+1
		field.data.monster_spawn = memo.regions.duplicate(true)
		var restored: Dictionary = memo.summary.duplicate(true)
		field.set_meta("current523_spawn_summary",restored)
		return restored
	var server_sets: Dictionary = {}
	# Only the rows of the offline world: a full copy is 5,266 rows per entry.
	var world_rows: Array = catalog.context_rows_where("ServerLimit", "WorldNo", int(MAP_CONTEXT.OFFLINE_PROFILE.WorldNo)) if catalog.has_method("context_rows_where") else catalog.context_rows("ServerLimit")
	for row: Dictionary in world_rows:
		if str(row.get("ServiceRegionCode", "")) == str(MAP_CONTEXT.OFFLINE_PROFILE.ServiceRegionCode) and LINKS._integer(row.get("WorldNo")) and int(row.WorldNo) == int(MAP_CONTEXT.OFFLINE_PROFILE.WorldNo):
			server_sets[int(row.get("ServerLimitSetID", -1))] = true
	var bounds: Rect2i = field.get("source_bounds") if field.get("source_bounds") is Rect2i else Rect2i()
	var categories: Array = catalog.context_rows("NpcCategory")
	var skipped: Dictionary = {}
	var regions: Array = []
	var seen: Dictionary = {}
	var boss_ids: Dictionary = {}
	var hotspots: Dictionary = {}
	# Relations in one Land often share an authored spawn pack. View
	# eligibility depends on the pack, NPC data and server selection only;
	# clipping, weekly scheduling and spawn counts still belong to each area.
	var eligible_by_pack: Dictionary = {}
	var absent_body_by_sprite: Dictionary = {}
	var placed: Dictionary = {"places": kind_places(catalog)}
	for relation: Dictionary in catalog.shard.spawn_relations:
		var territory: Dictionary = catalog.territories.get(int(relation.TerritoriesID), {})
		var pack_id: int = int(relation.NpcSpawnPackID)
		var reason: String = _excluded_territory(territory)
		var schedule: Dictionary = {}
		if reason.is_empty() and catalog.has_spawn_hold(pack_id):
			schedule = weekly_schedule(catalog, pack_id)
			if schedule.is_empty(): reason = "scheduled_pack"
		var box := Rect2i()
		if reason.is_empty():
			box = Rect2i(int(territory.StartX), int(territory.StartY), int(territory.EndX) - int(territory.StartX) + 1, int(territory.EndY) - int(territory.StartY) + 1)
			if box.size.x < 1 or box.size.y < 1 or box.get_area() > MAX_TERRITORY_CELLS: reason = "invalid_territory_area"
			elif bounds.has_area():
				box = box.intersection(bounds)
				if not box.has_area(): reason = "outside_field"
		var views: Array = []
		if reason.is_empty():
			if not eligible_by_pack.has(pack_id):
				var bodiless: bool = false
				for view: Dictionary in catalog.views_by_pack.get(pack_id, []):
					if LINKS.definition_state(view) != "DEFINED_IS_SPAWN_1_ACTIVATION_UNKNOWN": continue
					if not LINKS._integer(view.get("ServerLimitSetID")) or not local_server_set(server_sets, int(view.ServerLimitSetID)): continue
					var npc: Dictionary = catalog.npcs.get(int(view.NpcClassID), {})
					if not _enemy(categories, npc): continue
					if siege_only(npc): continue
					if ALBINO_LAB.is_lab(int(catalog.land.get("ID", -1))) and not ALBINO_LAB.plays(int(catalog.land.ID), int(view.NpcClassID)): continue
					# 진 기르타스 comes out of 기르타스, not beside him.
					if FORMS.RAID_FORMS.values().has(int(view.NpcClassID)): continue
					var sprite: int = int(npc.get("Sprite", -1))
					if not absent_body_by_sprite.has(sprite):
						absent_body_by_sprite[sprite] = SELECTION.bodiless_spawn_held(sprite)
					if absent_body_by_sprite[sprite]:
						bodiless = true
						continue
					views.append(view)
				eligible_by_pack[pack_id] = {"views":views, "empty_reason":"original_body_absent_in_bank" if bodiless else "no_enemy_view"}
			var eligible: Dictionary = eligible_by_pack[pack_id]
			views = eligible.views
			if views.is_empty(): reason = str(eligible.empty_reason)
		if not reason.is_empty():
			skipped[reason] = int(skipped.get(reason, 0)) + 1
			continue
		summary.relations += 1
		var budget: int = clampi(ceili(float(box.get_area()) / float(CELLS_PER_ACTOR)), MIN_PER_RELATION, MAX_PER_RELATION)
		# Bosses are kept apart from the normal budget. A pack's normal views
		# share the relation budget (share_out).
		var normal: Array = []
		var counts: Dictionary = {}
		# Kinds of the original pack on this server, before any of them is left out.
		var pack_kinds: int = catalog.views_by_pack.get(pack_id, []).filter(func(view: Dictionary) -> bool: return LINKS.definition_state(view) == "DEFINED_IS_SPAWN_1_ACTIVATION_UNKNOWN" and local_server_set(server_sets, int(view.ServerLimitSetID))).size() if views.any(func(view: Dictionary) -> bool: return FORMS.next_form(int(view.NpcClassID)) > 0) else views.size()
		for view: Dictionary in views:
			if spawn_boss(catalog.npcs.get(int(view.NpcClassID), {}), territory) or _hidden_monster(int(view.NpcClassID), pack_kinds): counts[int(view.ID)] = 1
			else: normal.append(view)
		if normal.size()==views.size() and budget<=MAX_PER_RELATION-4:
			budget+=hotspot_bonus(int(catalog.land.get("ID",-1)),territory,box,not schedule.is_empty(),normal.size(),budget,hotspots)
		# A listed hunting spot (field_hotspots523) adds to the count above. A
		# spot whose pack has one kind needs more than MAX_PER_VIEW of it.
		var hotspot: Dictionary = HOTSPOTS.entry_for_pack(int(catalog.land.get("ID",-1)),int(territory.ID),schedule.get("windows",[])) if not normal.is_empty() else {}
		var per_view: int = MAX_PER_VIEW
		if not hotspot.is_empty():
			budget = mini(budget, normal.size() * MAX_PER_VIEW) + int(hotspot.extra)
			per_view = maxi(MAX_PER_VIEW, ceili(float(budget) / float(normal.size())))
			summary.hotspot_zones = summary.get("hotspot_zones", {})
			summary.hotspot_zones[hotspot.key] = int(summary.hotspot_zones.get(hotspot.key, 0)) + budget
		# The added actors of a listed spot are shared out last and not counted, so
		# the list changes no other place.
		var extra: int = int(hotspot.get("extra", 0))
		share_out(normal, mini(budget - extra, normal.size() * MAX_PER_VIEW), MAX_PER_VIEW, placed, counts)
		if extra > 0: share_out(normal, extra, per_view, placed.duplicate(true), counts)
		for view: Dictionary in views:
			var count: int = int(counts.get(int(view.ID), 0))
			if count < 1: continue
			var npc_id: int = int(view.NpcClassID)
			var key: String = context_key(npc_id, int(view.ID), int(relation.ID))
			if seen.has(key): continue
			seen[key] = true
			var boss: bool = spawn_boss(catalog.npcs.get(npc_id, {}), territory)
			var region: Dictionary = {"id": "m523:" + key, "source_m_key": key, "monster_types": [key],
				"source_rect": box, "source_territory_id": int(territory.ID), "source_spawn_pack_id": pack_id,
				"source_npc_level": int(view.get("NpcLevel", 0)), "mode": "boss" if boss else "normal",
				"max_count": 1 if boss else mini(count, per_view),
				"respawn_time": boss_seconds if boss else float(NORMAL_RESPAWN_WINDOW[0]),
				"roaming_radius": 160.0 if boss else 120.0, "min_spacing": 24.0,
				"placement_policy": PLACEMENT_POLICY}
			if boss:
				# Candidate territories of one boss class share one life and timer.
				region.boss_id = "m523:boss:%d" % npc_id
				region.respawn_policy = "wall_clock"
				if boss_drop_npc(npc_id) != npc_id:
					region.boss_drop_npc_id = boss_drop_npc(npc_id)
					region.boss_drop_policy = str(STATIONARY_BOSSES[npc_id].get("approximation", ""))
			else:
				region.source_respawn_seconds = NORMAL_RESPAWN_WINDOW.duplicate()
				region.respawn_on_screen = false
				if _hidden_monster(npc_id, pack_kinds):
					region.hidden_monster = true
					region.max_count = 1
					# A stone brings a boss: it returns with the boss timer.
					var back: float = boss_seconds if FORMS.STONE_FORMS.has(npc_id) else HIDDEN_RESPAWN_SECONDS
					region.respawn_time = back
					region.source_respawn_seconds = [back, back + 1.0]
				if hotspot.get("instant") == true:
					# The spot is smaller than the screen: an off-screen rule
					# never lets a monster return while the player hunts there.
					region.hotspot = hotspot.key
					region.respawn_on_screen = true
			if boss or (region.has("hidden_monster") and _brings_boss(npc_id)): DUNGEON_BOSS.stage(int(catalog.land.get("ID", -1)), region)
			if ALBINO_LAB.is_lab(int(catalog.land.get("ID", -1))): ALBINO_LAB.stage(int(catalog.land.ID), npc_id, region)
			if not schedule.is_empty() and DUNGEON_BOSS.keeps_hours(int(catalog.land.get("ID", -1)), region):
				region.source_open_windows = schedule.windows.duplicate(true)
				region.source_naturally_disappear = bool(schedule.disappear)
				summary.scheduled = int(summary.get("scheduled", 0)) + 1
			var night: int = FORMS.night_form(npc_id) if schedule.get("daynight", false) else 0
			if night > 0: region.source_night_key = FORMS.form_key(key, night)
			regions.append(region)
			summary.regions += 1
			summary.slots += int(region.max_count)
			if boss: boss_ids[region.boss_id] = true
	field.data.monster_spawn = regions
	if not hotspots.is_empty():summary.hotspots=hotspots.values()
	summary.bosses = boss_ids.size()
	summary.skipped = skipped
	summary.ok = true
	summary.manifest_sha256 = catalog.manifest_sha256
	if remember and not regions.is_empty():
		var after:=_return_scope(field,catalog,boss_seconds)
		if not after.is_empty() and (scope.is_empty() or scope==after):
			memo.scope=after
			memo.summary=summary.duplicate(true)
			memo.regions=regions.duplicate(true)
	field.set_meta("current523_spawn_summary", summary)
	return summary

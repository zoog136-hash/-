extends RefCounted
## 기르타스 레이드 (CompetitionDungeon 242) for one player, always open (user
## decision 2026-12-24). Original: the places, the camps with their merchants
## and teleporters, the bosses, their drops, 2,000,000 아데나, level 85, and the
## order 군왕 -> 이계의 제단 포탈 -> 기르타스 -> 진 기르타스 (the raid's own texts).
## TWILIGHT: no 연맹 and no Saturday hour; the entry leads to the 에바 camp of
## 다크엘프의 성지 (the waiting room 47671 only gathers the 연맹); the four 군왕
## stand there together; each boss returns after the ordinary boss timer.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const DUNGEON: int = 242
const CASTLE: int = 47242
const LAIR: int = 47232
## [기르타스 개선] 에바 마을 영역.
const CAMP: int = 190531
## [기르타스] 이계의 제단 입장 포탈 (EarthObjectClass).
const PORTAL: int = 4272
const ARRIVED: String = "다크엘프의 성지에 도착했습니다. 군왕을 모두 쓰러뜨리면 이계의 제단으로 가는 포탈이 열립니다."
## Said before the price is taken.
const OFFER: String = "군왕과 기르타스를 상대하는 실제 전투입니다. 쓰러뜨린 보스는 24시간 뒤에 다시 나타납니다."
const KINGS: Array[int] = [64762,64772,64782,64792]
const GIRTAS: int = 64852
const TRUE_GIRTAS: int = 64862

## AI users stay out: they strike a boss down by its share of HP, and the day's
## raid the player paid for would be over (ai_user_service.hunting_field).
static func raid_ground(field: Object) -> bool:
	return field != null and field.get("data") is Dictionary and int(field.data.get("source_land_id",-1)) in [CASTLE,LAIR]

static func _director(world: Object) -> Object:
	var population: Variant = world.get("field_population") if world != null else null
	return population.boss_director if is_instance_valid(population) else null

## Seconds until a beaten boss is back; 0 = it can be fought.
static func _away(world: Object, land: int, npc: int) -> int:
	var director: Object = _director(world)
	var state: Dictionary = director.states.get("m523_land_%d:m523:boss:%d" % [land,npc],{}) if director != null else {}
	return maxi(0,ceili(float(state.ready_at)-Time.get_unix_time_from_system())) if str(state.get("phase","")) == "cooldown" else 0

## The 군왕 who have a body to stand up with.
static func _kings() -> Array:
	var selection: GDScript = load("res://scripts/monsters/current523_source_bank_selection.gd")
	return KINGS.filter(func(npc: int) -> bool: return not selection.bodiless_spawn_held(int(DEF.row("NpcClass",npc).get("Sprite",-1))))

static func kings_left(world: Object) -> int:
	return _kings().filter(func(npc: int) -> bool: return _away(world,CASTLE,npc) == 0).size()

## Why the portal to 이계의 제단 stays shut ("" = open).
static func portal_refusal(world: Object) -> String:
	var left: int = kings_left(world)
	return "군왕을 모두 쓰러뜨려야 이계의 제단으로 갈 수 있습니다. (남은 군왕 %d)" % left if left > 0 else ""

## Asked before the 2,000,000 are taken: nobody pays for an empty place.
static func entry_refusal(world: Object) -> String:
	if _away(world,LAIR,GIRTAS) == 0 or kings_left(world) > 0: return ""
	var first: int = _away(world,LAIR,GIRTAS)
	for npc: int in _kings(): first = mini(first,_away(world,CASTLE,npc))
	return "보스가 모두 쓰러졌습니다. %d시간 %02d분 뒤 다시 나타납니다." % [first/3600,first%3600/60]

## Called when a boss's life has ended: the last 군왕 opens the portal.
static func boss_died(world: Object, region: Dictionary) -> void:
	if not str(region.get("boss_id","")).trim_prefix("m523:boss:").to_int() in KINGS or kings_left(world) > 0: return
	var words: String = RegEx.create_from_string("<[^>]*>").sub(str(DEF.row("DescData_Korean",930192).get("Description","")),"",true).strip_edges()
	if words.is_empty(): words = "이계의 제단으로 향하는 포탈이 생성되었습니다."
	world.hud.show_message(words)
	world.hud.append_log(words)

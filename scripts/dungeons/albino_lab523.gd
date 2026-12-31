extends RefCounted
## [알비노 분지] 암흑룡의 실험실 (Land 48942) and 상급 실험실 (48952), one-person
## rooms entered with 할파스의 기운 / 빛나는 할파스의 기운. Original: the places,
## levels, numbers, attacks and drops of three 암흑룡 and three 알비노 bosses on
## the one cell "최종보스 위치", the entry items and level 75.
## TWILIGHT (user decision 2026-12-31): the tables give no order and no chance, so
## the three 암흑룡 stand at their places from the start and, when all three are
## beaten, one of the three 알비노 bosses comes, each as likely. Each stands once
## per entry. The two control devices, the bonus bosses (three on one pack) and
## the invisible 할파스의 기운 stay out: the tables do not say what they do.
const FINALS: Dictionary = {48942:[81702,81712,81722], 48952:[81912,81922,81932]}
const DRAGONS: Dictionary = {48942:[81672,81682,81692], 48952:[81882,81892,81902]}
const MARK: String = "lab_stage"
const DRAGON: int = 1
const FINAL: int = 2
const COMES: String = "%s이(가) 나타났습니다"
const DONE: String = "실험실의 보스를 모두 쓰러뜨렸습니다. 귀환 주문서로 돌아갈 수 있습니다."

static func is_lab(land: int) -> bool:
	return DRAGONS.has(land)

## AI users stay out: the room is for the one who paid the entry item.
static func ground(field: Object) -> bool:
	return field != null and field.get("data") is Dictionary and is_lab(int(field.data.get("source_land_id", -1)))

static func plays(land: int, npc: int) -> bool:
	return npc in DRAGONS.get(land, []) or npc in FINALS.get(land, [])

## The spawn region of one of them: one body, in view, not coming back.
static func stage(land: int, npc: int, region: Dictionary) -> void:
	region[MARK] = FINAL if npc in FINALS[land] else DRAGON
	region.max_count = 1
	region.respawn_time = 1.0
	region.respawn_on_screen = true

## Slots that wait for the 암흑룡 when the room is entered.
static func waits(region: Dictionary) -> bool:
	return int(region.get(MARK, 0)) == FINAL

## A monster of the room was beaten: its slot stays empty, and the last 암흑룡
## brings one final boss.
static func beaten(population: Object, slot: Dictionary) -> void:
	slot.remaining = INF
	slot["lab_beaten"] = true
	var hud: Object = population.world.hud
	if int(slot.region[MARK]) == FINAL:
		hud.show_message(DONE)
		hud.append_log(DONE)
		return
	var finals: Array = []
	for other: Dictionary in population.slots:
		match int(other.region.get(MARK, 0)):
			DRAGON:
				if not other.has("lab_beaten"): return
			FINAL: finals.append(other)
	if finals.is_empty(): return
	var chosen: Dictionary = finals[population.world.rng.randi_range(0, finals.size() - 1)]
	chosen.remaining = 1.0
	var title: String = str(population.records.get(str(chosen.region.source_m_key), {}).get("name", "보스"))
	hud.show_message(COMES % title)
	hud.append_log(COMES % title)

extends RefCounted
class_name TwilightConsumableRules

# Data-only rules for user consumables; no map, HUD, monster or animation dependencies.
# Lineage M reference: 2017 official powerbook (duration/effects), adjusted for offline game.
# TWILIGHT fixed balance table (30/10/5/2/1%), not falsely labeled as official NC rates.
# The 4th/5th stages are consciously TWILIGHT values until NC stage-specific rates can be verified.
const ELEMENT_CHANCES: Array[float] = [30.0, 10.0, 5.0, 2.0, 1.0]
const ELEMENT_NAMES: Dictionary = {"fire":"화령", "water":"수령", "earth":"지령", "wind":"풍령"}
const STAT_KEYS: Array[String] = ["STR", "DEX", "CON", "INT", "WIS", "CHA"]
const STATUS_CLEANSERS: Array[String] = ["상태이상 해제 물약", "상태 이상 해제 물약", "만능 해독제", "해독제", "해독 물약", "정화의 물약"]

static func normalize_name(item_name: String) -> String:
	return item_name.replace(" (각인)", "").replace("(각인)", "").strip_edges()

static func is_removed_item(item_name: String) -> bool:
	var normalized: String = normalize_name(item_name)
	return normalized in STATUS_CLEANSERS or normalized.contains("상태이상 해제 물약")

# Records without an original identity stay only while
# data/catalog/non_original_records_pending.json lists them. 2026-12-10:
# the TWILIGHT recovery potions, foods, combat scroll, random teleport scroll
# and elixirs were removed; their original items (e.g. #385, #855-857, #859,
# #2501, #313 and the original elixirs) use their own original owners
# (current523_native_stack / source523_item_effects / quest_regen523).
static func records() -> Array[Dictionary]:
	return [
		{"name":"귀환 주문서", "grade":"일반", "type":"이동주문서", "slot":"consumable",
		 "kind":"return", "desc":"가장 가까운 안전 마을로 귀환 (던전은 아덴 마을)"}
	]

static var _definitions: Dictionary = {}

static func definition(item_name: String) -> Dictionary:
	# AUTO polls every 0.2 seconds. Build the fixed catalog once, keeping the
	# existing fresh-copy contract for callers that modify nested buff data.
	if _definitions.is_empty():
		for record: Dictionary in records():
			_definitions[str(record["name"])] = record
	var record: Dictionary = _definitions.get(normalize_name(item_name), {})
	return record.duplicate(true)

static func element_success_chance(current_level: int) -> float:
	return ELEMENT_CHANCES[current_level] if current_level >= 0 and current_level < ELEMENT_CHANCES.size() else 0.0

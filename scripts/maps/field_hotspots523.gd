extends RefCounted
## The hunting spots (폭젠 / 핫스팟) with extra monsters and immediate respawn:
## data/monsters/field_hotspots523.json, the only list of them. A zone is one
## place; overlapping copies of a territory are entries of the same zone, so an
## increment is written once and never doubled. `extra` is added to the count
## the field already has. Spots stay as they were when their zone, or the whole
## file, has "enabled": false, or with TWILIGHT_FIELD_HOTSPOTS=0 /
## --twilight-field-hotspots-off.
const PATH: String = "res://data/monsters/field_hotspots523.json"
const SCHEMA: String = "twilight-field-hotspots523-v1"
const OFF_ARGUMENT: String = "--twilight-field-hotspots-off"
## A new monster lands at least this far from the player (world px, about two
## source cells across the screen and four down).
const PLAYER_DISTANCE: float = 96.0
## A weekly pack counts as nearly always open from this many minutes a week
## (of 10,080). 에스카로스 [일반] has 10,050, 나그바스 9,930; its raid packs and
## the 20-minute ones stay as they are.
const MOSTLY_OPEN_MINUTES: int = 9000
static var _entries: Dictionary = {}
static var _signature: String = ""
static var _loaded: bool = false

static func document() -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	return value if value is Dictionary and value.get("schema") == SCHEMA and value.get("zones") is Array else {}

static func switched_off() -> bool:
	return OS.get_environment("TWILIGHT_FIELD_HOTSPOTS") == "0" or OFF_ARGUMENT in OS.get_cmdline_user_args()

## Replaces the list in use (tests); reload() returns to the data file.
static func use(value: Dictionary) -> void:
	_entries = {}
	_loaded = true
	if value.get("enabled") == true:
		for zone: Dictionary in value.zones:
			if zone.get("enabled") != true: continue
			for territory: Dictionary in zone.territories:
				_entries[Vector2i(int(zone.land), int(territory.id))] = {"key": str(zone.key), "extra": maxi(0, int(territory.extra)), "instant": zone.get("instant_respawn") == true, "mostly_open": zone.get("mostly_open") == true}
	_signature = JSON.stringify(_entries.values()).sha256_text() if not _entries.is_empty() else "off"

static func reload() -> void:
	_loaded = false

static func _ready_entries() -> void:
	if not _loaded: use({} if switched_off() else document())

## {} for every territory that is not a listed, enabled spot.
static func entry(land_id: int, territory_id: int) -> Dictionary:
	_ready_entries()
	return _entries.get(Vector2i(land_id, territory_id), {})

## Identity of the list in use, for callers that keep a built population.
static func signature() -> String:
	_ready_entries()
	return _signature

## The entry that applies to one spawn relation: an unscheduled pack, or for a
## `mostly_open` zone the pack whose windows (day, start, minutes) cover it.
static func entry_for_pack(land_id: int, territory_id: int, windows: Array) -> Dictionary:
	var found: Dictionary = entry(land_id, territory_id)
	if found.is_empty() or windows.is_empty(): return found if windows.is_empty() and not found.get("mostly_open", false) else {}
	var minutes: int = 0
	for window: Array in windows: minutes += int(window[2])
	return found if found.mostly_open and minutes >= MOSTLY_OPEN_MINUTES else {}

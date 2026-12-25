extends RefCounted
## Original 523 rows of the PvP messages. A character may send the emoticons
## EmoticonTypeClassLink gives its class and gender (Emoticon ->
## SpriteAnimation -> SpriteAnimationAsset -> AssetView, 64x64 pictures of
## Image/Emoticon). The message itself is typed; the tables hold its length
## and one prepared line for a win and for a loss. {} or [] without the rows.
##
## EmoticonTypeClassLink and Emoticon are on the user's list of unread tables
## (current523_cut_tables.gd, 2026-11-10), an input of many startup bakes. Their
## rows are written out in LINKS, as alignment_buff523.gd does with its table;
## pvp_messages_main_test compares every one with the original tables.
const ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
const TEXT := preload("res://scripts/siege523/castle_rules.gd")
const IMAGES := preload("res://scripts/ui/source523_image_assets.gd")
const WORDS := "UITextData_Korean"
const COST_NORMAL := 1 # PVPBook Mockery
const COST_GLOBAL := 34 # PVPBook GlobalMockery
const LENGTH := 51304 # PvpMessageMaxLength
const DURATION := 262 # PVPEffectDuration
const WIN := [42064, "너에게 안식을 주마!"]
const LOSS := [42074, "반드시 복수하겠다!"]
## (ClassID, GenderId) -> {EmoticonTypeID: [EmoticonID, SpriteAnimationID]}.
const LINKS: Dictionary = {
	Vector2i(1,1):{3:[21,14], 4:[22,24], 5:[23,34], 6:[24,44]},
	Vector2i(1,2):{3:[18,64], 4:[17,54], 5:[19,74], 6:[20,84]},
	Vector2i(2,1):{3:[13,94], 4:[14,104], 5:[15,114], 6:[16,124]},
	Vector2i(2,2):{3:[9,134], 4:[10,144], 5:[11,154], 6:[12,164]},
	Vector2i(3,1):{3:[37,174], 4:[38,184], 5:[39,194], 6:[40,204]},
	Vector2i(3,2):{3:[33,214], 4:[34,224], 5:[35,234], 6:[36,244]},
	Vector2i(4,1):{3:[5,254], 4:[6,264], 5:[7,274], 6:[8,284]},
	Vector2i(4,2):{3:[1,294], 4:[2,304], 5:[3,314], 6:[4,324]},
	Vector2i(5,1):{3:[172,522], 4:[182,532], 5:[162,512], 6:[152,502]},
	Vector2i(5,2):{3:[992,1592], 4:[982,1602], 5:[972,1582], 6:[962,1572]},
	Vector2i(6,1):{4:[64,424], 6:[84,444]},
	Vector2i(6,2):{6:[124,484]},
	Vector2i(7,1):{3:[361,861], 4:[371,871], 5:[381,851], 6:[391,841]},
	Vector2i(7,2):{3:[922,1552], 4:[932,1562], 5:[942,1542], 6:[952,1532]},
	Vector2i(8,1):{3:[29,334], 4:[30,344], 5:[31,354], 6:[32,364]},
	Vector2i(8,2):{3:[25,374], 4:[26,384], 5:[27,394], 6:[28,404]},
	Vector2i(34,1):{3:[54,414], 4:[64,424], 5:[74,434], 6:[84,444]},
	Vector2i(34,2):{3:[94,454], 4:[104,464], 5:[114,474], 6:[124,484]},
	Vector2i(52,1):{3:[272,572], 4:[282,582], 5:[262,562], 6:[252,552]},
	Vector2i(52,2):{3:[692,1382], 4:[702,1352], 5:[712,1362], 6:[722,1372]},
	Vector2i(81,1):{3:[642,1292], 4:[632,1302], 5:[622,1282], 6:[612,1272]},
	Vector2i(81,2):{3:[341,731], 4:[351,741], 5:[331,721], 6:[321,711]},
	Vector2i(94,1):{3:[444,1084], 4:[454,1094], 5:[464,1074], 6:[474,1064]},
	Vector2i(94,2):{3:[733,1413], 4:[743,1423], 5:[753,1403], 6:[763,1393]},
	Vector2i(111,1):{3:[531,1251], 4:[541,1261], 5:[551,1241], 6:[561,1231]},
	Vector2i(111,2):{3:[873,1503], 4:[883,1513], 5:[893,1493], 6:[903,1483]},
	Vector2i(142,1):{3:[832,1462], 4:[842,1472], 5:[852,1452], 6:[862,1442]}}
static var _emoticons: Dictionary = {}
static var _generation: int = -1

static func words(id: int, fallback: String, values: Array = []) -> String:
	return TEXT.text(WORDS, id, fallback, values).replace("\r\n", "\n")

## [{"type","emoticon","delay" (seconds),"files":[path]}], lowest type first.
static func emoticons(class_id: int, gender: int) -> Array:
	if ROWS.not_installed(): return []
	if _generation != ROWS.cache_generation():
		_generation = ROWS.cache_generation()
		_emoticons = {}
	var key: Vector2i = Vector2i(class_id, gender)
	if _emoticons.has(key): return _emoticons[key]
	var found: Array = []
	for type: int in LINKS.get(key, {}):
		var animation: int = LINKS[key][type][1]
		var frames: Array[Dictionary] = ROWS.related("SpriteAnimationAsset", "SpriteAnimationID", animation)
		frames.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.Order) < int(b.Order))
		var files: Array[String] = []
		for frame: Dictionary in frames:
			var views: Array[Dictionary] = ROWS.related("AssetView", "AssetId", int(frame.AssetID))
			if views.size() != 1: continue
			files.append(str(ROWS.row("AssetType", int(views[0].get("AssetTypeId", -1))).get("Path", "")).path_join(str(views[0].get("FilePath", ""))))
		if not files.is_empty() and files.size() == frames.size():
			found.append({"type":type,"emoticon":int(LINKS[key][type][0]),"delay":maxf(0.05, float(ROWS.row("SpriteAnimation", animation).get("Delay", 100)) / 1000.0),"files":files})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.type) < int(b.type))
	_emoticons[key] = found
	return found

static func emoticon(class_id: int, gender: int, type: int) -> Dictionary:
	for choice: Dictionary in emoticons(class_id, gender):
		if int(choice.type) == type: return choice
	return {}

## The owner result of one frame ({"ok","texture",..}), as a picture slot takes it.
static func picture(file: String) -> Dictionary:
	return IMAGES.resolve_path(file, 9)

static func max_length() -> int:
	return _constant(LENGTH, 16)

static func seconds() -> float:
	return float(_constant(DURATION, 3))

static func _constant(id: int, fallback: int) -> int:
	var value: String = str(ROWS.row("ConstantData", id).get("Value", "")) if not ROWS.not_installed() else ""
	return int(value) if value.is_valid_int() and int(value) > 0 else fallback

## Price of a 조롱: {"adena","gems"}, {} without the row.
static func cost(global_mockery: bool) -> Dictionary:
	var row: Dictionary = ROWS.row("PVPBook", COST_GLOBAL if global_mockery else COST_NORMAL) if not ROWS.not_installed() else {}
	return {"adena":int(row.AdenaCost),"gems":int(row.GemCost)} if row.has("AdenaCost") and row.has("GemCost") else {}

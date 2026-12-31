extends RefCounted
## Presentation-only original ItemClass identity of a bag/ground/log entry.
##
## Phone report 2026-11-20: some bag slots stayed empty, their tap name showed
## TWILIGHT's internal "[원본 보상] [방어구-망토] 마법 망토 (각인)" key and the
## log showed "공성 포인트 · 원본#195371". Those entries come from older
## suppliers (legacy name catalog rows such as "각인 장비 상자", held quest
## rewards keyed by ItemClass.Name, " · 원본#N" native keys) whose record has
## no image route. Here the entry is matched to its original ItemClass row
## (explicit ID first, then the exact original Korean item name from
## DescData_Korean) so the original icon, name and grade color can be shown.
## Nothing here grants, converts or saves anything.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const NATIVE_SUFFIX := " · 원본#"
const HELD_PREFIX := "[원본 보상] "
const BLESS_SUFFIXES := {" · 축복":2, " · 저주":3}
static var _by_name: Dictionary = {}
static var _indexed_generation: int = -1
static var _cache: Dictionary = {}

static func _integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) > 0.0

## 수호석: its IdentifiedDescID is the description "수호성 슬롯 개방 재료", which
## read as a second item beside the 수호석 the guardian window counts (user
## 2026-12-31). Players see its DescID name; the record's own name is unchanged.
const GUARDIAN_STONE: int = 147672
const GUARDIAN_STONE_KEY := "수호성 슬롯 개방 재료 · 원본#147672"
const GUARDIAN_STONE_NAME := "수호석"

## " · 원본#N" / " · 축복" / "@@@instance" / "[원본 보상] " stripped: the
## text a player should read for an inventory key.
static func plain_text(text: String) -> String:
	var value: String = text.get_slice("@@@", 0).replace(GUARDIAN_STONE_KEY, GUARDIAN_STONE_NAME)
	if value.begins_with(HELD_PREFIX): value = value.trim_prefix(HELD_PREFIX)
	var regex := RegEx.create_from_string(" · 원본#\\d+")
	value = regex.sub(value, "", true)
	return value

## Strip internal identity markers inside free text (logs, messages).
static func clean_message(text: String) -> String:
	if not text.contains(NATIVE_SUFFIX) and not text.contains(HELD_PREFIX) and not text.contains("@@@"): return text
	var value: String = RegEx.create_from_string(" · 원본#\\d+").sub(text.replace(GUARDIAN_STONE_KEY, GUARDIAN_STONE_NAME), "", true)
	value = RegEx.create_from_string("@@@[0-9a-f]+").sub(value, "", true)
	return value.replace(HELD_PREFIX, "")

## Original ItemClass.ID for a record and/or inventory key, or -1.
static func item_class_id(record: Dictionary, key: String = "") -> int:
	var value: Variant = record.get("source_item_class_id")
	if _integer(value): return int(value)
	for id_value: Variant in [record.get("sourceId", ""), record.get("source_id", "")]:
		var text: String = str(id_value)
		if text.begins_with("m523:item:") and text.trim_prefix("m523:item:").is_valid_int(): return int(text.trim_prefix("m523:item:"))
	for text: String in [key.get_slice("@@@", 0), str(record.get("name", ""))]:
		var at: int = text.rfind(NATIVE_SUFFIX)
		if at >= 0:
			var digits: String = text.substr(at + NATIVE_SUFFIX.length()).get_slice(" ", 0)
			if digits.is_valid_int() and int(digits) > 0: return int(digits)
	var name: String = plain_text(key if not key.is_empty() else str(record.get("name", "")))
	for suffix: String in BLESS_SUFFIXES:
		if name.ends_with(suffix): name = name.trim_suffix(suffix)
	if name.is_empty(): return -1
	# A legacy catalog row (inven) whose publisher sourceId is the ItemClass.ID
	# of an item with exactly this original name. Variants can share both a
	# name and an icon while their other ItemClass fields differ.
	var source_id: String = str(record.get("sourceId", ""))
	if source_id.is_valid_int() and int(source_id) > 0 and name == original_name(int(source_id)): return int(source_id)
	return by_name(name)

## Bag names that are not an original Korean item name (2026-11-20 phone
## report: empty slots). data/ui/item_icon_identity.json (tools/
## build_item_icon_identity.py) gives each one original ItemClass whose
## original icon is shown: "exact" = the legacy catalog row's own original
## item (publisher sourceId = ItemClass.ID, same icon file), "approx" =
## TWILIGHT 근사 for TWILIGHT-local items (original icon of an original item
## of the same kind). Icon only: name, grade and gameplay are unchanged.
const ICON_IDENTITY_PATH := "res://data/ui/item_icon_identity.json"
static var _icon_identity: Dictionary = {}
static var _icon_identity_loaded: bool = false

static func _bare_name(record: Dictionary, key: String) -> String:
	var name: String = plain_text(key if not key.is_empty() else str(record.get("name", "")))
	for suffix: String in BLESS_SUFFIXES:
		if name.ends_with(suffix): name = name.trim_suffix(suffix)
	return name

## {item_class_id, icon_file, basis, approximation} or {} when the entry has
## an original identity of its own or no mapping.
static func icon_identity(record: Dictionary, key: String = "") -> Dictionary:
	var name: String = _bare_name(record, key)
	if name.is_empty(): return {}
	if not _icon_identity_loaded:
		_icon_identity_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ICON_IDENTITY_PATH)) if FileAccess.file_exists(ICON_IDENTITY_PATH) else null
		if parsed is Dictionary and parsed.get("schema") == "twilight-item-icon-identity-v1":
			# Only "exact" (the entry's own original item); TWILIGHT 근사 pairings
			# were removed (user rule 2026-12-08).
			for group: String in ["exact"]:
				var entries: Variant = parsed.get(group)
				if not entries is Dictionary: continue
				for entry_name: Variant in entries:
					var entry: Variant = entries[entry_name]
					if entry is Dictionary and _integer(entry.get("item_class_id")) and entry.get("icon_file") is String:
						_icon_identity[str(entry_name)] = {"item_class_id":int(entry.item_class_id),"icon_file":str(entry.icon_file),"basis":str(entry.get("basis","")),"approximation":group == "approx",
							"ground_item_class_id":int(entry.ground_item_class_id) if _integer(entry.get("ground_item_class_id")) else int(entry.item_class_id)}
	var found: Variant = _icon_identity.get(name)
	if not found is Dictionary or item_class_id(record, key) > 0: return {}
	return (found as Dictionary).duplicate()

## Unique original ItemClass for an exact original Korean item name. Several
## rows with one name count only when they share one IconID (the same
## picture); the lowest ID is returned.
static func by_name(name: String) -> int:
	if _cache.has(name): return int(_cache[name])
	_ensure_index()
	var found: int = -1
	var candidates: Variant = _by_name.get(name)
	if candidates is Array and not candidates.is_empty():
		var icon: int = int(candidates[0][1])
		found = int(candidates[0][0])
		for pair: Array in candidates:
			if int(pair[1]) != icon: found = -1; break
			found = mini(found, int(pair[0]))
	_cache[name] = found
	return found

## Every non-test original ItemClass shown under this exact Korean name.
static func ids_by_name(name: String) -> Array[int]:
	_ensure_index()
	var out: Array[int] = []
	var candidates: Variant = _by_name.get(name)
	if candidates is Array:
		for pair: Array in candidates: out.append(int(pair[0]))
	return out

static func _ensure_index() -> void:
	var generation: int = SOURCE.cache_generation()
	if _indexed_generation == generation and not _by_name.is_empty(): return
	_by_name.clear()
	_cache.clear()
	_indexed_generation = generation
	if SOURCE.not_installed(): return
	var ids: Variant = SOURCE.column("ItemClass", "ID")
	var descs: Variant = SOURCE.column("ItemClass", "DescID")
	var identified: Variant = SOURCE.column("ItemClass", "IdentifiedDescID")
	var icons: Variant = SOURCE.column("ItemClass", "IconID")
	var tests: Variant = SOURCE.column("ItemClass", "TestItem")
	var count: int = ids.size()
	if descs.size() != count or icons.size() != count: return
	for index: int in count:
		if tests.size() == count and tests[index] == true: continue
		var desc: int = int(identified[index]) if identified.size() == count and _integer(identified[index]) else 0
		var text: String = _label(desc) if desc > 0 else ""
		if text.is_empty() and _integer(descs[index]): text = _label(int(descs[index]))
		if text.is_empty() or not _integer(icons[index]): continue
		if not _by_name.has(text): _by_name[text] = []
		_by_name[text].append([int(ids[index]), int(icons[index])])

static func _label(desc_id: int) -> String:
	return str(SOURCE.row("DescData_Korean", desc_id).get("Description", "")).strip_edges()

## The original ItemClass row (empty when not installed / unknown).
static func row(id: int) -> Dictionary:
	if id <= 0 or SOURCE.not_installed(): return {}
	var value: Dictionary = SOURCE.row("ItemClass", id)
	return value if value.get("ID") == id and value.get("TestItem") != true else {}

## The original Korean item name (IdentifiedDescID, else DescID).
static func original_name(id: int) -> String:
	var source: Dictionary = row(id)
	if source.is_empty(): return ""
	var text: String = _label(int(source.get("IdentifiedDescID", 0))) if _integer(source.get("IdentifiedDescID")) and id != GUARDIAN_STONE else ""
	if text.is_empty() and _integer(source.get("DescID")): text = _label(int(source.DescID))
	return text

## The name a player reads: the original name when the entry has an original
## identity, else the key without internal markers.
static func display_name(record: Dictionary, key: String) -> String:
	var id: int = item_class_id(record, key)
	var text: String = original_name(id) if id > 0 else ""
	# 23 items (합성 포인트 주문서 …) hold a description of several lines in
	# IdentifiedDescID. Their DescID is the name; only what is shown changes,
	# the bag key keeps the text it was saved under.
	if text.contains("\n"):
		var named: String = _label(int(row(id).DescID)) if _integer(row(id).get("DescID")) else ""
		if not named.is_empty() and not named.contains("\n"): text = named
	if text.is_empty():
		text = str(record.get("source_display_name", ""))
	if text.is_empty(): text = plain_text(key if not key.is_empty() else str(record.get("name", "")))
	return text

## Original GradeID of the entry (0 when unknown).
static func grade_id(record: Dictionary, key: String) -> int:
	if _integer(record.get("source_grade_id")): return int(record.source_grade_id)
	var source: Dictionary = row(item_class_id(record, key))
	return int(source.get("GradeID", 0)) if _integer(source.get("GradeID")) else 0

static func reset() -> void:
	_by_name.clear()
	_cache.clear()
	_indexed_generation = -1

## Original acquisition message (UITextData_Korean 16771
## "%param%(을)(를) 획득하였습니다." / 16781 "%param% {0}개를 획득하였습니다.")
## with the Korean object particle chosen from the name's last syllable.
const ACQUIRE_ONE := 16771
const ACQUIRE_MANY := 16781

static func acquire_text(name: String, quantity: int) -> String:
	var plain: String = plain_text(name)
	var template: String = "" if SOURCE.not_installed() else str(SOURCE.row("UITextData_Korean", ACQUIRE_ONE if quantity <= 1 else ACQUIRE_MANY).get("Description", "")).strip_edges()
	if template.is_empty() or not template.contains("%param%"):
		return "%s ×%d 획득" % [plain, quantity] if quantity > 1 else "%s 획득" % plain
	return particles(template.replace("%param%", plain).replace("{0}", str(quantity)), plain)

## Resolves "(을)(를)", "(이)(가)", "(은)(는)", "(과)(와)" after `word`.
static func particles(text: String, word: String) -> String:
	var batchim: bool = false
	# A trailing note in brackets is not read aloud: "최상급 변신 뽑기팩(기간)"
	# takes the particle of 뽑기팩 (을), not of ")".
	var stripped: String = word.strip_edges()
	while stripped.length() > 1 and stripped[stripped.length() - 1] in [")", "]"]:
		var open: int = stripped.rfind("(" if stripped.ends_with(")") else "[")
		if open <= 0: break
		stripped = stripped.substr(0, open).strip_edges()
	word = stripped
	if not word.is_empty():
		var code: int = word.unicode_at(word.length() - 1)
		if code >= 0xAC00 and code <= 0xD7A3: batchim = (code - 0xAC00) % 28 != 0
		elif String.chr(code).is_valid_int(): batchim = String.chr(code) in ["0","1","3","6","7","8"]
	for pair: Array in [["(을)(를)","을","를"],["(이)(가)","이","가"],["(은)(는)","은","는"],["(과)(와)","과","와"]]:
		text = text.replace(pair[0], pair[1] if batchim else pair[2])
	return text

## Developer/verification wording in a player message ("검증된 … 미설치",
## "… 연결 대기", owner/receipt/SHA terms). Release screens show the original
## generic notice (UITextData_Korean 16572 "지금은 이용할 수 없습니다.")
## instead; debug and twilight_dev_ui builds keep the full text.
const UNAVAILABLE := 16572
const DEVELOPER_WORDS: Array[String] = ["검증", "검수", "미설치", "연결 대기", "미연결", "영수증", "소유자", "owner", "TWILIGHT", "source", "SHA", "ABI", "DTO", "원문", "정의 미등록", "입력 확인", "원본#", "UI 팩", "정의 ZIP", "원본 팩", "리소스 팩"]
## Build/version tags inside ordinary text ("원본523 제작 · 장검"): release
## screens drop the tag and keep the sentence.
const BUILD_TAG := "(원본|최신|현재)\\s?523\\s*(·\\s*)?|\\b(patch|current|client)523\\b"
## "523" naming the data version (not a number such as damage 523).
const VERSION_WORD := "(?<![0-9])523 ?(아덴|원본|리소스|캐릭터|지도|팩|UI|표|정의|이전|교체|데이터|SP2|기준)"

static var _version_word: RegEx = null
static var _build_tag: RegEx = null

static func developer_wording(text: String) -> bool:
	for word: String in DEVELOPER_WORDS:
		# 마트 영수증 (이벤트) and four more are original items.
		if text.contains(word) and (word != "영수증" or text.replace("영수증 (이벤트)", "").contains(word)): return true
	if not text.contains("523"): return false
	if _version_word == null: _version_word = RegEx.create_from_string(VERSION_WORD)
	return _version_word.search(text) != null

static func strip_build_tags(text: String) -> String:
	if not text.contains("523"): return text
	if _build_tag == null: _build_tag = RegEx.create_from_string(BUILD_TAG)
	var value: String = _build_tag.sub(text, "", true).strip_edges()
	while value.begins_with("·"): value = value.trim_prefix("·").strip_edges()
	while value.ends_with("·"): value = value.trim_suffix("·").strip_edges()
	return value

## Secondary text (window subtitles, notes): developer wording disappears on
## release screens instead of becoming a notice.
static func screen_note(text: String, developer: bool = preload("res://scripts/boot/build_flags.gd").developer_ui()) -> String:
	var value: String = clean_message(text)
	if developer: return value
	value = strip_build_tags(value)
	return "" if developer_wording(value) else value

static func screen_text(text: String, developer: bool = preload("res://scripts/boot/build_flags.gd").developer_ui()) -> String:
	var value: String = clean_message(text)
	if developer: return value
	value = strip_build_tags(value)
	return unavailable() if developer_wording(value) else value

## The original generic notice, "지금은 이용할 수 없습니다.".
static func unavailable() -> String:
	var notice: String = "" if SOURCE.not_installed() else str(SOURCE.row("UITextData_Korean", UNAVAILABLE).get("Description", "")).strip_edges()
	return notice if not notice.is_empty() else "지금은 이용할 수 없습니다."

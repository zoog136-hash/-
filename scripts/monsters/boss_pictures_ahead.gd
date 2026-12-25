extends RefCounted
## Original picture files (SP2 members) a boss is about to draw, read and parsed
## on worker tasks before that.
##
## A prepared bank keeps only the geometry of its members; their pixels go back
## to the shared store's idle budget. A large boss (17152 왜곡의 제니스 퀸: four
## files per action, 25 MB for idle, walk and attack) no longer fits there, so
## its first picture read and parsed four files again in the frame it appeared
## in (phone 523.2278: view.first_frame 656 ms of a 993 ms spawn), and its first
## step again (monster.view 281 ms, sp2.parse 251 ms).
##
## Nothing is drawn, chosen or admitted here. The draw asks the bank as always,
## with every check; it only finds the parse already there. A file that is not
## ready in time is parsed in the draw, as before.
const BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const ASSETS = preload("res://scripts/resources/reference_sp2_asset_service.gd")
## A boss not shown after this long shows with whatever is ready.
const WAIT_MAX_MSEC: int = 3000

## Parsed bytes held here now.
var bytes: int = 0
var _bank: BANK = null
var _waiting: Array[String] = []
var _owner: int = ASSETS.new_owner()
var _held: Dictionary = {} # parsed asset key -> true
var _limit: int = 0
var _until: int = 0

## `limit`: parsed bytes after which no further file is asked for (0: all, for a
## spawn that waits, so WAIT_MAX_MSEC at most).
func _init(bank: BANK, members: Array[String], limit: int = 0) -> void:
	_bank = bank
	for member: String in members:
		if not member in _waiting: _waiting.append(member)
	_limit = limit
	_until = Time.get_ticks_msec() + WAIT_MAX_MSEC if limit == 0 else 0

func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE: return
	for key: String in _held: ASSETS.release("parsed", key, _owner)

## Asks for what is missing and takes what is ready. True when all of it is
## here (or the wait is over).
func step() -> bool:
	if _waiting.is_empty(): return true
	if _until > 0 and Time.get_ticks_msec() >= _until:
		_waiting.clear()
		return true
	var still: Array[String] = []
	for member: String in _waiting:
		if _limit > 0 and bytes >= _limit: continue
		if not _bank.parse_pending(member).is_empty():
			still.append(member)
			continue
		if not _bank.take_member(member): continue # The draw reports it.
		var key: String = _bank.parsed_asset_key(member)
		if key.is_empty() or _held.has(key) or ASSETS.acquire("parsed", key, _owner) == null: continue
		_held[key] = true
		bytes += maxi(0, ASSETS.entry_bytes("parsed", key))
	_waiting = still
	return _waiting.is_empty()

## The files `track` draws in one stored direction, in the order they are first
## shown; `first_only`: those of its first frame.
static func members_of(track: Dictionary, direction: int, first_only: bool) -> Array[String]:
	var out: Array[String] = []
	var directions: Variant = track.get("directions")
	if not directions is Array or direction < 0 or direction >= directions.size() or not directions[direction] is Array: return out
	for frame: Variant in directions[direction]:
		if not frame is Dictionary: break
		for list: String in ["layers", "effect_layers"]:
			for layer: Variant in frame.get(list, []):
				if not layer is Dictionary or layer.has("client_null"): continue
				var member: Variant = layer.get("member")
				if member is String and not member.is_empty() and not member in out: out.append(member)
		if first_only: break
	return out

extends RefCounted
## What every character of the account shares about the 혈맹 레이드 (user decision
## 2026-12-25 "추천대로 해"): the week each raid was cleared in, and the raid a
## character is fighting now. Original texts: UIStaticTextData_Korean
## HELPPOPUP_CLANRAID\ND\ND_PLAY\LABEL_1 "레이드별 계정당 1회 클리어할 수
## 있습니다.", UIErrorTextData_Korean 15693 (already cleared, next week again)
## and 30908 (another character of the account is in a raid).
## Kept with the shared part of the save (characters/account_store.gd SHARED); a
## save without it has no clear of this week. The clan's own record of the raid
## (clan523.gd "raid": running raid, clears, box weeks) stays per character.
const SAVE_KEY := "clan_raid_account523"
## raid id -> week number (clan523_raid.gd week_key) of its last clear.
var weeks: Dictionary = {}
## {"id","started","deadline"} of the running raid, {} when none.
var run: Dictionary = {}

static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= 0.0 and float(value) <= 9007199254740991.0

func export_state() -> Dictionary:
	return {"weeks":weeks.duplicate(),"run":run.duplicate()}

func import_state(value: Variant) -> void:
	weeks = {}; run = {}
	if not value is Dictionary: return
	var saved: Variant = value.get("weeks",{})
	if saved is Dictionary:
		for id: Variant in saved:
			if str(id).is_valid_int() and _whole(saved[id]): weeks[str(id)] = int(saved[id])
	var going: Variant = value.get("run",{})
	if going is Dictionary and ["id","started","deadline"].all(func(key: String) -> bool: return _whole(going.get(key))):
		run = {"id":int(going.id),"started":int(going.started),"deadline":int(going.deadline)}

## For a save written before this record: the raid one of its characters still
## runs (the one that ends last), whichever of them is opened first.
static func from_older(data: Dictionary) -> Dictionary:
	var states: Array = [data]
	var envelope: Variant = data.get("character_account",{})
	if envelope is Dictionary and envelope.get("characters") is Array:
		for record: Variant in envelope.characters:
			if record is Dictionary: states.append(record.get("state"))
	var last: Dictionary = {}
	for state: Variant in states:
		var clan: Variant = state.get("clan523") if state is Dictionary else null
		var raid: Variant = clan.get("raid") if clan is Dictionary else null
		var going: Variant = raid.get("active") if raid is Dictionary else null
		if going is Dictionary and _whole(going.get("deadline")) and float(going.deadline) > float(last.get("deadline",0)): last = going
	return {"run":last}

## Cleared in this week. A clock set back stays before the kept week and
## opens no other.
func cleared(raid_id: int, week: int) -> bool:
	return weeks.has(str(raid_id)) and int(weeks[str(raid_id)]) >= week

## Seconds the raid of another character still runs, 0 when none. A run whose
## times cannot be of this clock (set back since) holds nobody.
func running_left(at: int) -> int:
	if run.is_empty() or at < int(run.started) or at > int(run.deadline): return 0
	return maxi(1,int(run.deadline) - at)

func begin(raid_id: int, started: int, deadline: int) -> void:
	run = {"id":raid_id,"started":started,"deadline":deadline}

## The run named by the character's own record has ended.
func end(own: Dictionary) -> void:
	if int(own.get("id",-1)) == int(run.get("id",-2)) and int(own.get("started",-1)) == int(run.get("started",-2)): run = {}

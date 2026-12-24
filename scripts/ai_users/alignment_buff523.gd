extends RefCounted
## The player's alignment (성향치) effects, as the original 523 has them:
## AlignmentSection -> BuffClass (BuffGroup 5264 "Buff_Alignment") -> BuffBonus
## -> Bonus. One stage is always held, like the clan's level buff: it has no
## time, a death does not end it (IsImmuneToDead) and nothing cancels it.
##
## The rows are written out below instead of reading the tables: the user cut
## AlignmentSection (current523_cut_tables.gd, 2026-11-10), and that file is an
## input of many startup bakes. alignment_buffs_main_test compares every row
## with the original tables when the pack is present.
##
## User decisions 2026-12-24:
## - the stage effects are applied (AC here);
## - NOT applied: BuffBonus 111 of BuffClass 67 (Bonus 1164,
##   PenaltiesItemDropPercent 100: more item loss at the third chaotic stage);
## - a monster kill raises the player's value by the monster's level. This is a
##   TWILIGHT rule: the original tables hold no gain rule we could confirm.
##   It follows the hunt experience: a kill that gives the player experience
##   counts once, whatever helped in it (summons, dolls, clan members). A kill
##   by an AI user, a summoned helper monster and a kill without experience
##   (NoExperience lands) do not count. Dungeon, tower and quest monsters are
##   ordinary kills.
## The value stays within AlignmentSection's outer ends, -32768 to 32767
## (ai_user_rules.json holds the same limits). Losing it for killing an AI user
## is unchanged (ai_user_state.on_kill).
const SECTIONS=preload("res://scripts/ui/original_ui/source_main_alignment.gd").SECTIONS
const PLAYER := "player"
## AlignmentSection ID -> its BuffClass (name DescID), and ArmorClassBonus as
## the [BuffBonus ID, Bonus ID, Value] row. `def` is what every other
## ArmorClassBonus row feeds: +1 is one AC better (shown AC -1).
## "potion" is the HPPotionDecreasePercent row (BonusType 128, per 1,000,000):
## 20000 / 50000 / 80000 are 2 / 5 / 8 %. The unit follows from other rows of
## the same type and their own text: BuffClass 58614 (100000, "회복량 -10%"),
## 64682 (200000, "감소 20%"), 100 (500000, "치유 효과 반감") and 94108
## (1000000, "회복 불가 상태"). HP potions only: the stages have no
## HPHealDecreasePercent row, so healing magic and regeneration stay as they are.
const STAGES: Dictionary={
	13:{"buff":67,"name":1284,"ac":[6302,80782,-5],"potion":[6332,80812,80000]},
	12:{"buff":66,"name":1283,"ac":[6292,80772,-3],"potion":[6322,80802,50000]},
	9:{"buff":65,"name":1282,"ac":[6282,80762,-1],"potion":[6312,80792,20000]},
	1:{"buff":68,"name":1285},
	2:{"buff":62,"name":1279,"ac":[85,1097,1]},
	3:{"buff":63,"name":1280,"ac":[86,1098,2]},
	8:{"buff":64,"name":1281,"ac":[87,1099,3]}}
const ROWS=preload("res://scripts/resources/current523_definition_rows.gd")

var _world: WeakRef
var _row_stage: int=-1
var _row: Dictionary={}

func configure(world: Node) -> void:
	_world=weakref(world)

func value() -> int:
	var world: Object=_world.get_ref() if _world!=null else null
	var users: Variant=world.get("ai_users") if world!=null else null
	return users.state.alignment(PLAYER) if users is Object and users.get("state") is Object else 0

## AlignmentSection ID of the player's present value.
func stage() -> int:
	var now: int=value()
	for section: Array in SECTIONS:
		if now>=int(section[1]) and now<=int(section[2]):return int(section[0])
	return 1

## What the held stage adds to an item-buff total (whole points).
func buff_value(key: String) -> int:
	return int((STAGES[stage()].get("ac",[0,0,0]) as Array)[2]) if key=="def" else 0

## HPPotionDecreasePercent of the held stage, per 1,000,000.
func potion_decrease() -> int:
	return int((STAGES[stage()].get("potion",[0,0,0]) as Array)[2])

## The player killed `level`'s monster for experience. True when the stage changed.
func on_player_kill(level: int) -> bool:
	var world: Object=_world.get_ref() if _world!=null else null
	if world==null or level<=0:return false
	var before: int=stage()
	world.ai_users.state.set_alignment(PLAYER,value()+level)
	return stage()!=before

## The held stage for the effect row and the 버프 정보 window; {} without an
## effect (neutral) or without the original tables. The original effect text of
## these buffs only says that the benefit or penalty applies, without a number:
## the value lines ("AC +1, 물약 회복량 -2%") are ours.
func display_row() -> Dictionary:
	var now: int=stage()
	if now==_row_stage:return _row
	_row_stage=-1
	_row={}
	var held: Dictionary=STAGES[now]
	if held.has("ac") and not ROWS.not_installed():
		var source: Dictionary=ROWS.row("BuffClass",int(held.buff))
		var name: String=str(ROWS.row("DescData_Korean",int(held.name)).get("Description",""))
		if not source.is_empty() and not name.is_empty():
			_row={"passive":true,"display_name":name,"desc":"","source_buff_class":source,"source_snapshot":"patch523","def":buff_value("def"),"potion_heal_pct":-potion_decrease()/10000.0,"row_values":2 if held.has("potion") else 1}
			_row_stage=now
	return _row

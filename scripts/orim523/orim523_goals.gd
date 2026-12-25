extends RefCounted
## The goals of the six 오림의 흔적 achievements of the original season 16
## (QuestView 99912 … 99962, TypeID 4) and which of them the player has met.
## Display and record only: quest_service alone decides, claims and pays (the
## user's automatic-completion rule: from level 80, no goal required).
## GOALS repeats the original QuestGoal and Goal rows, so that a clear is
## recorded even where the quest data could not be read
## (tests/orim_achievements_main_test.gd compares it with the tables):
##   hero  673 OrimsTrailCharacterPlay  OrimsTrailCharacter.ID, chapter 10 하드
##   quest 643 TargetQuestComplete      QuestView.ID
##   stage 621 OrimsTrailStageClear     OrimsTrailStage.ID
##   spell 663 OrimsTrailSpellGet       [group, level] of the OrimsTrailSpellClass,
##                                      chapter 10 하드
##   boss  683 OrimsTrailNpcKill        NpcClass.ID
## Met goals are kept in the dungeon ledger as the optional key `orim_goals`
## {GoalID: true}, written by the save that ends the run.
## TWILIGHT 근사 (the server's rules are in no table): hero and spell count in
## the run that clears chapter 10 하드; "업적 달성" means that quest is done here.
const KEY := "orim_goals"
const QUESTS: Array[int] = [99912,99922,99932,99942,99952,99962]
## OrimsTrailConstant 203.
const FINAL_STAGE := 201
const GOALS := {
	119272:{"hero":43}, 119282:{"hero":53},
	119292:{"quest":99952}, 119302:{"quest":99962}, 119312:{"quest":99942}, 119322:{"quest":99932},
	119332:{"stage":111}, 119342:{"stage":121}, 119352:{"stage":131}, 119362:{"stage":141}, 119372:{"stage":151},
	119382:{"stage":161}, 119392:{"stage":171}, 119402:{"stage":181}, 119412:{"stage":191}, 119422:{"stage":201},
	119432:{"spell":[401,5]},
	119442:{"boss":82761}, 119452:{"boss":82651}, 119462:{"boss":82541}, 119472:{"boss":82431}, 119482:{"boss":82321},
	119492:{"boss":82211}, 119502:{"boss":82101}, 119512:{"boss":81991}, 119522:{"boss":81881}, 119532:{"boss":81771},
	119542:{"spell":[72,5]}}

static func quest_key(quest_id: int) -> String:
	return "m523:quest:%d" % quest_id

## GoalIDs a cleared run meets, as the ledger keeps the run until it is paid.
static func earned(run: Dictionary) -> Array[int]:
	var met: Array[int] = []
	if run.get("kind","") != "orim" or run.get("status","") != "cleared" or not run.get("success") is bool or not run.success: return met
	var stage: int = int(run.get("stage_id",0))
	var hero: Dictionary = run.orim if run.get("orim") is Dictionary else {}
	var killed: Dictionary = {}
	for token: Variant in run.get("events",{}): killed[int(run.get("issued",{}).get(token,{}).get("source_id",0))] = true
	for id: int in GOALS:
		var goal: Dictionary = GOALS[id]
		if goal.has("stage"):
			if stage == int(goal.stage): met.append(id)
		elif goal.has("boss"):
			if killed.has(int(goal.boss)): met.append(id)
		elif stage != FINAL_STAGE or hero.is_empty(): continue
		elif goal.has("hero"):
			if int(hero.get("character",0)) == int(goal.hero): met.append(id)
		elif goal.has("spell"):
			if int(hero.get("spells",{}).get(str(goal.spell[0]),0)) >= int(goal.spell[1]): met.append(id)
	return met

## Adds what the ledger's own cleared run meets. Nothing is ever taken away.
static func record(ledger: Dictionary) -> void:
	var met: Array[int] = earned(ledger.active)
	if met.is_empty(): return
	var kept: Dictionary = ledger.get(KEY,{}).duplicate()
	for id: int in met: kept[str(id)] = true
	ledger[KEY] = kept

## A loaded ledger: a damaged entry is dropped alone, and a cleared run that a
## save from before this key still holds unpaid counts.
static func restore(ledger: Dictionary) -> void:
	if ledger.has(KEY):
		var kept: Dictionary = {}
		if ledger[KEY] is Dictionary:
			for key: Variant in ledger[KEY]:
				if key is String and key.length() <= 12 and key.is_valid_int() and ledger[KEY][key] is bool and ledger[KEY][key]: kept[key] = true
		if kept.is_empty(): ledger.erase(KEY)
		else: ledger[KEY] = kept
	record(ledger)

## Chapters cleared in 하드 before this record are in dungeon_extras523.orim_clears.
static func met(world: Object, goal_id: int) -> bool:
	var goal: Dictionary = GOALS.get(goal_id,{})
	if goal.has("quest"):
		var service: Variant = world.get("quest_service")
		return service is Object and service.claimed.has(quest_key(int(goal.quest)))
	var play: Variant = world.get("dungeon_play")
	if play is Object and play.state.get(KEY,{}).has(str(goal_id)): return true
	var extras: Variant = world.get("dungeon_extras523")
	return goal.has("stage") and extras is Object and extras.state.orim_clears.has("%d:hard" % ((int(goal.stage)-101)/10))

## A quest's goal rows with their count as the authored sample writes it
## ("퀘스트 목표 내용 (88/88)").
static func shown(world: Object, goals: Array) -> Array:
	return goals.map(func(row: Dictionary) -> Dictionary:
		var counted: Dictionary = row.duplicate()
		counted["description"] = "%s (%d/%d)" % [str(row.get("description","")),int(met(world,int(row.get("ID",0)))),int(row.get("Amount",1))]
		return counted)

extends "res://tests/angling_removed_main_test.gd"
## 사용자 결정 2026-12-31 about the fishing quests: the 30 업적 of the list still
## give their rewards one after another and leave the list once received; the
## other fishing quests are not listed. Actual Main with
## the original quest window, from the state of a character who already has the
## first three rewards: every reward is paid, kept over save and load, and the
## quests themselves are untouched.
const QUESTS=preload("res://tests/qa_quest_window.gd")
## 변신 카드 낚시 꿈나무 폴, 낚시 모험가 폴, 베테랑 낚시꾼 폴, 전설의 낚시왕 폴.
const IDENTITY=preload("res://scripts/cards/current523_card_identity.gd")
const CARDS: Array[int]=[306611,306621,306631,306641]

func result_marker() -> String:return "ANGLING_QUESTS_MAIN_RESULT"
func pack_part() -> String:return "fishing achievements on actual Main"

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	var service: Object=w.quest_service
	h.open_quests();await frames()
	if not ck(QUESTS.opened(w).get("kind")=="original","the original quest window opens"):return
	var opened: RefCounted=QUESTS.opened(w).window
	var others: int=0
	for quest: Dictionary in service.quests:
		var id: int=int(quest.get("source_id",0))
		if id in REMOVED.ACHIEVEMENT_IDS or not _about_fishing(id):continue
		others+=1
		if opened.TABS.has(str(quest.category)) and (opened._listed(w,id,false) or opened._listed(w,id,true)):ck(false,"fishing quest %d is listed" % id)
	ck(others==99 and REMOVED.ACHIEVEMENT_IDS.all(func(id: int) -> bool:return service.index.has(_key(id)) and opened._listed(w,id,false)),"only the 30 업적 are listed, %d other fishing quests are not" % others)
	var owed: Dictionary={}
	for index: int in REMOVED.ACHIEVEMENT_IDS.size():
		var id: int=REMOVED.ACHIEVEMENT_IDS[index]
		if not await _receive_reward(id,owed):return
		if index!=2:continue
		# The state of a real character: the first three are received.
		if not ck(w._save_game(true)==OK,"the first rewards are saved"):return
		w._load_game(true);await frames()
		_paid(owed,"after load")
		# The 뱃지 of the quests make the next two 엠블럼.
		_title(1881,"낚시 꿈나무 I")
		if not await _next_emblems():return
		_paid(owed.merged({306431:0,355441:0,355451:0,307111:1},true),"after two crafts")
		owed.merge({306431:0,355441:0,355451:0,307111:1},true)
		h.open_quests();await frames()
	var window: RefCounted=QUESTS.opened(w).window
	ck(QUESTS.original_rows(window,"achievement").all(func(row: Dictionary) -> bool:return int(row.get("source_id",0)) not in REMOVED.ACHIEVEMENT_IDS),"no fishing line is left")
	h._close_workspace();await frames()
	ck(w._save_game(true)==OK,"every reward is saved")
	w._load_game(true);await frames()
	_paid(owed,"all received and loaded")
	await _cards(owed)
	ck(REMOVED.ACHIEVEMENT_IDS.all(func(id: int) -> bool:return service.claimed.get(_key(id),false)),"the quests stay recorded as done")

func _key(id: int) -> String:return "m523:quest:%d" % id

func _about_fishing(id: int) -> bool:
	for link: Dictionary in SOURCE.related("QuestGoal","QuestID",id):
		var goal: Dictionary=SOURCE.row("Goal",int(link.GoalID))
		if str(SOURCE.row("GoalType",int(goal.GoalTypeID)).Name).begins_with("Fishing") or str(SOURCE.row("DescData_Korean",int(goal.DescID)).get("Description","")).contains("낚시"):return true
	return false

func _receive_reward(id: int, owed: Dictionary) -> bool:
	var window: RefCounted=QUESTS.opened(w).window
	var problem: String=QUESTS.press_original(w,_key(id))
	if not ck(problem.is_empty(),"%d is offered in its turn: %s" % [id,problem]):return false
	await frames()
	if not ck(w.quest_service.claimed.get(_key(id),false),"%d is received: %s" % [id,str(w.quest_auto.failures.get(_key(id),""))]):return false
	for link: Dictionary in SOURCE.related("QuestReward","QuestID",id):
		var reward: Dictionary=SOURCE.row("Reward",int(link.RewardID))
		owed[int(reward.RewardClassID)]=int(owed.get(int(reward.RewardClassID),0))+int(reward.Amount)
	ck(window._quest_rows.all(func(row: Dictionary) -> bool:return int(row.get("source_id",0))!=id),"%d left the list" % id)
	_paid(owed,"after %d" % id)
	return true

func _paid(owed: Dictionary, label: String) -> void:
	var held: Dictionary={}
	for uid: String in w.item_instances:
		var name: String=str(w.item_instances[uid].name)
		held[int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))]=int(w.inventory.get(name,0))
	for id: int in owed:
		if int(held.get(id,0))!=int(owed[id]):ck(false,"%s: #%d %s held %d of %d" % [label,id,str(SOURCE.row("ItemClass",id).get("Name","")),int(held.get(id,0)),int(owed[id])])

## Each kind of 폴 card the quests gave is used from the bag and owned.
func _cards(owed: Dictionary) -> void:
	h.toggle_inventory();await frames()
	for id: int in CARDS:
		var uid: String=_uid_of(id)
		if not ck(uid!="","a 변신 카드 #%d is in the bag" % id):continue
		var owner: Dictionary=STACK.profile(w.item_instances[uid].record).get("spec",{})
		var card: int=int(owner.get("card_id",0))
		var before: int=_card_count(card)
		h.inventory_item_activated.emit(str(w.item_instances[uid].name)+"@@@"+uid);await frames()
		ck(card>0 and _card_count(card)==before+1,"#%d registers its card %d: %s" % [id,card,str(h.message_label.text)])
		owed[id]=int(owed[id])-1
		h._close_workspace();await frames()
	_paid(owed,"one of each card used")
	ck(w._save_game(true)==OK,"the cards are saved")

func _card_count(card: int) -> int:return w.card_draw_fusion.total_count("변신","source:"+IDENTITY.source_id(1,card))

extends SceneTree
## Kept substitute for reward grants (user decision 2026-12-08 "다이아는 유지",
## pairs of cash_box_removed523.KEPT_SUBSTITUTES): a new grant of the TestItem
## 113892 드래곤의 다이아몬드 (각인) gives 549 드래곤의 다이아몬드, 113902
## 드래곤의 고급 다이아몬드 (각인) gives 124342, in the row's own amount. The
## mapping is applied at the shared supplier's grant call only.
## On actual Main with the pack:
## - 요정 숲 방어전: every win row of 113892 pays 549 ×100 once (the bag equals
##   the supplier's own staging of 549 ×100), the claim names 드래곤의
##   다이아몬드, a second claim and a row already claimed before the fix pay
##   nothing, and 잔당 토벌 시간 충전석 (이벤트) stays refused.
## - Other TestItems (113882 드래곤의 사파이어 (각인)) stay refused.
## - 마법인형 탐험 storage: 113892 / 113902 loot shows and is withdrawn as the
##   kept item through the supplier in the same save as the storage debit; a
##   failed save or a refused stage loses nothing, a second withdrawal pays
##   nothing, and the 모두 받기 of the storage pays each kept key once. A full
##   bag (no free slot, no 549 stack) refuses a single withdrawal and 모두
##   받기 with storage, bag, gold and the save file unchanged; one free slot
##   pays once; a full bag with a 549 stack pays into that stack.
## - Guard: the paths that still refuse these ids before the supplier (quest
##   provider, pass / attendance resolve) have nothing claimable that pays
##   them (fails once such a path opens while still unmapped).
## Fixtures (not original values): 12 wins this week; storage entries; the
## bag's slot capacity set to its current entry count (bag_box_quantity's way).
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const ITEMS=preload("res://scripts/loot/patch523_item_inventory.gd")
const STAGE_VIEW=preload("res://scripts/loot/patch523_stage_view.gd")
const Content=preload("res://scripts/content523/content523.gd")
const KEPT_IDS: Array=[113892,113902]
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("KEPT_DIAMOND_REWARDS_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func pack_free() -> void:
	check(ITEMS.kept_id(113892)==549 and ITEMS.kept_id(113902)==124342 and ITEMS.kept_id(113882)==113882 and ITEMS.kept_id(549)==549,"kept pairs: 113892→549, 113902→124342; others unchanged")
	var grants: Array=[{"item_class_id":113892.0,"amount":100.0,"bless_raw":1.0,"enchant":0.0},{"item_class_id":113882,"amount":2,"bless_raw":1,"enchant":0},{"item_class_id":113902,"amount":1,"bless_raw":2,"enchant":0}]
	var before: String=JSON.stringify(grants)
	var mapped: Array=ITEMS.kept_grants(grants)
	check(JSON.stringify(grants)==before,"the caller's grants are not changed")
	check(typeof(mapped[0].item_class_id)==TYPE_FLOAT and int(mapped[0].item_class_id)==549 and float(mapped[0].amount)==100.0 and mapped[1]==grants[1] and int(mapped[2].item_class_id)==124342 and int(mapped[2].bless_raw)==2,"only the id changes, number type, amount and bless kept: "+JSON.stringify(mapped))
	check(is_same(ITEMS.kept_grants(mapped),mapped) or ITEMS.kept_grants(mapped)==mapped,"mapping twice changes nothing")

## The bag after the supplier's own staging of `grants` on the live bag.
func staged_bag(grants: Array) -> Dictionary:
	var view: Node=STAGE_VIEW.make(world,world.inventory.duplicate(true),world.item_instances.duplicate(true),int(world.gold))
	var staged: Dictionary=ITEMS.stage(view,grants,{"kind":"test_projection"})
	view.free()
	return staged

func bag_delta(before: Dictionary) -> Dictionary:
	var delta: Dictionary={}
	for key: Variant in world.inventory:
		if int(world.inventory[key])!=int(before.get(key,0)):delta[key]=[before.get(key,0),world.inventory[key]]
	for key: Variant in before:
		if not world.inventory.has(key):delta[key]=[before[key],0]
	return delta

func elf() -> void:
	var service: RefCounted=world.content523
	var rows: Array=service.elf_rewards()
	if not check(rows.size()==12,"twelve 요정 숲 win rewards"):return
	var next: Dictionary=service._weekly(service.state.duplicate(true))
	next.elf.week_wins=12
	next.elf.wins=maxi(12,int(next.elf.get("wins",0)))
	# A row claimed before this change stays claimed (a pre-fix save).
	next.elf.claimed=[2]
	service.state=next
	var kept_rows: Array=[]
	var paid: Array=[]
	for row: Dictionary in rows:
		var ids: Array=(row.rewards as Array).map(func(rw: Dictionary) -> int:return int(rw.class_id))
		if not ids.any(func(id: int) -> bool:return id in KEPT_IDS):continue
		kept_rows.append(int(row.win_no))
		var before: Dictionary=world.inventory.duplicate(true)
		var grants: Array=(row.rewards as Array).map(func(rw: Dictionary) -> Dictionary:return {"item_class_id":ITEMS.kept_id(int(rw.class_id)),"amount":int(rw.amount),"bless_raw":maxi(1,int(rw.bless)),"enchant":0})
		var projected: Dictionary=staged_bag(grants)
		var result: Dictionary=service.claim_elf_reward(int(row.win_no))
		if int(row.win_no)==2:
			check(not result.get("ok",true) and world.inventory==before,"a row claimed before the change pays nothing: "+str(result))
			continue
		var names: Array=(row.rewards as Array).map(func(rw: Dictionary) -> String:return "%s ×%d" % [Content._item_name(ITEMS.kept_id(int(rw.class_id))),int(rw.amount)])
		check(result.get("ok",false) and projected.get("ok",false) and world.inventory==projected.overrides.inventory,"win %d pays the kept item in the row's amount: %s %s" % [int(row.win_no),str(result),str(bag_delta(before))])
		check(Array(result.get("granted",[]))==names and not ", ".join(result.get("granted",[])).contains("(각인)"),"win %d names the item received: %s" % [int(row.win_no),str(result.get("granted",[]))])
		check(int(row.win_no) in service.state.elf.claimed,"win %d is marked claimed" % int(row.win_no))
		var again: Dictionary=world.inventory.duplicate(true)
		var second: Dictionary=service.claim_elf_reward(int(row.win_no))
		check(not second.get("ok",true) and world.inventory==again,"win %d: a second claim pays nothing" % int(row.win_no))
		paid.append({"win":int(row.win_no),"granted":result.get("granted",[]),"delta":bag_delta(before)})
	check(kept_rows==[1,2,4,5,7,8,10,11],"the 113892 rows are wins 1 2 4 5 7 8 10 11: %s" % str(kept_rows))
	evidence["elf_paid"]=paid
	# The (이벤트) row is not a kept pair and stays refused.
	for row: Dictionary in service.elf_rewards():
		if int(row.win_no)!=12:continue
		var before: Dictionary=world.inventory.duplicate(true)
		var result: Dictionary=service.claim_elf_reward(12)
		check(not result.get("ok",true) and world.inventory==before and not bool(service.elf_rewards()[11].claimed),"win 12 (이벤트) stays refused: "+str(result))
		evidence["elf_win12"]=str(result.get("reason",""))

func others() -> void:
	var refused: Dictionary=staged_bag([{"item_class_id":113882,"amount":2,"bless_raw":1,"enchant":0}])
	check(not refused.get("ok",true),"other TestItems stay refused (113882): "+str(refused.get("error","")))
	# The routine reward rows of these ids (RoutineReward 2998 ×2, 3108 ×1)
	# go through the same supplier; their missions are not receivable today.
	var routine: Dictionary=staged_bag([{"item_class_id":113892,"amount":2,"bless_raw":1,"enchant":0}])
	var direct: Dictionary=staged_bag([{"item_class_id":549,"amount":2,"bless_raw":1,"enchant":0}])
	check(routine.get("ok",false) and direct.get("ok",false) and routine.overrides.inventory==direct.overrides.inventory,"a routine-shaped grant of 113892 ×2 stages as 549 ×2")
	evidence["routine_receivable"]={"2998":world.routines.receivable(2998),"3108":world.routines.receivable(3108)}

func put(key: String, amount: int) -> void:
	var ex: Variant=world.expedition_local
	ex.state.storage[key]=amount
	if not ex.state.has("storage_order"):ex.state.storage_order=[]
	if not key in ex.state.storage_order:ex.state.storage_order.append(key)

func save_sha() -> String:
	return FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else "absent"

## Bag entries (slots) as the bag counts them.
func entries() -> int:
	var bag: Control=world.hud.lineage_inventory_ui
	return bag._project_entries(world.inventory,world.item_instances,world.ui_preferences.get("item_locks",{}),{},{}).size()

## Runs before any 549 is paid: the full-bag cases.
func full_bag() -> void:
	var ex: Variant=world.expedition_local
	if not check(world.get_expedition_catalog().ready(),"expedition catalog ready"):return
	var limits:=preload("res://scripts/ui/lineage_inventory_ui.gd")
	var initial: int=limits._slot_capacity_memo
	check(not world.inventory.keys().any(func(name: Variant) -> bool:return str(name).contains("원본#549")),"no 549 stack before the full-bag cases")
	put("113892:1:0",3)
	world._save_game(true)
	limits._slot_capacity_memo=entries()
	var bag: Dictionary=world.inventory.duplicate(true)
	var instances: int=world.item_instances.size()
	var gold: int=int(world.gold)
	var storage: Dictionary=ex.state.storage.duplicate(true)
	var sha: String=save_sha()
	var single: Dictionary=ex.withdraw("113892:1:0",3)
	var same:=func() -> bool:return world.inventory==bag and world.item_instances.size()==instances and int(world.gold)==gold and ex.state.storage==storage and save_sha()==sha
	check(not single.get("ok",true) and same.call(),"full bag, no 549 stack: a single withdrawal is refused and nothing changes: "+str(single))
	var all: Dictionary=ex.withdraw_all(ex.state.storage.duplicate(),ex.state.storage_order.duplicate())
	check(not all.get("ok",true) and same.call(),"full bag, no 549 stack: 모두 받기 is refused and nothing changes: "+str(all))
	evidence["full_bag"]={"single":str(single.get("error","")),"all":str(all.get("error","")),"slots":limits._slot_capacity_memo}
	# One free slot: paid once.
	limits._slot_capacity_memo=entries()+1
	var projected: Dictionary=staged_bag([{"item_class_id":549,"amount":3,"bless_raw":1,"enchant":0}])
	var paid: Dictionary=ex.withdraw("113892:1:0",3)
	check(paid.get("ok",false) and world.inventory==projected.get("overrides",{}).get("inventory",{}) and not ex.state.storage.has("113892:1:0"),"one free slot: the withdrawal pays 549 ×3 once: "+str(paid))
	var after: Dictionary=world.inventory.duplicate(true)
	check(not ex.withdraw("113892:1:0",3).get("ok",true) and world.inventory==after,"one free slot: a second withdrawal pays nothing")
	# Full again, with the 549 stack: paid into that stack.
	put("113892:1:0",2)
	limits._slot_capacity_memo=entries()
	var stacked: Dictionary=staged_bag([{"item_class_id":549,"amount":2,"bless_raw":1,"enchant":0}])
	# The bag's own merge projection (box_reward_slots.fits) has room.
	var fits: bool=stacked.get("ok",false) and preload("res://scripts/loot/box_reward_slots.gd").fits(world,stacked.overrides.duplicate(true))
	var into: Dictionary=ex.withdraw("113892:1:0",2)
	check(fits and into.get("ok",false) and world.inventory==stacked.get("overrides",{}).get("inventory",{}),"full bag with a 549 stack: pays 549 ×2 into it: %s fits=%s" % [str(into),str(fits)])
	evidence["full_bag_stack"]={"fits":fits,"result":into,"entries":entries(),"slots":limits._slot_capacity_memo}
	limits._slot_capacity_memo=initial

func expedition() -> void:
	var ex: Variant=world.expedition_local
	if not check(world.get_expedition_catalog().ready(),"expedition catalog ready"):return
	put("113892:1:0",3)
	put("113902:1:0",2)
	var rows: Dictionary={}
	for row: Dictionary in ex.storage_view(false):rows[str(row.key)]=row
	check(int(rows.get("113892:1:0",{}).get("item_class_id",0))==549 and str(rows["113892:1:0"].item.get("ID",0)).to_int()==549,"storage shows 113892 loot as 549: "+str(rows.get("113892:1:0",{}).get("item",{}).get("Name","")))
	check(int(rows.get("113902:1:0",{}).get("item_class_id",0))==124342,"storage shows 113902 loot as 124342")
	# A failed save loses nothing and grants nothing.
	var bag: Dictionary=world.inventory.duplicate(true)
	var storage: Dictionary=ex.state.storage.duplicate(true)
	world.pending_map_save_record={"test":"blocked"}
	var failed: Dictionary=ex.withdraw("113892:1:0",3)
	world.pending_map_save_record={}
	check(not failed.get("ok",true) and world.inventory==bag and ex.state.storage==storage,"a failed save withdraws nothing: "+str(failed))
	# A stage the supplier refuses (non-equipment enchant) keeps the storage.
	put("113892:1:1",1)
	storage=ex.state.storage.duplicate(true)
	var refused: Dictionary=ex.withdraw("113892:1:1",1)
	check(not refused.get("ok",true) and world.inventory==bag and ex.state.storage==storage,"a refused stage withdraws nothing: "+str(refused))
	ex.state.storage.erase("113892:1:1"); ex.state.storage_order.erase("113892:1:1")
	var projected: Dictionary=staged_bag([{"item_class_id":549,"amount":3,"bless_raw":1,"enchant":0}])
	var taken: Dictionary=ex.withdraw("113892:1:0",3)
	check(taken.get("ok",false) and projected.get("ok",false) and world.inventory==projected.overrides.inventory,"113892 ×3 is withdrawn as the supplier's 549 ×3: %s %s" % [str(taken),str(bag_delta(bag))])
	check(not ex.state.storage.has("113892:1:0") and not ex.state.get("issued",{}).has("113892:1:0"),"the storage is debited and no 탐험 보상 record is issued")
	var after: Dictionary=world.inventory.duplicate(true)
	var again: Dictionary=ex.withdraw("113892:1:0",3)
	check(not again.get("ok",true) and world.inventory==after,"a second withdrawal pays nothing")
	evidence["expedition_single"]=bag_delta(bag)
	# 모두 받기: the kept key and an ordinary key, once each.
	put("887:1:0",1)
	var before_all: Dictionary=world.inventory.duplicate(true)
	var kept_projection: Dictionary=staged_bag([{"item_class_id":124342,"amount":2,"bless_raw":1,"enchant":0}])
	var all: Dictionary=ex.withdraw_all(ex.state.storage.duplicate(),ex.state.storage_order.duplicate())
	var delta: Dictionary=bag_delta(before_all)
	var pearl: String=ex.inventory_name("887:1:0")
	var expected: Dictionary=kept_projection.get("overrides",{}).get("inventory",{}).duplicate()
	expected[pearl]=int(expected.get(pearl,0))+1
	check(all.get("ok",false) and world.inventory==expected and ex.state.storage.is_empty(),"모두 받기 pays 124342 ×2 and the ordinary loot once: %s %s" % [str(all),str(delta)])
	var empty: Dictionary=ex.withdraw_all(ex.state.storage.duplicate(),ex.state.storage_order.duplicate())
	check(not empty.get("ok",true) and bag_delta(before_all)==delta,"a second 모두 받기 pays nothing")
	evidence["expedition_all"]=delta

## Paths that refuse these ids before the supplier: nothing claimable today.
func guards() -> void:
	var u: Variant=world.unconfirmed523
	var source: Variant=u.source
	var reward_ids: Dictionary={}
	for reward: Dictionary in source.rows("Reward"):
		if int(reward.get("RewardTypeID",0))==2 and int(reward.get("RewardClassID",0)) in [113892,289922,113902]:reward_ids[int(reward.ID)]=true
	check(not reward_ids.is_empty(),"the original reward rows of the kept ids")
	var quest_ids: Dictionary={}
	for id: int in reward_ids:
		for link: Dictionary in source.find_rows("QuestReward","RewardID",id):quest_ids[int(link.QuestID)]=true
	var service: Variant=world.quest_service
	world.quest_auto.refresh_context(world)
	var high: Dictionary=world.quest_auto.context.duplicate()
	high.level=99; high.max_level=99
	var now: int=int(Time.get_unix_time_from_system())
	var open: Array=[]
	for id: int in quest_ids:
		var row: Dictionary=service.index.get("m523:quest:%d" % id,{})
		if not row.is_empty() and service.source.gate(row,high,service.claimed,now).is_empty():open.append(id)
	check(open.is_empty(),"no quest paying a kept id is claimable while quest_item_provider238.resolve refuses it: "+str(open))
	evidence["quest_guard"]={"quests":quest_ids.size(),"open":open}
	var passes: Dictionary=u.pass_rows(false)
	var listed: Array=[]
	var paying: Array=[]
	for entry: Variant in passes.get("passes",[]):
		if not entry is Dictionary:continue
		var id: int=int(entry.get("id",entry.get("pass_id",0)))
		listed.append(id)
		for level: Dictionary in source.find_rows("PassSystemLevel","PassSystemID",id):
			if reward_ids.has(int(level.get("RewardID",0))) or reward_ids.has(int(level.get("PremiumRewardID",0))):paying.append(int(level.ID))
	check(passes.get("ok",false) and not listed.is_empty() and paying.is_empty(),"no active pass tier pays a kept id while source523.item_eligibility refuses it: %s %s" % [str(listed),str(paying)])
	evidence["pass_guard"]={"passes":listed,"paying":paying}

func finish(ran: bool) -> void:
	print("KEPT_DIAMOND_REWARDS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran,"evidence":evidence},ran,"kept diamond substitutes for reward grants on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	pack_free()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	await frames(20)
	if not world.content523.models().get("elf",{}).get("ok",false):
		await finish(false)
		return
	full_bag()
	elf()
	others()
	expedition()
	guards()
	await finish(true)

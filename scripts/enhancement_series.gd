extends RefCounted
## 다중 강화 in rounds: a round (round_once) gives every picked item that is not
## done yet the world's existing single roll (World._attempt_enhancement: its
## rules, cost and random draws) once, in the picked order, and is one save.
## 원본: several items "동시에" up to the goal, a cancel at the +5 step of
## +0 -> +6 keeps +4 (2021-04-28 공지); "안전 강화 구간이 0인 경우는 기존과
## 동일하게 +1 단계씩 강화를 시도합니다", the 안전 구간 runs through without its
## effects and the lowest safe level counts for differing items (2026-03-04
## 패치 노트): rounds in which every roll is safe follow each other at once and
## share one save. TWILIGHT 근사: with items at different levels each one below
## the goal rises by its own +1 per round.
##
## 사용자 결정 (2026-12-22): an item that fails (유지 / 하락) or is destroyed is
## done, and the remaining items go on; only a scroll that cannot be used
## (none left, too little Adena) ends the series; so does the character's
## death. An item that is gone, locked, or refused by its own rule
## is passed over. The 523
## tables and patch notes do not state what a failure does; their only
## stopping text is 49011 (강화 주문서를 사용할 수 없는 상태).
## 일괄 사용 (use_all) takes each roll's scroll from the held stacks of the same
## use in enhancement_scroll_use.gd's order; 개별 사용 only the chosen stack.
const SCROLL_USE=preload("res://scripts/enhancement_scroll_use.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const CANCELLED="cancel"
const TOKEN_RANK=preload("res://scripts/loot/current523_native_stack.gd").TOKEN_RANK

var scroll: String=""
var targets: Array=[]
var goal: int=0
var steps: Array=[]
## target -> what became of it: goal, maintain, decrease, destroy, missing,
## locked, blocked (no rule at its level) or refused by the roll. Absent: not finished.
var results: Dictionary={}
var rolls: int=0
var reached: int=0
var failed: int=0
var powder: int=0
var stop: String=""
var finished: bool=false
var _world: WeakRef
var _kind: String=""
var _refused: int=0
var _pool: Array=[]
## A picked bulk token -> its unit split off by the first roll that changed it.
var _units: Dictionary={}

func _init(world: Node, scroll_name: String, raw_targets: Array, goal_level: int, use_all: bool=false) -> void:
	_world=weakref(world)
	scroll=scroll_name
	targets=raw_targets.duplicate()
	goal=goal_level
	var stock: Dictionary=world._enhancement_stock(scroll,1)
	_kind=world._scroll_kind(scroll,stock.get("proof",{}).get("record",{}))
	if use_all:_pool=world.enhancement_scroll_pool(scroll)

## True while a picked item can still be rolled.
func pending() -> bool:
	return not finished and stop.is_empty() and targets.any(func(raw: Variant) -> bool: return not results.has(str(raw)))

## The next round's level: that of the lowest item still in it (0: none).
func next_level() -> int:
	var world: Node=_world.get_ref()
	if world==null or not pending():return 0
	var lowest: int=0
	for raw: Variant in targets:
		if results.has(str(raw)):continue
		var target: Dictionary=_target(world,str(raw))
		if not world.item_instances.has(str(target.get("id",""))):continue
		var next: int=_level(world,target)+1
		if lowest==0 or next<lowest:lowest=next
	return lowest

## True when no roll of the next round can fail its item (안전 구간).
func next_is_safe() -> bool:
	var world: Node=_world.get_ref()
	return world!=null and pending() and _all_safe(world)

func _all_safe(world: Node) -> bool:
	for raw: Variant in targets:
		if results.has(str(raw)):continue
		var target: Dictionary=_target(world,str(raw))
		if not world.item_instances.has(str(target.get("id",""))):continue
		if bool(world.enhancement_series_quote(scroll,[_units.get(str(raw),str(raw))],_level(world,target)+1).get("unsafe",true)):return false
	return true

## One round, or in the 안전 구간 every round up to its end: one save, all of
## it is kept or none. A refused save ends the series with bag, Adena,
## equipment and random state as before. Returns the number of rolls made.
func round_once() -> int:
	var world: Node=_world.get_ref()
	if world==null or not pending():return 0
	var before: Array=[steps.size(),results.duplicate(),rolls,reached,failed,powder,_refused,scroll,_units.duplicate()]
	var step: int=FRAME_HITCH.now()
	if not world.enhancement_batch_begin():
		stop="save"
		return 0
	step=FRAME_HITCH.detail_next("enhance.round_begin",step)
	var again: bool=true
	while again:
		var safe: bool=_all_safe(world)
		var made: int=rolls
		_roll_all(world)
		_settle(world)
		again=safe and rolls>made and pending() and _all_safe(world)
	if rolls==int(before[2]):
		world.enhancement_batch_drop()
		return 0
	step=FRAME_HITCH.detail_next("enhance.round_rolls",step)
	var kept: bool=world.enhancement_batch_commit()
	FRAME_HITCH.detail("enhance.round_commit",step)
	if kept:return rolls-int(before[2])
	steps.resize(before[0])
	results=before[1]
	rolls=before[2];reached=before[3];failed=before[4];powder=before[5];_refused=before[6];scroll=before[7];_units=before[8]
	stop="save"
	return 0

func _roll_all(world: Node) -> void:
	for raw: Variant in targets:
		if results.has(str(raw)):continue
		var next: Dictionary=_ready_roll(world,str(raw))
		if not stop.is_empty():return
		if not next.is_empty():_roll(world,str(raw),str(next.name),int(next.level))
		if not stop.is_empty():return

## Items at the goal after a round are done without another one.
func _settle(world: Node) -> void:
	for raw: Variant in targets:
		if results.has(str(raw)):continue
		var target: Dictionary=_target(world,str(raw))
		if world.item_instances.has(str(target.get("id",""))) and _level(world,target)>=goal:
			reached+=1
			_done(str(raw),"goal")

func _target(world: Node, raw: String) -> Dictionary:
	return world._parse_enhancement_target(str(_units.get(raw,raw)))

func _level(world: Node, target: Dictionary) -> int:
	var id: String=str(target.get("id",""))
	if world.item_instances[id].has(TOKEN_RANK):return int(world.item_instances[id][TOKEN_RANK])
	return int(world.item_instances[id].get("element_level",0)) if _kind=="elemental" else world._item_instance_level(id,str(target.get("name","")))

## {name, level} when `raw` can be rolled now; {} when it is done (`results`)
## or the series ends (`stop`).
func _ready_roll(world: Node, raw: String) -> Dictionary:
	if world.hp<=0 or world.death_recovery.blocked():
		stop="death"
		return {}
	var target: Dictionary=_target(world,raw)
	var id: String=str(target.get("id",""))
	var name: String=str(target.get("name",""))
	if not world.item_instances.has(id):
		_done(raw,"missing")
		return {}
	var level: int=_level(world,target)
	if level>=goal:
		reached+=1
		_done(raw,"goal")
		return {}
	if world._item_locked(name,id):
		_done(raw,"locked")
		return {}
	_next_stack(world,1)
	var owned: int=int(world.inventory.get(scroll,0))
	if owned<=0:
		stop="scroll"
		return {}
	var quote: Dictionary=world.enhancement_series_quote(scroll,[_units.get(raw,raw)],level+1)
	if not (quote.get("blocked",[]) as Array).is_empty():
		_done(raw,"blocked")
		return {}
	var need: int=maxi(1,int(quote.get("scrolls",1)))
	if need>1:
		_next_stack(world,need)
		owned=int(world.inventory.get(scroll,0))
	var stock: Dictionary=world._enhancement_stock(scroll,need)
	if owned<need or (stock.get("native",false) and not stock.get("ok",false)):stop="scroll"
	elif int(world.gold)<int(quote.get("cost",0)):stop="adena"
	else:return {"name":name,"level":level}
	return {}

## 일괄 사용: the first stack that still holds `need` becomes the scroll.
func _next_stack(world: Node, need: int) -> void:
	for row: Dictionary in _pool:
		if SCROLL_USE.locked(world,row):continue
		SCROLL_USE.select(world,row)
		var stock: Dictionary=world._enhancement_stock(str(row.name),need)
		if int(world.inventory.get(str(row.name),0))>=need and (stock.get("ok",false) or not stock.get("native",false)):
			scroll=str(row.name)
			return

func _done(raw: String, result: String) -> void:
	results[raw]=result

## Every round up to the goal.
func run() -> void:
	while round_once()>0:pass

func _roll(world: Node, raw: String, name: String, level: int) -> void:
	var scrolls_before: int=int(world.inventory.get(scroll,0))
	world.enhancement_series_last={}
	world.enhancement_series_quiet=true
	world._attempt_enhancement(scroll,str(_units.get(raw,raw)))
	world.enhancement_series_quiet=false
	var last: Dictionary=world.enhancement_series_last
	if last.is_empty() or int(world.inventory.get(scroll,0))>=scrolls_before:
		# One item's own refusal passes on to the next; two in a row mean the
		# rolls themselves are refused now (save failure, 사용 불가 상태).
		_done(raw,"refused")
		_refused+=1
		if _refused>1:stop="refused"
		return
	_refused=0
	var result: String=str(last.get("result",""))
	if last.has("physical_id"):_units[raw]=name+"@@@"+str(last.physical_id)
	rolls+=1
	powder+=int(last.get("powder",0))
	steps.append({"name":name,"target":raw,"result":result,"from":int(last.get("from",level)),"to":int(last.get("to",level)),"screen":bool(last.get("screen",true))})
	if result!="success":
		failed+=1
		_done(raw,result)

## Ends the series (`reason` CANCELLED when it was stopped early): the total
## line and, with `reopen`, the refreshed enchant list.
func finish(reason: String="", reopen: bool=true) -> Dictionary:
	if finished:return outcome("")
	if stop.is_empty():stop=reason
	finished=true
	var world: Node=_world.get_ref()
	if world==null:return outcome("")
	var texts: Dictionary={"":"다중 강화 완료","scroll":"주문서가 부족해 멈췄습니다","adena":"아데나가 부족해 멈췄습니다","refused":"강화가 처리되지 않아 멈췄습니다","death":"캐릭터가 사망해 멈췄습니다","save":"강화 저장 실패 · 주문서·장비·난수 상태를 보존했습니다",CANCELLED:"강화를 중지했습니다"}
	var message: String=str(texts.get(stop,""))
	if stop!="save":message+=" · %d회 · 목표 달성 %d/%d" % [rolls,reached,targets.size()]
	if powder>0:message+=" · 축복의 가루 %s개 획득" % world._enhancement_powder_text(powder)
	var tell: Callable=func() -> void:
		world.hud.show_message(message)
		world.hud.append_log(message)
	if world.hud.has_method("after_enhancement_reveal"):world.hud.after_enhancement_reveal(tell)
	else:tell.call()
	if reopen:
		# 일괄 사용 may have moved on to another stack: ask for the rows first.
		var rows: Array=candidates()
		world.hud.call("open_enhancement",scroll,rows)
	return outcome(message)

## The scroll's refreshed target rows ([] once the scroll is used up).
func candidates() -> Array:
	var world: Node=_world.get_ref()
	if world!=null:_next_stack(world,1)
	if world==null or int(world.inventory.get(scroll,0))<=0:return []
	return world._enhancement_candidates(_kind,world._scroll_mode(scroll),scroll)

func outcome(message: String) -> Dictionary:
	return {"ok":stop.is_empty(),"rolls":rolls,"reached":reached,"failed":failed,"stop":stop,"message":message,"powder":powder,"steps":steps,"results":results}

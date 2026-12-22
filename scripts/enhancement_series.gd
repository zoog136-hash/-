extends RefCounted
## 다중 강화: the world's existing single roll (World._attempt_enhancement: its
## rules, cost, durable save and rollback) run one roll per step(). Each roll
## is saved with its scroll, fee and item before step() returns, so leaving,
## cancelling or losing the process between two rolls keeps exactly the rolls
## made so far (NC 2021-04-28 patch note: 취소 시점까지의 강화는 진행되며 이후
## 강화는 중단).
##
## 사용자 결정 (2026-12-22): an item that fails (유지 / 하락) or is destroyed is
## done, and the remaining items go on; only the user's 중지 or a scroll that
## cannot be used (none left, too little Adena) ends the series; so does the
## character's death. An item that is gone, locked, or refused by its own rule
## is passed over. The 523
## tables and patch notes do not state what a failure does; their only
## stopping text is 49011 (강화 주문서를 사용할 수 없는 상태).
## 일괄 사용 (use_all) takes each roll's scroll from the held stacks of the same
## use in enhancement_scroll_use.gd's order; 개별 사용 only the chosen stack.
const SCROLL_USE=preload("res://scripts/enhancement_scroll_use.gd")
const CANCELLED="cancel"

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
var _index: int=0
var _next: Dictionary={}
var _failures_before: int=0
var _refused: int=0
var _pool: Array=[]

func _init(world: Node, scroll_name: String, raw_targets: Array, goal_level: int, use_all: bool=false) -> void:
	_world=weakref(world)
	scroll=scroll_name
	targets=raw_targets.duplicate()
	goal=goal_level
	_failures_before=world.enhancement_failures
	var stock: Dictionary=world._enhancement_stock(scroll,1)
	_kind=world._scroll_kind(scroll,stock.get("proof",{}).get("record",{}))
	if use_all:_pool=world.enhancement_scroll_pool(scroll)

## The next roll {target, name, level}; {} when nothing is left to roll (all
## done, or `stop` set). Kept until step(), which looks again.
func current() -> Dictionary:
	if _next.is_empty():_next=_find_next()
	return _next

func _find_next() -> Dictionary:
	var world: Node=_world.get_ref()
	if finished or world==null:return {}
	while stop.is_empty() and _index<targets.size():
		if world.hp<=0 or world.death_recovery.blocked():
			stop="death"
			break
		var raw: String=str(targets[_index])
		var target: Dictionary=world._parse_enhancement_target(raw)
		var id: String=str(target.get("id",""))
		var name: String=str(target.get("name",""))
		if not world.item_instances.has(id):
			_done(raw,"missing")
			continue
		var level: int=int(world.item_instances[id].get("element_level",0)) if _kind=="elemental" else world._item_instance_level(id,name)
		if level>=goal:
			reached+=1
			_done(raw,"goal")
			continue
		if world._item_locked(name,id):
			_done(raw,"locked")
			continue
		_next_stack(world,1)
		var owned: int=int(world.inventory.get(scroll,0))
		if owned<=0:
			stop="scroll"
			break
		var quote: Dictionary=world.enhancement_series_quote(scroll,[raw],level+1)
		if not (quote.get("blocked",[]) as Array).is_empty():
			_done(raw,"blocked")
			continue
		var need: int=maxi(1,int(quote.get("scrolls",1)))
		if need>1:
			_next_stack(world,need)
			owned=int(world.inventory.get(scroll,0))
		var stock: Dictionary=world._enhancement_stock(scroll,need)
		if owned<need or (stock.get("native",false) and not stock.get("ok",false)):stop="scroll"
		elif int(world.gold)<int(quote.get("cost",0)):stop="adena"
		else:return {"target":raw,"name":name,"level":level}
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
	_index+=1

## Makes that roll. False when there was none.
func step() -> bool:
	_next={}
	var next: Dictionary=current()
	if next.is_empty():return false
	_next={}
	_roll(_world.get_ref(),str(next.target),str(next.name),int(next.level))
	return true

func _roll(world: Node, raw: String, name: String, level: int) -> void:
	var scrolls_before: int=int(world.inventory.get(scroll,0))
	world.enhancement_series_last={}
	world.enhancement_series_quiet=true
	world._attempt_enhancement(scroll,raw)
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
	rolls+=1
	powder+=int(last.get("powder",0))
	steps.append({"name":name,"target":raw,"result":result,"from":int(last.get("from",level)),"to":int(last.get("to",level)),"screen":bool(last.get("screen",true))})
	if result!="success":
		failed+=1
		_done(raw,result)

## Ends the series (`reason` CANCELLED when it was stopped early): the total
## line, the failure save and, with `reopen`, the refreshed enchant list.
func finish(reason: String="", reopen: bool=true) -> Dictionary:
	if finished:return outcome("")
	if stop.is_empty():stop=reason
	finished=true
	var world: Node=_world.get_ref()
	if world==null:return outcome("")
	if world.enhancement_failures!=_failures_before:world._request_general_save()
	var texts: Dictionary={"":"다중 강화 완료","scroll":"주문서가 부족해 멈췄습니다","adena":"아데나가 부족해 멈췄습니다","refused":"강화가 처리되지 않아 멈췄습니다","death":"캐릭터가 사망해 멈췄습니다",CANCELLED:"강화를 중지했습니다"}
	var message: String="%s · %d회 · 목표 달성 %d/%d" % [str(texts.get(stop,"")),rolls,reached,targets.size()]
	if powder>0:message+=" · 축복의 가루 %s개 획득" % world._enhancement_powder_text(powder)
	world.hud.show_message(message)
	world.hud.append_log(message)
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

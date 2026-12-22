extends RefCounted
## 다중 강화: the world's existing single roll (World._attempt_enhancement: its
## rules, cost, durable save and rollback) run one roll per step(). Each roll
## is saved with its scroll, fee and item before step() returns, so leaving,
## cancelling or losing the process between two rolls keeps exactly the rolls
## made so far (NC 2021-04-28 patch note: 취소 시점까지의 강화는 진행되며 이후
## 강화는 중단).
##
## 정책 (user decision pending): a failed or destroyed target ends the series,
## as TWILIGHT does today. true goes on with the remaining targets instead.
const CONTINUE_AFTER_FAILURE: bool=false
const CANCELLED="cancel"
const AUTO_ROLL_LIMIT: int=500

var scroll: String=""
var targets: Array=[]
var goal: int=0
var auto: bool=false
var continue_after_failure: bool=CONTINUE_AFTER_FAILURE
var steps: Array=[]
var rolls: int=0
var reached: int=0
var failed: int=0
var powder: int=0
var stop: String=""
var stop_name: String=""
var finished: bool=false
var _world: WeakRef
var _kind: String=""
var _index: int=0
var _failures_before: int=0

func _init(world: Node, scroll_name: String, raw_targets: Array, goal_level: int, auto_series: bool=false) -> void:
	_world=weakref(world)
	scroll=scroll_name
	targets=raw_targets.duplicate()
	goal=goal_level
	auto=auto_series
	_failures_before=world.enhancement_failures
	var stock: Dictionary=world._enhancement_stock(scroll,1)
	_kind=world._scroll_kind(scroll,stock.get("proof",{}).get("record",{}))

## The next roll {target, name, level}; {} when nothing is left to roll (all
## reached, or `stop` set).
func current() -> Dictionary:
	var world: Node=_world.get_ref()
	if finished or world==null:return {}
	while stop.is_empty() and _index<targets.size():
		var raw: String=str(targets[_index])
		var target: Dictionary=world._parse_enhancement_target(raw)
		var id: String=str(target.get("id",""))
		var name: String=str(target.get("name",""))
		if not world.item_instances.has(id):
			stop="missing"
			break
		var level: int=int(world.item_instances[id].get("element_level",0)) if _kind=="elemental" else world._item_instance_level(id,name)
		if level>=goal:
			reached+=1
			_index+=1
			continue
		if int(world.inventory.get(scroll,0))<=0:stop="scroll"
		elif auto and rolls>=AUTO_ROLL_LIMIT:stop="limit"
		else:return {"target":raw,"name":name,"level":level}
	return {}

## Makes that roll. False when there was none.
func step() -> bool:
	var next: Dictionary=current()
	if next.is_empty():return false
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
		stop="refused"
		return
	var result: String=str(last.get("result",""))
	rolls+=1
	powder+=int(last.get("powder",0))
	steps.append({"name":name,"target":raw,"result":result,"from":int(last.get("from",level)),"to":int(last.get("to",level))})
	if result=="success" or (auto and result!="destroy"):return
	failed+=1
	if continue_after_failure:
		_index+=1
		return
	stop="destroy" if result=="destroy" else "fail"
	stop_name=name

## Ends the series (`reason` CANCELLED when it was stopped early): the total
## line, the failure save and, with `reopen`, the refreshed enchant list.
func finish(reason: String="", reopen: bool=true) -> Dictionary:
	if finished:return outcome("")
	if stop.is_empty():stop=reason
	finished=true
	var world: Node=_world.get_ref()
	if world==null:return outcome("")
	if world.enhancement_failures!=_failures_before:world._request_general_save()
	var texts: Dictionary={"":"자동 강화 완료" if auto else "다중 강화 완료","fail":"강화 실패로 멈췄습니다","destroy":"장비가 소실되어 멈췄습니다","scroll":"주문서가 부족해 멈췄습니다","refused":"강화할 수 없는 단계라 멈췄습니다","missing":"장비를 찾을 수 없어 멈췄습니다","limit":"자동 강화 %d회에 도달해 멈췄습니다" % AUTO_ROLL_LIMIT,CANCELLED:"강화를 중지했습니다"}
	var message: String="%s · %d회 · 목표 달성 %d/%d%s" % [str(texts.get(stop,"")),rolls,reached,targets.size()," · "+stop_name if not stop_name.is_empty() else ""]
	if powder>0:message+=" · 축복의 가루 %s개 획득" % world._enhancement_powder_text(powder)
	world.hud.show_message(message)
	world.hud.append_log(message)
	if reopen:world.hud.call("open_enhancement",scroll,candidates())
	return outcome(message)

## The scroll's refreshed target rows ([] once the scroll is used up).
func candidates() -> Array:
	var world: Node=_world.get_ref()
	if world==null or int(world.inventory.get(scroll,0))<=0:return []
	return world._enhancement_candidates(_kind,world._scroll_mode(scroll),scroll)

func outcome(message: String) -> Dictionary:
	return {"ok":stop.is_empty(),"rolls":rolls,"reached":reached,"stop":stop,"message":message,"powder":powder,"steps":steps,"auto":auto,"failed":failed}

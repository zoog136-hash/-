extends RefCounted
## Builds a missing prepared static index on this device, a few milliseconds
## per frame after Loading, with the same build step, bake name, key and
## format the private startup build uses (trade523_market search index,
## skill_card523 card index). A sealed seed whose key no longer matches the
## running code (an unsealed OTA, a changed INDEX_CODE script) left every
## whole-market search scanning the original catalog: 523.1319
## market.search 2.0 s on the phone. Until a build completes the callers keep
## their existing uncached paths; once written, the next session reads the
## bake through load_prepared_index() as it would a seed.
const MARKET=preload("res://scripts/exchange/trade523_market.gd")
## Main-thread time per frame. The steps check it between entries.
const FRAME_BUDGET_USEC: int=2000
## Seconds after Loading before the first slice (arrival work goes first).
const START_DELAY_SECONDS: float=8.0
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")

var _wait: float=START_DELAY_SECONDS
var _done: bool=false
## {"market":{"frames","usec","max_usec","ready_before"}, "skill_cards":{...}}
var stats: Dictionary={}

func done() -> bool:
	return _done

## One slice; call once per frame after the prepared indexes were offered.
func tick(world: Object, delta: float) -> void:
	if _done or world==null:return
	if _wait>0.0:
		_wait-=delta
		return
	var started: int=Time.get_ticks_usec()
	if not _step("market",func() -> bool: return MARKET.build_index_step(world,FRAME_BUDGET_USEC),func() -> bool: return MARKET.index_ready()):
		FRAME_HITCH.detail("index_repair.market",started)
		return
	var cards: Variant=world.get("skill_cards523")
	if cards is Object and (cards as Object).has_method("build_index_step"):
		if not _step("skill_cards",func() -> bool: return cards.build_index_step(FRAME_BUDGET_USEC),func() -> bool: return cards.index_ready()):
			FRAME_HITCH.detail("index_repair.skill_cards",started)
			return
	_done=true

## True when `name` needs no more slices (ready, built, or given up by its step).
func _step(name: String, step: Callable, ready: Callable) -> bool:
	var row: Dictionary=stats.get(name,{})
	if row.is_empty():
		row={"ready_before":bool(ready.call()),"frames":0,"usec":0,"max_usec":0,"over_16ms":0}
		stats[name]=row
	if bool(row.ready_before) or row.get("finished",false):return true
	var started: int=Time.get_ticks_usec()
	var finished: bool=bool(step.call())
	var spent: int=Time.get_ticks_usec()-started
	row.frames=int(row.frames)+1
	row.usec=int(row.usec)+spent
	row.max_usec=maxi(int(row.max_usec),spent)
	# A step checks the budget between entries: an entry whose definitions are
	# read for the first time this session (the same cost an uncached search
	# pays at its tap) can run past it once.
	if spent>16000:row.over_16ms=int(row.over_16ms)+1
	if finished:
		row["finished"]=true
		row["ready_after"]=bool(ready.call())
	return finished

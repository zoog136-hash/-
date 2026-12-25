extends RefCounted
## The client's 연금 result sequence on its own Roulette scene (Refine_Roulette,
## Alchemy_Roulette), for a result that is already committed and saved:
##  1. the material slots' beam (Fx_Start of Refine_Item / Alchemy_Item);
##  2. Roulette_Start (flash), then Roulette_Loop: the reel turns under the
##     scene's own "화면을 터치하세요" until the player touches it;
##  3. Roulette_Stop: the reel slows down onto Item_5, the committed result
##     (another touch goes straight to the end);
##  4. the outcome clip where the scene has one, then its loop with the
##     confirm button.
## It rolls, pays and saves nothing. The items passing before Item_5 are what
## could have come out; their order is TWILIGHT 근사 (not in the tables).
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const START="Roulette_Start"
const SPIN="Roulette_Loop"
const STOP="Roulette_Stop"
const REEL: int=6
var scene: Node2D
var names: Dictionary={}
var _outcome: String=""
var _settled_loop: String=""
var _lead: Node
var _on_shown: Callable
var _phase: String=""
var _touched: bool=false

## `lead`: the item page's player whose Fx_Start comes first (null: none).
## `on_shown` runs when the roulette takes the page over. `steady` (축소 연출)
## enters the settled result at once.
func begin(effect: Node2D, keys: Dictionary, outcome: String, settled_loop: String, lead: Node, on_shown: Callable, steady: bool) -> void:
	scene=effect
	names=keys
	_outcome=outcome
	_settled_loop=settled_loop
	_on_shown=on_shown
	scene.connect("clip_finished",_clip_finished)
	if steady:
		_show()
		_phase="settled"
		var clip: String=outcome if not outcome.is_empty() else settled_loop
		scene.play(clip,false)
		scene.seek_frame(float(scene._clip.endIndex if not outcome.is_empty() else scene._clip.startIndex))
		scene.stop()
		return
	if is_instance_valid(lead) and lead.play("Fx_Start",false).get("ok",false):
		_phase="lead"
		_lead=lead
		scene.hide()
		lead.connect("clip_finished",func(_clip: String) -> void:_spin(),CONNECT_ONE_SHOT)
		return
	_spin()

func _show() -> void:
	scene.show()
	if _on_shown.is_valid():_on_shown.call()

func _spin() -> void:
	if not _phase in ["","lead"] or not is_instance_valid(scene) or scene.is_queued_for_deletion():return
	_show()
	_phase="start"
	scene.play(START,false)

## A touch: ends the turning, or the slowing down.
func touch() -> Dictionary:
	match _phase:
		"start":_touched=true
		"spin":_stop()
		"stop":_reveal()
		_:return {"ok":true,"ignored":true}
	return {"ok":true,"phase":_phase}

## Straight to the settled result: Roulette_Stop and the outcome clip at their
## ends, whatever was playing.
func skip() -> void:
	if _phase in ["","settled"] or not is_instance_valid(scene):return
	if _phase=="lead":_show()
	_phase="stop"
	for clip: String in [STOP,_outcome]:
		if _phase!="settled" and not clip.is_empty():
			scene.play(clip,false)
			scene._advance_playback(1000.0)

func settled() -> bool:
	return _phase=="settled"

func phase() -> String:
	return _phase

func _stop() -> void:
	_phase="stop"
	scene.play(STOP,false)

func _reveal() -> void:
	if _outcome.is_empty():
		_settle()
		return
	_phase="outcome"
	scene.play(_outcome,false)

func _settle() -> void:
	_phase="settled"
	scene.play(_settled_loop,true)

func _clip_finished(_clip: String) -> void:
	match _phase:
		"start":
			if _touched:_stop()
			else:
				_phase="spin"
				scene.play(SPIN,true)
		"stop":_reveal()
		"outcome":_settle()

## The six reel items: five that could have come out, then the result.
static func reel(result: int, others: Array) -> Array[int]:
	var ids: Array[int]=[]
	for index: int in REEL-1:ids.append(int(others[index%others.size()]) if not others.is_empty() else result)
	ids.append(result)
	return ids

extends Node
## What a travel leaves behind: the actors of the old Land and its map. All of it
## was freed at the end of the arrival's frame (PC 30-120 ms in no named span;
## phone 523.2622: 395 ms of a 930 ms frame, and 99 ms map.renderer_retire).
## The same objects are freed over the next frames instead, all within
## RELEASE_SECONDS. Until then nothing can use them: an actor is out of the tree,
## dead and in a life nobody knows, the map is hidden, disabled and no longer the
## world's.
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const RELEASE_SECONDS: float = 1.0
const FRAME_USEC: int = 3000
## [node, msec it must be gone by; 0 until the first frame after the arrival]
var _waiting: Array = []
## Frames since the newest one's time was over.
var _late: int = 0

func _init() -> void:
	name = "LeftLandRelease"
	process_mode = Node.PROCESS_MODE_ALWAYS # also under the loading cover, which pauses the tree
	set_process(false)

func waiting() -> int: return _waiting.size()

## A map renderer, still in the tree; its retire_step() lets go of a part at a time.
## It goes first: it holds the most memory.
func take_map(renderer: Node) -> void: _take(renderer, true)

func take_actor(actor: Node) -> void:
	if actor.get_parent() != null: actor.get_parent().remove_child(actor)
	# An impact on its way, a skill or an AI user that still holds it finds it gone.
	# It did not die, though: what was put on it belonged to another life, as
	# after a freed one. A debuff on it would otherwise take this for its kill.
	if "dead" in actor: actor.set("dead", true)
	if "life_id" in actor: actor.set("life_id", int(actor.get("life_id")) + 1)
	_take(actor)

func _take(node: Node, first: bool = false) -> void:
	var entry: Array = [node, 0]
	if first: _waiting.push_front(entry)
	else: _waiting.append(entry)
	set_process(true)

func _process(delta: float) -> void:
	var started: int = Time.get_ticks_usec()
	var at: int = Time.get_ticks_msec()
	var newest: int = 0
	for entry: Array in _waiting:
		if int(entry[1]) == 0: entry[1] = at + int(RELEASE_SECONDS * 1000.0)
		newest = maxi(newest, int(entry[1]))
	# So many a frame that the last one is gone in time. The arrival's own long
	# frame says nothing about those that follow; after a second of long frames
	# the rest goes in five.
	_late = _late + 1 if newest <= at else 0
	var frames_left: float = (newest - at) / (clampf(delta, 0.016, 0.066) * 1000.0)
	var due: int = ceili(_waiting.size() / maxf(maxf(1.0, 5.0 - _late), frames_left))
	while not _waiting.is_empty() and (due > 0 or Time.get_ticks_usec() - started < FRAME_USEC):
		if _release(_waiting[0][0], int(_waiting[0][1]) <= at):
			_waiting.pop_front()
			due -= 1
		elif Time.get_ticks_usec() - started >= FRAME_USEC: break
	FRAME_HITCH.detail("land.left_release", started)
	if _waiting.is_empty(): set_process(false)

## True when the node is gone. `whole`: its time is over, in one piece.
func _release(node: Variant, whole: bool) -> bool:
	if not is_instance_valid(node): return true
	if not whole and node.has_method("retire_step") and not node.retire_step(): return false
	node.free()
	return true

func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE: return
	for entry: Array in _waiting: if is_instance_valid(entry[0]): entry[0].free()
	_waiting.clear()

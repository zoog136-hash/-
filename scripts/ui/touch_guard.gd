extends Node
## Swallows every new touch for a moment after a result or an effect was closed
## or skipped: the second touch of a double tap must not press what lies below
## (another 강화, 연금 or purchase). As the root's last child it gets each event
## before every other _input and before the controls, on any canvas layer.
const SECONDS: float = 0.4
## The most one frame counts: a slow frame right after the closing holds back
## the second touch as well, so it must not use the guard's time up.
const FRAME: float = 0.05
var left: float = SECONDS
## Touches (and mouse buttons, below 0) swallowed at their press: their drag and
## release too. The release of an older touch passes (a held 이동 must end).
var _taken: Dictionary = {}
## Runs once a frame until it returns false (at most STEPS frames); only then
## the time above starts (presentation_skip.gd).
const STEPS: int = 90
var step: Callable
var _steps: int = 0

static func hold(host: Node, seconds: float = SECONDS, work: Callable = Callable(), touch: int = -1) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree(): return
	var guard: Node = new()
	guard.name = "TouchGuard"
	guard.left = seconds
	guard.step = work
	if touch >= 0: guard._taken[touch] = true
	guard.process_mode = Node.PROCESS_MODE_ALWAYS
	host.get_tree().root.add_child(guard)

func _process(delta: float) -> void:
	if step.is_valid():
		_steps += 1
		if step.call() and _steps < STEPS: return
		step = Callable()
	left -= minf(delta, FRAME)
	# A swallowed touch still down keeps its release from the controls as well.
	if left <= 0.0 and _taken.is_empty() or left <= -SECONDS: queue_free()

func _input(event: InputEvent) -> void:
	var key: Variant = null
	if event is InputEventScreenTouch or event is InputEventScreenDrag: key = event.index
	elif event is InputEventMouseButton: key = -1 - event.button_index
	if key == null: return
	if event is InputEventScreenDrag:
		if not _taken.has(key): return
	elif event.pressed:
		if left <= 0.0: return
		_taken[key] = true
	elif not _taken.erase(key): return
	get_viewport().set_input_as_handled()

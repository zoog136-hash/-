extends SceneTree
## Taps queued while a draw is worked out all arrive in the frame its result
## window opens. Before the window has been drawn once they must do nothing:
## three of them turned the cards, closed the window and used the next pack from
## the quick slot below it (12 taps in one frame spent four packs).
const BUTTON = preload("res://scripts/ui/original_ui/source_button.gd")
const GACHA = preload("res://scripts/ui/original_ui/source_main_card_gacha_window.gd")
var checks: int = 0
var failures: Array[String] = []

class Plain extends RefCounted:
	var taps: int = 0
	func act() -> Dictionary:
		taps += 1
		return {"ok":true}

class Result extends GACHA:
	var taps: int = 0
	func act() -> Dictionary:
		taps += 1
		return {"ok":true}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CARD_DRAW_STACKED_TAPS_FAIL: ", label)

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var window := Result.new()
	var button = BUTTON.new()
	button._activation = Callable(window, "act")
	var answers: Array = []
	button.activation_result.connect(func(answer: Dictionary) -> void: answers.append(answer))
	window.open(null, [{"name":"카드","grade":"희귀"}], "변신")
	window._scene = Node2D.new()
	for tap: int in 3: button._dispatch_activation()
	check(window.is_open() and window.taps == 0 and answers.is_empty(), "taps of the opening frame do nothing")
	await process_frame; await process_frame
	button._dispatch_activation()
	check(window.taps == 1 and answers.size() == 1, "the first tap after the window was drawn works")
	window.open(null, [{"name":"카드","grade":"희귀"}], "변신")
	button._dispatch_activation()
	check(window.taps == 1, "the next result waits for its own picture too")
	await process_frame; await process_frame
	button._dispatch_activation()
	check(window.taps == 2, "and then takes taps")
	var plain := Plain.new()
	button._activation = Callable(plain, "act")
	button._dispatch_activation()
	check(plain.taps == 1, "other buttons act at once")
	window._scene.free()
	button.free()
	print("CARD_DRAW_STACKED_TAPS_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

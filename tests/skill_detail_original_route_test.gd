extends SceneTree
## DRAFT (red until the 스킬 상세 PR): the skill window's 상세 보기 must open
## the original detail (ToolTip_HudType_Skill, source_main_skill_detail) and
## not the self-made workspace (renewal_skills). Routing only: no original
## pack is read here, and a pass is not evidence of the original look.
## Register in tools/ci_core.py together with the change that makes it pass.
const SKILL=preload("res://scripts/ui/original_ui/source_main_skill_window.gd")

class Host extends Node:
	var workspace_opened: Array[String]=[]
	var messages: Array[String]=[]
	func open_skills_workspace(id: String="") -> void:
		workspace_opened.append(id)
	func show_message(text: String) -> void:
		messages.append(text)
	func _sync_screen_focus() -> void:
		pass

## The real window with only the pack-reading detail replaced by a recorder.
class RecordingWindow extends SKILL:
	var details: Array[String]=[]
	var parents: Array[Node]=[]
	func original_detail_available() -> bool:
		return true
	func open_original_detail(parent: Node, record: Dictionary, _restore: Callable) -> Dictionary:
		parents.append(parent)
		details.append(str(record.get("id","")))
		return {"ok":true,"handled":true}

var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		print("SKILL_DETAIL_ORIGINAL_ROUTE_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var host:=Host.new()
	root.add_child(host)
	var canvas:=Node2D.new()
	root.add_child(canvas)
	var window:=RecordingWindow.new()
	window._hud=weakref(host)
	window._parent=weakref(canvas)
	window._records.assign([{"id":"one","name":"첫 스킬"},{"id":"two","name":"둘째 스킬"}])
	window._detail_requested()
	check(window.details.is_empty() and host.workspace_opened.is_empty(),"상세 보기 without a selection opens nothing")
	window._selected="two"
	window._detail_requested()
	check(window.details==["two"],"상세 보기 opens the original detail of the selected skill")
	check(window.parents==[canvas],"the original detail is mounted on the original UI canvas")
	check(host.workspace_opened.is_empty(),"상세 보기 does not open the self-made workspace")
	check(window._selected=="two","the selection stays")
	print("SKILL_DETAIL_ORIGINAL_ROUTE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	host.queue_free()
	canvas.queue_free()
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## User 523.1719 (요정 on the original 캐릭터 생성): the class hexagons
## (CharacterCreateLayout CB_<class>) were hidden under the class body. The
## layout orders Nd_Char_Appear (the lent lobby presentation) before every
## CB_<class> box, all at z 0; the presentation's mounts carried z 1 / 2
## (body / front effect), which drew them above the whole original tree.
## Lent to the slot, the mounts are z 0 (tree order keeps back < body <
## front); given back, the lobby's explicit z order returns.
const PRESENTATION = preload("res://scripts/characters/lobby_source_presentation.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("LOBBY_CLASS_BOXES_FAIL: ", label)

func _initialize() -> void:
	_run.call_deferred()

## The z a canvas item draws with (relative z summed up its ancestors).
static func _absolute_z(item: CanvasItem) -> int:
	var z: int = 0
	var node: Node = item
	while node is CanvasItem:
		z += (node as CanvasItem).z_index
		if not (node as CanvasItem).z_as_relative: break
		node = node.get_parent()
	return z

func _run() -> void:
	var layout := Node2D.new()
	layout.name = "CharacterCreateLayout"
	var slot := Node2D.new()
	slot.name = "Nd_Char_Appear"
	var box := Node2D.new()
	box.name = "CB_elf"
	layout.add_child(slot)
	layout.add_child(box)
	root.add_child(layout)
	var presentation: Control = PRESENTATION.new()
	slot.add_child(presentation)
	await process_frame
	var stage: Node = presentation.get_node_or_null("SourcePreviewRoot")
	check(stage != null and stage.get_child_count() == 3, "the presentation mounts back / body / front")
	if stage != null and stage.get_child_count() == 3:
		check(stage.get_child(0).z_index < stage.get_child(1).z_index and stage.get_child(1).z_index < stage.get_child(2).z_index, "the lobby's own screen keeps the explicit layer z order")
		check(presentation.has_method("set_layer_z_lift"), "the presentation can drop its z lift while lent")
		if presentation.has_method("set_layer_z_lift"):
			presentation.call("set_layer_z_lift", false)
			var highest: int = -1000
			for mount: Node in stage.get_children(): highest = maxi(highest, _absolute_z(mount as CanvasItem))
			check(highest <= _absolute_z(box), "lent to Nd_Char_Appear no layer draws above the later CB_<class> box (layer z %d, box z %d)" % [highest, _absolute_z(box)])
			check(stage.get_child(0).name == "BackEffect" and stage.get_child(1).name == "SpineBody" and stage.get_child(2).name == "FrontEffect", "tree order still keeps back < body < front")
			presentation.call("set_layer_z_lift", true)
			check(stage.get_child(0).z_index == 0 and stage.get_child(1).z_index == 1 and stage.get_child(2).z_index == 2, "given back, the explicit z order returns")
	var skin: String = FileAccess.get_file_as_string("res://scripts/characters/original_lobby_skin.gd")
	check(skin.contains("_lend(\"character\", presentation, CHARACTER_RECT, slot)\n\t\tif presentation.has_method(\"set_layer_z_lift\"): presentation.call(\"set_layer_z_lift\", false)"), "the original lobby drops the lift when it lends the body")
	check(skin.contains("control.call(\"set_layer_z_lift\", true)"), "the original lobby restores the lift when it gives the body back")
	layout.queue_free()
	await process_frame
	print("LOBBY_CLASS_BOXES_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

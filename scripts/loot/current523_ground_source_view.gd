extends Node2D
## Source ground picture via the client static branch; owns no loot or save state.
signal source_status_changed(status: Dictionary)
const SELECTION = preload("res://scripts/resources/current523_source_ground_selection.gd")
const BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const CELL_ORIGIN: Vector2 = preload("res://scripts/animation/original_source_preview.gd").CELL_ORIGIN
var selection_status: Dictionary = {}

func _init() -> void:
	set_process(false)

func clear_source() -> void:
	set_process(false)
	hide()

func configure_ground_source(original_item: Dictionary, source_bank_context: Dictionary = {}, binding: Dictionary = {}, owner_context: Dictionary = {}, expected_ground_id: String = "") -> bool:
	clear_source()
	if not owner_context.is_empty() and owner_context.get("ok") != true:
		selection_status = SELECTION.fail("current523_ground_owner_context_unavailable",{"table":"ItemClass","row":original_item.duplicate(true),"field":"SpriteID"})
	elif not owner_context.is_empty() and ((not expected_ground_id.is_empty() and owner_context.get("ground_id") != expected_ground_id) or owner_context.get("original_item") != original_item):
		selection_status = SELECTION.fail("current523_ground_owner_selection_differs",{"table":"ItemClass","row":original_item.duplicate(true),"field":"SpriteID"})
	else:
		selection_status = SELECTION.select(original_item,source_bank_context,binding)
	if not owner_context.is_empty(): selection_status["source_owner_context"] = owner_context.duplicate(true)
	if selection_status.get("ok",false) and selection_status.get("status") == "selected_static_picture":
		if not _draw_static_picture(): selection_status = SELECTION.fail("current523_ground_static_picture_render_failed",selection_status.get("source_reference",{}))
	source_status_changed.emit(selection_status.duplicate(true))
	return selection_status.get("ok",false) and selection_status.get("status") == "selected_static_picture"

## Rendered ground pictures by bank manifest, sprite and branch: [ok, rows]
## with rows [layer kind, texture, offset] in client draw order. Every drop
## used to open the bank, decode the SP2 layers and upload new textures for
## the same few item pictures (drop.ground_static ~1.3 ms per drop on
## desktop). Textures are read-only and shared by the floor sprites; a bank
## that fails to open is not remembered (tried again on the next drop).
static var _pictures: Dictionary = {}
const PICTURE_CACHE_LIMIT: int = 512

static func _rendered_picture(manifest_path: String, manifest_sha256: String, sprite_id: int, still: bool) -> Array:
	var key: String = "%s|%s|%d|%s" % [manifest_path, manifest_sha256, sprite_id, still]
	if _pictures.has(key): return _pictures[key]
	var bank = BANK.new()
	var opened: Dictionary = bank.call("load_ground_still" if still else "load_static",manifest_path,manifest_sha256,sprite_id)
	if not opened.get("ok",false): return [false, []]
	var rows: Array = []
	var ok: bool = true
	for index: int in range(opened.layers.size()):
		var layer: Dictionary = opened.layers[index]
		var picture: Dictionary = bank.render_layer(layer)
		if not picture.get("ok",false):
			if layer.kind == "body":
				ok = false
				break
			continue
		if picture.get("empty",false): continue
		rows.append([str(layer.kind), ImageTexture.create_from_image(picture.image), Vector2(picture.offset), index])
	var result: Array = [ok, rows]
	if _pictures.size() >= PICTURE_CACHE_LIMIT: _pictures.clear()
	_pictures[key] = result
	return result

func _draw_static_picture() -> bool:
	# Client draw order for the static branch: main, then shadow. Each layer is
	# placed by its own SP2 frame offset; nothing is substituted when a layer fails.
	for child: Node in get_children(): child.queue_free()
	var still: bool = selection_status.get("branch") == "approx_static_branch_of_declared_action_body"
	var rendered: Array = _rendered_picture(str(selection_status.manifest_path),str(selection_status.manifest_sha256),int(selection_status.sprite_id),still)
	if not bool(rendered[0]): return false
	var drawn: Array = []
	for row: Array in rendered[1]:
		var sprite := Sprite2D.new()
		sprite.name = "Static" + str(row[0]).capitalize()
		sprite.centered = false
		# The drop stands on its cell centre (original_source_preview.gd, "Cell
		# origin"): item pictures are centred at (24, 11) of their offsets.
		sprite.offset = CELL_ORIGIN
		sprite.texture = row[1]
		# Source pixels 1:1 like SP2 actors and the drop effect: under the
		# 1.75x field camera the inherited linear filter blurred the item body
		# while its counter-scaled name stayed sharp (phone 2026-11-20).
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.position = row[2]
		sprite.z_index = -int(row[3]) if row[0] == "shadow" else 0
		add_child(sprite)
		drawn.append(str(row[0]))
	selection_status["drawn_layers"] = drawn
	if drawn.is_empty() or drawn[0] != "body": return false
	show()
	return true

func source_frame_status() -> Dictionary:
	return {}

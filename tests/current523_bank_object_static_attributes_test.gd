extends SceneTree
## Device report 2026-12-06 (신념의 탑 1층, Map/13398 tail 80018001.s32): by
## the boss stairs an opaque white/lavender mist, pink spikes and a red hand.
## They are client static picture 21371 (no action; list_21.spr:8339, own104
## attr 128 = multiply), placed at the same point as the 21370 glow effect
## (attr 8) that declares 21371 as its clothes layer. The bank's static picture
## branch carries no own104 field, so the map objects drew 21371 as plain
## opaque pixels. A static picture now takes the own104 attributes a
## co-located action sprite declares for it with the same literal declaration.
## Synthetic checks always run; with --source523-pack=<root> the real bank's
## 21370/21371 pair is laid out and must draw 21371 with the multiply material.
const OBJ = preload("res://scripts/maps/current523_bank_objects.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const POLICY = preload("res://scripts/animation/source_playback_policy.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
var checks: int = 0
var failures: Array[String] = []
var real: String = "skipped_no_pack"

class Mapping extends RefCounted:
	var valid: bool = true
	func to_world(v: Vector2, _snap: bool = false) -> Vector2:
		return Vector2(v.x * 24.0, v.y * 12.0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _static(id: int, line: int) -> Dictionary:
	return {"ok":true,"action":-1,"static":true,"total":0.0,"static_declaration":{"alias_target":null,"source_file":"list_21.spr","source_line":line},
		"frames":[{"duration":0.0,"layers":[{"kind":"body","member":"Sprite/%d-0.sp2" % id,"source_sprite_id":id,"group_bit":0,"frame_index":0}]}]}

func _action(child: int, line: int, attrs: Array, client_null: bool = false) -> Dictionary:
	var effect: Dictionary = {"kind":"clothes","source_sprite_id":child,"source_attributes":attrs,"source_attributes_unresolved":false,
		"source_attribute_declarations":[{"sprite_id":child,"alias_target":null,"source_file":"list_21.spr","source_line":line}],"source_attribute_projection":{"ok":true,"flags":128,"present":true}}
	if client_null: effect["client_null"] = "direction_absent"
	return {"ok":true,"action":3,"static":false,"frames":[{"layers":[{"kind":"body","source_sprite_id":child - 1,"source_attributes":["8"]}],"effect_layers":[effect]}]}

func _row(id: int, x: int, y: int) -> Dictionary:
	return {"sprite_id":id,"raw_x":x,"raw_y":y}

func _synthetic() -> void:
	var parent: Dictionary = _action(21371, 8339, ["128"])
	var found: Dictionary = OBJ.static_layer_declaration(parent, 21371, {"alias_target":null,"source_file":"list_21.spr","source_line":8339})
	check(found.get("source_attributes") == ["128"], "declared clothes attributes found: " + str(found))
	check(OBJ.static_layer_declaration(parent, 21371, {"alias_target":null,"source_file":"list_21.spr","source_line":8340}).is_empty(), "another declaration line is not used")
	check(OBJ.static_layer_declaration(parent, 21372, {"alias_target":null,"source_file":"list_21.spr","source_line":8339}).is_empty(), "another sprite ID is not used")
	check(OBJ.static_layer_declaration(_action(21371, 8339, ["128"], true), 21371, {"alias_target":null,"source_file":"list_21.spr","source_line":8339}).is_empty(), "a null clothes layer gives no attributes")

	var objects = OBJ.new()
	var stat: Dictionary = _static(21371, 8339)
	var lone: Dictionary = _static(30001, 9000)
	var entries: Array = [[_row(21370, 10, 10), parent, "a"], [_row(21371, 10, 10), stat, "b"], [_row(21371, 40, 40), stat, "c"], [_row(30001, 20, 20), lone, "d"]]
	objects.call("_resolve_static_attributes", entries, true)
	var shown: Dictionary = entries[1][1]
	check(not is_same(shown, stat) and shown.get("own_attributes", {}).get("source_attributes") == ["128"], "co-located static picture takes its declared attributes")
	check(shown.frames[0].layers[0].get("source_attributes") == ["128"] and not stat.frames[0].layers[0].has("source_attributes"), "attributed copy; cached original layer untouched")
	check(is_same(entries[2][1], shown), "every placement of the same static ID uses the attributed copy")
	check(is_same(entries[3][1], lone) and not lone.frames[0].layers[0].has("source_attributes"), "static picture without a declaring neighbour is unchanged")
	var style: Dictionary = POLICY.effect(shown.frames[0].layers[0].source_attributes, "compatible")
	check(int(style.get("blend_mode", -1)) == CanvasItemMaterial.BLEND_MODE_MUL, "attr 128 selects multiply")
	# Resolved and unmatched IDs are not scanned again.
	var again: Array = [[_row(30001, 20, 20), lone, "d"]]
	objects.call("_resolve_static_attributes", again, true)
	check((objects.get("_static_checked") as Dictionary).has(30001) and (objects.get("_static_checked") as Dictionary).has(21371), "checked IDs remembered")
	# While a co-located sprite is still loading the unmatched ID stays open.
	var waiting = OBJ.new()
	waiting.call("_resolve_static_attributes", [[_row(30002, 1, 1), _static(30002, 1), "e"]], false)
	check(not (waiting.get("_static_checked") as Dictionary).has(30002), "incomplete refresh does not close an unmatched ID")
	objects.free(); waiting.free()

func _sha(path: String) -> String:
	var context := HashingContext.new(); context.start(HashingContext.HASH_SHA256)
	context.update(FileAccess.get_file_as_bytes(path)); return context.finish().hex_encode()

func _holder_material(objects: Node, id: int) -> Material:
	for node: Node in objects.get_children():
		if int(node.get_meta("sprite_id", -1)) == id and node.get_child_count() > 0:
			return (node.get_child(0) as Sprite2D).material
	return null

func _real(pack: String) -> void:
	var manifest: String = pack.path_join("bank/manifest.json")
	if not FileAccess.file_exists(manifest.path_join("../raw/Sprite/21371-0.sp2").simplify_path()) or not FileAccess.file_exists(manifest):
		real = "skipped_missing_members"; return
	var objects = OBJ.new()
	objects.manifest_path = manifest
	objects.manifest_sha256 = _sha(manifest)
	objects.coordinates = Mapping.new()
	objects.set("_mode", "compatible")
	objects.offscreen_culling = false
	root.add_child(objects)
	var rows: Array[Dictionary] = [_row(21370, 32871, 32862), _row(21371, 32871, 32862)]
	objects.refresh(rows)
	var metrics: Dictionary = objects.metrics()
	check(int(metrics.get("drawn_records", 0)) == 2, "real pair drawn: " + str(metrics))
	var glow: Material = _holder_material(objects, 21370)
	var mist: Material = _holder_material(objects, 21371)
	check(glow is CanvasItemMaterial and (glow as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD, "21370 glow keeps additive attr 8")
	check(mist != null and COMPOSITOR.material_blend(mist) == CanvasItemMaterial.BLEND_MODE_MUL, "21371 static picture draws with multiply (attr 128), not opaque")
	# Alone (no declaring neighbour) it keeps the previous plain draw.
	var alone = OBJ.new()
	alone.manifest_path = manifest; alone.manifest_sha256 = objects.manifest_sha256
	alone.coordinates = Mapping.new(); alone.set("_mode", "compatible"); alone.offscreen_culling = false
	root.add_child(alone)
	var lone_rows: Array[Dictionary] = [_row(21371, 1, 1)]
	alone.refresh(lone_rows)
	check(_holder_material(alone, 21371) == null, "lone static picture unchanged (plain draw)")
	objects.queue_free(); alone.queue_free()
	real = "checked"

func _initialize() -> void:
	_synthetic()
	var pack: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source523-pack="): pack = argument.trim_prefix("--source523-pack=")
	if pack.is_empty(): pack = OS.get_environment("TWILIGHT_SOURCE523_PACK_ROOT")
	if not pack.is_empty() and DirAccess.dir_exists_absolute(pack): _real(pack)
	print("CURRENT523_BANK_OBJECT_STATIC_ATTRIBUTES_RESULT " + JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "real_pack": real}, not real.begins_with("skipped"), "static attributes of real bank objects")))
	quit(0 if failures.is_empty() else 1)

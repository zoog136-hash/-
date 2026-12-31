extends RefCounted
const BLESS_FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
## What an open 컬렉션 window shows, as sorted lines: every visible picture,
## text and button with its place, look and action, and the scroll position of
## every list (not the drifting particles of the background). Two windows that show the same give the same lines.
static func of(book: RefCounted) -> PackedStringArray:
	var lines: PackedStringArray=[]
	_walk(book._scene,0,lines)
	for key: String in book._scrolls:
		var view: Dictionary=book._scrolls[key]
		if is_instance_valid(view.content) and (view.content as Node2D).is_visible_in_tree():
			lines.append("scroll %s %.2f/%.2f min %.2f %s" % [key,view.value,view.content.position.x if view.get("axis","y")=="x" else view.content.position.y,view.min,view.get("axis","y")])
	lines.sort()
	return lines

static func _walk(node: Node, z: int, lines: PackedStringArray) -> void:
	if node is CanvasItem:
		# The background's drifting particles are where their clock is.
		if not node.visible or node.has_meta("source_particle"):return
		# A bless glint / curse smoke is wherever its loop is: which one it is and
		# where it lies are compared, not its moment.
		if node.has_meta("panel") and str(node.name).begins_with(BLESS_FX.NODE_NAME):
			lines.append("glint %s at (%.2f,%.2f)" % [node.get_meta("panel"),node.global_position.x,node.global_position.y])
			return
		z=z+node.z_index if node.z_as_relative else node.z_index
		var look: String=""
		if node is Sprite2D and node.texture!=null:look="picture %d%s" % [node.texture.get_instance_id(),node.get_rect()]
		elif node is TextureRect and node.texture!=null:look="face %d%s" % [node.texture.get_instance_id(),node.size]
		elif node is NinePatchRect and node.texture!=null:look="nine %d%s" % [node.texture.get_instance_id(),node.size]
		elif node.get("source_lines")!=null:look="text %s %s" % ["|".join(node.source_lines),str(node.line_placements())]
		elif node is Control and node.clip_contents:look="clip %s" % node.size
		var activation: Variant=node.get("_activation")
		if activation is Callable:
			var action: Callable=activation
			look+="button %s %s %s %s" % [action.get_method(),action.get_bound_arguments(),node.get("current_state"),_rect(node.get("_input_area").get_global_rect()) if is_instance_valid(node.get("_input_area")) else ""]
		if not look.is_empty():
			var at: Transform2D=node.get_global_transform()
			lines.append("%s at (%.2f,%.2f) x(%.3f,%.3f) y(%.3f,%.3f) z%d %s %s %s" % [look,at.origin.x,at.origin.y,at.x.x,at.x.y,at.y.x,at.y.y,z,
				node.modulate.to_html(),node.self_modulate.to_html(),_material(node.material)])
	for child: Node in node.get_children():_walk(child,z,lines)

static func _rect(area: Rect2) -> String:
	return "%.2f,%.2f %.2fx%.2f" % [area.position.x,area.position.y,area.size.x,area.size.y]

static func _material(material: Material) -> String:
	if not material is ShaderMaterial or material.shader==null:return "-"
	var look: String=str(material.shader.code.hash())
	for uniform: Dictionary in material.shader.get_shader_uniform_list():
		if not str(uniform.name).contains("copy"):look+=" %s=%s" % [uniform.name,material.get_shader_parameter(uniform.name)]
	return look

## The lines only one of the two has.
static func differences(a: PackedStringArray, b: PackedStringArray) -> Array:
	var counts: Dictionary={}
	for line: String in a:counts[line]=int(counts.get(line,0))+1
	for line: String in b:counts[line]=int(counts.get(line,0))-1
	var found: Array=[]
	for line: String in counts:
		if counts[line]!=0:found.append("%+d %s" % [counts[line],line.left(300)])
	return found

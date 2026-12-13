extends RefCounted
## Store_All's purchase switches. UI52 keeps this subtree in layout_sources
## but prunes it from the executable scene. Never mount the separate
## Nd_SaleButton, a cart, or another sibling just to restore these switches.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Scope=preload("res://scripts/ui/original_ui/source_node_scope.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const ROOT="UI/Store/Store_All.csb"
const GROUP=43088
# Node offsets (not the Button option record offsets).
const FACES={
	47232:["Btn_Max49_ON",499,true],45872:["Btn_Max49_OFF",499,false],
	43152:["Btn_Max82_ON",829,true],44512:["Btn_Max82_OFF",829,false],
}
var _projection: Dictionary={}
var _pin: String=""
var scene: Node2D
var target: int=0

static func _widget(node: Dictionary) -> Dictionary:
	var options: Dictionary=node.get("options",{})
	return options.get("widgetOptions",options.get("nodeOptions",options))

static func _include(node: Dictionary, offsets: Array[int]) -> void:
	offsets.append(int(node.get("_offset",-1)))
	for child: Dictionary in node.get("children",[]):_include(child,offsets)

static func project(pack: RefCounted, layout: Dictionary={}) -> Dictionary:
	if not pack.has_method("layout_source"):return {"ok":false,"code":"store_max_layout_unavailable"}
	# The manual order has already read Store_All. Only the older layout
	# needs a separate read. Keep the SHA and node-identity checks below.
	if layout.is_empty():layout=pack.layout_source(ROOT)
	var sha: String=str(pack.manifest.get("files",{}).get(ROOT,{}).get("sha256",""))
	if sha.length()!=64 or layout.get("_source_sha256")!=sha:return {"ok":false,"code":"store_max_layout_identity"}
	var group: Dictionary=Scene._node_at_offset(layout.get("nodeTree",{}),GROUP)
	if _widget(group).get("name")!="Nd_Max":return {"ok":false,"code":"store_max_group_missing"}
	var offsets: Array[int]=[GROUP]
	var callbacks: Dictionary={}
	for offset: int in FACES:
		var node: Dictionary=Scene._node_at_offset(group,offset)
		var widget: Dictionary=_widget(node)
		if node.get("classname")!="Button" or widget.get("name")!=FACES[offset][0]:
			return {"ok":false,"code":"store_max_button_mismatch","offset":offset}
		callbacks[offset]=str(widget.get("callBackName",""))
		_include(node,offsets)
	var projection: Dictionary=Scope.select(layout,offsets)
	projection["callbacks"]=callbacks
	return projection

func reset() -> void:
	target=0
	scene=null

func mount(pack: RefCounted, parent: Node2D, activate: Callable, layout: Dictionary={}) -> Dictionary:
	scene=null
	var pin: String=str(pack.get_instance_id())+"|"+str(pack.get("manifest_sha256"))
	if _pin!=pin:
		target=0
		_pin=pin
		_projection=project(pack,layout)
	if not _projection.ok:return _projection
	var spec: Dictionary={"Nd_Max":{"visible":true}}
	for offset: int in FACES:
		var face: Array=FACES[offset]
		spec[face[0]]={"activate":activate.bind(face[1]),"touch_enabled":true,"displaystate":true,
			"callback_name":_projection.callbacks[offset],"visible":(target==face[1])==face[2]}
	# Supply just this verified projection for one binding/staging call.
	# Normal renderer checks (scope, textures, fonts and callbacks) still run.
	var reads: Dictionary={}
	reads["scene|"+str(pack.get_instance_id())+"|"+ROOT]=_projection.tree
	var built: Dictionary=NamedTree.new(pack,{ROOT:[GROUP]},true).scene_of(ROOT,spec,{},reads)
	if not built.ok:
		target=0
		return built
	scene=built.scene
	parent.add_child(scene)
	return {"ok":true}

func toggle(value: int) -> Dictionary:
	if value not in [499,829] or not is_instance_valid(scene) or not scene.is_visible_in_tree():
		return {"ok":false,"code":"store_max_inactive"}
	target=0 if target==value else value
	for offset: int in FACES:
		var face: Array=FACES[offset]
		scene.set_bound_visible(offset,(target==face[1])==face[2])
	return {"ok":true,"target":target}

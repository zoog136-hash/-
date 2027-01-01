extends RefCounted
## Name-path binding of a whole original scene (the domination window's
## generic binder, shared): every node of the member (and of its nested
## ProjectNodes) keeps its original record and is listed in the node scope;
## spec entries keyed by an original node-name path suffix supply the live
## roles, texts and visibility. Buttons without a spec stay inert, touch
## widgets swallow their touch, texts keep their original static text.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const StageReads=preload("res://scripts/ui/original_ui/source_stage_tree_reads.gd")
var pack: RefCounted
var member_scopes: Dictionary={}
var _share_scene_records: bool=false
## Name paths that more than one node of a bound tree shares (sibling nodes
## of the same name): path -> [{member, chain, offset}] in tree order. `out`
## keeps the last one under the path (as before); locate_exact and
## node_key name each node uniquely.
var duplicate_paths: Dictionary={}
## Buttons left inert (no spec activate): path -> callback name (may be "").
var inert_buttons: Dictionary={}

func _init(source_pack: RefCounted, scopes: Dictionary={}, share_scene_records: bool=false) -> void:
	pack=source_pack
	member_scopes=scopes
	_share_scene_records=share_scene_records

func _ignore() -> Dictionary:
	return {"ok":true}

func _ignore_input(_event: InputEvent) -> void:
	pass

func bind(member: String, key: String, chain: Array, spec: Dictionary, out: Dictionary, reads: Dictionary={}) -> Dictionary:
	if key.is_empty() and chain.is_empty():
		duplicate_paths.clear()
		inert_buttons.clear()
	# Only rules with the node's final path component can match it. Keep
	# insertion order within that component, including overlapping rules.
	var rules: Dictionary={}
	for pattern: String in spec:
		var leaf: String=pattern.substr(pattern.rfind("/")+1)
		if not rules.has(leaf):rules[leaf]=[]
		rules[leaf].append(["/"+pattern,spec[pattern]])
	return _bind_indexed(member,key,chain,rules,out,reads)

func _bind_indexed(member: String, key: String, chain: Array, rules: Dictionary, out: Dictionary, reads: Dictionary) -> Dictionary:
	var tree: Dictionary=StageReads.node_tree(pack,member,reads,_share_scene_records)
	var scope: Array[int]=[]
	var bindings: Dictionary={}
	var external: Array=pack.manifest.get("externally_bound_texture_nodes",{}).get(member,[])
	var roots: Array=[]
	if member_scopes.has(member):
		for offset: int in member_scopes[member]:roots.append(Scene._node_at_offset(tree,offset))
	else:roots=tree.get("children",[])
	for node: Dictionary in roots:_walk(node,member,key,chain,rules,scope,bindings,external,out,reads)
	return {"scope":scope,"bindings":bindings}

func _walk(node: Dictionary, member: String, parent_key: String, chain: Array, rules: Dictionary, scope: Array[int], bindings: Dictionary, external: Array, out: Dictionary, reads: Dictionary) -> void:
	if node.is_empty():return
	var options: Dictionary=node.get("options",{})
	var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",options))
	var offset: int=int(node.get("_offset",-1))
	var name: String=str(widget.get("name",""))
	var key: String=parent_key+"/"+name
	var kind: String=str(node.get("classname",""))
	var candidates: Variant=rules.get(name.substr(name.rfind("/")+1) if "/" in name else name)
	if candidates!=null:
		for rule: Array in candidates:
			if key.ends_with(rule[0]) and bool(rule[1].get("exclude",false)):return
	scope.append(offset)
	var binding: Dictionary={}
	match kind:
		"ProjectNode":
			var child_member: String=str(options.get("fileName",""))
			if not child_member.begins_with("UI/"):child_member="UI/"+child_member
			var next_chain: Array=chain.duplicate()
			next_chain.append(offset)
			var child: Dictionary=_bind_indexed(child_member,key,next_chain,rules,out,reads)
			binding={"role":"project","source_node_offsets":child.scope,"bindings":child.bindings}
		"Button":binding={"role":"button","activate":Callable(self,"_ignore")}
		"CheckBox":binding={"role":"checkbox","displaystate":false}
		"Text","TextBMFont":binding={"role":"static_source_text"}
		"ListView":
			var rows: Array=[]
			for row: Dictionary in node.get("children",[]):rows.append(int(row.get("_offset",-1)))
			binding={"role":"source_list","row_offsets":rows}
			# Only a touch-enabled list takes input (a list inside a
			# ScrollView leaves the touch to the ScrollView).
			if bool(widget.get("touchEnabled",false)):binding["input"]=Callable(self,"_ignore_input")
		"ScrollView":
			if bool(widget.get("touchEnabled",false)):binding={"role":"source_scroll","input":Callable(self,"_ignore_input")}
		"LoadingBar":binding={"role":"source_percent","percent":0.0}
	if offset in external and kind=="Sprite":binding={"role":"source_asset_slot","visible":false}
	elif bool(widget.get("touchEnabled",false)) and not binding.has("role") and kind!="ProjectNode":binding["role"]="consume"
	if candidates!=null:
		for rule: Array in candidates:
			if key.ends_with(rule[0]):binding.merge(rule[1],true)
	if kind=="Button" and binding.get("activate")==Callable(self,"_ignore"):inert_buttons[key]=str(widget.get("callBackName",""))
	if member=="UI/CommonUi/Common_Slot.csb" and kind=="Button":
		var handler: Callable=binding.get("activate",Callable())
		if handler.is_valid() and handler.get_method()!=&"_ignore":binding["route_feature_slot"]=true
	if not binding.is_empty():bindings[offset]=binding
	var entry: Dictionary={"chain":chain,"offset":offset,"kind":kind,"member":member}
	if out.has(key):
		if not duplicate_paths.has(key):duplicate_paths[key]=[out[key]]
		(duplicate_paths[key] as Array).append(entry)
	out[key]=entry
	if kind=="ProjectNode":return
	for child: Dictionary in node.get("children",[]):_walk(child,member,key,chain,rules,scope,bindings,external,out,reads)

## The player owning `suffix` and the node offset in it.
static func locate(root: Node2D, out: Dictionary, suffix: String) -> Dictionary:
	for key: String in out:
		if not key.ends_with("/"+suffix):continue
		var entry: Dictionary=out[key]
		var player: Dictionary=root.project_player(entry.chain) if not (entry.chain as Array).is_empty() else {"ok":true,"player":root}
		if not player.get("ok",false):return player
		return {"ok":true,"player":player.player,"offset":int(entry.offset),"key":key}
	return {"ok":false,"error":"source_named_node_missing","suffix":suffix}

## The unique key of a bound node: its member, the ProjectNode offset chain
## and its own offset (name paths can repeat; this does not).
static func node_key(entry: Dictionary) -> String:
	var parts: PackedStringArray=[]
	for offset: Variant in entry.get("chain",[]):parts.append(str(offset))
	return "%s|%s|%d" % [str(entry.get("member","")),",".join(parts),int(entry.get("offset",-1))]

## Every node path of `out` ending in `suffix` (one entry per path).
static func matches(out: Dictionary, suffix: String) -> Array[String]:
	var found: Array[String]=[]
	for key: String in out:
		if key.ends_with("/"+suffix):found.append(key)
	return found

## locate, but only when `suffix` names exactly one node: several paths
## ending in it, or a path shared by sibling nodes (duplicates, from the
## binding NamedTree), give source_named_node_ambiguous with the candidates
## instead of the first match.
static func locate_exact(root: Node2D, out: Dictionary, suffix: String, duplicates: Dictionary={}) -> Dictionary:
	var found: Array[String]=matches(out,suffix)
	if found.is_empty():return {"ok":false,"error":"source_named_node_missing","suffix":suffix}
	if found.size()>1 or duplicates.has(found[0]):
		var candidates: Array=[]
		for key: String in found:
			for entry: Variant in duplicates.get(key,[out[key]]):candidates.append(key+"#"+node_key(entry))
		return {"ok":false,"error":"source_named_node_ambiguous","suffix":suffix,"candidates":candidates}
	return locate(root,out,suffix)

## Spec suffixes of `spec` that select more than one node of the bound tree
## (a binding that lands on several nodes, or a locate that would take the
## first of several): suffix -> candidate count. Empty means every suffix
## is unique.
func ambiguous_suffixes(out: Dictionary, spec: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for suffix: String in spec:
		var count: int=0
		for key: String in matches(out,suffix):count+=(duplicate_paths[key] as Array).size() if duplicate_paths.has(key) else 1
		if count>1:result[suffix]=count
	return result

func scene_of(member: String, spec: Dictionary, out: Dictionary, reads: Dictionary={}) -> Dictionary:
	var bound: Dictionary=bind(member,"",[],spec,out,reads)
	var scene:=Scene.new()
	var result: Dictionary=scene.configure_nodes(pack,member,bound.scope,bound.bindings,"",reads if _share_scene_records else null)
	if not result.get("ok",false):
		scene.free()
		return result
	return {"ok":true,"scene":scene}

## Bind an optional subtree from the same installed layout. Never promote
## unverified layout offsets into an executable scene or change shared scope.
static func layout_branch(source_pack: RefCounted, member: String, sha: String, offsets: Array[int], spec: Dictionary) -> Dictionary:
	if not source_pack.has_method("layout_source") or offsets.is_empty():return {"ok":false}
	if source_pack.manifest.get("files",{}).get(member,{}).get("sha256")!=sha:return {"ok":false}
	var layout: Dictionary=source_pack.layout_source(member)
	if layout.get("_source_sha256")!=sha:return {"ok":false}
	var projected:=preload("res://scripts/ui/original_ui/source_node_scope.gd").select(layout,offsets)
	if not projected.ok:return projected
	var reads: Dictionary={}
	reads["scene|"+str(source_pack.get_instance_id())+"|"+member]=projected.tree
	var tree=new(source_pack,{member:[offsets[0]]},true)
	return tree.scene_of(member,spec,{},reads)

## The first child panel of a row scene: {size, position, anchor}. Kept: the
## member never changes, and every row placed in a list asks for it.
var _row_panels: Dictionary={}
func row_panel(member: String, reads: Dictionary={}) -> Dictionary:
	if _row_panels.has(member):return _row_panels[member]
	var panel: Dictionary=_row_panel_now(member,reads)
	if float(panel.size[1])>0.0:_row_panels[member]=panel
	return panel

func _row_panel_now(member: String, reads: Dictionary) -> Dictionary:
	var tree: Dictionary=StageReads.node_tree(pack,member,reads)
	var panel: Dictionary=(tree.get("children",[]) as Array)[0] if not (tree.get("children",[]) as Array).is_empty() else {}
	var widget: Dictionary=panel.get("options",{}).get("widgetOptions",{})
	return {"size":widget.get("size",[0,0]),"position":widget.get("position",[0,0]),"anchor":widget.get("anchorPoint",[0,0])}

## Places an original row scene top-down in a ListView's content (Cocos y up,
## content origin at the list's lower-left), centred horizontally.
func add_row(content: Node2D, member: String, row: Node2D, index: int, list_size: Vector2, gap: float=0.0, reads: Dictionary={}) -> float:
	var panel: Dictionary=row_panel(member,reads)
	var size: Array=panel.size
	var position: Array=panel.position
	var anchor: Array=panel.anchor
	var height: float=float(size[1])
	var bottom: float=list_size.y-(height+gap)*float(index+1)
	var x: float=(list_size.x-float(size[0]))*0.5-(float(position[0])-float(anchor[0])*float(size[0]))
	var y: float=bottom-(float(position[1])-float(anchor[1])*float(size[1]))
	row.position=Vector2(x,-y)
	# A row that stays in this list, or comes from the previous tree's one.
	if row.get_parent()==content:return height+gap
	if row.get_parent()!=null:row.get_parent().remove_child(row)
	content.add_child(row)
	return height+gap

static func list_size(out: Dictionary, source_pack: RefCounted, member: String, suffix: String, reads: Dictionary={}) -> Vector2:
	for key: String in out:
		if not key.ends_with("/"+suffix):continue
		var node: Dictionary=Scene._node_at_offset(StageReads.node_tree(source_pack,member,reads),int(out[key].offset))
		var size: Array=node.get("options",{}).get("widgetOptions",{}).get("size",[0,0])
		return Vector2(float(size[0]),float(size[1]))
	return Vector2.ZERO

## Original UI pack texture (unchanged original PNG of the pack) as an
## asset-slot owner result for set_bound_source_visual_result.
static func pack_picture(source_pack: RefCounted, path: String) -> Dictionary:
	var texture: Texture2D=source_pack.texture({"path":path,"resourceType":0},true) if source_pack!=null else null
	if texture==null:return {"ok":false,"status":"source_pack_texture_missing","path":path}
	return {"ok":true,"texture":texture,"status":"original_ui_pack_png","provenance":{"member":{"path":"UI/"+path,"format":"PNG"},"pack_manifest_sha256":str(source_pack.manifest_sha256)}}

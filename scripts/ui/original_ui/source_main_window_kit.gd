extends RefCounted
## Shared mounting for the original 523 feature windows
## (source_main_*_window.gd that extend this file). A window names its
## original root member and a spec keyed by original node-name path
## suffixes; every other node of the mounted tree keeps its original record
## (texts static, buttons inert, touch panels consumed, lists empty). The
## window then fills ListViews with original row scenes. Rules, costs and
## saves stay in the existing game features; nothing here draws or
## substitutes art.
##
## Spec entries: {"exclude":true} leaves the node (and subtree) out of the
## node scope; any other keys merge into the sprite_scene binding (role,
## text, visible, activate, displaystate, percent, ...).
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Router=preload("res://scripts/ui/original_ui/source_button_router.gd")
const HelpBox=preload("res://scripts/ui/original_ui/source_main_help_box.gd")
const StageReads=preload("res://scripts/ui/original_ui/source_stage_tree_reads.gd")
const UI_TRACE = preload("res://scripts/ui/original_ui/source_action_timing.gd")
const FRAME_HITCH_LOG=preload("res://scripts/boot/frame_hitch_log.gd")
signal closed
var _pack: RefCounted
var _hud: WeakRef
var _parent: WeakRef
var _scene: Node2D
var _out: Dictionary={}
## List key suffix -> {content, min, value} for vertical drag scrolling.
var _scrolls: Dictionary={}
var _moved: float=0.0
var _dragging: String=""
var last_result: Dictionary={}
var _help_box: RefCounted
var _stage_trees: Variant=null

## Members the window cannot open without (overridden).
func required_members() -> Array[String]:
	return [_root_member()]

func _root_member() -> String:
	return ""

## The pack that serves `member`: the window's own pack unless a window
## reads a row member the main UI pack does not carry from a scoped pack.
func _pack_for(_member: String) -> RefCounted:
	return _pack

## Design-space position of the mounted root (Cocos y up, flipped).
func _root_position() -> Vector2:
	return Vector2(600.0,-337.5)

func _spec() -> Dictionary:
	return {}

func _fill(_root: Node2D, _out_keys: Dictionary) -> Dictionary:
	return {"ok":true}

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in required_members():
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_window_member_missing","member":member}
	_pack=pack
	_hud=weakref(hud)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func open_window(parent: Node) -> Dictionary:
	if not is_instance_valid(parent):return _fail("source_window_host_unavailable")
	_parent=weakref(parent)
	# Opened again: over every other window.
	if is_open():_scene.move_to_front()
	return _stage()

func refresh() -> Dictionary:
	return _stage() if is_open() else {"ok":true,"handled":false}

func close() -> void:
	_open_trees={}
	if _help_box!=null:_help_box.close()
	var previous: Node2D=_scene
	_scene=null
	_scrolls.clear()
	_dragging=""
	_moved=0.0
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func hud() -> Object:
	return _hud.get_ref() if _hud!=null else null

func world() -> Object:
	var owner: Object=hud()
	return owner.get_parent() if owner is Node else null

func _stage() -> Dictionary:
	# Bindings and geometry repeatedly inspect the same authored row and its
	# projects. Reuse those trees only during this synchronous build.
	var previous: Variant=_stage_trees
	_stage_trees=_first_stage_trees()
	var timing := UI_TRACE.window(self, is_open())
	var result: Dictionary=_build_stage()
	UI_TRACE.finish(timing)
	UI_TRACE.contents(timing,_scene)
	_stage_trees=previous
	return result

## The records a build starts with. A window opened many times in a row may
## hand back the ones it read last time (they are only read, never written).
func _first_stage_trees() -> Dictionary:
	return {}

func _build_stage() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent==null or hud()==null:return _fail("source_window_host_unavailable")
	var keep: Dictionary={}
	for key: String in _scrolls:keep[key]=float(_scrolls[key].get("value",0.0))
	_scrolls.clear()
	var out: Dictionary={}
	var phase: int=FRAME_HITCH_LOG.now()
	var spec: Dictionary=_spec()
	# A slow one also says which window it was.
	if FRAME_HITCH_LOG.now()-phase>=FRAME_HITCH_LOG.DETAIL_SPAN_USEC:FRAME_HITCH_LOG.detail("ui.window_spec."+_window_name(),phase)
	phase=FRAME_HITCH_LOG.detail_next("ui.window_spec",phase)
	var built: Dictionary=_scene_of(_root_member(),spec,out)
	phase=FRAME_HITCH_LOG.detail_next("ui.window_root",phase)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	_out=out
	var filled: Dictionary=_fill(next,out)
	phase=FRAME_HITCH_LOG.detail_next("ui.window_fill",phase)
	if not filled.get("ok",false):
		next.free()
		last_result=filled
		return filled
	for key: String in _scrolls.keys():
		if keep.has(key):_scroll_to(key,float(keep[key]))
	var previous: Node2D=_scene
	next.position=_root_position()
	parent.add_child(next)
	# Keeps its place: a window opened over this one stays over it (HUD touches
	# follow the tree order, not z).
	if is_instance_valid(previous) and not previous.is_queued_for_deletion() and previous.get_parent()==parent:parent.move_child(next,previous.get_index())
	next.z_index=150
	_scene=next
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	FRAME_HITCH_LOG.detail("ui.window_attach",phase)
	last_result={"ok":true,"handled":true,"member":_root_member(),"filled":filled}
	return last_result

## "item_book" of source_main_item_book_window.gd.
func _window_name() -> String:
	return str((get_script() as Script).resource_path.get_file().get_basename()).trim_prefix("source_main_").trim_suffix("_window")

## --- Original-tree binding ---------------------------------------------------

## Authored trees read by in-place updates of the open window (tab and
## popup changes), kept until it closes or its pack changes.
var _open_trees: Dictionary={}
var _open_trees_pack: int=0
func _window_trees() -> Dictionary:
	var id: int=_pack.get_instance_id() if _pack!=null else 0
	if id!=_open_trees_pack:
		_open_trees={}
		_open_trees_pack=id
	return _open_trees

# Opt in only for owners whose binder treats all original records as
# read-only. The renderer still projects each mounted instance separately.
func _share_stage_records() -> bool:
	return false

func _read_stage_tree(member: String) -> Dictionary:
	return StageReads.node_tree(_pack_for(member),member,_stage_trees if _stage_trees!=null else {},_share_stage_records())

## {scope, bindings} for `member` mounted under `key`. `out` maps each node
## key to {chain, offset, kind, member}. `list_key` makes touch panels of a
## row scene forward drags to that list's scroll instead of consuming them.
func _bind(member: String, key: String, chain: Array, spec: Dictionary, out: Dictionary, list_key: String="") -> Dictionary:
	# A spec suffix matches only a key with the same final slash component.
	# Keep rules of the same name in insertion order (overlapping overrides)
	# and check the whole suffix below. Scope this index to this binding; page
	# callbacks and visibility can change on the next invocation.
	var rules: Dictionary={}
	for pattern: String in spec:
		var leaf: String=pattern.substr(pattern.rfind("/")+1)
		if not rules.has(leaf):rules[leaf]=[]
		rules[leaf].append(["/"+pattern,spec[pattern]])
	return _bind_indexed(member,key,chain,rules,out,list_key)

func _bind_indexed(member: String, key: String, chain: Array, rules: Dictionary, out: Dictionary, list_key: String) -> Dictionary:
	var tree: Dictionary=_read_stage_tree(member)
	var scope: Array[int]=[]
	var bindings: Dictionary={}
	var external: Array=_pack_for(member).manifest.get("externally_bound_texture_nodes",{}).get(member,[])
	for node: Dictionary in tree.get("children",[]):_walk(node,member,key,chain,rules,scope,bindings,external,out,list_key)
	return {"scope":scope,"bindings":bindings}

func _walk(node: Dictionary, member: String, parent_key: String, chain: Array, rules: Dictionary, scope: Array[int], bindings: Dictionary, external: Array, out: Dictionary, list_key: String) -> void:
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
	var touch: bool=bool(widget.get("touchEnabled",false))
	var binding: Dictionary={}
	match kind:
		"ProjectNode":
			var child_member: String=str(options.get("fileName",""))
			if not child_member.begins_with("UI/"):child_member="UI/"+child_member
			var next_chain: Array=chain.duplicate()
			next_chain.append(offset)
			if _lazy_project(node,member,key,candidates):
				# A hidden page that the renderer mounts only when shown: its
				# own bindings are read then (bind_lazy_project), not on every
				# build of the window.
				binding={"role":"project","bindings":{}}
				out[key]={"chain":chain,"offset":offset,"kind":kind,"member":member,
					"lazy":{"member":child_member,"chain":next_chain,"list_key":list_key}}
			else:
				var child: Dictionary=_bind_indexed(child_member,key,next_chain,rules,out,list_key)
				binding={"role":"project","source_node_offsets":child.scope,"bindings":child.bindings}
		"Button":
			binding={"role":"button","activate":Callable(self,"_ignore")}
			if not str(widget.get("callBackName","")).is_empty():binding["callback_name"]=str(widget.callBackName)
		"CheckBox":binding={"role":"checkbox","displaystate":false}
		"Text","TextBMFont":binding={"role":"static_source_text"}
		"ListView":
			var rows: Array=[]
			# An authored row a rule leaves out is not in the mounted scope.
			for row: Dictionary in node.get("children",[]):
				if not _excluded(row,key,rules):rows.append(int(row.get("_offset",-1)))
			binding={"role":"source_list","row_offsets":rows}
			if touch:binding["input"]=Callable(self,"_list_input").bind(list_key if not list_key.is_empty() else key)
		"ScrollView":
			if touch:binding={"role":"source_scroll","input":Callable(self,"_ignore_input")}
		"LoadingBar":binding={"role":"source_percent","percent":0.0}
		# An unwired Slider stays where it was authored (as an unwired Button).
		"Slider":binding={"role":"source_slider","activate":Callable(self,"_ignore_percent")}
	if offset in external and kind=="Sprite":binding={"role":"source_asset_slot","visible":false}
	elif touch and not binding.has("role") and kind!="ProjectNode":
		if not list_key.is_empty() and kind in ["Panel","ImageView"]:binding["input"]=Callable(self,"_list_input").bind(list_key)
		else:binding["role"]="consume"
	if candidates!=null:
		for rule: Array in candidates:
			if key.ends_with(rule[0]):binding.merge(rule[1],true)
	if member=="UI/CommonUi/Common_Slot.csb" and kind=="Button":
		var handler: Callable=binding.get("activate",Callable())
		if handler.is_valid() and handler.get_method()!=&"_ignore":binding["route_feature_slot"]=true
	if not binding.is_empty():bindings[offset]=binding
	if not out.has(key) or not (out[key] as Dictionary).has("lazy"):
		out[key]={"chain":chain,"offset":offset,"kind":kind,"member":member}
	if kind=="ProjectNode":return
	for child: Dictionary in node.get("children",[]):_walk(child,member,key,chain,rules,scope,bindings,external,out,list_key)

## True when a rule {"exclude":true} matches authored child `node` of `parent_key`.
static func _excluded(node: Dictionary, parent_key: String, rules: Dictionary) -> bool:
	var options: Dictionary=node.get("options",{})
	var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",options))
	var name: String=str(widget.get("name",""))
	var candidates: Variant=rules.get(name.substr(name.rfind("/")+1) if "/" in name else name)
	if candidates==null:return false
	var key: String=parent_key+"/"+name
	for rule: Array in candidates:
		if key.ends_with(rule[0]) and bool(rule[1].get("exclude",false)):return true
	return false

## A spec rule {"visible":false,"defer_until_shown":true,"lazy_bind":true}
## on a ProjectNode with no authored children and no track of its own in
## `member`: the renderer keeps a hidden slot (sprite_scene deferred project).
func _lazy_project(node: Dictionary, member: String, key: String, candidates: Variant) -> bool:
	if candidates==null or not node.get("children",[]).is_empty():return false
	var lazy: bool=false
	for rule: Array in candidates:
		if not key.ends_with(rule[0]):continue
		var values: Dictionary=rule[1]
		lazy=values.get("lazy_bind")==true and values.get("defer_until_shown")==true and values.get("visible")==false
	if not lazy:return false
	var options: Dictionary=node.get("options",{})
	var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",options))
	return int(widget.get("actionTag",0)) not in _timeline_tags(member)

## Action tags with a timeline in `member` (one read per pack and member).
var _timeline_tag_cache: Dictionary={}
func _timeline_tags(member: String) -> Dictionary:
	var pack: RefCounted=_pack_for(member)
	var cache_key: String=str(pack.get_instance_id())+"|"+member
	if _timeline_tag_cache.has(cache_key):return _timeline_tag_cache[cache_key]
	var source: Dictionary=pack.scope_input(member).tree if pack.has_method("scope_input") else pack.scene(member)
	var tags: Dictionary={}
	var action: Variant=source.get("action")
	if action is Dictionary:
		for timeline: Dictionary in action.get("timeLines",[]):tags[int(timeline.get("actionTag",0))]=true
	_timeline_tag_cache[cache_key]=tags
	return tags

## Binds a lazily mounted page (see _lazy_project) with the current `spec`
## before it is first shown: its node keys join `out` and the renderer's
## binding receives the page's scope and bindings. True when the page is
## ready to be shown (bound now or before).
func bind_lazy_project(root: Node2D, out: Dictionary, suffix: String, spec: Dictionary) -> bool:
	for key: String in out:
		if not key.ends_with("/"+suffix):continue
		var entry: Dictionary=out[key]
		if not entry.has("lazy"):return true
		var located: Dictionary=_locate(root,out,suffix)
		if not located.get("ok",false):return false
		var binding: Variant=located.player._bindings.get(int(entry.offset))
		if not binding is Dictionary or not located.player._deferred_projects.has(int(entry.offset)):return false
		var lazy: Dictionary=entry.lazy
		var rules: Dictionary={}
		for pattern: String in spec:
			var leaf: String=pattern.substr(pattern.rfind("/")+1)
			if not rules.has(leaf):rules[leaf]=[]
			rules[leaf].append(["/"+pattern,spec[pattern]])
		var previous: Variant=_stage_trees
		if _stage_trees==null:_stage_trees={}
		var child: Dictionary=_bind_indexed(str(lazy.member),key,lazy.chain,rules,out,str(lazy.list_key))
		_stage_trees=previous
		binding["source_node_offsets"]=child.scope
		binding["bindings"]=child.bindings
		entry.erase("lazy")
		entry["was_lazy"]=lazy
		return true
	return false

## Takes a page shown by bind_lazy_project out of the window again.
func drop_lazy_project(root: Node2D, out: Dictionary, suffix: String) -> bool:
	for key: String in out:
		if not key.ends_with("/"+suffix):continue
		var entry: Dictionary=out[key]
		var located: Dictionary=_locate(root,out,suffix)
		if not entry.has("was_lazy") or not located.get("ok",false) or not located.player.unmount_deferred_project(located.offset).get("ok",false):return false
		for inner: String in out.keys():
			if inner.begins_with(key+"/"):out.erase(inner)
		entry["lazy"]=entry.was_lazy
		entry.erase("was_lazy")
		return true
	return false

## Bindings a mounted scene can change in place (sprite_scene set_bound_*).
const BOUND_PROPERTIES=["text","visible","percent","displaystate"]

## Applies the bound properties that changed from `before` to `after`.
static func _apply_changed_bindings(scene: Node2D, out: Dictionary, before: Dictionary, after: Dictionary) -> bool:
	for suffix: String in after:
		var update: Dictionary=after[suffix]
		var previous: Dictionary=before.get(suffix,{})
		if update==previous:continue
		var target: Dictionary={}
		for property: String in BOUND_PROPERTIES:
			if not update.has(property) or update[property]==previous.get(property):continue
			if target.is_empty():
				target=_locate(scene,out,suffix)
				if not target.get("ok",false):return false
			if not target.player.call("set_bound_"+property,target.offset,update[property]).get("ok",false):return false
	return true

## Whether two specs differ only in properties a mounted scene can update
## (BOUND_PROPERTIES). Bound callables compare by target, method and
## arguments (Callable == ignores the bound arguments).
static func _same_unbound(before: Dictionary, after: Dictionary) -> bool:
	if before.size()!=after.size():return false
	for suffix: String in after:
		if not before.has(suffix):return false
		var previous: Dictionary=before[suffix]
		var update: Dictionary=after[suffix]
		if previous.size()!=update.size():return false
		for property: String in update:
			if not previous.has(property):return false
			if property in BOUND_PROPERTIES:continue
			var a: Variant=previous[property]
			var b: Variant=update[property]
			if typeof(a)!=typeof(b):return false
			if a is Callable:
				if (a as Callable).get_object()!=(b as Callable).get_object() or (a as Callable).get_method()!=(b as Callable).get_method() \
						or (a as Callable).get_bound_arguments()!=(b as Callable).get_bound_arguments():return false
			elif a!=b:return false
	return true

## The player owning the node at `suffix` and its offset.
static func _locate(root: Node2D, out: Dictionary, suffix: String) -> Dictionary:
	for key: String in out:
		if not key.ends_with("/"+suffix):continue
		var entry: Dictionary=out[key]
		var player: Dictionary=root.project_player(entry.chain) if not (entry.chain as Array).is_empty() else {"ok":true,"player":root}
		if not player.get("ok",false):return player
		return {"ok":true,"player":player.player,"offset":int(entry.offset),"key":key,"member":str(entry.member)}
	return {"ok":false,"error":"source_window_node_missing","suffix":suffix}

## Attach a presentation to the authored panel without adding an input owner.
func _play_card_effect(effect: Callable, root: Node2D, out: Dictionary, panel: String, card: Dictionary, settled: Callable) -> bool:
	if not effect.is_valid(): return false
	var located: Dictionary = _locate(root, out, panel)
	if not located.get("ok", false): return false
	var host: Variant = located.player.source_nodes.get(located.offset)
	if not host is Node2D: return false
	var origin: Node2D = host.get_node_or_null("SourceContentOrigin")
	var extent: Vector2 = _card_effect_extent(located, out, panel)
	if origin == null or extent.x <= 0.0 or extent.y <= 0.0: return false
	if not bool(effect.call(origin, Rect2(Vector2(0.0, -extent.y), extent), card, settled)): return false
	host.show()
	return true

## For mounted card face panels, the selected original record is already
## present in this exact project instance. Its authored widget size is not
## the rendered (possibly scale-nine) size. Do not re-open the pack here.
func _card_effect_extent(located: Dictionary, out: Dictionary, panel: String) -> Vector2:
	var player: Node2D=located.player
	if player is Scene and player.source_member==located.member and out[located.key].get("kind")=="Panel":
		var node: Dictionary=Scene._node_at_offset(player.source_tree.get("nodeTree",{}),int(located.offset))
		if node.get("classname")=="Panel":return _authored_extent(node)
	return _node_size(out,panel)

func _scene_of(member: String, spec: Dictionary, out: Dictionary, list_key: String="") -> Dictionary:
	return _scene_with_clip(member,spec,out,list_key,"")

func _scene_with_clip(member: String, spec: Dictionary, out: Dictionary, list_key: String, clip: String) -> Dictionary:
	var phase: int=FRAME_HITCH_LOG.now()
	var bound: Dictionary=_bind(member,"",[],spec,out,list_key)
	phase=FRAME_HITCH_LOG.detail_next("ui.window_bind",phase)
	var scene:=Scene.new()
	var result: Dictionary=scene.configure_nodes(_pack_for(member),member,bound.scope,bound.bindings,clip,_stage_trees if _share_stage_records() else null)
	FRAME_HITCH_LOG.detail("ui.window_configure",phase)
	if not result.get("ok",false):
		scene.free()
		result["member"]=member
		return result
	return {"ok":true,"scene":scene}

## The original size of the node at `suffix`.
func _node_size(out: Dictionary, suffix: String) -> Vector2:
	for key: String in out:
		if not key.ends_with("/"+suffix):continue
		var node: Dictionary=Scene._node_at_offset(_read_stage_tree(str(out[key].member)),int(out[key].offset))
		return _authored_extent(node)
	return Vector2.ZERO

static func _authored_extent(node: Dictionary) -> Vector2:
	var options: Dictionary=node.get("options",{})
	var size: Array=options.get("widgetOptions",options.get("nodeOptions",{})).get("size",[0,0])
	return Vector2(float(size[0]),float(size[1]))

func _node_options(out: Dictionary, suffix: String) -> Dictionary:
	for key: String in out:
		if key.ends_with("/"+suffix):return Scene._node_at_offset(_read_stage_tree(str(out[key].member)),int(out[key].offset)).get("options",{})
	return {}

## {ok, content, size} of the ListView at `suffix`.
func _list(root: Node2D, out: Dictionary, suffix: String) -> Dictionary:
	var located: Dictionary=_locate(root,out,suffix)
	if not located.get("ok",false):return located
	var node: Node2D=located.player.source_nodes.get(located.offset)
	var content: Variant=(node.get_meta("source_list_content") if node.has_meta("source_list_content") else null) if is_instance_valid(node) else null
	if not content is Node2D:return _fail("source_window_list_content_missing")
	return {"ok":true,"content":content,"size":_node_size(out,suffix),"key":located.key}

## The first (root) panel of an original row member: size and origin offset.
func _row_geometry(member: String) -> Dictionary:
	var tree: Dictionary=_read_stage_tree(member)
	var children: Array=tree.get("children",[])
	var panel: Dictionary=children[0] if not children.is_empty() else {}
	var options: Dictionary=panel.get("options",{})
	var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",{}))
	var size: Array=widget.get("size",[0,0])
	var position: Array=widget.get("position",[0,0])
	var anchor: Array=widget.get("anchorPoint",[0,0])
	return {"size":Vector2(float(size[0]),float(size[1])),"origin":Vector2(float(position[0])-float(anchor[0])*float(size[0]),float(position[1])-float(anchor[1])*float(size[1]))}

## Places a row scene so its root panel's lower-left sits at `bottom_left`
## (Cocos list content space, y up).
static func _place(content: Node2D, scene: Node2D, geometry: Dictionary, bottom_left: Vector2) -> void:
	var at: Vector2=bottom_left-(geometry.origin as Vector2)
	scene.position=Vector2(at.x,-at.y)
	content.add_child(scene)

## Builds `rows` ([{member, spec}]) top-down (or left to right) in the list
## at `suffix`; returns {ok, rows, scenes, outs}. Vertical lists scroll.
func _fill_list(root: Node2D, out: Dictionary, suffix: String, rows: Array, gap: float=NAN, horizontal: bool=false, columns: int=1, scroll_key: String="") -> Dictionary:
	var list: Dictionary=_list(root,out,suffix)
	if not list.get("ok",false):return list
	var key: String=str(list.key) if scroll_key.is_empty() else scroll_key
	# The ListView's own itemMargin unless the caller names the spacing.
	if is_nan(gap):gap=float(_node_options(out,suffix).get("itemMargin",0))
	var size: Vector2=list.size
	var y: float=size.y
	var scenes: Array[Node2D]=[]
	var outs: Array[Dictionary]=[]
	var x: float=0.0
	var line_height: float=0.0
	var column: int=0
	for row: Dictionary in rows:
		var member: String=str(row.member)
		var row_out: Dictionary={}
		var built: Dictionary=_scene_of(member,row.get("spec",{}),row_out,key)
		if not built.get("ok",false):return built
		var geometry: Dictionary=_row_geometry(member)
		var extent: Vector2=geometry.size
		if horizontal:
			_place(list.content,built.scene,geometry,Vector2(x,size.y-extent.y))
			x+=extent.x+gap
		else:
			var width: float=extent.x*float(columns)+gap*float(columns-1)
			var left: float=(size.x-width)*0.5+float(column)*(extent.x+gap)
			_place(list.content,built.scene,geometry,Vector2(left,y-extent.y))
			line_height=maxf(line_height,extent.y)
			column+=1
			if column>=columns:
				column=0
				y-=line_height+gap
				line_height=0.0
		# A row of an outer list is marked so a list inside it (a row's own
		# horizontal card list) can hand vertical drags to the outer list.
		built.scene.set_meta(ROW_LIST_META,key)
		_forward_row_drags(built.scene,key,_outer_list_key(root))
		scenes.append(built.scene)
		outs.append(row_out)
	if column>0:y-=line_height+gap
	if not horizontal:
		var used: float=size.y-y-gap
		_scrolls[key]={"content":list.content,"min":minf(0.0,size.y-used),"value":0.0}
	elif x-gap>size.x:
		# A horizontal list wider than its ListView scrolls along x.
		_scrolls[key]={"content":list.content,"min":size.x-(x-gap),"value":0.0,"axis":"x"}
	return {"ok":true,"rows":rows.size(),"scenes":scenes,"outs":outs}

## --- Virtual lists -------------------------------------------------------------
## A long ListView mounts only the rows in and next to its authored view;
## scrolling mounts the rows it reaches and frees those it leaves. The rows,
## their order, geometry and bindings are the ones _fill_list would build.

## Indices cover one row of overscan on each side of the authored view.
static func _list_span(count: int,scroll: float,height: float,pitch: float) -> Vector2i:
	return Vector2i(maxi(0,floori(-scroll/pitch)-1),mini(count,ceili((-scroll+height)/pitch)+1))

## `build.call(row, list_key)` returns {ok, scene, origin[, slots, pictures]}
## for one row of `rows`, each `extent` in size.
func _virtual_list(root: Node2D,out: Dictionary,suffix: String,rows: Array,extent: Vector2,build: Callable,columns: int=1,scroll_key: String="") -> Dictionary:
	var list: Dictionary=_list(root,out,suffix)
	if not list.get("ok",false):return list
	var key: String=list.key if scroll_key.is_empty() else scroll_key
	var size: Vector2=list.size
	var gap: float=float(_node_options(out,suffix).get("itemMargin",0))
	var pitch: float=extent.y+gap
	if pitch<=0.0 or size.y<=0.0:return _fail("source_window_list_geometry_invalid")
	var count: int=ceili(float(rows.size())/float(columns))
	var view: Dictionary={"content":list.content,"value":0.0,"min":minf(0.0,size.y-count*pitch+gap),
		"size":size,"rows":rows,"extent":extent,"pitch":pitch,"columns":columns,"count":count,
		"build":build,"mounted":{},"span":Vector2i(-1,-1),"held_line":-1}
	var result: Dictionary=_mount_list_rows(key,view,0.0)
	if result.get("ok",false):_scrolls[key]=view
	return result

func _mount_list_rows(key: String,view: Dictionary,at: float) -> Dictionary:
	var span: Vector2i=_list_span(view.count,at,view.size.y,view.pitch)
	if span==view.span and not view.get("prune",false):return {"ok":true}
	var entries: Array=view.rows
	var columns: int=view.columns
	var size: Vector2=view.size
	var extent: Vector2=view.extent
	var mounted: Dictionary=view.mounted
	var ready: Dictionary={}
	var slots: int=0
	var pictures: int=0
	for i: int in range(span.x*columns,mini(span.y*columns,entries.size())):
		if mounted.has(i):continue
		var row: Dictionary=view.build.call(entries[i],key)
		if not row.get("ok",false):
			for pending: Dictionary in ready.values():pending.scene.free()
			return row
		ready[i]=row
		slots+=int(row.get("slots",0))
		pictures+=int(row.get("pictures",0))
	for i: int in mounted.keys():
		var line: int=i/columns
		if (line>=span.x and line<span.y) or line==view.held_line:continue
		var previous: Node2D=mounted[i]
		mounted.erase(i)
		_virtual_row_freed(previous)
		previous.hide()
		previous.queue_free()
	for i: int in ready:
		var row: Dictionary=ready[i]
		var position: Vector2=Vector2((size.x/columns-extent.x)*0.5+float(i%columns)*size.x/columns,
			size.y-extent.y-view.pitch*float(i/columns))
		_place(view.content,row.scene,{"origin":row.origin},position)
		row.scene.set_meta(ROW_LIST_META,key)
		_forward_row_drags(row.scene,key)
		mounted[i]=row.scene
	view.span=span
	view.prune=false
	return {"ok":true,"slots":slots,"pictures":pictures,"mounted":mounted.size()}

## Called for a virtual row scene that scrolled out of its list's view.
func _virtual_row_freed(_scene: Node2D) -> void:
	pass

## Repeats an authored ListView row (a template with no row member of its
## own, e.g. "ListView_Effect/Panel_set") once per spec: each copy is the
## template's own subtree (with its ancestors) of `member`, shifted down by
## `step` per row and added to `host` at `origin`. Copies past `limit` rows
## are not built (the list's own height).
func _repeat_template(host: Node2D, member: String, template_suffix: String, specs: Array, step: float, origin: Vector2, limit: int) -> Dictionary:
	var probe: Dictionary={}
	_bind(member,"",[],{},probe)
	var template: int=-1
	for key: String in probe:
		if key.ends_with("/"+template_suffix):template=int(probe[key].offset)
	if template<0:return _fail("source_window_template_missing")
	var scope: Array[int]=[]
	_collect_subtree(Scene._node_at_offset(_read_stage_tree(member),template),scope)
	var built: int=0
	for index: int in range(mini(specs.size(),limit)):
		var bound: Dictionary=_bind(member,"",[],specs[index],{})
		var scene:=Scene.new()
		var result: Dictionary=scene.configure_nodes(_pack_for(member),member,scope,bound.bindings)
		if not result.get("ok",false):
			scene.free()
			return result
		scene.position=origin+Vector2(0.0,step*float(index))
		host.add_child(scene)
		built+=1
	return {"ok":true,"rows":built}

static func _collect_subtree(node: Dictionary, result: Array[int]) -> void:
	if node.is_empty():return
	result.append(int(node.get("_offset",-1)))
	if node.get("classname")=="ProjectNode":return
	for child: Dictionary in node.get("children",[]):_collect_subtree(child,result)

func _scroll_to(key: String, value: float) -> void:
	var state: Dictionary=_scrolls.get(key,{})
	if state.is_empty() or not is_instance_valid(state.content):return
	# Only this kit's virtual lists (_virtual_list: "build") remount here; a
	# window's own row list (e.g. the trade market's "market_rows") mounts its
	# rows in its override first. Reading that state as a virtual list failed
	# with "Invalid access to key 'count'" on every market scroll.
	if state.has("mounted") and state.has("build") and not _mount_list_rows(key,state,clampf(value,float(state.min),0.0)).get("ok",false):return
	state.value=clampf(value,float(state.min),0.0)
	if state.get("axis","y")=="x":(state.content as Node2D).position.x=float(state.value)
	else:(state.content as Node2D).position.y=float(state.value)
	_scrolled(key)

## Called after list `key` moved (overridden by windows with virtual lists).
func _scrolled(_key: String) -> void:
	pass

## True while the current press has moved like a list drag (row taps ignore it).
## A finger that lands on a row's button still scrolls its list: the native
## button router owns that press, so each row button hands its finger's drag
## to the list (source_button_router DRAG_META, as a Cocos ListView child
## button passes its move to the list). Without it a list whose rows are all
## buttons could not be dragged on a phone.
const ROW_LIST_META="source_window_list_row"

func _forward_row_drags(node: Node, key: String, outer: String="", forward: Callable=Callable()) -> void:
	if not forward.is_valid():
		forward=Callable(self,"_list_input").bind(key) if outer.is_empty() else Callable(self,"_nested_list_input").bind(key,outer)
	for meta: String in ["source_button","source_checkbox"]:
		if node.has_meta(meta):
			var button: Variant=node.get_meta(meta)
			# A list's default forward (sprite_scene, any ListView row) yields
			# to the window's own (a nested list's row hands vertical drags out).
			if is_instance_valid(button) and (not (button as Object).has_meta(Router.DRAG_META) or (button as Object).has_meta(Scene.LIST_DRAG_AUTO_META)):
				(button as Object).set_meta(Router.DRAG_META,forward)
				(button as Object).remove_meta(Scene.LIST_DRAG_AUTO_META)
	# A source node always holds its content origin: a childless node is a picture.
	for child: Node in node.get_children():
		if child.get_child_count()>0:_forward_row_drags(child,key,outer,forward)

## The list whose row `node` sits in ("" when it is no list row).
static func _outer_list_key(node: Node) -> String:
	var at: Node=node
	while at!=null:
		if at.has_meta(ROW_LIST_META):return str(at.get_meta(ROW_LIST_META))
		at=at.get_parent()
	return ""

## A list inside another list's row: a drag along the inner list's axis
## scrolls it, any other drag scrolls the outer list (as Cocos nested lists).
func _nested_list_input(event: InputEvent, key: String, outer: String) -> void:
	if not event is InputEventScreenDrag:
		_list_input(event,key)
		_list_input(event,outer)
		return
	var along_x: bool=_scrolls.has(key) and _scrolls[key].get("axis","y")=="x"
	var inner_axis: bool=absf(event.relative.x)>=absf(event.relative.y) if along_x else absf(event.relative.y)>absf(event.relative.x)
	_list_input(event,key if inner_axis and _scrolls.has(key) else outer)

func _dragged() -> bool:
	return absf(_moved)>12.0

func _list_input(event: InputEvent, key: String) -> void:
	var view: Dictionary=_scrolls.get(key,{})
	if event is InputEventScreenTouch and view.has("mounted") and view.has("build") and is_instance_valid(view.content):
		# A virtual list (_virtual_list) keeps the touched row mounted until
		# the finger lifts; a window's own row list (trade market) is not one.
		if event.pressed and not event.canceled:
			var local: Vector2=view.content.get_global_transform_with_canvas().affine_inverse()*event.position
			view.held_line=floori((local.y+float(view.size.y))/float(view.pitch))
		else:
			view.held_line=-1
			view.prune=true
			_mount_list_rows(key,view,view.value)
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		if event.pressed and not (event is InputEventScreenTouch and event.canceled):
			_dragging=key
			_moved=0.0
		elif _dragging==key:
			# The native router disarms dragged rows before forwarding the
			# release. Never carry this gesture into a separate tab or action.
			_dragging=""
			_moved=0.0
		return
	var delta: float=0.0
	var along_x: bool=_scrolls.has(key) and _scrolls[key].get("axis","y")=="x"
	if event is InputEventScreenDrag:delta=event.relative.x if along_x else event.relative.y
	elif event is InputEventMouseMotion and _dragging==key:delta=event.relative.x if along_x else event.relative.y
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=120.0*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0 or not _scrolls.has(key):return
	var content: Node2D=_scrolls[key].content
	if not is_instance_valid(content):return
	var scale_y: float=absf(content.get_global_transform_with_canvas().get_scale().x if along_x else content.get_global_transform_with_canvas().get_scale().y)
	if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
	if not event is InputEventMouseButton:_moved+=delta
	_scroll_to(key,float(_scrolls[key].value)+delta)

## Common item picture and information routes for original feature windows.
func _show_item_icon(player: Node2D, offset: int, info: Dictionary) -> bool:
	return preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd").show_item(player, offset, info, hud())

func _open_item_info(item_class_id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	return preload("res://scripts/ui/original_ui/source_reward_item_info.gd").toggle(hud(), item_class_id)

## Uploads an owner-resolved original picture into a source_asset_slot.
static func _show_picture(player: Node2D, offset: int, owner: Dictionary) -> bool:
	if not owner.get("ok",false):return false
	var uploaded: Dictionary=player.set_bound_source_visual_result(offset,owner)
	return uploaded.get("ok",false) and player.set_bound_visible(offset,true).get("ok",false)

## --- Shared -------------------------------------------------------------------

func _message(text: String) -> void:
	var owner: Object=hud()
	if owner!=null and owner.has_method("show_message"):owner.call("show_message",text)

func _notify(result: Dictionary, success: String="") -> void:
	if result.get("ok",false):
		if not success.is_empty():_message(success)
	else:_message(str(result.get("error",result.get("message","실패"))))

## Opens the window's original help popup (source_main_help_box);
## {handled:false} when the UI pack lacks the help member. `texts` (node path
## -> original text) and `page` are passed to the help box.
func _open_help(member: String, texts: Dictionary={}, page: int=0) -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if _help_box==null:
		_help_box=HelpBox.new()
		_help_box.configure(_pack)
	if not parent is Node or not _help_box.available(member):return {"ok":false,"handled":false,"code":"source_help_box_member_missing"}
	return _help_box.open(parent,member,texts,page)

func _ignore() -> Dictionary:
	return {"ok":true}

func _ignore_percent(_percent: float) -> void:
	pass

func _ignore_input(_event: InputEvent) -> void:
	pass

func _close_requested() -> Dictionary:
	close()
	closed.emit()
	return {"ok":true,"closed":true}

## Closes this window and runs an existing HUD action (another window).
func _route(method: String, args: Array=[]) -> Dictionary:
	var owner: Object=hud()
	close()
	if owner!=null and owner.has_method(method):owner.callv(method,args)
	return {"ok":true,"routed":method}

static func _number(value: int) -> String:
	var digits: String=str(absi(value))
	var parts: PackedStringArray=[]
	while digits.length()>3:
		parts.insert(0,digits.right(3))
		digits=digits.left(digits.length()-3)
	parts.insert(0,digits)
	return ("-" if value<0 else "")+",".join(parts)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}

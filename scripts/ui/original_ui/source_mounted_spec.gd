extends RefCounted
## A mounted original scene (sprite_scene) together with the window-kit spec
## it shows. `apply` moves it to another spec by touching only what differs:
## texts, visibility, states and what a button does. A spec that needs other
## nodes (another set of entries, another role, a button that gains or loses
## its action) is refused before anything is changed: the caller builds anew.
const Kit=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const BOUND: Array[String]=["activate","text","visible","percent","displaystate"]
var scene: Node2D
var out: Dictionary
## What the scene shows now (also after a refused text).
var spec: Dictionary
## The last apply stopped at a text the original widget does not take (too
## long for its box, a glyph its font lacks): a new build refuses it as well.
var text_refused: bool=false
## suffix -> [player, offset]
var _seats: Dictionary={}

func _init(mounted: Node2D, keys: Dictionary, shown: Dictionary) -> void:
	scene=mounted
	out=keys
	spec=shown

## [player, offset] of the entry's node; [null] when the scene has no such
## node (a build passes over that entry too), [] when it cannot be reached.
func seat(suffix: String) -> Array:
	var known: Variant=_seats.get(suffix)
	if known!=null and (known[0]==null or is_instance_valid(known[0])):return known
	var located: Dictionary=Kit._locate(scene,out,suffix)
	if located.get("error","")=="source_window_node_missing":
		_seats[suffix]=[null]
		return [null]
	if not located.get("ok",false):return []
	known=[located.player,located.offset]
	_seats[suffix]=known
	return known

func apply(after: Dictionary) -> bool:
	text_refused=false
	if not is_instance_valid(scene) or not takes(after):return false
	for suffix: String in after:
		var update: Dictionary=after[suffix]
		var before: Dictionary=spec[suffix]
		if is_same(update,before):continue
		var at: Array=[]
		var rebound: bool=false
		for property: String in BOUND:
			if not update.has(property) or same(update[property],before[property]) and not (rebound and property=="displaystate"):continue
			if at.is_empty():
				at=seat(suffix)
				if at.is_empty():return false
			if at[0]==null:break
			if property=="activate":
				if not _rebind(at[0],at[1],update.activate):return false
				rebound=true
			elif not at[0].call("set_bound_"+property,at[1],update[property]).get("ok",false):
				text_refused=property=="text"
				return false
		if update.has("selected") and update.selected!=before.selected:
			if at.is_empty():at=seat(suffix)
			if at.is_empty() or at[0]!=null and not at[0].set_bound_selected_state(at[1],update.selected).get("ok",false):return false
		spec[suffix]=update
	return true

## Whether the mounted nodes can show `after`.
func takes(after: Dictionary) -> bool:
	if after.size()!=spec.size():return false
	for suffix: String in after:
		var before: Variant=spec.get(suffix)
		if before==null:return false
		var update: Dictionary=after[suffix]
		if is_same(update,before):continue
		if update.size()!=(before as Dictionary).size():return false
		for property: String in update:
			if not before.has(property):return false
			if property=="activate":
				# The input rectangle of a button is made with its first action.
				if (update.activate as Callable).is_valid()!=(before.activate as Callable).is_valid():return false
			elif property not in BOUND and property!="selected" and not same(update[property],before[property]):return false
	return true

## Bound callables compare by target, method and arguments (Callable ==
## ignores the bound arguments).
static func same(a: Variant, b: Variant) -> bool:
	if typeof(a)!=typeof(b):return false
	if a is Callable:
		return (a as Callable).get_object()==(b as Callable).get_object() and (a as Callable).get_method()==(b as Callable).get_method() \
			and (a as Callable).get_bound_arguments()==(b as Callable).get_bound_arguments()
	return a==b

static func _rebind(player: Node2D, offset: int, action: Callable) -> bool:
	var binding: Variant=player._bindings.get(offset)
	var node: Variant=player.source_nodes.get(offset)
	if not binding is Dictionary or not is_instance_valid(node) or not node.has_meta("source_button"):return false
	binding["activate"]=action
	node.get_meta("source_button").rebind_activation(action)
	return true

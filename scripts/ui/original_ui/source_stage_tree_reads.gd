extends RefCounted
## Reuse read-only source records within one synchronous binding/staging
## call. The scratch dictionary never crosses a wait or pack replacement.
## The renderer still validates and owns each projected instance.
const MAX_MEMBERS: int=24

static func node_tree(pack: RefCounted, member: String, scratch: Dictionary, share_record: bool=false) -> Dictionary:
	var key: String=str(pack.get_instance_id())+"|"+member
	# Kept from an earlier stage without its record (timelines).
	if scratch.has(key):return scratch[key]
	if share_record or scratch.has("scene|"+key):
		return scene_record(pack,member,scratch).get("nodeTree",{})
	var tree: Dictionary=_read(pack,member).get("nodeTree",{})
	if scratch.size()<MAX_MEMBERS:scratch[key]=tree
	return tree

## This record is shared with the binder. The renderer must project into
## its own copy, including when a ProjectNode replaces the root options.
static func scene_record(pack: RefCounted, member: String, scratch: Dictionary) -> Dictionary:
	var key: String="scene|"+str(pack.get_instance_id())+"|"+member
	if scratch.has(key):return scratch[key]
	var source: Dictionary=_read(pack,member)
	if scratch.size()<MAX_MEMBERS:scratch[key]=source
	return source

static func _read(pack: RefCounted, member: String) -> Dictionary:
	return pack.scope_input(member).tree if pack.has_method("scope_input") else pack.scene(member)

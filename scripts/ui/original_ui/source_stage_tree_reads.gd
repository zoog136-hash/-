extends RefCounted
## Reuse read-only source node trees within one synchronous binding/staging
## call. The scratch dictionary never crosses a wait or pack replacement.
## The renderer still validates and owns each projected instance.
const MAX_MEMBERS: int=24

static func node_tree(pack: RefCounted, member: String, scratch: Dictionary) -> Dictionary:
	if scratch.has(member):return scratch[member]
	var source: Dictionary=pack.scope_input(member).tree if pack.has_method("scope_input") else pack.scene(member)
	var tree: Dictionary=source.get("nodeTree",{})
	if scratch.size()<MAX_MEMBERS:scratch[member]=tree
	return tree

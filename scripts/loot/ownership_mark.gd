extends RefCounted
## Marks an in-place edit of the live bag or physical table on its owner
## (world.mark_ownership_changed, structure step 2). Owners without the
## counter (test doubles, detached views) are left alone.
static func touch(owner: Object) -> void:
	if owner != null and owner.has_method("mark_ownership_changed"): owner.call("mark_ownership_changed")

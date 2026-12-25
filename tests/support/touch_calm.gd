extends RefCounted
## Waits like a player between two separate touches: longer than a double tap
## (presentation_skip.gd), and until no TouchGuard swallows touches any more.
static func wait(tree: SceneTree) -> void:
	var until: int=Time.get_ticks_msec()+400
	while Time.get_ticks_msec()<until:await tree.process_frame
	for i: int in 600:
		if tree.root.find_children("TouchGuard*","Node",true,false).is_empty():return
		await tree.process_frame

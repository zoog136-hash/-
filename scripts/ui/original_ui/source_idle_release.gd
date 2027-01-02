extends RefCounted
## What closed windows leave behind, given back while nobody uses it: the phone
## went from 3,908 to 11,896 nodes in seven minutes of opening windows (2622).
## The bag keeps its own rule (source_main_inventory_view.gd): it is opened
## often. Every piece goes in its own frame, so hunting does not stutter.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
## No window but the bag for this long: the next one is not opened right away.
const IDLE_MSEC: int=60000
const CHECK_MSEC: int=1000
const STEP_USEC: int=500
## Decoded pictures let go in one frame.
const PICTURE_BYTES: int=1024*1024
## Nodes of a retired scene freed in one frame.
const NODES_PER_FRAME: int=64
## Counts the times pictures were let go: what was prepared before is gone.
static var picture_releases: int=0
var _checked: int=0
var _last_open: int=0
## Something was opened since the last release.
var _due: bool=false

## Once per frame, from the HUD.
func step(ui: Node, now: int=Time.get_ticks_msec()) -> void:
	if now-_checked>=CHECK_MSEC:
		_checked=now
		if not ui.open_window_name() in ["","inventory"]:
			_last_open=now
			_due=true
		if ui._production_window!=null:ui._production_window.expire_parked()
	if not _due or now-_last_open<IDLE_MSEC:return
	var started: int=Time.get_ticks_usec()
	while Time.get_ticks_usec()-started<STEP_USEC:
		if Scene.release_scoped_tree():continue
		# Then the pictures the windows read, up to 32 MB. What is on the
		# screen holds its own and stays.
		var held: int=ui._pack.texture_cache_resident_bytes()
		ui._pack.trim_texture_cache(maxi(0,held-PICTURE_BYTES))
		picture_releases+=1
		_due=held>PICTURE_BYTES
		return

## All of it at once, behind the map loading screen: the old and the new map
## are in memory together there.
static func release_now(ui: Node) -> void:
	while Scene.release_scoped_tree():pass
	if ui._production_window!=null:ui._production_window.discard_parked()
	var guardian: RefCounted=ui.feature_window("guardians")
	if guardian!=null:guardian.discard_parked_graph()
	ui.discard_parked_symbol()
	ui._pack.trim_texture_cache(0)
	picture_releases+=1

## Frees a hidden scene over several frames: whole authored projects, deepest
## first. It starts a frame later, for it can be called from the opening input
## of another window.
static func retire(retired: Node2D) -> void:
	if not retired.is_inside_tree():
		retired.queue_free()
		return
	var tree: SceneTree=retired.get_tree()
	await tree.process_frame
	if not is_instance_valid(retired) or retired.is_queued_for_deletion():return
	var projects: Array[Node]=retired.find_children("*","Node2D",true,false).filter(func(node: Node) -> bool:return node is Scene)
	projects.reverse()
	var used: int=0
	for project: Node in projects:
		if not is_instance_valid(project):continue
		var authored: int=maxi(1,project.source_nodes.size())
		if used>0 and used+authored>NODES_PER_FRAME:
			await tree.process_frame
			if not is_instance_valid(retired) or retired.is_queued_for_deletion():return
			used=0
		if is_instance_valid(project):project.queue_free()
		used+=authored
	await tree.process_frame
	if is_instance_valid(retired):retired.queue_free()

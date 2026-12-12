extends RefCounted
## SystemMessageScene's DecoratedSystemMessageLayout mounts this original
## banner at the center of the 1200 × 675 source HUD.
const TREE = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const MEMBER := "UI/SystemMessage/Change_Collection.csb"
const SHA := "42022ed5e261be01c4c11928a9419bece85e4f2df50a1fe118309dd7fbf94533"
const CLIP := "Fx_Confirm_On"
const TEXT := "Nd_Collection/Bg/Text_Title_"
const CENTER := Vector2(600.0,-337.5)

static func mount(pack: RefCounted, parent: Node, title: String, effects: String) -> Dictionary:
	if pack == null or not is_instance_valid(parent) or title.is_empty() \
			or pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","") != SHA:
		return {"ok":false,"code":"source_collection_notice_unavailable"}
	var lines: PackedStringArray = effects.split("\n",false,1)
	var bindings: Dictionary = {
		TEXT+"1":{"role":"source_text","text":title},
		TEXT+"2":{"role":"source_text","text":lines[0] if not lines.is_empty() else "","visible":not lines.is_empty()},
		TEXT+"3":{"role":"source_text","text":lines[1] if lines.size()>1 else "","visible":lines.size()>1},
	}
	var output: Dictionary = {}
	var built: Dictionary = TREE.new(pack).scene_of(MEMBER, bindings, output)
	if not built.get("ok",false): return built
	var scene: Node2D = built.scene
	scene.position = CENTER
	scene.z_index = 185
	parent.add_child(scene)
	var played: Dictionary = scene.play(CLIP,false)
	if not played.get("ok",false):
		scene.queue_free()
		return played
	scene.clip_finished.connect(func(_clip: String) -> void: scene.queue_free(), CONNECT_ONE_SHOT)
	return {"ok":true,"scene":scene,"clip":CLIP}

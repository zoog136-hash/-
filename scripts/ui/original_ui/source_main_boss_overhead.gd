extends RefCounted
## The original 523 boss overhead mark (UI/Overhead/NameCardLayout_BossMonster.csb)
## over a boss monster's name. The NPC's original UIBossNpcClass row names
## its BossNpcOverheadID (1 / 11 / 21 / 31); UIBossNpcOverhead names the one
## Nd_Level_0..3 node of the CSB to show (every other Nd_Level stays hidden).
## The mark plays the CSB's own Fx_On clip once, then its Fx_Loop clip
## repeating. Presentation only: nothing here reads or changes combat.
## Btn_Icon is left out of the scope (the field keeps its taps).
## TWILIGHT 근사: the client's exact anchor above the name card is not in
## the tables; the mark sits centred on top of the existing name label.
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const NODE_NAME: String="SourceBossOverhead"
const MEMBER="UI/Overhead/NameCardLayout_BossMonster.csb"
const LEVELS: Array[String]=["Nd_Level_0","Nd_Level_1","Nd_Level_2","Nd_Level_3"]
## TWILIGHT presentation for verified boss actors with no authored rank.
## Use the lowest authored artwork without assigning a combat or reward tier.
const UNRANKED_BOSS_MARK := "Nd_Level_0"
## Frames of Fx_On (5..20) at the Cocos 60 fps timeline.
const ON_SECONDS: float=15.0/60.0

## The Nd_Level node of NPC class `npc_class_id` ("" when it has no mark).
static func resource_name(npc_class_id: int) -> String:
	# The table lookup verifies its own original archive. The last problem
	# can belong to an unrelated optional lookup earlier in the same frame.
	if npc_class_id<0:return ""
	for row: Dictionary in SOURCE.related("UIBossNpcClass","NpcClassID",npc_class_id):
		var overhead: int=int(row.get("BossNpcOverheadID",0))
		if overhead<=0:continue
		var name: String=str(SOURCE.row("UIBossNpcOverhead",overhead).get("ResourceName",""))
		if name in LEVELS:return name
	return ""

## {ok, scene, node} for the mark showing `node` (one of LEVELS), playing.
static func build(pack: RefCounted, node: String) -> Dictionary:
	if pack==null or not pack.manifest.get("scenes",{}).has(MEMBER):return {"ok":false,"handled":false,"code":"source_boss_overhead_member_missing"}
	if node not in LEVELS:return {"ok":false,"handled":false,"code":"source_boss_overhead_unknown_level"}
	var spec: Dictionary={"Btn_Icon":{"exclude":true}}
	for level: String in LEVELS:spec[level]={"visible":level==node}
	var out: Dictionary={}
	var built: Dictionary=NamedTree.new(pack).scene_of(MEMBER,spec,out)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	scene.name=NODE_NAME
	# The three other ranks stay hidden for the mark's whole life; their share
	# of the clip (three quarters of its tracks) was still computed every frame
	# for every boss near the player.
	var hidden: Array[Node]=[]
	for level: String in LEVELS:
		var entry: Dictionary=out.get("/"+level,{})
		var other: Variant=scene.source_nodes.get(int(entry.get("offset",-1))) if level!=node and not entry.is_empty() else null
		if other is Node:hidden.append(other)
	scene.skip_unshown(hidden)
	var played: Dictionary=start(scene)
	if not played.get("ok",false):
		scene.free()
		return played
	return {"ok":true,"handled":true,"scene":scene,"node":node,"out":out}

## Plays a mark from its beginning: Fx_On once, then Fx_Loop. A mark that was
## shown before starts exactly like a new one.
static func start(scene: Node2D) -> Dictionary:
	rest(scene)
	# A mark taken back carries its own name again (the monster finds it by
	# name; several marks waiting together are renamed by the tree) and none
	# of what its previous boss changed about it.
	scene.name=NODE_NAME
	scene.transform=Transform2D.IDENTITY
	scene.modulate=Color.WHITE
	scene.self_modulate=Color.WHITE
	scene.z_index=0
	scene.visible=true
	var played: Dictionary=scene.play("Fx_On",false)
	if not played.get("ok",false):return played
	var timer:=Timer.new()
	timer.name="SourceBossOverheadStart"
	timer.one_shot=true
	timer.wait_time=ON_SECONDS
	timer.autostart=true
	timer.timeout.connect(func() -> void:
		if is_instance_valid(scene):scene.play("Fx_Loop",true)
		timer.queue_free())
	scene.add_child(timer)
	return played

## Stops a mark that is no longer shown; it can be started again.
static func rest(scene: Node2D) -> void:
	scene.stop()
	for child: Node in scene.get_children():
		if child is Timer:
			scene.remove_child(child)
			child.queue_free()

## Every Nd_Level node's own visibility in a built mark (for checks).
static func shown_levels(scene: Node2D, out: Dictionary) -> Array[String]:
	var shown: Array[String]=[]
	for level: String in LEVELS:
		var entry: Dictionary=out.get("/"+level,{})
		var node: Variant=scene.source_nodes.get(int(entry.get("offset",-1))) if not entry.is_empty() else null
		if node is CanvasItem and (node as CanvasItem).visible:shown.append(level)
	return shown

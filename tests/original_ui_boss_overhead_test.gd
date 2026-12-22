extends SceneTree
## The original boss overhead mark (source_main_boss_overhead): with the
## 523 definition archive a boss NPC's UIBossNpcClass row names its
## UIBossNpcOverhead node and an ordinary NPC has none; with a real UI pack
## (TWILIGHT_SOURCE_UI_PACK=<pack root holding source523_addons.json>) the
## mark shows only that Nd_Level node through its Fx_On clip and keeps it
## while Fx_Loop repeats, and takes no touch (Btn_Icon out of scope).
## Without the member the mark is refused.
##   godot --headless --path <repo> --script res://tests/original_ui_boss_overhead_test.gd
const OVERHEAD=preload("res://scripts/ui/original_ui/source_main_boss_overhead.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
var checks: int=0
var failures: Array[String]=[]
var samples: Dictionary={}

class FakePack extends RefCounted:
	var manifest: Dictionary={"scenes":{}}

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_BOSS_OVERHEAD_FAIL: "+label)
	return ok

func _initialize() -> void:_run.call_deferred()

func _run() -> void:
	check(not OVERHEAD.build(FakePack.new(),"Nd_Level_0").get("ok",true),"a pack without the boss card is refused")
	check(OVERHEAD.resource_name(-1)=="","no NPC, no mark")
	samples["definitions"]=SOURCE.problem().is_empty() and not SOURCE.not_installed() and SOURCE.row_count("UIBossNpcClass")>0
	if samples.definitions:
		SOURCE.row("UIBossNpcClass",-1)
		# 523 UIBossNpcClass: 79142 -> 21 (Nd_Level_2); 301 -> 0 (none).
		check(OVERHEAD.resource_name(79142)=="Nd_Level_2","an unrelated missing row cannot suppress the boss NPC's original mark")
		check(OVERHEAD.resource_name(301)=="","an NPC with overhead 0 has none")
		var kinds: Dictionary={}
		for row: Dictionary in SOURCE.rows("UIBossNpcClass"):
			var name: String=OVERHEAD.resource_name(int(row.NpcClassID))
			if not name.is_empty():kinds[name]=int(kinds.get(name,0))+1
		samples["marks"]=kinds
		check(kinds.size()==4,"all four original marks are reachable (%s)" % str(kinds))
	var pack_root: String=OS.get_environment("TWILIGHT_SOURCE_UI_PACK")
	samples["real_pack"]=not pack_root.is_empty()
	if not pack_root.is_empty():await _real(pack_root)
	print("ORIGINAL_UI_BOSS_OVERHEAD_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"samples":samples}, samples.definitions and samples.real_pack, "UIBossNpcClass rows and the real boss overhead card", "" if not samples.definitions else "TWILIGHT_SOURCE_UI_PACK")))
	quit(0 if failures.is_empty() else 1)

func _controls(node: Node) -> int:
	var count: int=1 if node is Control and (node as Control).mouse_filter!=Control.MOUSE_FILTER_IGNORE else 0
	for child: Node in node.get_children():count+=_controls(child)
	return count

func _real(pack_root: String) -> void:
	PACK.bake_enabled=false
	var addons: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_root.path_join("source523_addons.json")))
	var pack=PACK.new()
	var opened: Dictionary=pack.open(pack_root.path_join("ui"),str(addons.ui.manifest_sha256))
	check(opened.get("ok",false),"the real UI pack opens")
	if not opened.get("ok",false):return
	var host:=Node2D.new()
	root.add_child(host)
	for level: String in OVERHEAD.LEVELS:
		var built: Dictionary=OVERHEAD.build(pack,level)
		if not check(built.get("ok",false),level+" builds (%s)" % str(built.get("code",built.get("error","")))):continue
		host.add_child(built.scene)
		check(OVERHEAD.shown_levels(built.scene,built.out)==[level],level+": only its node is shown at the start")
		check(_controls(built.scene)==0,level+": the mark takes no touch")
	await create_timer(0.5).timeout
	for scene: Node in host.get_children():
		var status: Dictionary=scene.playback_status()
		check(status.clip=="Fx_Loop" and status.playing and status.loop,"after Fx_On the mark loops Fx_Loop")
	var built: Dictionary=OVERHEAD.build(pack,"Nd_Level_3")
	if built.get("ok",false):
		host.add_child(built.scene)
		await create_timer(1.5).timeout
		check(OVERHEAD.shown_levels(built.scene,built.out)==["Nd_Level_3"],"the chosen node stays the only one while looping")
	_same_pixels(pack)
	await _reused(pack)
	host.free()

## What is drawn of `node`: place, visibility, colours and picture of itself
## and everything below it.
func _drawn(node: Node, out: Array=[]) -> Array:
	if node is CanvasItem:
		var item: CanvasItem=node
		out.append([item.get_class(),item.visible,item.modulate,item.self_modulate,item.get("transform")])
		if node is Sprite2D:out.append([(node as Sprite2D).texture,(node as Sprite2D).position,str(node.get_parent().get_parent().get_meta("source_blend","")) if node.get_parent().get_parent()!=null else ""])
	for child: Node in node.get_children():_drawn(child,out)
	return out

## A mark handed back is stopped and hidden, and the next boss of the same rank
## gets it: it then draws and plays exactly like a newly built one.
func _reused(pack: RefCounted) -> void:
	var hud: Object=(load("res://scripts/ui/original_ui/source_main_hud.gd") as Script).new()
	var stage:=Node2D.new()
	root.add_child(stage)
	hud.set("_pack",pack)
	hud.set("_coordinates",stage)
	# 79142 is an Nd_Level_2 boss; an unknown NPC shows the unranked mark.
	var first: Node2D=hud.boss_overhead(79142,true)
	if not check(first!=null and first.get_meta("boss_mark_rank","")=="Nd_Level_2","a boss gets its rank's mark"):stage.free();hud.free();return
	stage.add_child(first)
	await create_timer(1.0).timeout
	check(first.playback_status().clip=="Fx_Loop","the first boss's mark is looping")
	check(hud.return_boss_overhead(first) and not first.is_visible_in_tree() and not first.playback_status().playing,"a returned mark is hidden and stopped")
	first.scale=Vector2(3,3);first.modulate=Color.RED;first.z_index=9
	var other: Node2D=hud.boss_overhead(-1,true)
	check(other!=null and other!=first and other.get_meta("boss_mark_rank","")=="Nd_Level_0","another rank does not get it")
	var again: Node2D=hud.boss_overhead(79142,true)
	check(is_same(again,first),"the next boss of the rank does")
	var fresh: Dictionary=OVERHEAD.build(pack,"Nd_Level_2")
	stage.add_child(again);stage.add_child(fresh.scene)
	var same: bool=again.playback_status().clip=="Fx_On" and _drawn(again)==_drawn(fresh.scene) and again._frame==fresh.scene._frame
	for step: int in 20:
		for scene: Node in [again,fresh.scene]:scene._advance_playback(1.0/60.0)
		same=same and _drawn(again)==_drawn(fresh.scene)
	for scene: Node in [again,fresh.scene]:scene.play("Fx_Loop",true)
	for step: int in 130:
		for scene: Node in [again,fresh.scene]:scene._advance_playback(1.0/60.0)
		same=same and _drawn(again)==_drawn(fresh.scene)
	check(same,"a reused mark draws every frame like a new one")
	var made: Array=[]
	for _i: int in 6:made.append(hud.boss_overhead(79142,true))
	var kept: int=0
	for mark: Node2D in made:
		if hud.return_boss_overhead(mark):kept+=1
		else:mark.free()
	check(kept==hud.BOSS_MARKS_KEPT,"only a few marks are kept (%d)" % kept)
	check(not hud.prewarm_boss_overhead(79142),"a rank on the shelf is not built again")
	other.free()
	check(hud.prewarm_boss_overhead(-1),"a missing rank is built ahead")
	var ahead: Node2D=hud.boss_overhead(-1,true)
	check(ahead!=null and ahead.playback_status().playing and OVERHEAD.shown_levels(fresh.scene,fresh.out)==["Nd_Level_2"],"and starts when a boss takes it")
	if ahead!=null:ahead.free()
	stage.free()
	hud.free()

## The mark skips the tracks of the ranks it never shows and reads decoded
## keys. Every frame of both clips must draw exactly what the complete live
## playback draws.
func _same_pixels(pack: RefCounted) -> void:
	for level: String in OVERHEAD.LEVELS:
		var mark: Dictionary=OVERHEAD.build(pack,level)
		var whole: Dictionary=OVERHEAD.build(pack,level)
		if not check(mark.get("ok",false) and whole.get("ok",false),level+" builds twice"):continue
		var hidden: Array[Node]=[]
		check(mark.scene._unshown_tracks.size()>=30,level+": the hidden ranks' tracks are skipped (%d)" % mark.scene._unshown_tracks.size())
		whole.scene.skip_unshown(hidden)
		whole.scene._indexed_keyframes.clear()
		var frames: int=0;var moved: Dictionary={};var same: bool=true
		for clip: Dictionary in mark.scene.source_tree.animationList:
			if clip.name not in ["Fx_On","Fx_Loop"]:continue
			for scene: Node in [mark.scene,whole.scene]:scene.play(clip.name,clip.name=="Fx_Loop")
			for step: int in int(clip.endIndex)-int(clip.startIndex)+6:
				for scene: Node in [mark.scene,whole.scene]:scene._advance_playback(1.0/60.0)
				var shown: Array=_drawn(mark.scene.source_nodes[int(mark.out["/"+level].offset)])
				same=same and shown==_drawn(whole.scene.source_nodes[int(whole.out["/"+level].offset)]) \
					and OVERHEAD.shown_levels(mark.scene,mark.out)==[level] and mark.scene._frame==whole.scene._frame
				moved[hash(shown)]=true
				frames+=1
		check(same and frames>40,level+": every frame draws the same (%d frames)" % frames)
		check(moved.size()>5,level+": the shown rank really animates (%d poses)" % moved.size())
		mark.scene.free();whole.scene.free()

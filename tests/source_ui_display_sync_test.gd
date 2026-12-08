extends SceneTree
## Ordinary playback re-syncs the display colour only below the nodes whose
## colour or opacity track changed (sprite_scene._seek_frame). An in-memory
## oracle compiled from the same sprite_scene source keeps the previous rule
## (an unforced sync of the whole scene on every colour change, descending
## into particle emitters). Both play the same scenes frame by frame and must
## leave every node with the same display colour, sprite material and widget
## colours. Synthetic scenes always run; with --source523-pack the original
## Fx_Item_Bless (with particles) and Fx_Item_Curse scenes run too.
##   godot --headless --path <repo> --script res://tests/source_ui_display_sync_test.gd [-- --source523-pack=<pack>]
const SCENE=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
var checks: int=0
var failures: Array[String]=[]
var samples: Dictionary={}

class DisplayProbe extends Node2D:
	var colors: Array[Color]=[]
	func set_source_display(color: Color) -> void:colors.append(color)

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SOURCE_UI_DISPLAY_SYNC_FAIL: "+label)
	return ok

func _initialize() -> void:run.call_deferred()

func oracle_script() -> GDScript:
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/sprite_scene.gd")
	var full: String="(force_display or _last_parent_display!=parent_display):"
	var leaf: String="\tif node.has_meta(\"source_display_leaf\"):return\n"
	check(source.count(full)==1 and source.count(leaf)==1,"the actual display sync rules are located")
	source=source.replace(full,"(force_display or color_changed or _last_parent_display!=parent_display):").replace(leaf,"")
	var script:=GDScript.new()
	script.source_code=source
	check(script.reload()==OK,"the previous-rule oracle compiles")
	return script

## Every display-relevant value of a scene, in tree order.
func snapshot(node: Node, out: Array) -> Array:
	var row: Array=[str(node.get_path())]
	row.append(node.get_meta("source_display_color") if node.has_meta("source_display_color") else null)
	if node is CanvasItem:row.append([(node as CanvasItem).modulate,(node as CanvasItem).self_modulate,(node as CanvasItem).visible])
	var material: Material=(node as CanvasItem).material if node is CanvasItem else null
	if material is ShaderMaterial:
		var params: Array=[]
		for uniform: Dictionary in (material as ShaderMaterial).shader.get_shader_uniform_list():params.append([uniform.name,(material as ShaderMaterial).get_shader_parameter(uniform.name)])
		row.append(params)
	if node is DisplayProbe:row.append((node as DisplayProbe).colors.duplicate())
	out.append(row)
	for child: Node in node.get_children():snapshot(child,out)
	return out

func same(a: Node, b: Node) -> bool:
	var left: Array=snapshot(a,[])
	var right: Array=snapshot(b,[])
	if left.size()!=right.size():return false
	for i: int in range(left.size()):
		# Paths differ only by the root's own name.
		var l: Array=left[i].slice(1)
		var r: Array=right[i].slice(1)
		if var_to_str(l)!=var_to_str(r):
			samples["first_difference"]=[left[i],right[i]]
			return false
	return true

## A nested synthetic scene: tags 10 > 20 > 30 (a chain), 40 beside them,
## and an emitter-like leaf under 20, each with a colour probe.
func synthetic(script: Script, seed_value: int) -> Node2D:
	var player: Node2D=script.new()
	player.name="Synthetic"
	player.set_process(false)
	var tags: Dictionary={}
	var parent: Node=player
	for tag: int in [10,20,30]:
		var node:=Node2D.new()
		node.name="T%d" % tag
		node.set_meta("source_rgba",[255,255,255,255])
		var probe:=DisplayProbe.new()
		probe.name="Probe"
		node.set_meta("source_panel",probe)
		node.add_child(probe)
		parent.add_child(node)
		tags[tag]=node
		parent=node
	var side:=Node2D.new()
	side.name="T40"
	side.set_meta("source_rgba",[200,180,160,255])
	var side_probe:=DisplayProbe.new()
	side_probe.name="Probe"
	side.set_meta("source_panel",side_probe)
	side.add_child(side_probe)
	player.add_child(side)
	tags[40]=side
	var leaf:=Node2D.new()
	leaf.name="Leaf"
	leaf.set_meta("source_display_leaf",true)
	for i: int in range(3):
		var quad:=Sprite2D.new()
		quad.name="Quad%d" % i
		leaf.add_child(quad)
	tags[20].add_child(leaf)
	player.set("_tags",tags)
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var timelines: Array=[]
	for tag: int in [10,20,30,40]:
		var alpha: Array=[]
		var color: Array=[]
		for k: int in range(6):
			alpha.append({"intFrame":{"_type":"IntFrame","frameIndex":k*10+rng.randi_range(0,4),"value":rng.randi_range(0,255),"tween":rng.randf()<0.7,"easingData":{"type":0}}})
			color.append({"colorFrame":{"_type":"ColorFrame","frameIndex":k*10+rng.randi_range(0,4),"color":[255,rng.randi_range(0,255),rng.randi_range(0,255),rng.randi_range(0,255)],"tween":rng.randf()<0.7,"easingData":{"type":0}}})
		if rng.randf()<0.85:timelines.append({"property":"Alpha","actionTag":tag,"_offset":tag+1,"frames":alpha})
		if rng.randf()<0.6:timelines.append({"property":"CColor","actionTag":tag,"_offset":tag+2,"frames":color})
	player.set("source_tree",{"action":{"duration":60,"timeLines":timelines}})
	return player

func play_pair(a: Node2D, b: Node2D, frames: Array, label: String, host_alpha_at: int=-1) -> void:
	var host_a:=Node2D.new()
	var host_b:=Node2D.new()
	host_a.add_child(a)
	host_b.add_child(b)
	root.add_child(host_a)
	root.add_child(host_b)
	a.seek_frame(0)
	b.seek_frame(0)
	var mismatch: int=-1
	for i: int in range(frames.size()):
		if i==host_alpha_at:
			host_a.set_meta("source_display_color",Color8(255,255,255,140))
			host_b.set_meta("source_display_color",Color8(255,255,255,140))
		a.call("_seek_frame",float(frames[i]),false)
		b.call("_seek_frame",float(frames[i]),false)
		if mismatch<0 and not same(a,b):mismatch=i
	check(mismatch<0,"%s: the changed-subtree sync leaves every display value of the whole-scene sync (first mismatch at step %d: %s)" % [label,mismatch,str(samples.get("first_difference",""))])
	host_a.free()
	host_b.free()

func run() -> void:
	var oracle: GDScript=oracle_script()
	var frames: Array=[]
	for f: int in range(0,62):frames.append(f)
	for f: int in [12.5,13.25,59.0,0.0,30.0,61.0]:frames.append(f)
	for seed_value: int in range(12):
		play_pair(synthetic(SCENE,seed_value),synthetic(oracle,seed_value),frames,"synthetic seed %d" % seed_value,30 if seed_value%3==0 else -1)
	# A colour change under an unchanged parent and a parent change in the
	# same frame (both orders) reach the child exactly once each way.
	var probe_scene: Node2D=synthetic(SCENE,99)
	var tags: Dictionary=probe_scene.get("_tags")
	var chain: Array=[]
	for t: Dictionary in probe_scene.get("source_tree").action.timeLines:chain.append(int(t.actionTag))
	samples["synthetic_tracks_seed99"]=chain
	probe_scene.free()
	var source: RefCounted=FX.pack()
	samples["real_pack"]=source!=null
	if source!=null:
		var tree:=NamedTree.new(source)
		var cases: Array=[[FX.MEMBER,FX.CLIP,{"Panel_Fx_Legend":{"visible":true},"Panel_Fx_Common":{"exclude":true},"Panel_Fx_Rare":{"exclude":true},"Panel_Fx_Unique":{"exclude":true},"Panel_Fx_Epic":{"exclude":true},"Panel_Fx_Myth":{"exclude":true}}],[FX.MEMBER,FX.CLIP,{}]]
		var fx_script: Script=FX
		var constants: Dictionary=fx_script.get_script_constant_map()
		if constants.has("CURSE_MEMBER") and source.manifest.get("scenes",{}).has(constants.CURSE_MEMBER):cases.append([constants.CURSE_MEMBER,constants.CURSE_CLIP,{}])
		for case: Array in cases:
			var bound: Dictionary=tree.bind(case[0],"",[],case[2],{})
			var players: Array[Node2D]=[]
			for script: Script in [SCENE,oracle]:
				var p: Node2D=script.new()
				var configured: Dictionary=p.configure_nodes(source,case[0],bound.scope,bound.bindings)
				check(configured.get("ok",false),"%s configures (%s)" % [case[0],str(configured)])
				p.set_process(false)
				players.append(p)
			var clip: Dictionary={}
			for c: Dictionary in players[0].source_tree.get("animationList",[]):
				if c.get("name")==case[1]:clip=c
			var clip_frames: Array=[]
			var start: float=float(clip.get("startIndex",0))
			var end: float=float(clip.get("endIndex",60))
			var at: float=start
			while at<=end:
				clip_frames.append(at)
				at+=1.0
			for f: float in [start+0.5,start+37.25,end-0.75,start]:clip_frames.append(f)
			play_pair(players[0],players[1],clip_frames,"%s (%d scoped nodes)" % [str(case[0]).get_file(),bound.scope.size()])
	print("SOURCE_UI_DISPLAY_SYNC_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"samples":samples}))
	quit(0 if failures.is_empty() else 1)

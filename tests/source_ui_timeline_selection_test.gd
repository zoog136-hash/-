extends SceneTree
## Compile an in-memory selector oracle (Cocos: a frame before the first
## keyframe enters that keyframe); execute actual seek_frame paths.
## No persistent production cache, private source files or Android claims.
const SCENE=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const OLD_SELECTION="""		var selected: Dictionary={}
		for raw: Dictionary in timeline.frames:
			var value: Dictionary=_frame_value(raw)
			if float(value.frameIndex)<=frame_number and (selected.is_empty() or float(value.frameIndex)>=float(selected.frameIndex)): selected=value
		var first_entry: bool=false
		if selected.is_empty():
			# Cocos enters the first keyframe before it (events / inner actions excepted).
			if timeline.property in ["FrameEvent","ActionValue"]: continue
			for raw: Dictionary in timeline.frames:
				var first_value: Dictionary=_frame_value(raw)
				if selected.is_empty() or float(first_value.frameIndex)<float(selected.frameIndex): selected=first_value
			if selected.is_empty(): continue
			first_entry=true
		var following: Dictionary={}
		for raw: Dictionary in timeline.frames:
			var value: Dictionary=_frame_value(raw)
			if not first_entry and float(value.frameIndex)>float(selected.frameIndex) and (following.is_empty() or float(value.frameIndex)<float(following.frameIndex)): following=value
"""
class Pack extends RefCounted:
	var manifest: Dictionary={}
	var manifest_sha256: String=""
	var tree: Dictionary={}
	func scene(_member: String) -> Dictionary:return tree.duplicate(true)

class TexturePack extends RefCounted:
	var textures: Dictionary={}
	var calls: int=0
	func texture(reference: Dictionary, _cocos_pixels: bool=false) -> Texture2D:
		calls+=1
		return textures.get(reference.path)

class DisplayProbe extends Node2D:
	var colors: Array[Color]=[]
	func set_source_display(color: Color) -> void:
		colors.append(color)

var checks: int=0
var failures: Array[String]=[]
var decode_proofs: int=0
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label);printerr("SOURCE_UI_TIMELINE_SELECTION_FAIL ",label)
func _initialize() -> void:run.call_deferred()
func instrument(old: bool) -> GDScript:
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/sprite_scene.gd")
	var begin: int=source.find("\t\tvar selected: Dictionary={}",source.find("func _seek_frame("))
	var end: int=source.find("\t\tvar ratio: float=0.0",begin)
	check(begin>=0 and end>begin,"actual selector source located")
	if old:source=source.left(begin)+OLD_SELECTION+source.substr(end)
	# Count actual union decoder calls in test copies, never a production hook.
	source=source.replace("extends Node2D\n","extends Node2D\nvar _test_decodes: int=0\n")
	var indent: String="\t\t\t" if old else "\t\t\t\t"
	source=source.replace("\n"+indent+"var value: Dictionary=_frame_value(raw)","\n"+indent+"_test_decodes+=1\n"+indent+"var value: Dictionary=_frame_value(raw)")
	# Count all direct union decodes in configure, including a redundant
	# second pass at texture/seek-index setup if it is reintroduced.
	var start:=source.find("func configure(pack:")
	var limit:=source.find("func _validate(",start)
	check(start>0 and limit>start,"actual configuration body located")
	source=source.left(start)+source.substr(start,limit-start).replace("_frame_value(","_count_load(")+source.substr(limit)
	source+="\nvar _load_count: int=0\nfunc _count_load(raw: Dictionary) -> Dictionary:\n\t_load_count+=1\n\treturn _frame_value(raw)\n"
	var script:=GDScript.new();script.source_code=source
	check(script.reload()==OK,"instrumented actual scene compiles")
	return script
func player(script: Script) -> Node2D:
	var result: Node2D=script.new()
	var target:=Node2D.new();target.name="Target";result.add_child(target)
	result.set("_tags",{10:target});result.set_process(false)
	return result
func action(indices: Array, tween: bool) -> Dictionary:
	var positions: Array=[]
	var events: Array=[]
	for i: int in indices.size():
		positions.append({"pointFrame":{"_type":"PointFrame","frameIndex":indices[i],"postion":[float(i*11+7),float(i*3-5)],"tween":tween,"easingData":{"type":0},"_offset":i+100}})
		events.append({"eventFrame":{"_type":"EventFrame","frameIndex":indices[i],"value":"event_%d"%i,"tween":false,"_offset":i+200}})
	return {"action":{"duration":100,"timeLines":[{"property":"Position","actionTag":10,"_offset":1,"frames":positions},{"property":"FrameEvent","actionTag":10,"_offset":2,"frames":events}]}}
func compare(players: Array[Node2D], tree: Dictionary, at: float) -> void:
	var bytes: PackedByteArray=var_to_bytes(tree)
	for p: Node2D in players:
		p.set("source_tree",tree)
		p.get_node("Target").position=Vector2(999,-999)
		if "_test_decodes" in p:p.set("_test_decodes",0)
		p.call("seek_frame",at)
	var oracle: Node2D=players[0]
	for p: Node2D in players.slice(1):
		check(p.get_node("Target").position==oracle.get_node("Target").position,"position/tween predecessor-successor equivalence at %s"%at)
		check(p.get("_entered_frames")==oracle.get("_entered_frames"),"last duplicate event selection equivalence")
		check(p.get("_frame")==oracle.get("_frame"),"requested frame retained")
	check(var_to_bytes(tree)==bytes,"live source remains unchanged")
	var timelines: Array=tree.get("action",{}).get("timeLines",[])
	var expected_old: int=0
	var expected_new: int=0
	for timeline: Dictionary in timelines:
		var selected: bool=false
		for raw: Dictionary in timeline.frames:
			if float(SCENE._frame_value(raw).frameIndex)<=at:selected=true
		expected_new+=timeline.frames.size()
		var first_entry: bool=not selected and not timeline.frames.is_empty() and str(timeline.property) not in ["FrameEvent","ActionValue"]
		expected_old+=timeline.frames.size()*(2 if selected or first_entry else 1)
	check(int(oracle.get("_test_decodes"))==expected_old,"old actual decoder calls")
	check(int(players[1].get("_test_decodes"))==expected_new,"one actual decoder call per live frame")
	decode_proofs+=1
func failures_unchanged() -> void:
	var frames: Array=[]
	var decoded: Array=[]
	for i: int in [5,9,5,2,7,2]:
		var texture: Dictionary={"_type":"TextureFrame","frameIndex":i}
		frames.append({"textureFrame":texture})
		decoded.append(texture)
	for at: int in [-1,2,4,5,6,7,9,10]:
		check(SCENE._texture_key_at(decoded,at,true)==SCENE._texture_key_at(frames,at),"configured texture entry keeps clip tie order %d"%at)
	for malformed: Dictionary in [{},{"pointFrame":{"_type":"PointFrame","frameIndex":0},"scaleFrame":{"_type":"ScaleFrame","frameIndex":0}}]:
		var pack:=Pack.new()
		pack.tree={"nodeTree":{"classname":"Node","options":{"rotationSkew":[0,0]}},"action":{"timeLines":[{"property":"Position","actionTag":10,"frames":[malformed]}]}}
		var p:=SCENE.new();var result: Dictionary=p.configure(pack,"synthetic")
		check(not result.get("ok",false) and result.get("details",[]).has("unsupported_frame_union"),"missing/ambiguous union still rejected before scene commit")
		check(p.source_tree.is_empty() and p.get_child_count()==0,"invalid scene creates no nodes")
		p.free()
	var pack:=Pack.new();pack.tree={"nodeTree":{"classname":"Node","options":{"rotationSkew":[0,0]}},"action":{"timeLines":[{"property":"Unknown","actionTag":10,"frames":[]}]}}
	var p:=SCENE.new();var result: Dictionary=p.configure(pack,"synthetic")
	check(not result.get("ok",false) and result.get("details",[]).has("unsupported_timeline:Unknown"),"unknown property remains rejected")
	p.free()
func ordered_configuration(counted: Script) -> void:
	var times: Array=[]
	for i: int in 64:times.append(float(i>>1))
	var tree: Dictionary=action(times,true)
	var widget: Dictionary={"name":"Indexed","actionTag":10,"rotationSkew":[0.0,0.0],"zOrder":0,"visible":true,"alpha":255,"position":[0,0],"scale":[1,1],"anchorPoint":[0,0],"color":[255,255,255,255],"size":[0,0]}
	tree["nodeTree"]={"classname":"Node","_offset":10,"options":widget,"children":[]}
	var source:=Pack.new()
	source.tree=tree
	var indexed: Node2D=counted.new()
	var scan: Node2D=counted.new()
	var configured: Dictionary=indexed.configure(source,"ordered",true)
	var scan_result: Dictionary=scan.configure(source,"ordered",true)
	check(configured.get("ok",false) and scan_result.get("ok",false),"ordered original shape configures")
	if configured.get("ok",false) and scan_result.get("ok",false):
		check(indexed.get("_load_count")==128,"configure resolves each key once across both ordered tracks")
		check(indexed.get("_indexed_keyframes").size()==2,"both long ordered tracks indexed")
		scan.set("_indexed_keyframes",{})
		for at: float in [-1.0,0.0,0.2,1.0,11.5,31.0,32.0,INF,NAN,0.0]:
			indexed.set("_test_decodes",0)
			scan.set("_test_decodes",0)
			indexed.seek_frame(at)
			scan.seek_frame(at)
			check(indexed.source_nodes[10].position==scan.source_nodes[10].position and indexed.get("_entered_frames")==scan.get("_entered_frames"),"ordered seek matches scan at %s"%at)
			check(is_nan(at) or (indexed.get("_test_decodes")==0 and scan.get("_test_decodes")==128),"indexed seeks skip the original frame union decoding")
		check(var_to_bytes(indexed.source_tree)==var_to_bytes(tree),"the indexed tree still contains the exact authored records")
		indexed.source_tree=action([0,4,8],true)
		check(indexed.get("_indexed_keyframes").is_empty(),"replacing the source tree clears the old track index")
	indexed.free()
	scan.free()
	# An unordered long track keeps the serialized tie order via the scan.
	source.tree=tree.duplicate(true)
	source.tree.action.timeLines[0].frames.reverse()
	var unordered: Node2D=counted.new()
	var unordered_result: Dictionary=unordered.configure(source,"unordered",true)
	check(unordered_result.get("ok",false) and unordered.get("_indexed_keyframes").keys()==[1],"only the ordered track is indexed")
	unordered.free()
	# The deal and its ProjectNodes seek even the short tracks repeatedly.
	source.tree=action([0,1,1,3],true)
	source.tree["nodeTree"]=tree.nodeTree
	for nested: bool in [false,true]:
		var cell: Node2D=counted.new()
		var reference: Node2D=counted.new()
		if nested:cell._project_ancestry.append(SCENE.CARD_DEAL_MEMBER)
		var member: String="card" if nested else SCENE.CARD_DEAL_MEMBER
		if check_ready(cell,reference,source,member):
			for at: float in [-1.0,0.0,0.5,1.0,1.5,3.0,4.0,0.0]:
				cell.seek_frame(at)
				reference.seek_frame(at)
				check(cell.source_nodes[10].position==reference.source_nodes[10].position and cell._entered_frames==reference._entered_frames,"short deal track matches live scan "+str(at))
			check(cell._test_decodes==0 and reference._test_decodes==64,"short deal reuses validated keys")
		cell.free()
		reference.free()

func check_ready(cell: Node2D, reference: Node2D, source: Pack, member: String) -> bool:
	var ready: bool=cell.configure(source,member,true).get("ok",false) and reference.configure(source,"control",true).get("ok",false)
	check(ready and cell._indexed_keyframes.size()==2 and reference._indexed_keyframes.is_empty(),"short tracks scoped to the card deal")
	return ready

## A part its owner never shows: its tracks are skipped, everything else (the
## hidden node's own tracks included) plays as before.
func unshown_part() -> void:
	var skipping: Node2D=SCENE.new()
	var whole: Node2D=SCENE.new()
	for p: Node2D in [skipping,whole]:
		var tags: Dictionary={}
		var shown:=Node2D.new();p.add_child(shown);tags[1]=shown
		var hidden:=Node2D.new();hidden.visible=false;p.add_child(hidden);tags[2]=hidden
		var inside:=Node2D.new();hidden.add_child(inside);tags[3]=inside
		p.set("_tags",tags);p.set_process(false)
		var lines: Array=[]
		for tag: int in [1,2,3]:
			var track: Dictionary=action([0,4,8],true).action.timeLines[0].duplicate(true)
			track.actionTag=tag
			lines.append(track)
		p.source_tree={"action":{"duration":8,"speed":1.0,"timeLines":lines}}
	var parts: Array[Node]=[skipping._tags[2]]
	check(skipping.skip_unshown(parts)==1,"only the track below the hidden node is skipped")
	var before: Vector2=skipping._tags[3].position
	for at: float in [0.0,1.5,4.0,7.0,8.0]:
		skipping.seek_frame(at);whole.seek_frame(at)
		check(skipping._tags[1].position==whole._tags[1].position and skipping._tags[2].position==whole._tags[2].position,"shown tracks are unchanged "+str(at))
	check(skipping._tags[3].position==before and whole._tags[3].position!=before,"the hidden child is left alone")
	parts.clear()
	skipping.skip_unshown(parts);skipping.seek_frame(7.0);whole.seek_frame(7.0)
	check(skipping._tags[3].position==whole._tags[3].position,"without a hidden part everything plays")
	skipping.free();whole.free()

## A track that keeps one value through the playing clip is left out of it.
func still_part() -> void:
	var p: Node2D=SCENE.new()
	var tags: Dictionary={}
	var lines: Array=[]
	for tag: int in [1,2]:
		var node:=Node2D.new();p.add_child(node);tags[tag]=node
		var track: Dictionary=action([0,4,8],true).action.timeLines[0].duplicate(true)
		track.actionTag=tag
		lines.append(track)
	# The second one only moves before the clip starts.
	var keys: Array=lines[1].frames
	for frame: Dictionary in keys.slice(1):SCENE._frame_value(frame).postion=[7.0,7.0]
	p.set("_tags",tags);p.set_process(false)
	p.source_tree={"animationList":[{"name":"Loop","startIndex":4,"endIndex":8},{"name":"All","startIndex":0,"endIndex":8}],"action":{"duration":8,"speed":1.0,"timeLines":lines}}
	p.play("All",true)
	check(p.skip_still()==0,"tracks that move in the clip all play")
	p.play("Loop",true)
	check(p.skip_still()==1 and p._unshown_tracks.has(1),"the still track is left out")
	p.seek_frame(6.0)
	check(tags[2].position==Vector2(7.0,-7.0) and tags[1].position!=Vector2.ZERO,"it keeps its value; the other moves")
	p.free()

func held_texture() -> void:
	var p: Node2D=player(SCENE)
	var target: Node2D=p.get_node("Target")
	var sprite:=Sprite2D.new()
	var origin:=Node2D.new()
	target.add_child(origin)
	origin.add_child(sprite)
	target.set_meta("source_sprite",sprite)
	target.set_meta("source_anchor",[0.25,0.5])
	target.set_meta("source_origin",origin)
	target.set_meta("source_blend","1:771")
	var pack:=TexturePack.new()
	var a: Texture2D=ImageTexture.create_from_image(Image.create(8,4,false,Image.FORMAT_RGBA8))
	var b: Texture2D=ImageTexture.create_from_image(Image.create(12,6,false,Image.FORMAT_RGBA8))
	pack.textures={"a.png":a,"b.png":b}
	p.set("source_pack",pack)
	var frames: Array=[
		{"textureFrame":{"_type":"TextureFrame","frameIndex":0,"textureFile":{"path":"a.png"}}},
		{"textureFrame":{"_type":"TextureFrame","frameIndex":10,"textureFile":{"path":"b.png"}}}]
	var tree: Dictionary={"action":{"duration":20,"timeLines":[{"property":"FileData","actionTag":10,"frames":frames}]}}
	p.set("source_tree",tree)
	for frame: int in 10:p.seek_frame(frame)
	check(pack.calls==1 and sprite.texture==a and sprite.position.y==-4 and origin.position==Vector2(-2,2),
		"a held image uses one lookup and the authored anchor")
	p.call("_seek_frame",10.0,false)
	check(pack.calls==2 and sprite.texture==b and sprite.position.y==-6 and origin.position==Vector2(-3,3),
		"the next authored image still binds with its own geometry")
	sprite.texture=a
	p.seek_frame(11)
	check(pack.calls==3 and sprite.texture==b,"a replaced sprite texture is rebound even within the same source key")
	p.seek_frame(0)
	check(pack.calls==4 and sprite.texture==a,"a backwards seek binds the original earlier texture")
	p.set("source_tree",tree.duplicate(true))
	p.seek_frame(0)
	check(pack.calls==5 and sprite.texture==a,"replacing the source tree clears the held frame binding")
	p.free()

func tint_playback() -> void:
	var p: Node2D=player(SCENE)
	var parent: Node2D=p.get_node("Target")
	parent.set_meta("source_rgba",[255,255,255,255])
	var child:=DisplayProbe.new()
	child.set_meta("source_rgba",[255,127,63,127])
	child.set_meta("source_panel",child)
	parent.add_child(child)
	var frames: Array=[
		{"intFrame":{"_type":"IntFrame","frameIndex":0,"value":255}},
		{"intFrame":{"_type":"IntFrame","frameIndex":10,"value":128}}]
	p.set("source_tree",{"action":{"duration":20,"timeLines":[{"property":"Alpha","actionTag":10,"frames":frames}]}})
	p.seek_frame(0)
	p.call("_seek_frame",1.0,false)
	check(child.colors.size()==1 and child.colors[0]==Color8(255,127,63,127),
		"a held display color needs no second widget update")
	p.call("_seek_frame",10.0,false)
	check(child.colors.size()==2 and child.colors[1]==Color8(255,127,63,63),
		"a parent's alpha change reaches an otherwise unchanged child during playback")
	p.seek_frame(10)
	check(child.colors.size()==3 and child.colors[2]==child.colors[1],"an explicit seek still rebinds the same display color")
	var host:=Node2D.new()
	host.set_meta("source_display_color",Color8(255,255,255,128))
	host.add_child(p)
	p.call("_seek_frame",10.0,false)
	check(child.colors.size()==4 and child.colors[3]==Color8(255,127,63,31),
		"an inherited display change crosses the scene boundary without a local key change")
	host.free()

func run() -> void:
	var old:=instrument(true)
	var counted:=instrument(false)
	var players: Array[Node2D]=[player(old),player(counted),player(SCENE)]
	var patterns: Array=[[],[0],[3,0,3,-2,8,8,1],[1,1,1,1],[-2.5,0.25,0.25,4.75]]
	var dense: Array=[]
	for i: int in 64:dense.append(float((i*37)%17)-8.0)
	patterns.append(dense)
	for indices: Array in patterns:
		for tween: bool in [false,true]:
			var tree: Dictionary=action(indices,tween)
			for at: float in [-10.0,-2.5,-2.0,-0.25,0.0,0.125,0.25,0.5,1.0,2.0,3.0,3.5,4.75,8.0,10.0,100.0]:compare(players,tree,at)
	var mutable: Dictionary=action([0,4,8],true)
	compare(players,mutable,2)
	mutable.action.timeLines[0].frames[0].pointFrame.postion=[70.0,30.0]
	mutable.action.timeLines[0].frames[1].pointFrame.frameIndex=1.5
	mutable.action.timeLines[1].frames.reverse()
	compare(players,mutable,2)
	# Missing tags skip their tracks; an absent action leaves visible state alone.
	for p: Node2D in players:p.set("_tags",{})
	compare(players,action([0,4],true),1)
	compare(players,{},1)
	for p: Node2D in players:p.free()
	ordered_configuration(counted)
	held_texture()
	unshown_part()
	still_part()
	tint_playback()
	failures_unchanged()
	print("SOURCE_UI_TIMELINE_SELECTION_RESULT "+JSON.stringify({"checks":checks,"failures":failures,"decode_comparisons":decode_proofs,"synthetic_only":true}))
	quit(0 if failures.is_empty() else 1)

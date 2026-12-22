extends "res://tests/reference_sp2_load_memo_test.gd"
## A floor drop effect is shown again and again. Its views share one validated
## read-only bank (original_source_preview.gd share_effect_bank), as NPC bodies
## do, instead of rebuilding it from the original files at every drop. The
## picture must be the one an unshared view draws, frame by frame, and every
## changed file is still refused. Synthetic bank; with --source523-pack also
## the original effect of every item grade.
const PREPARED=preload("res://scripts/resources/reference_sp2_prepared_bank.gd")
const PREVIEW=preload("res://scripts/animation/original_source_preview.gd")
const EFFECT=preload("res://scripts/loot/current523_ground_drop_effect.gd")
const SOURCE=preload("res://scripts/resources/current523_source_bank.gd")
const ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const DROP: Dictionary={"drop":3}
const LOOP: Dictionary={"drop":true}

func view(path: String, sha: String, sprite: int, share: bool, mode: String="") -> Node2D:
	var made:=PREVIEW.new()
	made.playback_mode_override=mode
	made.share_effect_bank=share
	root.add_child(made)
	check(made._configure_reference_bank(path,sha,sprite,DROP,LOOP,"drop","overlay"),"effect view configures: "+str(made.reference_bank_status.get("error","")))
	return made

func same_picture(left: Node2D, right: Node2D, label: String, steps: int) -> void:
	check(var_to_bytes(left._playback_tracks)==var_to_bytes(right._playback_tracks),label+": same tracks and timing")
	check(left.get_child_count()==right.get_child_count() and left._layers.size()==right._layers.size(),label+": same nodes")
	var moved: Dictionary={}
	for step: int in steps:
		var ok: bool=left.advance_reference_source(1.0/30.0,"drop",0) and right.advance_reference_source(1.0/30.0,"drop",0)
		var equal: bool=ok and left.last_source_frame==right.last_source_frame and left.get_child_count()==right.get_child_count()
		moved[left.last_source_frame]=true
		for index: int in left.get_child_count() if equal else 0:
			var a: Node=left.get_child(index)
			var b: Node=right.get_child(index)
			if not a is Sprite2D or not b is Sprite2D:
				equal=equal and a.get_class()==b.get_class()
				continue
			equal=equal and a.visible==b.visible and a.position==b.position and a.offset==b.offset and a.modulate==b.modulate and a.z_index==b.z_index
			equal=equal and (a.material==null)==(b.material==null)
			if equal and a.material is CanvasItemMaterial: equal=b.material is CanvasItemMaterial and a.material.blend_mode==b.material.blend_mode
			if equal and a.visible and a.texture!=null: equal=b.texture!=null and a.texture.get_image().get_data()==b.texture.get_image().get_data()
		if not equal:
			check(false,label+": step %d draws the same picture" % step)
			return
	check(moved.size()>1,label+": every step draws the same picture (%d source frames)" % moved.size())

func synthetic() -> void:
	var directory: String="user://drop_effect_shared_%d" % OS.get_process_id()
	var data: Dictionary=fixture(directory)
	PREPARED.clear()
	var alone: Node2D=view(data.path,data.sha,ACTOR,false)
	check(alone._reference_bank._prepared_snapshot==null and PREPARED.size()==0,"other overlays keep their own bank")
	var first: Node2D=view(data.path,data.sha,ACTOR,true)
	HITCH._counters.clear()
	var second: Node2D=view(data.path,data.sha,ACTOR,true)
	check(HITCH._counters.get("sp2.prepared_hit")==1 and not HITCH._counters.has("sp2.layer_validate"),"the next drop builds nothing")
	check(is_same(first._record,second._record) and not is_same(first._playback_tracks.drop,second._playback_tracks.drop) and not is_same(first._layers[0],second._layers[0]),"one record, own playback and nodes")
	same_picture(alone,second,"shared effect",40)
	check(first._clock==0.0,"another drop's clock does not move")
	first.free()
	check(second.advance_reference_source(0.1,"drop",0),"picking one item up leaves the other's effect")
	second.free()
	var later: Node2D=view(data.path,data.sha,ACTOR,true)
	check(HITCH._counters.get("sp2.prepared_hit")==2,"a drop after the last one was picked up builds nothing")
	later.free()
	# Changed originals are refused although the effect was shown before.
	var raw: PackedByteArray=FileAccess.get_file_as_bytes(data.raw)
	write_bytes(data.raw,raw+PackedByteArray([0]))
	var changed:=PREVIEW.new()
	changed.share_effect_bank=true
	check(not changed._configure_reference_bank(data.path,data.sha,ACTOR,DROP,LOOP,"drop","overlay"),"a changed original file is refused")
	changed.free()
	write_bytes(data.raw,raw)
	alone.free()
	# Drops keep their own places: no monster kind is pushed out.
	PREPARED.clear()
	for index: int in PREPARED.RECENT_KEEP: PREPARED.remember("npc%d" % index,PREPARED.new())
	for index: int in PREPARED.EFFECT_KEEP+4:
		var value:=PREPARED.new()
		value.effect=true
		PREPARED.remember("drop%d" % index,value)
	check(range(PREPARED.RECENT_KEEP).all(func(index: int) -> bool: return PREPARED.lookup("npc%d" % index)!=null),"every recent monster kind stays")
	check(PREPARED.size()==PREPARED.RECENT_KEEP+PREPARED.EFFECT_KEEP and PREPARED.lookup("drop0")==null and PREPARED.lookup("drop%d" % (PREPARED.EFFECT_KEEP+3))!=null,"kept effects are bounded, oldest first")
	PREPARED.erase("drop%d" % (PREPARED.EFFECT_KEEP+3))
	check(PREPARED.lookup("drop%d" % (PREPARED.EFFECT_KEEP+3))==null,"a refused effect is not kept")
	PREPARED.release_recent()
	check(PREPARED.size()==0,"and all of it is released together")

func original() -> bool:
	if not PRESENCE.definitions(): return false
	var supplied: Dictionary=SOURCE.options({})
	if not check_ok(supplied.get("ok",false),"the original bank is installed"): return true
	var path: String=str(supplied.options.manifest_path)
	var sha: String=str(supplied.options.manifest_sha256)
	var seen: Dictionary={}
	for grade: Dictionary in ROWS.rows("Grade"):
		var sprite: int=int(grade.get("DropItemEffectSpriteID",0))
		if sprite<=0 or seen.has(sprite): continue
		seen[sprite]=true
		var alone: Node2D=view(path,sha,sprite,false)
		view(path,sha,sprite,true).free()
		HITCH._counters.clear()
		var shown: Node2D=view(path,sha,sprite,true)
		check(HITCH._counters.get("sp2.prepared_hit")==1,"original effect %d is reused" % sprite)
		same_picture(alone,shown,"original effect %d" % sprite,60)
		alone.free();shown.free()
		var drops: Array=[EFFECT.new(),EFFECT.new()]
		for drop: Node2D in drops:
			root.add_child(drop)
			check(drop.configure({"ID":999999001,"GradeID":grade.ID}) and drop.status.status=="playing_original" and int(drop.status.sprite_id)==sprite,"a dropped item of grade %s shows it" % grade.ID)
		check(is_same(drops[0].visual._record,drops[1].visual._record),"two drops of one grade share its bank")
		for drop: Node2D in drops: drop.free()
	check(seen.size()==5,"every original grade effect was compared: %s" % [seen.keys()])
	return true

func check_ok(value: bool, label: String) -> bool:
	check(value,label)
	return value

func run() -> void:
	synthetic()
	var ran: bool=original()
	print("DROP_EFFECT_SHARED_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},ran,"original drop effects of every grade")))
	quit(0 if failures.is_empty() else 1)

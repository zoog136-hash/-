extends SceneTree
## The original blessed-item glint (source_item_bless_fx): ItemBlessCode 2
## picks it, the item's Grade.ColorID ColorTable name picks the panel of
## Fx_Item_Bless.csb, and with the installed complete 523 UI (the selected
## --source523-pack) every panel builds and plays Fx_Bless_Loop showing only
## its own panel. A slot icon gets one glint, swaps it on a grade change and
## drops it when the item is not blessed.
##   godot --headless --path <repo> --script res://tests/source_item_bless_fx_test.gd -- --source523-pack=<pack>
const FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const GRADE=preload("res://scripts/loot/current523_item_grade.gd")
var checks: int=0
var failures: Array[String]=[]
var samples: Dictionary={}

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SOURCE_ITEM_BLESS_FX_FAIL: "+label)
	return ok

func _initialize() -> void:_run.call_deferred()

func _run() -> void:
	check(FX.blessed({"source_bless_raw":2}) and not FX.blessed({"source_bless_raw":1}) and not FX.blessed({"source_bless_raw":3}),"ItemBlessCode 2 is the blessed state")
	check(FX.cursed({"source_bless_raw":3}) and not FX.cursed({"source_bless_raw":2}) and FX.cursed({"bless_state":"저주"}) and not FX.cursed({}),"ItemBlessCode 3 is the cursed state")
	check(FX.wanted({"source_grade_id":4,"source_bless_raw":3})==FX.CURSE and FX.wanted({"source_grade_id":52,"source_bless_raw":3})==FX.CURSE,"every cursed item shows the curse smoke, whatever its grade")
	check(FX.wanted({"source_grade_id":4,"source_bless_raw":1})=="","an ordinary item shows neither")
	# A worn or loaded item: the catalog row says 1, the owned item is blessed.
	check(FX.blessed({"source_bless_raw":1,"bless_state":"blessed"}) and not FX.blessed({"source_bless_raw":1,"bless_state":"normal"}),"the owned item's bless state counts over the catalog row's")
	# 138633 is named "축복받은 …" but is ItemBlessCode 1.
	var named: Dictionary={"name":"축복받은 상자 · 원본#138633","source_grade_id":42,"source_bless_raw":1}
	check(FX.wanted(named)=="" and FX.wanted(FX.owned_record(named,{"9":{"name":named.name,"bless_state":"normal","record":named}},"9"))=="","an item only named 축복받은 has no glint")
	named["bless_state"]="blessed"
	check(FX.blessed(named),"the same item in the blessed state is blessed")
	check(FX.blessed({"source_bless_raw":1,"blessed":true}) and not FX.blessed({"source_bless_raw":1,"blessed":false}),"the blessed flag counts")
	var plain: Dictionary={"source_grade_id":4,"source_bless_raw":1,"bless_state":"normal"}
	var owned: Dictionary={"7":{"name":"x","bless_state":"blessed","record":{"source_bless_raw":2}},"8":{"name":"x","bless_state":"normal","record":{"source_bless_raw":1}}}
	check(FX.blessed(FX.owned_record(plain,owned,"7")) and not FX.blessed(FX.owned_record(plain,owned,"8")) and not FX.blessed(FX.owned_record(plain,owned,"")) and not FX.blessed(plain),"a worn slot shows its owned item's present state; the record itself is not written")
	check(FX.blessed({"bless_state":"blessed"}) and FX.blessed({"bless_state":"축복"}) and not FX.blessed({"bless_state":"cursed"}) and not FX.blessed({}),"legacy bless labels")
	samples["grades"]=GRADE.grade_id({"source_grade_id":4})==4
	if samples.grades:
		var expected: Dictionary={1:"Panel_Fx_Common",2:"Panel_Fx_Rare",3:"Panel_Fx_Unique",4:"Panel_Fx_Legend",5:"Panel_Fx_Epic",32:"Panel_Fx_Myth",42:"Panel_Fx_Common",52:"Panel_Fx_Common"}
		for id: int in expected:
			check(FX.panel_for({"source_grade_id":id})==expected[id],"grade %d -> %s (got %s)" % [id,expected[id],FX.panel_for({"source_grade_id":id})])
		check(FX.wanted(named)=="Panel_Fx_Common","a blessed 특수 item shows the authored panel")
		check(FX.wanted({"source_grade_id":4,"source_bless_raw":2})=="Panel_Fx_Legend","a blessed hero item glints red")
		check(FX.wanted({"source_grade_id":5,"source_bless_raw":1})=="","an ordinary legend item has no bless glint")
	var pack: RefCounted=FX.pack()
	samples["real_pack"]=pack!=null
	if pack!=null:
		for panel: String in FX.PANELS:
			var built: Dictionary=FX.build(panel)
			if not check(built.get("ok",false),"%s builds (%s)" % [panel,str(built.get("code",""))]):continue
			var scene: Node2D=built.scene
			root.add_child(scene)
			check(scene.playback_status().get("clip","")==FX.CLIP or str(scene.playback_status()).contains(FX.CLIP),"%s plays %s (%s)" % [panel,FX.CLIP,str(scene.playback_status())])
			var shown: Array[String]=[]
			for node: Node in scene.find_children("Panel_Fx_*","",true,false):
				if node is CanvasItem and (node as CanvasItem).visible:shown.append(String(node.name))
			if shown.is_empty():shown=_shown_by_meta(scene)
			samples[panel]=shown
			for i: int in range(5):await process_frame
			var kept: Array[String]=[]
			for name: String in FX.PANELS:
				if scene.find_child(name,true,false)!=null:kept.append(name)
			check(kept==[panel],"%s keeps only its own panel (%s)" % [panel,str(kept)])
			check(scene._tags.size()==6,"%s animates only its own 6 tagged nodes (%d of 36)" % [panel,scene._tags.size()])
			var emitters: int=0
			for node: Node in scene.find_children("*","",true,false):
				if node.has_meta("source_particle"):emitters+=1
			check(emitters==2,"%s runs only its two original emitters (%d)" % [panel,emitters])
			scene.queue_free()
		var curse: Dictionary=FX.build(FX.CURSE)
		if check(curse.get("ok",false),"the curse smoke builds (%s)" % str(curse.get("code",""))):
			var smoke: Node2D=curse.scene
			root.add_child(smoke)
			check(str(smoke.playback_status()).contains(FX.CURSE_CLIP),"the curse smoke plays %s (%s)" % [FX.CURSE_CLIP,str(smoke.playback_status())])
			samples["curse_member"]=str(smoke.get("source_member"))
			check(str(smoke.get("source_member"))==FX.CURSE_MEMBER,"the curse smoke is the original Fx_Item_Curse scene")
			for i: int in range(5):await process_frame
			smoke.queue_free()
		var holder:=Node2D.new()
		var icon:=Node2D.new()
		icon.position=Vector2(10,20)
		holder.add_child(icon)
		root.add_child(holder)
		check(FX.apply(icon,{"source_grade_id":4,"source_bless_raw":2})=="Panel_Fx_Legend" and holder.get_node_or_null(FX.NODE_NAME)!=null,"a blessed slot gets the glint")
		var first: Node=holder.get_node(FX.NODE_NAME)
		check(first.position==Vector2(10,20),"the centred panel sits on the centred icon")
		FX.apply(icon,{"source_grade_id":4,"source_bless_raw":2})
		check(holder.get_node(FX.NODE_NAME)==first,"an unchanged slot keeps its glint")
		FX.apply(icon,{"source_grade_id":32,"source_bless_raw":2})
		var swapped: Node=holder.get_node_or_null(FX.NODE_NAME)
		check(swapped!=null and swapped!=first and str(swapped.get_meta("panel"))=="Panel_Fx_Myth","a grade change swaps the panel")
		FX.apply(icon,{"source_grade_id":32,"source_bless_raw":3})
		var cursed_node: Node=holder.get_node_or_null(FX.NODE_NAME)
		check(cursed_node!=null and cursed_node!=swapped and str(cursed_node.get_meta("panel"))==FX.CURSE and (cursed_node as Node2D).position==Vector2(10,20),"a cursed item swaps to the curse smoke on the icon")
		FX.apply(icon,{"source_grade_id":32,"source_bless_raw":1})
		check(holder.get_node_or_null(FX.NODE_NAME)==null,"an unblessed item loses the glint")
		holder.queue_free()
	await process_frame
	print("SOURCE_ITEM_BLESS_FX_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"samples":samples},pack!=null,"original Fx_Item_Bless panels")))
	quit(0 if failures.is_empty() else 1)

func _shown_by_meta(scene: Node) -> Array[String]:
	var shown: Array[String]=[]
	for node: Node in scene.find_children("*","CanvasItem",true,false):
		var name: String=str(node.get_meta("source_name","")) if node.has_meta("source_name") else String(node.name)
		if name.begins_with("Panel_Fx_") and (node as CanvasItem).visible:shown.append(name)
	return shown

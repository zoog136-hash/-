extends SceneTree
## source_layout_facts answers what a window binder asks of a pack scene: the
## same answers as walking the record, one decode per member of a pinned pack,
## a fresh read for any other pack. A slot's icon contract and a moving icon's
## head are read once too, and a prepared icon's record is decoded once.
const Facts=preload("res://scripts/ui/original_ui/source_layout_facts.gd")
const CardWindow=preload("res://scripts/ui/original_ui/source_main_change_window.gd")
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const BagView=preload("res://scripts/ui/original_ui/source_main_inventory_view.gd")
const Icons=preload("res://scripts/ui/source523_original_ui_icons.gd")
const M="UI/fixture/Window.csb"
var checks: int=0
var failures: Array[String]=[]

class Pack extends RefCounted:
	var manifest_sha256: String="a".repeat(64)
	var manifest: Dictionary={"externally_bound_texture_nodes":{M:[40]}}
	var bytes: PackedByteArray
	var reads: int=0
	var broken: bool=false
	func scene(_member: String) -> Dictionary:
		reads+=1
		if broken:return {}
		return bytes_to_var(bytes)
	func layout_source(_member: String) -> Dictionary:return {}

static func node(offset: int, kind: String, touch: bool, children: Array=[]) -> Dictionary:
	return {"_offset":offset,"classname":kind,"children":children,"options":{"text":"t%d" % offset,"blendFunc":{"src":1,"dst":771},
		"widgetOptions":{"name":"n%d" % offset,"touchEnabled":touch,"position":[1,2],"size":[3,4],"anchorPoint":[0,0]}}}

static func fixture(extra: int=0) -> Pack:
	var pack:=Pack.new()
	var rows: Array=[node(10,"Panel",true,[node(11,"Text",false),node(12,"Text",true),node(13,"Button",true,[node(14,"TextBMFont",false)])]),
		node(20,"ProjectNode",true,[node(21,"Text",false)]),node(30,"Node",false,[node(31,"Panel",true),node(40,"Sprite",false)])]
	for i: int in extra:rows.append(node(100+i,"Text",false))
	pack.bytes=var_to_bytes({"_source_sha256":"b".repeat(64),"animationList":[{"name":"normal"},{"name":"On"}],"nodeTree":node(1,"Node",false,rows)})
	return pack

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SOURCE_LAYOUT_FACTS_FAIL: ",label)

func _initialize() -> void:_run.call_deferred()

func walked(pack: Pack, roots: Array[int], bindings: Dictionary) -> Array:
	var tree: Dictionary=bytes_to_var(pack.bytes).nodeTree
	var scope: Array[int]=[]
	for offset: int in roots:CardWindow._collect(Scene._node_at_offset(tree,offset),scope)
	var bound: Dictionary=bindings.duplicate(true)
	for offset: int in scope:CardWindow._consume_subtree(Scene._node_at_offset(tree,offset),bound,scope)
	return [scope,bound]

func asked(pack: Pack, roots: Array[int], bindings: Dictionary) -> Array:
	var reads: Dictionary={}
	var scope: Array[int]=Facts.subtree(pack,M,roots,reads)
	var bound: Dictionary=bindings.duplicate(true)
	Facts.complete_bindings(pack,M,scope,bound,reads)
	return [scope,bound]

func _run() -> void:
	var pack:=fixture()
	var given: Dictionary={12:{"input":1},13:{"role":"button"},31:{"visible":true}}
	var questions: Array=[[10],[13,10],[20,30],[1],[999],[31,31]]
	for roots: Array in questions:
		var typed: Array[int]=[]
		typed.assign(roots)
		check(asked(pack,typed,given)==walked(pack,typed,given),"roots %s: the answer of walking the record" % str(roots))
	check(Facts.node(pack,M,13).options==node(13,"Button",true).options and not Facts.node(pack,M,13).has("children"),"one node's own record")
	check(Facts.node(pack,M,999).is_empty(),"an absent node has none")
	pack.reads=0
	for roots: Array in questions:
		var typed: Array[int]=[]
		typed.assign(roots)
		asked(pack,typed,given)
	Facts.node(pack,M,13)
	check(pack.reads==0,"a pinned pack is not decoded again: %d" % pack.reads)
	Facts.subtree(pack,M,[10]).append(5)
	check(not Facts.subtree(pack,M,[10]).has(5),"a caller's list is its own")
	var other:=fixture(1)
	check(Facts.subtree(other,M,[1]).has(100) and not Facts.subtree(pack,M,[1]).has(100),"another pack has its own answers")
	var loose:=fixture()
	loose.manifest_sha256=""
	Facts.subtree(loose,M,[1])
	loose.bytes=fixture(2).bytes
	check(Facts.subtree(loose,M,[1]).has(101),"a pack without a pin is read again")
	# A failed read is no answer: the next question reads the record again.
	for ask: Callable in [func(from: Pack) -> Variant:return Facts.node(from,M,13),func(from: Pack) -> Variant:return Facts.subtree(from,M,[10] as Array[int]),
			func(from: Pack) -> Variant:
				var bound: Dictionary={}
				Facts.complete_bindings(from,M,[10,11] as Array[int],bound)
				return bound]:
		var failing:=fixture()
		failing.broken=true
		check(ask.call(failing).is_empty(),"a failed read has no answer")
		failing.broken=false
		check(ask.call(failing)==ask.call(fixture()) and not ask.call(failing).is_empty(),"and it is not kept: "+str(ask.call(failing)))
	# The bag asks its list's height outside a stage too (a small bag grew).
	var view:=BagView.new()
	var bag_pack:=fixture()
	view._pack=bag_pack
	view._view_height()
	check(bag_pack.reads==1 and not view._stage_reads,"the height read outside a stage leaves no record in the view")
	view=null
	# The slot contract of a picture, and the head of a moving icon.
	pack.reads=0
	var first: Dictionary=Scene._kept_slot_contract(pack,M,40)
	first.original_widget_options.position[0]=99
	var second: Dictionary=Scene._kept_slot_contract(pack,M,40)
	check(second.get("ok",false) and second.original_widget_options.position==[1,2] and pack.reads==1,"a slot's contract is read once: %d" % pack.reads)
	for i: int in 2:check(not Scene._kept_slot_contract(pack,M,41).get("ok",true),"a node that is no icon slot is refused")
	check(not Scene._kept_slot_contract(null,M,40).get("ok",true),"no pack, no contract")
	pack.reads=0
	for i: int in 3:check(Icons._scene_head(pack,M).clips==["normal","On"] and Icons._scene_head(pack,M).sha=="b".repeat(64),"a moving icon's clips and hash")
	check(pack.reads==1,"are read once: %d" % pack.reads)
	# A record handed to the renderer is used once and not decoded again.
	var scene:=Scene.new()
	scene._handed_record={"nodeTree":{}}
	pack.reads=0
	scene.configure(pack,M)
	check(pack.reads==0 and scene._handed_record.is_empty(),"the handed record is taken instead of a read")
	scene.free()
	# The list shows the rows with a pixel in view: 425 high, a row every 146.
	for row: Array in [[0.0,Vector2i(0,9)],[-15.0,Vector2i(0,12)],[-149.0,Vector2i(0,12)],[-151.0,Vector2i(3,12)],[-10000.0,Vector2i(150,150)]]:
		check(CardWindow.shown_card_range(150,row[0],150.0)==row[1],"rows in view at %s: %s" % [str(row[0]),str(CardWindow.shown_card_range(150,row[0],150.0))])
	for scroll: int in range(0,4000,7):
		var shown: Vector2i=CardWindow.shown_card_range(150,-scroll,150.0)
		var all: Vector2i=CardWindow.visible_card_range(150,-scroll,150.0)
		for index: int in range(0,150,3):
			var top: float=float(index/3)*146.0
			var visible: bool=top<float(scroll)+425.0 and top+150.0>float(scroll)
			if visible!=(index>=shown.x and index<shown.y) or (visible and (index<all.x or index>=all.y)):
				check(false,"scroll %d row %d" % [scroll,index/3])
	check(CardWindow.shown_card_range(0,0.0,150.0)==Vector2i.ZERO,"an empty list shows none")
	print("SOURCE_LAYOUT_FACTS_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

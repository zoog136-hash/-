extends SceneTree
## 각성 카드 look on the original Change_Card_A cells (user report
## 2026-12-05 "카드 보기에서 각성카드들 각성이펙트가 안보여 ... 카드컬렉션에서
## 구분이 안돼 원본참조"): the card view lists an awakened card (the existing
## option awakening owner) with its prefab's own Panel_Fx and the
## Change_Card_A_Amount Sp_Awaken mark; a collection's IsAwaken member gets
## the same look and its tap names its deck; a pack without those nodes or
## textures leaves the card plain (no fallback art).
## Without arguments the private pack is replaced by a minimal in-memory
## tree (geometry from data/ui/base508_card_layout.json). Add
## -- --pack=<original main UI pack directory> to also resolve the real nodes.
const MARK=preload("res://scripts/ui/original_ui/source_main_card_awaken_mark.gd")
const PAGE=preload("res://scripts/ui/original_ui/source_main_change_page.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_change_window.gd")
var checks: int=0
var failures: Array[String]=[]

class FakePack extends RefCounted:
	var manifest: Dictionary={"scenes":{}}
	var missing: Array=[]
	var trees: Dictionary={}
	func scene(member: String) -> Dictionary:
		return {"nodeTree":trees.get(member,{})}
	func texture(reference: Dictionary, _cocos: bool=false) -> Texture2D:
		var path: String=str(reference.get("path",""))
		if path.is_empty() or path in missing:return null
		return PlaceholderTexture2D.new()

class Collection extends "res://scripts/ui/original_ui/source_main_card_collection_window.gd":
	var rows_seen: Array=[]
	var made: Array[Node2D]=[]
	var marked: Array[String]=[]
	var records: Dictionary={}
	func _lookup() -> Dictionary:
		return records
	func _fill_list(_root: Node2D, _out: Dictionary, _suffix: String, rows: Array, _gap: float=NAN, _horizontal: bool=false, _columns: int=1, _scroll_key: String="") -> Dictionary:
		rows_seen=rows
		var scenes: Array[Node2D]=[]
		var outs: Array[Dictionary]=[]
		for row: Variant in rows:
			var scene:=Node2D.new()
			made.append(scene)
			scenes.append(scene)
			outs.append({})
		return {"ok":true,"scenes":scenes,"outs":outs}
	func _card_picture(_scene: Node2D, _out: Dictionary, _record: Dictionary) -> bool:
		return false
	func _card_awaken_mark(scene: Node2D, card: Dictionary) -> bool:
		if not bool(card.get("awakened",false)):return false
		marked.append(str(card.record.get("name","")))
		return scene!=null

class FakeAwakening extends RefCounted:
	var awakened: Dictionary={}
	func is_awakened(category: String, identity: Variant) -> bool:
		return awakened.has(category+":"+str(identity))

class FakeWorld extends Node:
	var option_awakening: FakeAwakening=FakeAwakening.new()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_CARD_AWAKEN_MARK_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_layout_contract()
	_panel_scope()
	_card_rows()
	_collection_members()
	_window_state()
	_wiring()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pack="):_original(arg.trim_prefix("--pack="))
	print("ORIGINAL_UI_CARD_AWAKEN_MARK_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

## The constants are the inspected original CSB nodes, not guesses.
func _layout_contract() -> void:
	var layout: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/ui/base508_card_layout.json"))
	var screens: Dictionary=layout.screens
	for member: String in MARK.PANEL_FX:
		var found: Dictionary={}
		for node: Dictionary in screens.get(member,[]):
			if int(node.table_offset)==int(MARK.PANEL_FX[member]):found=node
		check(found.get("name")=="Panel_Fx" and found.get("classname")=="Panel" and found.get("visible")==false,"%s Panel_Fx is the hidden authored panel at %d" % [member,int(MARK.PANEL_FX[member])])
	var paths: Array[String]=[]
	for member: String in PAGE.GRADE_MEMBERS.values():
		check(MARK.PANEL_FX.has(member),"every card prefab has its Panel_Fx offset: "+member)
		if not member.ends_with("Common.csb") and not member.ends_with("Rare.csb"):
			for node: Dictionary in screens[member]:
				for reference: Dictionary in node.get("resources",[]):paths.append(str(reference.path))
	check(paths.has("Fx_Seet_CardBorder_White_00.png") and paths.has("Fx_Simbol_01.png"),"the awakened border light is the prefab's own CardBorder sheet")
	var amount: Dictionary={}
	for node: Dictionary in screens["UI/Change/Change_Card_A_Amount.csb"]:amount[int(node.table_offset)]=node
	check(amount.get(MARK.AWAKEN_MARK,{}).get("name")=="Sp_Awaken" and amount[MARK.AWAKEN_MARK].resources[0].path=="Com_Icn_Awaken.png" and amount[MARK.AWAKEN_MARK].visible==false,"Sp_Awaken is the hidden Com_Icn_Awaken mark")
	check(amount.get(MARK.AMOUNT_PANEL,{}).get("name")=="Panel" and amount[MARK.AMOUNT_PANEL].position==[62.0,71.0],"the Amount panel sits at its bottom-left corner")
	check(MARK.AMOUNT_ALIGN==Vector2(-62,71),"the mark is aligned onto the centred Change_Card_A cell")
	for grade: String in ["일반","고급","희귀"]:check(not MARK.shows(grade),grade+" cards cannot be awakened")
	for grade: String in ["영웅","전설","신화","유일"]:check(MARK.shows(grade),grade+" cards show the awakened look")

func _fake_pack() -> FakePack:
	var pack:=FakePack.new()
	var member: String="UI/Change/Change_Card_A_Legend.csb"
	var sprite: Callable=func(offset: int, name: String, path: String) -> Dictionary:
		return {"_offset":offset,"classname":"Sprite","options":{"nodeOptions":{"name":name},"fileNameData":{"path":path,"plistFile":"UI_Resource/Atlas_Z_Fx_Seet_CardBorder_White.plist","resourceType":1}},"children":[]}
	var fx: Dictionary={"_offset":3528,"classname":"Panel","options":{"widgetOptions":{"name":"Panel_Fx","visible":false}},"children":[
		sprite.call(4808,"Fx_Border_Glow","Fx_Simbol_01.png"),sprite.call(4404,"Fx_Border_Seet","Fx_Seet_CardBorder_White_00.png"),
		{"_offset":3584,"classname":"Panel","options":{"widgetOptions":{"name":"Panel"}},"children":[sprite.call(3632,"Fx_Border_Seet","Fx_Seet_CardBorder_White_00.png")]}]}
	pack.trees[member]={"_offset":272,"children":[{"_offset":320,"classname":"Panel","options":{"widgetOptions":{"name":"Panel_Root"}},"children":[fx]}]}
	pack.manifest.scenes[member]={}
	return pack

func _panel_scope() -> void:
	var member: String="UI/Change/Change_Card_A_Legend.csb"
	var pack: FakePack=_fake_pack()
	var scope: Array[int]=MARK.panel_fx_scope(pack,member)
	check(scope==[3528,4808,4404,3584,3632],"Panel_Fx mounts with its whole authored subtree: "+str(scope))
	check(MARK.panel_fx_scope(null,member).is_empty() and MARK.panel_fx_scope(pack,"UI/Change/Change_Card_A_Epic.csb").is_empty(),"no pack or no prefab scene: no effect")
	pack.missing=["Fx_Seet_CardBorder_White_00.png"]
	check(MARK.panel_fx_scope(pack,member).is_empty(),"a missing border sheet leaves the card plain instead of failing it")
	pack.missing=[]
	pack.trees[member].children[0].children[0].options.widgetOptions.name="Other"
	check(MARK.panel_fx_scope(pack,member).is_empty(),"a pack whose node at the offset is not Panel_Fx is not used")
	check(MARK.mark(null)==null and MARK.mark(pack)==null,"no Change_Card_A_Amount scene: no mark")
	pack.manifest.scenes[MARK.AMOUNT]={}
	pack.trees[MARK.AMOUNT]={"_offset":140,"children":[{"_offset":188,"classname":"Panel","options":{"widgetOptions":{"name":"Panel"}},"children":[
		{"_offset":3624,"classname":"Sprite","options":{"nodeOptions":{"name":"Sp_Awaken"},"fileNameData":{"path":"Com_Icn_Awaken.png","plistFile":"UI_Resource/Atlas_Common2.plist","resourceType":1}},"children":[]}]}]}
	pack.missing=["Com_Icn_Awaken.png"]
	check(MARK.mark(pack)==null,"a missing Com_Icn_Awaken texture: no mark")
	check(not MARK.add_mark(pack,null),"add_mark without a card does nothing")

func _card_rows() -> void:
	var page=PAGE.new()
	page._pack=_fake_pack()
	var legend: Dictionary={"grade":"영웅","name":"데스나이트"}
	var plain: Dictionary=page._card_row(legend,false,Callable())
	check(plain.spec[MARK.PANEL_FX_PATH]=={"exclude":true} and not plain.awakened,"a plain card keeps Panel_Fx out")
	var lit: Dictionary=page._card_row(legend,false,Callable(),true)
	check(lit.spec[MARK.PANEL_FX_PATH]=={"visible":true} and lit.awakened and lit.awaken_fx,"an awakened card shows its Panel_Fx")
	page._pack.missing=["Fx_Simbol_01.png"]
	var unlit: Dictionary=page._card_row(legend,false,Callable(),true)
	check(unlit.spec[MARK.PANEL_FX_PATH]=={"exclude":true} and unlit.awakened and not unlit.awaken_fx,"without the border texture the panel stays out; the mark is still asked for")
	var common: Dictionary=page._card_row({"grade":"일반"},false,Callable(),true)
	check(common.spec[MARK.PANEL_FX_PATH]=={"exclude":true} and not common.awakened,"a grade that cannot awaken never shows it")
	var cell:=Node2D.new()
	check(not page._card_awaken_mark(cell,plain) and cell.get_child_count()==0,"no mark for a plain card")
	cell.free()

func _collection_members() -> void:
	var window:=Collection.new()
	window.category="마법인형"
	window.records={"마법인형:doll":{"grade":"영웅","name":"데스나이트"},"변신:poly":{"grade":"영웅","name":"데스나이트"}}
	var row: Dictionary={"requirements":[
		{"category":"마법인형","id":"doll","name":"데스나이트","awakened":true,"met":false},
		{"category":"변신","id":"poly","name":"데스나이트","awakened":false,"met":true}]}
	var host:=Node2D.new()
	var filled: Dictionary=window._fill_cards(host,{},row,"members")
	check(filled.get("ok",false) and int(filled.cards)==2 and int(filled.awakened)==1 and int(filled.awaken_marks)==1,"the IsAwaken member alone is marked: "+str(filled))
	check(window.rows_seen.size()==2 and bool(window.rows_seen[0].awakened) and not bool(window.rows_seen[1].awakened),"the awakened look follows requirement.awakened")
	check(window._member_label(row.requirements[0])=="데스나이트 · 마법인형 · 각성 카드","an awakened member's tap names its deck and the awakening: "+window._member_label(row.requirements[0]))
	check(window._member_label(row.requirements[1])=="데스나이트 · 변신","a same-name 변신 card in a 마법인형 collection names its deck")
	check(window.marked==["데스나이트"],"the mark is mounted once, on the IsAwaken member")
	for scene: Node2D in window.made:scene.free()
	host.free()

func _window_state() -> void:
	var world:=FakeWorld.new()
	var hud:=Node.new()
	world.add_child(hud)
	root.add_child(world)
	var window=WINDOW.new()
	window._hud=weakref(hud)
	window._category="성물"
	world.option_awakening.awakened["성물:relic"]=true
	check(window._awakened("relic") and not window._awakened("other"),"the card view reads the existing option awakening owner")
	window._category="변신"
	check(not window._awakened("relic"),"the state is per deck")
	world.free()

func _wiring() -> void:
	var change: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_change_window.gd")
	check(change.contains("AwakenMark.panel_fx_scope(_pack,member)") and change.contains("AwakenMark.add_mark(_pack,scene)"),"the card view mounts the panel and the mark")
	var collection: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_card_collection_window.gd")
	check(collection.contains("bool(requirement.get(\"awakened\",false))"),"collection members pass the IsAwaken requirement")

func _original(directory: String) -> void:
	var pack:=preload("res://scripts/ui/original_ui/source_pack.gd").new()
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("receipt.json")))
	if not receipt is Dictionary or not pack.open(directory,str(receipt.get("manifest_sha256",""))).get("ok",false):
		check(false,"open the original UI pack")
		return
	for grade: String in ["영웅","전설","신화","유일"]:
		var member: String=PAGE.GRADE_MEMBERS[grade]
		check(not MARK.panel_fx_scope(pack,member).is_empty(),"original %s Panel_Fx resolves with its textures" % grade)
	var badge: Node2D=MARK.mark(pack)
	check(badge!=null,"original Sp_Awaken mark builds")
	if badge!=null:badge.free()

extends SceneTree
## User 523.1719: the original 변신 / 마법인형 window listed only the owned
## cards ("희귀 (2/150)" showed 2 cards). The client lists the whole deck:
## owned cards in their own colours, unowned ones grayed
## (source_main_change_window._listed_cards / _gray).
## Without arguments: the list holds every catalog card of the category,
## highest grade first and owned first within a grade; a 변신 주문서 (scroll
## mode) still lists only owned cards; an unowned card's pictures take the
## client's gray UI shader (source_material ccShader_UI_Gray).
## -- --pack=<private original main UI pack directory>: the real
## Change_WinTotal mounts the unowned card and grays it, the owned one not.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_change_window.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const CARDS=preload("res://scripts/card_draw_fusion.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeWorld extends Node:
	var catalog_db: Dictionary={}

class FakeHud extends Node:
	signal catalog_equip_requested(category: String, record: Dictionary)
	signal option_awakening_open_requested(category: String, target_id: String)
	var catalog_data: Dictionary={}
	var card_collection_state: Dictionary={}
	var character_state: Dictionary={}
	func open_normal_card_collections(_category: String, _identity: String = "") -> void:pass

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CHANGE_UNOWNED_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

static func _card(name: String, grade: String, id: int) -> Dictionary:
	return {"name":name,"grade":grade,"sourceId":"m523:1:%d" % id,"source_original_card":{"ID":id,"AttackTypeID":51}}

func _run() -> void:
	var legend: Dictionary=_card("데스나이트","전설",1)
	var hero_missing: Dictionary=_card("미보유 영웅","영웅",2)
	var hero: Dictionary=_card("다크엘프","영웅",3)
	var rare_missing: Dictionary=_card("미보유 희귀","희귀",4)
	var hud:=FakeHud.new()
	hud.catalog_data={"변신":[legend,hero_missing,hero,rare_missing]}
	hud.card_collection_state={"owned":{"변신":{CARDS.card_id(legend):true,CARDS.card_id(hero):true}}}
	var window=WINDOW.new()
	window._hud=weakref(hud)
	window._category="변신"
	var owned: Array[Dictionary]=window._owned_cards()
	var listed: Array=window._filtered(window._listed_cards(owned)).map(func(r: Dictionary) -> String: return r.name)
	check(listed==["데스나이트","다크엘프","미보유 영웅","미보유 희귀"],"every card is listed, highest grade first, owned first within a grade: "+str(listed))
	window._grade="희귀"
	var rare: Array=window._filtered(window._listed_cards(owned)).map(func(r: Dictionary) -> String: return r.name)
	check(rare==["미보유 희귀"],"a grade tab lists its unowned cards too: "+str(rare))
	var counts: Dictionary=window._grade_counts(owned)
	check(counts["희귀"]==[0,1] and counts["전체"]==[2,4],"the grade counts stay owned / catalog: "+str(counts))
	window._grade="전체"
	window._scroll_mode=true
	check(window._listed_cards(owned).size()==2,"a 변신 주문서 still lists only owned cards")
	window._scroll_mode=false
	check(window._is_owned(CARDS.card_id(hero)) and not window._is_owned(CARDS.card_id(hero_missing)),"ownership follows the collection state")
	var scene:=Node2D.new()
	var sprite:=Sprite2D.new()
	var image:=Image.create(4,4,false,Image.FORMAT_RGBA8)
	image.fill(Color(0.9,0.2,0.1,1.0))
	sprite.texture=ImageTexture.create_from_image(image)
	scene.add_child(sprite)
	check(WINDOW._gray(scene)==1 and sprite.material is ShaderMaterial and bool((sprite.material as ShaderMaterial).get_shader_parameter("source_gray")),"an unowned card's picture takes the gray UI shader")
	scene.free()
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir,hud)
	hud.free()
	print("CHANGE_UNOWNED_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

func _real_pack(pack_dir: String, hud: FakeHud) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded).left(200))
	if not loaded.get("ok",false):return
	var host:=FakeWorld.new()
	var owner:=FakeHud.new()
	owner.catalog_data={"변신":[_card("데스나이트","전설",1),_card("미보유 영웅","영웅",2)]}
	owner.card_collection_state={"owned":{"변신":{CARDS.card_id(owner.catalog_data["변신"][0]):true}}}
	host.add_child(owner)
	root.add_child(host)
	var window=WINDOW.new()
	window.configure(pack,owner)
	var parent:=Node2D.new()
	root.add_child(parent)
	var opened: Dictionary=window.open(parent,"변신")
	check(opened.get("handled",false) and opened.get("cards")==2 and opened.get("owned")==1,"the original window lists the owned and the unowned card: "+str(opened).left(300))
	var states: Dictionary={}
	for scene: Node2D in window._card_scenes.values():
		var meta: Dictionary=scene.get_meta("source_change_card",{})
		states[str(meta.get("id",""))]=[bool(meta.get("owned",false)),int(meta.get("grayed",-1))]
	var owned_id: String=CARDS.card_id(owner.catalog_data["변신"][0])
	var missing_id: String=CARDS.card_id(owner.catalog_data["변신"][1])
	check(states.get(owned_id,[])==[true,0],"the owned card keeps its colours: "+str(states))
	check(states.get(missing_id,[false,0])[0]==false and int(states.get(missing_id,[false,0])[1])>0,"the unowned card is grayed: "+str(states))
	window.close()
	await process_frame
	parent.queue_free()
	host.queue_free()

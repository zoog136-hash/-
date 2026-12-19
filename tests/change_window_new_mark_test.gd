extends SceneTree
## Newly acquired cards carry the original NEW mark in the 변신 / 마법인형 /
## 성물 window (user: "새로 얻은 카드에 레드닷, 원본대로"). The original UI holds
## the mark: Change_Card_A_Amount Panel/Icon_New (Hud_IconNew.png) on a card
## cell and Change_WinTotal_Class Panel/Icon_New on a grade row. Which cards
## the client marks and when it clears is not in the 523 tables; TWILIGHT
## marks an owned card acquired since the window last listed it (cards held
## at load are not new) and clears it when the window closes.
## Without arguments: the HUD's seen-card ledger and the window's NEW rule.
## -- --pack=<original main UI pack directory>: the real Change_WinTotal
## mounts Icon_New on the new card only and the grade rows mark its grade.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_change_window.gd")
const HUD=preload("res://scripts/ui/renewal_hud.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const MARK=preload("res://scripts/ui/original_ui/source_main_card_awaken_mark.gd")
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
	var unseen: Dictionary={}
	var acknowledged: Array=[]
	func open_normal_card_collections(_category: String, _identity: String = "") -> void:pass
	func card_unseen(_category: String, id: String) -> bool: return unseen.has(id)
	func acknowledge_cards(category: String, ids: Array) -> void: acknowledged.append([category, ids.duplicate()])

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CHANGE_NEW_MARK_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

static func _card(name: String, grade: String, id: int) -> Dictionary:
	return {"name":name,"grade":grade,"sourceId":"m523:1:%d" % id,"source_original_card":{"ID":id,"AttackTypeID":51}}

func _run() -> void:
	_ledger()
	var old: Dictionary=_card("데스나이트","전설",1)
	var fresh: Dictionary=_card("다크엘프","영웅",3)
	var missing: Dictionary=_card("미보유 희귀","희귀",4)
	var hud:=FakeHud.new()
	hud.catalog_data={"변신":[old,fresh,missing]}
	hud.card_collection_state={"owned":{"변신":{CARDS.card_id(old):true,CARDS.card_id(fresh):true}}}
	hud.unseen={CARDS.card_id(fresh):true,CARDS.card_id(missing):true}
	var window=WINDOW.new()
	window._hud=weakref(hud)
	window._category="변신"
	check(window._is_fresh(CARDS.card_id(fresh)),"an owned card acquired since the last listing is new")
	check(not window._is_fresh(CARDS.card_id(old)),"a card already seen is not new")
	check(not window._is_fresh(CARDS.card_id(missing)),"an unowned card is never new")
	window._scroll_mode=true
	check(not window._is_fresh(CARDS.card_id(fresh)),"a 변신 주문서 list shows no NEW mark")
	window._scroll_mode=false
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	hud.free()
	print("CHANGE_NEW_MARK_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

## The real HUD ledger: cards held at the first published state are seen; a
## card owned later is unseen until acknowledged.
func _ledger() -> void:
	var hud: Node=HUD.new()
	check(not hud.card_unseen("변신","a"),"nothing is new before the first card state")
	hud.set_card_collection_state({"owned":{"변신":{"a":true}}})
	check(not hud.card_unseen("변신","a"),"a card held when the game loads is not new")
	hud.set_card_collection_state({"owned":{"변신":{"a":true,"b":true}}})
	check(hud.card_unseen("변신","b"),"a card acquired later is new")
	check(not hud.card_unseen("마법인형","b"),"new is per category")
	hud.acknowledge_cards("변신",["b"])
	check(not hud.card_unseen("변신","b"),"a listed new card is seen after the window closes")
	hud.free()

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded).left(200))
	if not loaded.get("ok",false):return
	check(MARK.new_mark(pack)!=null,"the pack holds Change_Card_A_Amount Icon_New with its texture")
	var host:=FakeWorld.new()
	var owner:=FakeHud.new()
	var old: Dictionary=_card("데스나이트","전설",1)
	var fresh: Dictionary=_card("다크엘프","영웅",3)
	owner.catalog_data={"변신":[old,fresh]}
	owner.card_collection_state={"owned":{"변신":{CARDS.card_id(old):true,CARDS.card_id(fresh):true}}}
	owner.unseen={CARDS.card_id(fresh):true}
	host.add_child(owner)
	root.add_child(host)
	var window=WINDOW.new()
	window.configure(pack,owner)
	var parent:=Node2D.new()
	root.add_child(parent)
	var opened: Dictionary=window.open(parent,"변신")
	check(opened.get("handled",false),"the original window opens: "+str(opened).left(200))
	var marks: Dictionary={}
	for scene: Node2D in window._card_scenes.values():
		var meta: Dictionary=scene.get_meta("source_change_card",{})
		var badge: Node=scene.get_node_or_null(MARK.NEW_MARK_NAME)
		marks[str(meta.get("id",""))]=badge!=null and (badge as CanvasItem).visible
	check(marks.get(CARDS.card_id(fresh))==true,"the new card shows the original Icon_New: "+str(marks))
	check(marks.get(CARDS.card_id(old))==false,"a seen card shows no NEW mark: "+str(marks))
	window.close()
	check(owner.acknowledged.size()==1 and owner.acknowledged[0][1]==[CARDS.card_id(fresh)],"closing the window marks the shown new card seen: "+str(owner.acknowledged))
	await process_frame
	parent.queue_free()
	host.queue_free()

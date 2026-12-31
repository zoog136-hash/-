extends SceneTree
## Two user reports about 컬렉션 (synthetic fixtures, no original files needed):
## (A) "변신 인형 성물 컬렉션이 완료가 안돼 이미 보유중인데": a 변신/마법인형/성물
##     collection whose original row carries a ServerLimitSetID completes from
##     the owned cards when no server context was ever saved (local KR world 1,
##     like the 아이템 컬렉션), owned cards are never consumed, an explicitly
##     saved other world still gates it, and other consumers keep the explicit
##     (empty) context.
## (B) "갯수가 여러개 컬렉션 등록해야 하는 거는 일부도 등록 가능하도록": an
##     아이템 컬렉션 card needing N copies takes what the bag holds (3 of 20),
##     saves the progress, shows it (3/20, 진행 중, red dot while more are held),
##     and completes when the rest is added; old saves keep their full cards.
const Runtime=preload("res://scripts/cards/collection_runtime.gd")
const NativeRules=preload("res://scripts/cards/native_collection_rules.gd")
const IB=preload("res://tests/item_book523_test.gd")
const BOOK=preload("res://scripts/collections/item_book523_runtime.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_item_book_window.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeFusion extends RefCounted:
	var owned: Dictionary={"변신":{},"마법인형":{},"성물":{}}

class FakeOptionCore extends RefCounted:
	var native_mode: bool=true

class FakeOptions extends RefCounted:
	var core:=FakeOptionCore.new()
	var progress: Dictionary={"revision":0}
	func native_collection_state() -> Dictionary:return {"earned":{}}

class FakeWorld extends Node:
	var card_draw_fusion:=FakeFusion.new()
	var option_awakening:=FakeOptions.new()

## The fixture's bag proof also says how many copies it found (the real
## _prove reports "available" for 일부 등록).
class PartialRuntime extends IB.TestRuntime:
	func _prove(option: Dictionary, expected_uid: String = "") -> Dictionary:
		var proven: Dictionary=super._prove(option,expected_uid)
		if proven.ok:return proven
		var found: int=0
		for uid: Variant in world.item_instances:
			if not expected_uid.is_empty() and uid!=expected_uid:continue
			var entry: Dictionary=world.item_instances[uid]
			if int(entry.record.source_item_class_id)==int(option.item_class_id) and int(entry.level)==int(option.enchant) and int(entry.record.get("source_bless_raw",1))==int(option.bless):found+=1
		proven["available"]=found
		return proven

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("COLLECTION_PARTIAL_OWNED_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_owned_card_collections()
	_partial_item_book()
	print("COLLECTION_PARTIAL_OWNED_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(1 if not failures.is_empty() else 0)

static func _member(category: String, id: String, limit: int=0) -> Dictionary:
	return {"id":id,"category":category,"name":id,"awakened":false,"source_original":{"ServerLimitSetID":limit,"IsAwaken":false}}

static func _row(id: String, category: String, members: Array, limit: int, hp: int) -> Dictionary:
	return {"id":id,"name":id,"category":category,"requirements":members,"effects":[{"key":"max_hp","unit":"flat","value":hp,"native_supported":true}],
		"source_original":{"ServerLimitSetID":limit},"source":{"snapshot":"patch523","url":id}}

func _owned_card_collections() -> void:
	var world:=FakeWorld.new()
	var runtime=Runtime.new()
	runtime.world=world
	var core=NativeRules.new()
	core.conditions.configure([{"ID":1,"ServerLimitSetID":512,"ServiceRegionCode":"KR","WorldNo":1},{"ID":2,"ServerLimitSetID":512,"ServiceRegionCode":"KR","WorldNo":2},
		{"ID":3,"ServerLimitSetID":522,"ServiceRegionCode":"TW","WorldNo":1}])
	core.definitions.assign([_row("poly","변신",[_member("변신","p1"),_member("변신","p2")],512,10),
		_row("doll","마법인형",[_member("마법인형","d1",512)],0,20),
		_row("relic","성물",[_member("성물","r1")],0,40),
		_row("taiwan","변신",[_member("변신","p1")],522,80)])
	core.availability={"poly":["native_server_context_required"],"doll":["native_server_context_required"],"relic":[],"taiwan":["native_server_context_required"]}
	runtime.core=core
	var owned: Dictionary=world.card_draw_fusion.owned
	for pair: Array in [["변신","p1"],["변신","p2"],["마법인형","d1"],["성물","r1"]]:owned[pair[0]][pair[1]]=true
	var ledger: String=JSON.stringify(owned)
	runtime.restore_from_owned()
	check(runtime.source_server_context().is_empty(),"no server context was saved")
	check(runtime._completed.has("poly") and runtime._completed.has("doll") and runtime._completed.has("relic"),
		"owned 변신/마법인형/성물 cards complete their server-limited collections without a saved context: "+str(runtime._completed.keys()))
	check(not runtime._completed.has("taiwan"),"a collection limited to another region stays incomplete")
	check(is_equal_approx(runtime.bonus("max_hp:flat"),70.0),"the completed collections add their effects once: "+str(runtime.totals))
	check(JSON.stringify(owned)==ledger,"completion reads ownership only: no owned card is consumed")
	var shown: Dictionary={}
	for row: Dictionary in runtime.snapshot():shown[str(row.id)]=row
	check(shown.poly.completed and shown.poly.met_count==2 and shown.poly.problems.is_empty(),"the window row shows the collection complete (2/2, no 적용 보류)")
	check(runtime.collection_server_context()==Runtime.DEFAULT_COLLECTION_CONTEXT and runtime.source_server_context().is_empty(),
		"only collection completion uses the local profile; other consumers keep the explicit context")
	check(runtime.set_source_server_context({"source_snapshot":"base508","ServiceRegionCode":"KR","WorldNo":2}),"an explicit context is accepted")
	runtime._ensure()
	check(runtime._completed.has("poly") and runtime._completed.has("relic"),"a saved eligible world keeps them complete")
	check(runtime.set_source_server_context({"source_snapshot":"base508","ServiceRegionCode":"KR","WorldNo":77}),"an explicit other world")
	runtime._ensure()
	check(not runtime._completed.has("poly") and not runtime._completed.has("doll") and runtime._completed.has("relic"),"a saved ineligible world still gates server-limited rows")
	runtime.set_source_server_context({})
	runtime._ensure()
	check(runtime._completed.has("poly") and runtime._completed.has("doll"),"clearing the context returns to the local profile")
	owned["변신"].erase("p2")
	runtime.invalidate();runtime._ensure()
	check(not runtime._completed.has("poly") and runtime._completed.has("doll"),"a collection with an unowned member stays incomplete")
	world.free()

func _host() -> IB.Host:
	var host:=IB.Host.new()
	host.hud=IB.FakeHud.new()
	host.add_child(host.hud)
	root.add_child(host)
	host.item_book523=PartialRuntime.new()
	host.item_book523.test_reader=IB.fixture()
	host.item_book523.configure(host)
	return host

static func _give(host: Node, count: int, first: int) -> void:
	for index: int in count:
		host.item_instances[str(first+index)]=IB.equipment(504,0)
	host.inventory["장비#504"]=int(host.inventory.get("장비#504",0))+count

static func _row_of(rows: Array, id: String) -> Dictionary:
	for row: Dictionary in rows:
		if str(row.id)==id:return row
	return {}

func _partial_item_book() -> void:
	var host:=_host()
	var book=host.item_book523
	check(book.prepare(),"the fixture tables load")
	# Collection 120 has one card that needs 20 조각 (ItemBookItem 5, Amount 20).
	_give(host,3,100)
	book.mark_registrable_dirty()
	var summary: Dictionary=book.registrable_summary()
	check(summary.any and summary.collections.has("120") and summary.tabs.has("Btn_UnIdentified"),"3 of 20 held: the collection is registrable (red dot)")
	var row: Dictionary=_row_of(book.rows("Btn_All"),"120")
	check(row.cards[0].possible and int(row.cards[0].progress)==0 and int(row.cards[0].amount)==20,"the slot is possible with 3 of 20 held")
	check(WINDOW.registrable(row) and _row_of(WINDOW.registrable_first(book.rows("Btn_All")),"120")==row and str(WINDOW.registrable_first(book.rows("Btn_All"))[0].id)=="120",
		"the registrable-first sort counts the partial slot")
	var offer: Dictionary=book.quote("120","1201")
	check(offer.get("ok",false) and int(offer.count)==3 and int(offer.option.amount)==20 and str(offer.message).contains("3개") and str(offer.message).contains("0/20 → 3/20"),
		"the quote registers the 3 held copies: "+str(offer.get("message",offer)))
	var done: Dictionary=book.execute("120","1201",int(offer.revision))
	check(done.get("ok",false) and done.get("partial",false) and int(done.progress)==3 and not done.completed and str(done.message).contains("3/20"),"일부 등록 saves 3/20: "+str(done))
	check(host.item_instances.is_empty() and not host.inventory.has("장비#504"),"the 3 registered copies leave the bag")
	check(not book.card_registered("120","1201") and book.card_progress("120","1201")==3 and not book.complete("120"),"the card stays open at 3/20")
	var saved: Dictionary=host.saves[-1]
	check(saved.has(BOOK.SAVE_KEY) and int(saved[BOOK.SAVE_KEY].partial["120"]["1201"].progress)==3 and saved.has("inventory"),"progress and bag are one save")
	row=_row_of(book.rows("Btn_All"),"120")
	check(int(row.cards[0].progress)==3 and int(row.partial)==1 and int(row.registered)==0 and not row.cards[0].possible,"the row shows 3/20 and nothing more is held")
	check(WINDOW.filtered([row],1)==[row],"진행 중 lists a row whose only progress is a partial card")
	check(not book.registrable_summary().collections.has("120"),"no copy left: no red dot")
	var slot: Dictionary=WINDOW.slot_spec(false,false,false,20,Callable(),3)
	check(slot["Panel/Text_Amount"].visible and slot["Panel/Text_Amount"].text=="3/20","the slot shows its progress 3/20")
	check(WINDOW.slot_spec(false,true,false,20,Callable())["Panel/Text_Amount"].text=="20" and WINDOW.slot_spec(true,false,false,20,Callable(),0)["Panel/Text_Amount"].text=="20",
		"a card without progress keeps the plain amount")
	# Save round trip and backwards compatibility.
	var exported: Dictionary=book.export_state()
	check(BOOK.validate(exported).is_empty(),"a save with progress validates")
	var other:=_host()
	other.item_book523.import_state(exported)
	check(other.item_book523.prepare() and other.item_book523.card_progress("120","1201")==3 and other.item_book523.save_problem.is_empty(),"a loaded save keeps 3/20")
	var old: Dictionary=BOOK.fresh()
	old.registered["100"]={"1001":{"item_class_id":501,"enchant":7,"bless":1,"amount":1},"1002":{"item_class_id":502,"enchant":5,"bless":1,"amount":1}}
	check(not old.has("partial") and BOOK.validate(old).is_empty(),"an old save without progress validates")
	other.item_book523.import_state(old)
	check(other.item_book523.complete("100") and other.item_book523.card_progress("120","1201")==0 and other.item_book523.export_state()==old,"old full registrations stay complete and the save is unchanged")
	var broken: Dictionary=exported.duplicate(true)
	broken.partial["120"]["1201"].progress=20
	other.item_book523.import_state(broken)
	check(not other.item_book523.save_problem.is_empty() and other.item_book523.export_state()==broken and not other.item_book523.quote("120","1201").ok,"an impossible progress is preserved unread and blocks registering")
	other.queue_free()
	# More copies than still missing: only the missing 17 are taken.
	_give(host,25,200)
	book.mark_registrable_dirty()
	check(book.registrable_summary().collections.has("120"),"held copies light the partial card again")
	var rest: Dictionary=book.quote("120","1201")
	check(rest.get("ok",false) and int(rest.count)==17 and str(rest.message).contains("3/20 → 20/20"),"the quote takes just the missing 17: "+str(rest.get("message",rest)))
	var finished: Dictionary=book.execute("120","1201",int(rest.revision))
	check(finished.get("ok",false) and finished.completed and not finished.get("partial",false),"the last copies complete the collection")
	var record: Dictionary=book.state.registered["120"]["1201"]
	check(book.card_registered("120","1201") and book.complete("120") and int(record.amount)==20 and (record.physical_ids as Array).size()==20,"the card is registered with all 20 copies")
	check(not book.state.get("partial",{}).has("120") and book.card_progress("120","1201")==0,"the finished progress entry is removed")
	check(int(host.inventory.get("장비#504",0))==8 and host.item_instances.size()==8,"8 surplus copies stay in the bag")
	check(not book.quote("120","1201").ok and book.quote("120","1201").code=="registered","a full card is not registered again")
	# A card in progress keeps the alternative it started with.
	check(BOOK._same_option({"item_class_id":501,"enchant":7,"bless":2,"book_item_id":2},{"item_class_id":501,"enchant":7,"bless":2,"book_item_id":2})
		and not BOOK._same_option({"item_class_id":501,"enchant":7,"bless":1,"book_item_id":1},{"item_class_id":501,"enchant":7,"bless":2,"book_item_id":2})
		and BOOK._same_option({"item_class_id":501,"enchant":7,"bless":1,"book_item_id":1},{}),"progress is tied to its started alternative")
	host.queue_free()

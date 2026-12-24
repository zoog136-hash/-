extends SceneTree
## 사용자 목록 8 (컬렉션 렉): a card acquisition re-derives only the collections
## that hold the card (collection_runtime._rederive_changed), with exactly the
## rows, totals, completion and stat record a full derive gives. Synthetic.
const Runtime=preload("res://scripts/cards/collection_runtime.gd")
const Rules=preload("res://scripts/cards/collection_rules.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeFusion extends RefCounted:
	var owned: Dictionary={"변신":{},"마법인형":{},"성물":{}}

class Profile extends RefCounted:
	var number: int=1
	func source_server_context() -> Dictionary:
		return {"source_snapshot":"patch523","WorldNo":number,"ServiceRegionCode":"KR"}

class FakeWorld extends Node:
	var card_collections:=Profile.new()
	var card_draw_fusion:=FakeFusion.new()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CARD_COLLECTION_INCREMENTAL_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

static func _data() -> Dictionary:
	var collections: Array=[]
	for index: int in 40:
		var requirements: Array=[]
		for member: int in 3:
			var card: int=(index*2+member)%30
			requirements.append({"id":"source:c%d" % card,"category":"변신","name":"카드 %d" % card})
		collections.append({"id":"col%d" % index,"category":"변신","requirements":requirements,
			"effects":[{"key":"max_hp","unit":"flat","value":index+1},{"key":"mr","unit":"flat","value":1}],
			"source":{"verified_pre2026":true,"date":"2024-01-01"}})
	return {"schema_version":1,"collections":collections}

static func _catalog() -> Dictionary:
	var cards: Array=[]
	for card: int in 30:cards.append({"sourceId":"c%d" % card,"name":"카드 %d" % card})
	return {"변신":cards,"마법인형":[],"성물":[]}

## A fresh runtime that derives everything from the same owned cards.
func _full(owned: Dictionary) -> Object:
	var world:=FakeWorld.new()
	world.card_draw_fusion.owned=owned.duplicate(true)
	var runtime=Runtime.new()
	runtime.world=world
	runtime.core=Rules.new()
	runtime.core.configure(_data(),_catalog())
	runtime.invalidate();runtime._ensure()
	world.free()
	return runtime

func _same(a: Object, b: Object, label: String) -> void:
	check(a.totals==b.totals,label+": totals "+str(a.totals)+" vs "+str(b.totals))
	check(a._completed==b._completed,label+": completed collections")
	check(a._record==b._record,label+": stat record")
	check(a.snapshot("변신")==b.snapshot("변신"),label+": every shown row")
	var cards: Dictionary={}
	for row: Dictionary in a.snapshot("변신"):
		for need: Dictionary in row.requirements:cards[[str(need.category),str(need.id)]]=true
	check(not cards.is_empty() and cards.keys().all(func(card: Array) -> bool:return a.collection_count(card[0],card[1])==a.snapshot(card[0],card[1]).size()) and a.collection_count("변신","none")==0,label+": a card's collection count is its number of rows")

func _option_bindings() -> void:
	var host:=FakeWorld.new()
	var options=preload("res://scripts/cards/option_awakening_runtime.gd").new()
	options.world=host
	var card: String="source:test:1"
	options.core.native_mode=true
	options.core.definitions={"변신":{card:{"native_source":{
		"group":{"ID":2},"card":{"ID":1,"StartDateTimeID":0,"EndDateTimeID":0},
		"limits":[3],"slot_snapshot":"patch523"
	}}}}
	options.core.patch523_conditions.configure([{"ID":4,"ServerLimitSetID":3,"ServiceRegionCode":"KR","WorldNo":1}])
	var first: Dictionary=options.native_collection_state()
	check(first.bindings[card].eligible and first.bindings.is_read_only() and first.bindings[card].is_read_only(),"immutable eligible source bindings")
	options.progress.cards["변신"][card]={"awakened":true}
	options.progress.cards["변신"]["missing"]={"awakened":true}
	host.card_draw_fusion.owned["변신"]={card:true,"missing":true}
	var earned: Dictionary=options.native_collection_state()
	check(is_same(first.bindings,earned.bindings) and first.earned["변신"].is_empty(),"acquisition shares bindings only")
	check(earned.earned["변신"]=={card:true},"require native definition, ownership and live awakening")
	options.progress.cards["변신"][card].awakened=false
	check(options.native_collection_state().earned["변신"].is_empty(),"same revision progress replacement")
	options.progress.cards["변신"][card].awakened=true
	host.card_draw_fusion.owned["변신"].erase(card)
	check(options.native_collection_state().earned["변신"].is_empty(),"lost ownership clears earned")
	host.card_collections.number=2
	var another: Dictionary=options.native_collection_state()
	check(not another.bindings[card].eligible and first.bindings[card].eligible,"profile change replaces the bindings")
	check(not options.core.configure({"native_mode":true},{},{}),"reject missing configuration")
	check(options.native_collection_state().bindings.is_empty(),"reconfiguration discards the old bindings even on failure")
	host.free()

func _run() -> void:
	_option_bindings()
	var world:=FakeWorld.new()
	var runtime=Runtime.new()
	runtime.world=world
	runtime.core=Rules.new()
	check(runtime.core.configure(_data(),_catalog()),"fixture configures: "+runtime.core.error)
	runtime.invalidate();runtime._ensure()
	check(runtime.incremental_count==0 and runtime.rebuild_count==1,"the first derive is a full one")
	var owned: Dictionary=world.card_draw_fusion.owned
	var rng:=RandomNumberGenerator.new()
	rng.seed=523
	for step: int in 25:
		var pick: int=rng.randi_range(0,29)
		while owned["변신"].has("source:c%d" % pick):pick=(pick+1)%30
		owned["변신"]["source:c%d" % pick]=true
		var before: int=runtime.revision
		runtime.invalidate();runtime._ensure()
		check(runtime.revision==before+1,"each acquisition is a new revision")
		if step%5==4:_same(runtime,_full(owned),"after %d acquisitions" % (step+1))
	check(runtime.incremental_count==25 and runtime.rebuild_count==runtime.incremental_count+1,"acquisitions re-derive only the touched collections: "+str([runtime.incremental_count,runtime.rebuild_count]))
	check(not runtime.totals.is_empty(),"completed collections add their effects")
	var completed: Array[String]=runtime.reconcile()
	check(completed.size()>1 and runtime.reconcile().is_empty(),"only first reconciliation announces a batch")
	if completed.size()>1:
		var ids: Array[String]=[completed[0],completed[0],completed[1],"unearned"]
		var notices: Array=runtime.completion_notices(ids)
		check(notices.size()==2 and notices[0].lines.size()==2 and notices[1].lines.size()==2,"once per earned identity, all effects")
	var book = preload("res://scripts/collections/item_book523_runtime.gd")
	var effects: Array=[{"type":"ArmorClass","display":"물리 방어력 +1"},{"type":"AttackSpeedBonus","display":"공격 속도 +1.5%"},{"type":"AttackSpeedBonus","display":"공격 속도 +1%"},{"type":"HPPlus","display":"최대 HP +10"},{"type":"unknown","display":"미지원 +10"}]
	var lines: PackedStringArray=book.completion_lines(effects,{"max_hp:flat":10,"ac:flat":-2},{"max_hp:flat":10,"ac:flat":-3,"attack_speed:percent":2.5})
	check(lines==PackedStringArray(["물리 방어력 -1","공격 속도 +2.5%"]),"display the net applied stats once, excluding replaced and unsupported rewards")
	var first: Dictionary=runtime.core.definitions[0]
	var original: Array=first.effects
	first.effects=[{"key":"max_hp","unit":"flat","value":10,"label":"최대 HP +10"},{"key":"attack_speed","unit":"percent","value":1.5,"label":"공격 속도 +1.5%"},{"key":"mp","unit":"flat","value":0,"label":"미적용"},{"key":"unknown","native_supported":false,"unit":"raw","value":5,"label":"보류"}]
	var sample: Array[String]=[str(first.id)]
	runtime._completed[first.id]=true
	var notice: Array=runtime.completion_notices(sample)
	check(notice.size()==1 and notice[0].lines==PackedStringArray(["최대 HP +10","공격 속도 +1.5%"]),"source names and percent labels, no inactive or unsupported lines")
	first.effects=original
	if not completed.has(first.id):runtime._completed.erase(first.id)
	# Losing a card (a reload of an older ledger) is the same change backwards.
	owned["변신"].erase(owned["변신"].keys()[0])
	runtime.invalidate();runtime._ensure()
	_same(runtime,_full(owned),"after a removal")
	# Many changes at once: one full derive.
	var full_before: int=runtime.rebuild_count-runtime.incremental_count
	world.card_draw_fusion.owned={"변신":{},"마법인형":{},"성물":{}}
	for card: int in 30:world.card_draw_fusion.owned["변신"]["source:c%d" % card]=true
	runtime.invalidate();runtime._ensure()
	_same(runtime,_full(world.card_draw_fusion.owned),"after a bulk change")
	check(runtime.rebuild_count-runtime.incremental_count==full_before or runtime.rebuild_count-runtime.incremental_count==full_before+1,"a bulk change stays exact")
	# Nothing changed: no re-derive at all.
	var stable: int=runtime.rebuild_count
	runtime.invalidate();runtime._ensure()
	check(runtime.rebuild_count==stable,"an unchanged ledger is not derived again")
	world.free()
	print("CARD_COLLECTION_INCREMENTAL_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

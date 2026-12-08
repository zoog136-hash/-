extends SceneTree
## Regression: "일부 변신 인형 성물 각성이 안돼".
## 1. Always: server-limited cards (most 전설/신화/유일) must be eligible on the
##    offline KR world 1 profile when no server profile was declared; a set
##    the archive defines no rows for does not block that offline profile;
##    a declared profile keeps exact matching.
## 2. With the original 523 pack (--source523-pack=<dir> or an installed pack):
##    every 변신, 마법인형 and 성물 of an awakenable grade feeds to 100% and
##    attempts awakening through the real Main runtime and save writer.
const Core=preload("res://scripts/cards/option_awakening_service.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const Runtime=preload("res://scripts/cards/option_awakening_runtime.gd")
const Cards=preload("res://scripts/card_draw_fusion.gd")
const Econ=preload("res://scripts/cards/native_option_economy.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const OFFLINE: Dictionary=preload("res://scripts/maps/current523_map_runtime_context.gd").OFFLINE_PROFILE
const GRADES: Array[String]=["영웅","전설","신화","유일"]
var _checks: int=0
var _errors: Array[String]=[]
var _summary: Dictionary={}

func _initialize() -> void:
	run.call_deferred()

func check(value: bool,label: String) -> bool:
	_checks+=1
	if not value:
		_errors.append(label);printerr("OPTION_AWAKENING_ALL_CARDS_FAIL: "+label)
	return value

func _json(path: String) -> Dictionary:
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

func _row(category: String,number: int,grade: String,limits: Array,probability: int) -> Dictionary:
	return {"category":category,"id":"source:m508:9:%d" % number,"expected_name":"시험%d" % number,"grade":grade,"stats":{},
		"bonus_options":[],"applied_options":[],"pending_options":[],
		"native_source":{"available":true,"card":{"ID":number,"BuffCardDeckID":9,"GradeID":4,"StartDateTimeID":0,"EndDateTimeID":0},
			"group":{"ID":number,"SlotIndex":1,"AwakenProbability":probability*100,"ServerLimitsetID":limits[1]},
			"effects":[],"limits":limits,"slot_snapshot":"patch523","secondary_groups":[]}}

func _unit() -> void:
	var data: Dictionary=_json("res://data/cards/option_awakening_cards.json")
	var settings: Dictionary=_json("res://data/cards/option_awakening_policy.json")
	if not check(not data.is_empty() and not settings.is_empty(),"shipped option awakening data and policy parse"):return
	var catalog: Dictionary={}
	data.cards=[]
	var number: int=990001
	for category: String in Core.CATEGORIES:
		catalog[category]=[]
		var rates: Dictionary={}
		for rate: Dictionary in data.provenance.sources[category].success_probabilities:rates[rate.rarity]=int(round(float(rate.probability_percent)*100.0))
		# A: KR world 1 set (rows only in the base508 list, read by the
		# patch523 evaluator). B: a set with no archive rows. C: JP-only set.
		for spec: Array in [["전설",[990772,0]],["영웅",[990274,990274]],["신화",[990900,0]]]:
			var row: Dictionary=_row(category,number,spec[0],spec[1],rates[spec[0]])
			data.cards.append(row)
			catalog[category].append({"name":row.expected_name,"grade":row.grade,"sourceId":"m508:9:%d" % number})
			number+=1
	data.native_mode=true
	data.native_server_limits=[{"ID":1,"ServerLimitSetID":990772,"ServiceRegionCode":"KR","WorldNo":1},{"ID":2,"ServerLimitSetID":990772,"ServiceRegionCode":"JP","WorldNo":1}]
	data.patch523_server_limits=[{"ID":3,"ServerLimitSetID":990900,"ServiceRegionCode":"JP","WorldNo":1}]
	var core: RefCounted=Core.new()
	if not check(core.configure(data,settings,catalog),"synthetic server-limited rows configure: "+core.problem):return
	var host: Node=Node.new()
	var runtime: RefCounted=Runtime.new()
	runtime.world=host
	runtime.core=core
	runtime._sync_native_context()
	host.free()
	check(core.source_server_context==OFFLINE,"no declared server profile -> offline KR world 1 profile (was an empty context)")
	for category: String in Core.CATEGORIES:
		var ids: Array=core.definitions[category].keys()
		check(ids.size()==3,category+" keeps all synthetic definitions")
		if ids.size()!=3:continue
		check(core.native_eligibility(category,ids[0]).ok,category+" 전설 card limited to KR world 1 is awakenable offline")
		check(core.native_eligibility(category,ids[1]).ok,category+" card whose server set has no archive rows is awakenable offline")
		check(not core.native_eligibility(category,ids[2]).ok,category+" JP-only card stays ineligible on the KR profile")
		check(core.native_material_available({"source_original":{"source_snapshot":"base508","server_limit_set_id":990772}}),category+" KR-limited duplicate counts as material offline")
	core.source_server_context={}
	check(not core.native_eligibility("변신",core.definitions["변신"].keys()[0]).ok,"an empty context still fails closed inside the service")
	core.source_server_context={"source_snapshot":"base508","ServiceRegionCode":"JP","WorldNo":1}
	var ids: Array=core.definitions["성물"].keys()
	check(core.native_eligibility("성물",ids[0]).ok and core.native_eligibility("성물",ids[2]).ok,"a declared JP profile matches its own rows")
	check(not core.native_eligibility("성물",ids[1]).ok,"a declared profile keeps exact matching for undefined sets")

func _world() -> void:
	var selector: Node=root.get_node_or_null("Source523Pack")
	if selector==null or not bool(selector.get("configured")):
		_summary["source_pack"]=false
		print("OPTION_AWAKENING_ALL_CARDS_NOTE original 523 pack not configured; catalog sweep skipped")
		return
	_summary["source_pack"]=true
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	for i: int in 3:await process_frame
	check(QA.enter_game(w),"Main admits the local test character")
	w.set_process(false)
	w.save_timer=-100000
	var rt: RefCounted=w.option_awakening
	if not check(rt.problem.is_empty() and rt.core.native_mode,"option awakening configures from the original catalog: "+str(rt.problem)):
		w.queue_free();return
	w.gold=2000000000
	for category: String in Core.CATEGORIES:
		var counts: Dictionary={"awakenable":0,"ok":0,"peer":[]}
		for record: Dictionary in w.catalog_db.get(category,[]):
			if not str(record.get("grade","")) in GRADES:continue
			var id: String=Cards.card_id(record)
			counts.awakenable+=1
			var label: String="%s %s(%s)" % [category,str(record.name),id]
			var definition: Dictionary=rt.core.definitions[category].get(id,{})
			if not check(not definition.is_empty(),label+" has an awakening definition"):continue
			if definition.has("twilight_peer_awakening"):counts.peer.append(str(record.name))
			var eligible: Dictionary=rt.core.native_eligibility(category,id)
			if not check(eligible.ok,label+" is eligible: "+str(eligible.get("error",""))):continue
			w.card_draw_fusion.owned[category][id]=true
			var rule: Dictionary=Econ.rule(definition)
			if not check(not rule.is_empty(),label+" has an original economy rule"):continue
			var material_id: String=""
			for candidate: String in rt.core.catalog[category]:
				if candidate!=id and not Econ.material(rt.core.catalog[category][candidate],rule).is_empty() and rt.core.native_material_available(rt.core.catalog[category][candidate]):
					material_id=candidate;break
			if not check(not material_id.is_empty(),label+" has an allowed material card"):continue
			w.card_draw_fusion.owned[category][material_id]=true
			w.card_draw_fusion.spare[category][material_id]=100000
			var view: Dictionary=rt.view(category,id)
			if not check(view.get("can_feed",false),label+" can feed: "+str(view.get("blocked_reason",view.get("error","")))):continue
			var per_card: int=int(Econ.material(rt.core.catalog[category][material_id],rule).experience)
			var need: int=ceili(float(int(view.required_experience)-int(view.experience))/float(per_card))
			var fed: Dictionary=rt.feed(category,id,{material_id:need})
			if not check(fed.get("ok",false),label+" feed commits: "+str(fed.get("error",""))):continue
			if not check(rt.view(category,id).get("can_awaken",false),label+" awakening button is enabled at 100%"):continue
			var attempt: Dictionary=rt.awaken(category,id)
			if not check(attempt.get("ok",false),label+" awakening attempt commits: "+str(attempt.get("error",""))):continue
			if attempt.get("success",false):check(rt.is_awakened(category,id),label+" success is reflected as awakened")
			counts.ok+=1
		check(int(counts.awakenable)>0 and int(counts.ok)==int(counts.awakenable),category+" every awakenable card awakens (%d/%d)" % [counts.ok,counts.awakenable])
		_summary[category]=counts
	check(_summary.get("마법인형",{}).get("peer",[]).has("타코"),"마법인형 타코 (no original awaken group) gets its peer's awakening")
	w.queue_free()
	await process_frame

func run() -> void:
	_unit()
	await _world()
	print("OPTION_AWAKENING_ALL_CARDS_RESULT ",JSON.stringify(PRESENCE.partial({"result":"PASS" if _errors.is_empty() else "FAIL","checks":_checks,"failures":_errors.slice(0,30),"summary":_summary}, bool(_summary.get("source_pack",false)), "every awakenable card awakened on actual Main")))
	quit(0 if _errors.is_empty() else 1)

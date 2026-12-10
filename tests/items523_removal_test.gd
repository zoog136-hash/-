extends SceneTree
## 사용자 결정 2026-12-08 (docs/ITEMS523_REMOVAL.md): deleted event items,
## routine ItemPay mission items (3198/3248) and option-awakening confirm
## tickets are removed at runtime: no new grant (drops, shops, rewards,
## crafting all stage through the same grant), no use, the missions are not
## offered. ScrollQuest items were already retired. TJ coupons (every
## PlayerValueReturn item and the coupon viewer, docs/TJ_COUPON_REMOVAL.md) are
## removed the same way; held ones are deleted once on load
## (tj_coupon_items523.gd). With the seed-archive rebuild the base retired list
## includes the removals, so catalog registration and baked projections drop
## them too; other held copies stay in the bag (kept by save, deletable).
const REMOVED = preload("res://scripts/loot/removed_items523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const RUNTIME = preload("res://scripts/loot/retired_runtime_items523.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const USE = preload("res://scripts/loot/patch523_item_use.gd")
const ROUTINE = preload("res://scripts/routine523/routine523_source.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const MISSION_ITEMS: Array[int] = [118702,162523]
const AWAKEN_TICKETS: Array[int] = [321078,321088,321098,356604,356614,356624,363834,363844,363854,371938,371948,371958]
const TJ_COUPONS: Array[int] = [246113,298073,365404]
## "-12/30 삭제", "(삭제-2/21)", "- 9/29삭제" deleted event items.
const DELETED: Array[int] = [167314,34032,162282,144153,163013]
## Kept: 캐릭터 삭제 티켓, "삭제일자 없음" coin, an ordinary item.
const KEPT: Array[int] = [151972,216053,196231,263378]
## Siege-only items (user decision 2026-12-10, "공성 포인트 그냥 삭제"): 공성 포인트,
## its scroll, Giran siege stones, a [공성전] coin and loot box. 263378 (relic
## card "공성 병기") only shares the word and is kept above.
const SIEGE: Array[int] = [195371,350552,133094,160032,29533,203692]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("ITEMS523_REMOVAL_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func rules() -> void:
	check(REMOVED.GROUP_COUNTS=={"deleted_event":7502,"mission":2,"scroll_quest":0,"awaken_confirm":12,"tj_coupon":197,"siege":34} and REMOVED.UNION_COUNT==7737, "group counts (%s, %d)" % [str(REMOVED.GROUP_COUNTS),REMOVED.UNION_COUNT])
	for id: int in MISSION_ITEMS + AWAKEN_TICKETS + DELETED + TJ_COUPONS + SIEGE:
		check(REMOVED.item(id) and RUNTIME.item(id) and RUNTIME.record({"source_item_class_id":id}) and RUNTIME.retired_reference("x · 원본#%d" % id), "#%d is removed at runtime" % id)
		if PERIOD.MAP.has(id):
			check(not RETIRED.item(id) and not RETIRED.item(PERIOD.canonical(id)), "#%d is a period copy: it stays out of the base list so its holders keep the permanent #%d" % [id, PERIOD.canonical(id)])
		else:
			check(RETIRED.item(id) and RETIRED.record({"source_item_class_id":id}), "#%d is in the base retired list, so catalog registration and baked projections drop it (seed rebuild)" % id)
	for id: int in KEPT:
		check(not REMOVED.item(id) and not RUNTIME.item(id), "#%d stays" % id)
	check(RUNTIME.item(772) and RUNTIME.REASON==RETIRED.REASON, "the earlier retired items stay retired with the same reason")
	check(RUNTIME.catalog([{"source_item_class_id":34032},{"source_item_class_id":196231}]).size()==1, "catalog filtering drops a removed record")
	check(ROUTINE.REMOVED_MISSIONS=={3198:true,3248:true}, "ItemPay missions 3198/3248 are removed")

func runtime() -> void:
	var contract: Dictionary = ROUTINE.load_contract()
	if check(contract.get("ok",false), "routine contract loads (%s)" % str(contract.get("code",""))):
		check(not contract.missions.has(3198) and not contract.missions.has(3248) and contract.missions.size()>30, "missions 3198/3248 are not offered (%d missions)" % contract.missions.size())
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	var origin := {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
	for id: int in [118702,321078,34032,246113]:
		var staged: Dictionary = INVENTORY.stage(world,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}],origin)
		check(not staged.get("ok",true) and str(staged.get("error",""))==RUNTIME.REASON, "#%d: a new grant is refused (%s)" % [id,str(staged.get("error",""))])
		check(USE.eligibility(world,{"source_item_class_id":id,"source_m_native_item":true,"name":"x"})==RUNTIME.REASON, "#%d: use is refused" % id)
	var ok: Dictionary = INVENTORY.stage(world,[{"item_class_id":196231,"amount":1,"bless_raw":1,"enchant":0}],origin)
	evidence["kept_grant"] = {"ok":ok.get("ok",false),"error":str(ok.get("error",""))}
	check(str(ok.get("error",""))!=RUNTIME.REASON, "an ordinary item is not refused as removed")
	world.queue_free()
	await process_frame

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("ITEMS523_REMOVAL_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "removed original items on actual Main")))
	quit(0 if failures.is_empty() else 1)

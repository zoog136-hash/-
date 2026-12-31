extends RefCounted
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const STAGE = preload("res://scripts/loot/patch523_stage_view.gd")
const ITEMS = preload("res://scripts/loot/patch523_item_inventory.gd")
## Native monster floor -> exact source ownership + removed floor + receipt.
## Uses existing data/physical suppliers and the existing full save writer.
const RETIRED_ITEMS = preload("res://scripts/loot/retired_runtime_items523.gd")
const DUNGEON_BOSS=preload("res://scripts/monsters/dungeon_boss_rules523.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const D=preload("res://scripts/loot/patch523_monster_drops.gd")
const Transfer=preload("res://scripts/loot/inventory_ground_transfer.gd")
const Supply=preload("res://scripts/cards/source_awakening_items.gd")
const Identity=preload("res://scripts/equipment523/native_catalog.gd")
const Dummy=preload("res://scripts/quests/source_dummy523.gd")
const ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const FIELD="source_ground_acquisitions" ## retired save field (removed on load)
const TRIM=preload("res://scripts/loot/save_provenance_trim.gd")
var _busy: bool=false
var _candidate: Dictionary={}

class PhysicalView extends Node:
	var item_instances: Dictionary
	var next_item_instance_id: int

func authorizes(payload: Dictionary) -> bool:
	return not _candidate.is_empty() and Identity.same(_candidate,payload)

static func _integer(value: Variant,minimum: int=0) -> int:
	if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)) or float(value)!=floorf(float(value)) or value<minimum or value>9007199254740991:return -1
	return int(value)

static func _fail(reason: String) -> Dictionary:
	return {"handled":true,"ok":false,"reason":reason}

static func _source(pending: Dictionary) -> Dictionary:
	var item: Variant=pending.get("item_record")
	if pending.get("player_dropped",false) or not item is Dictionary or item.get("source_m_native_item")!=true or item.get("source_snapshot")!="patch523":return {}
	var proof: Variant=item.get("source_m_drop_proof")
	return {"item":item,"proof":proof if proof is Dictionary else {}} if item.has("source_m_item_id") else {}

## data() holds a monster only once it has appeared since the start of the app.
## What a boss left on the floor before a restart is asked of the original rows
## themselves, by the same conditions; the boss may be away for days.
static func _unread_source(npc_id: int,rows: Variant) -> Dictionary:
	var npc: Dictionary=ROWS.row("NpcClass",npc_id)
	if npc.is_empty() or not ROWS.declared_exclusion("NpcClass",npc).is_empty() or _integer(npc.get("Category"))<0 or not rows is Array or not D._current_source_positions():return {}
	var found: Array[Dictionary]=[]
	for row: Variant in rows:
		var position: int=D._current_drop_position(_integer(row.get("ID"),1)) if row is Dictionary else 0
		if position<1:continue
		var raw: Dictionary=ROWS.row_at("NpcItemDropView",position-1)
		var bless: Dictionary=ROWS.row("ItemBlessCode",_integer(raw.get("Bless")))
		if _integer(raw.get("NpcClassID"))!=npc_id or bless.is_empty() or not ROWS.declared_exclusion("ItemBlessCode",bless).is_empty() or not ROWS.declared_exclusion("NpcItemDropView",raw).is_empty():continue
		found.append(raw.merged({"source_row_1based":position}))
	return {"npcs":{str(npc_id):{"source_name":npc.get("Name",""),"test_npc":npc.get("TestNPC",true),"attackable":ROWS.row("NpcCategory",int(npc.Category)).get("IsAttackable",false)}},"drops":{str(npc_id):found}}

static func _proof_problem(item: Dictionary,proof: Dictionary,quantity: int) -> String:
	if RETIRED_ITEMS.record(item):return RETIRED_ITEMS.REASON
	var id: int=_integer(item.get("source_item_class_id"),1)
	if _integer(item.get("source_m_item_id"),1)!=id or _integer(proof.get("bless_raw"),1) not in [1,2,3]:return "원본 드랍 품목·축복 식별 불일치"
	# One unit a roll; a boss of the world and master dungeons leaves more.
	if quantity<1 or quantity>DUNGEON_BOSS.max_quantity() or proof.get("quantity_policy")!="host_one" or proof.get("selection_policy")!="host_uniform_distinct_items_then_distinct_variants":return "기존 원본 드랍 수량·선택 정책 확인 필요"
	if id<1 or proof.get("source_snapshot")!="patch523" or _integer(proof.get("source_item_class_id"),1)!=id or _integer(proof.get("bless_raw"),1)!=_integer(item.get("source_bless_raw"),1) or _integer(proof.get("required_quest_id"))!=0:return "정확한 원본 드랍 정체·축복·퀘스트 조건 확인 필요"
	var definition: Dictionary=D.item_definition(item)
	var raw: Dictionary=definition.get("original_item",{})
	if definition.is_empty() or raw.get("TestItem")!=false or not Dummy.item_evidence(raw).is_empty():return "시험·더미 또는 미확인 원본 아이템은 신규 습득 연결에서 제외"
	var document: Dictionary=D.data()
	var npc_id: int=_integer(proof.get("source_npc_id"),1)
	if npc_id>0 and not document.get("npcs",{}).has(str(npc_id)):document=_unread_source(npc_id,proof.get("source_rows"))
	var npc: Dictionary=document.get("npcs",{}).get(str(npc_id),{})
	if npc_id<1 or npc.get("test_npc",true) or not npc.get("attackable",false):return "원본 드랍 몬스터 제공 조건 확인 필요"
	if not Dummy.evidence("NpcClass",{"ID":npc_id,"Name":npc.get("source_name","")}).is_empty():return "원본 더미 선언 몬스터의 신규 습득 연결 제외"
	var rows: Variant=proof.get("source_rows")
	if not rows is Array or rows.is_empty():return "원본 드랍 행 증명 누락"
	for row: Variant in rows:
		if not row is Dictionary or _integer(row.get("ItemClassID"),1)!=id or _integer(row.get("Bless"),1)!=_integer(proof.get("bless_raw"),1) or int(row.get("RequiredQuestID",-1))!=0:return "원본 드랍 행 관계 불일치"
		var matched: bool=false
		for original: Dictionary in document.get("drops",{}).get(str(npc_id),[]):
			if Identity.same(original,row):matched=true;break
		if not matched:return "현재 원본 팩에 없는 드랍 행 · 바닥과 기존 소유 보존"
	return ""

func collect(world: Node,view: Button,pending: Dictionary) -> Dictionary:
	var acquire_mark: int=FRAME_HITCH.now()
	var source: Dictionary=_source(pending)
	if source.is_empty():return {"handled":false}
	if _busy:return _fail("원본 습득 저장 중 · 중복 요청 보존")
	if not world.ground_loot.valid_view(view) or not Transfer.can_collect(world,pending) or world.hp<=0:return _fail("바닥 개체·생존·물리 소유 상태 확인 필요")
	var point: Variant=pending.get("position")
	if not point is Array or point.size()<2 or typeof(point[0]) not in [TYPE_INT,TYPE_FLOAT] or typeof(point[1]) not in [TYPE_INT,TYPE_FLOAT]:return _fail("바닥 좌표 구조 오류 · 원본 보존")
	var target:=Vector2(float(point[0]),float(point[1]))
	if not target.is_finite() or world.player.global_position.distance_to(target)>world._ground_pickup_radius() or Time.get_ticks_msec()-int(view.get("visible_since"))<world.ground_loot.MIN_VISIBLE_MS or not world._has_line_of_sight_world(world.player.global_position,target):return _fail("기존 습득 거리·표시 시간·시야 조건 미충족")
	var quantity: int=_integer(pending.get("quantity"),1)
	acquire_mark=FRAME_HITCH.detail_next("loot.acq_checks",acquire_mark)
	var problem: String=_proof_problem(source.item,source.proof,quantity)
	acquire_mark=FRAME_HITCH.detail_next("loot.acq_proof",acquire_mark)
	if not problem.is_empty():return _fail(problem)
	if source.item.get("name")!=pending.get("item_name"):return _fail("바닥 원본 소지 키 불일치")
	var pack: Dictionary=D.pack_identity()
	if pack.get("source_snapshot")!="patch523" or pack.get("schema") not in [3,4]:return _fail("원본 습득 입력 정체 확인 필요")
	if pack.get("schema")==4 and pack.get("source_definition_archive")!=preload("res://scripts/resources/current523_definition_rows.gd").identity():return _fail("새 원문 정의 출처 불일치 · 바닥 보존")
	var alias: bool=PERIOD.record_alias(source.item)
	var delivery: Dictionary=ITEMS.period_record(world,int(source.item.source_item_class_id),int(source.item.source_bless_raw)) if alias else source.item
	if delivery.is_empty():return _fail("기간 통합 본품 정의 확인 필요 · 바닥 보존")
	var deadline: String=D.deadline_problem(delivery,int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540)))
	if not deadline.is_empty():return _fail(deadline)
	var id: String=str(pending.get("id",""))
	if id.is_empty():return _fail("바닥 개체 ID 확인 필요 · 원본 보존")
	# No per-floor pickup receipt is kept (save_provenance_trim.gd): the floor
	# entry leaves in this same save, so it cannot be picked up twice.
	acquire_mark=FRAME_HITCH.detail_next("loot.acq_identity",acquire_mark)
	var state: Dictionary=world.consumable_service.export_state()
	state.erase(FIELD)
	acquire_mark=FRAME_HITCH.detail_next("loot.acq_consumables",acquire_mark)
	var wallet: String=D.wallet_name(source.item)
	# A dropped original coin (#3252 ...) joins its wallet only (user decision
	# 2026-12-08): no "[화폐]" key and no physical quantity entry below.
	var coin_wallet: String="" if not wallet.is_empty() or alias else preload("res://scripts/loot/legacy_item_migration523.gd").coin_drop_wallet(source.item)
	if not coin_wallet.is_empty():wallet=coin_wallet
	var key: String=wallet if not wallet.is_empty() else str(delivery.name)
	var inventory: Dictionary=world.inventory.duplicate(true)
	var gold: int=world.gold
	if wallet=="아데나":
		if gold<0 or gold>9007199254740991-quantity:return _fail("원본 재화 정수 범위 초과")
		gold+=quantity
	else:
		var before: int=_integer(inventory.get(key,0))
		if before<0 or before>9007199254740991-quantity:return _fail("원본 소지 수량 범위 초과")
		inventory[key]=before+quantity
		var carried: int=world.carried_weight.total(inventory,world.item_weight_index)
		if carried>world._carrying_capacity()*world.carried_weight.scale:
			var refused: Dictionary=_fail("기존 소지 무게 한도 초과 · 바닥 아이템 보존")
			refused["weight_units"]=carried-int(world._inventory_weight_units())
			return refused
	acquire_mark=FRAME_HITCH.detail_next("loot.acq_bag",acquire_mark)
	var physical:=PhysicalView.new()
	# Shallow: the suppliers below only add new physical IDs (each returns its
	# own copy); existing entries are never edited here, and shared entries keep
	# the ownership comparison against the live bag cheap.
	physical.item_instances=world.item_instances.duplicate(false);physical.next_item_instance_id=world.next_item_instance_id
	Transfer.restore_physical(physical,pending)
	var acquired: Dictionary={"item_instances":physical.item_instances,"next_item_instance_id":physical.next_item_instance_id} if not coin_wallet.is_empty() else Supply.prepare_pickup(pending,physical.item_instances,physical.next_item_instance_id)
	var symbols: Dictionary=world.growth.source523.prepare_pickup(pending,acquired.item_instances,int(acquired.next_item_instance_id))
	var instances: Dictionary=symbols.item_instances
	var next_id: int=int(symbols.next_item_instance_id)
	var stock: Script=load("res://scripts/loot/current523_native_stack.gd")
	if alias:
		var issued: Dictionary=STAGE.stage_one(world,world.inventory,world.item_instances,world.gold,int(source.item.source_item_class_id),quantity,
			int(source.item.source_bless_raw),{"kind":"source523_floor","source_drop_proof":source.proof})
		if not issued.get("ok",false):physical.free();return _fail(str(issued.get("error","기간 통합 본품 지급 실패")))
		inventory=issued.overrides.inventory
		gold=int(issued.overrides.gold)
		instances=issued.overrides.item_instances
	else:
		var granted: Dictionary=stock.call("stage_floor_grant",source.item,quantity,instances)
		if granted.get("handled",false):
			if not granted.get("ok",false):physical.free();return _fail("원본 물리 수량 영수증 생성 실패 · 바닥 보존")
			instances=granted.item_instances
	physical.free()
	# Newly created entries only: existing ones must stay byte-identical here.
	for uid: String in instances:
		if not world.item_instances.has(uid) and instances[uid] is Dictionary:instances[uid]=TRIM.entry(instances[uid])
	acquire_mark=FRAME_HITCH.detail_next("loot.acq_physical",acquire_mark)
	var receipt: Dictionary={"item_class_id":int(source.item.source_item_class_id),"bless_raw":int(source.item.source_bless_raw),"quantity":quantity,"inventory_key":key}
	# Read-only here: the payload below is only validated (validate_only), so
	# the live floor records are borrowed (same expiry boundary) instead of a
	# deep copy of every floor record on each pickup.
	var floor_started: int=FRAME_HITCH.now()
	var floor: Array=world.ground_loot.native_stack_validation_records() if world.ground_loot.has_method("native_stack_validation_records") else world._ground_drops_snapshot()
	FRAME_HITCH.detail("loot.pickup_floor",floor_started)
	var after: Array=[];var found: bool=false
	for entry: Dictionary in floor:
		if str(entry.get("id",""))==id:
			if found or not Identity.same(entry,pending):return _fail("선택 바닥 개체 변경 · 습득 취소")
			found=true
		else:after.append(entry)
	if not found:return _fail("선택 바닥 개체가 없습니다")
	var payload: Dictionary={"inventory":inventory,"item_instances":instances,"next_item_instance_id":next_id,"gold":gold,"ground_drops":after,"consumable_state":state}
	# The pickup is checked by the full save validation now and written by the
	# batched save (deferred_save, 10 s window; pause/quit save at once): one
	# file write per window instead of one per item, so a pickup no longer
	# serialises and writes the whole save in its frame. The floor removal and
	# the grant are written by the same save, so a crash before it loses both
	# together (the item is back on the floor, never duplicated).
	# Only checked here (validate_only returns before observe_staged_owner,
	# the one reader of authorizes()), and nothing changes the payload during
	# the check: the candidate is the payload itself, not a deep copy of the
	# whole bag on every pickup. Reset by assignment so the payload survives.
	_busy=true;_candidate=payload
	var validation_started: int=FRAME_HITCH.now()
	var checked: Error=world._save_game(true,payload,{},true)
	FRAME_HITCH.detail("loot.validate_staged_pickup",validation_started)
	_candidate={}
	if checked!=OK:
		_busy=false
		return _fail("원본 습득 검증 실패 · 바닥·소유 보존")
	acquire_mark=FRAME_HITCH.now()
	var taken: Dictionary=world.ground_loot.take(view,world.player.global_position,world._ground_pickup_radius())
	acquire_mark=FRAME_HITCH.detail_next("loot.acq_take",acquire_mark)
	if taken.is_empty():
		world.patch523_owner_state_problem="원본 습득은 저장됐지만 바닥 상태 채택 미확정 · 다시 불러오기 필요"
		_busy=false
		return _fail(world.patch523_owner_state_problem)
	world.inventory=inventory;world.item_instances=instances;world.next_item_instance_id=next_id;world.gold=gold
	world.consumable_service.import_state(state)
	FRAME_HITCH.detail("loot.acq_import",acquire_mark)
	_busy=false
	world._request_deferred_save()
	if alias:taken=taken.merged({"item_name":key,"item_record":delivery},true)
	return {"handled":true,"ok":true,"saved":false,"save_pending":true,"record":taken,"receipt":receipt}

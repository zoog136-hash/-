extends RefCounted
## 전체 복용 of the original 엘릭서 복용 popup: `count` doses of one stack in one
## save, under the same checks as one dose from the bag. A file of its own: the
## native stack code is part of the baked data key of every phone.
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const USE="res://scripts/loot/patch523_item_use.gd"

static func use(world: Node,uid: String,count: int) -> Dictionary:
	var runtime: Variant=world.get("half_elixir")
	if runtime==null:return _failure("하프 엘릭서 기능 연결 필요 · 아이템 보존")
	if STACK.busy or not world._patch523_item_allowed() or world.hp<=0 or world._option_awakening_busy():return _failure("지금은 하프 엘릭서를 사용할 수 없습니다")
	var owned: Dictionary=STACK.proof(world,uid)
	if owned.is_empty() or count<1 or count>int(owned.remaining) or STACK.profile(owned.record).get("kind")!="half_elixir_charge":return _failure("하프 엘릭서 수량을 다시 확인하세요")
	var record: Dictionary=owned.record
	var restriction: String=str(load(USE).call("eligibility",world,record))
	if not restriction.is_empty():return _failure(restriction)
	if count==1:return STACK.use_half_elixir_charge(world,uid,owned,record)
	var plan: Dictionary=runtime.plan_native_charge(STACK.whole(record.get("source_item_class_id")),STACK.D.item_definition(record).get("original_item",{}),count)
	if not plan.get("ok",false):return _failure(str(plan.get("message"))+" · 아이템 보존")
	var left: int=int(owned.remaining)-count
	var paid: Dictionary=STACK.stage_debit(world,[{"physical_id":uid,"quantity":count,"expected_quantity":owned.remaining,"expected_remaining":left,"source_native_stack_receipt":owned.receipt}])
	if not paid.get("ok",false):return _failure(str(paid.get("reason",paid.get("error","하프 엘릭서 수량 차감 검증 실패"))))
	var payload: Dictionary=paid.overrides
	payload[runtime.KEY]=plan.state
	STACK.busy=true
	runtime.busy=true
	var saved: Error=world._save_game(true,payload)
	runtime.busy=false
	STACK.busy=false
	if saved!=OK:return _failure("하프 엘릭서 저장 실패 · 포인트와 아이템 보존")
	world.inventory=payload.inventory
	world.item_instances=payload.item_instances
	world.consumable_service.import_state(payload.consumable_state)
	runtime.accept(plan.state)
	world.deferred_save.cancel()
	return {"handled":true,"ok":true,"saved":true,"consumed":count,"physical_id":uid,"remaining_quantity":left,"message":"하프 엘릭서 능력치 포인트 +%d" % count}

## 능력치 결정 of the original window: every staged ability (bonus ID ->
## purchases) in one save, or none, under the checks of one "invest" request.
static func invest(world: Node,staged: Dictionary) -> Dictionary:
	var runtime: Variant=world.get("half_elixir")
	if runtime==null:return {"ok":false,"message":"지금은 능력치를 결정할 수 없습니다"}
	if runtime.busy or runtime.save_blocked:return runtime.failure("다른 처리가 진행 중이거나 저장 보호 중입니다.")
	var problem: String=runtime.validate(runtime.state)
	if not problem.is_empty():return runtime.failure(problem)
	var source: Variant=runtime.source_for(runtime.state)
	if source==null or not source.pairs.has(runtime.state.context):return runtime.failure("지역과 월드를 먼저 선택해 주세요.")
	var selected: Dictionary=source.profile(runtime.state.context)
	var next: Dictionary=runtime.state.duplicate(true)
	for id: String in staged:
		var count: int=int(staged[id])
		if not selected.has(id) or count<1:return runtime.failure("현재 서버에 없는 투자 규칙입니다.")
		var purchases: int=int(next.allocations.get(id,0))+count
		if purchases*int(selected[id].raw.Cost)>source.cap(id,next.extension):return runtime.failure("능력치 한도를 초과합니다.")
		next.allocations[id]=purchases
	if staged.is_empty() or runtime.points_used(next)>int(next.points):return runtime.failure("능력치 포인트가 부족합니다")
	next.revision+=1
	problem=runtime.validate(next)
	if not problem.is_empty():return runtime.failure(problem)
	runtime.busy=true
	var saved: Error=world._save_game(true,{runtime.KEY:next})
	runtime.busy=false
	if saved!=OK:return runtime.failure("저장 실패 · 포인트를 변경하지 않았습니다.")
	runtime.accept(next)
	world.hp=mini(world.hp,world._effective_max_hp())
	world._update_hud("half_elixir_doses523.invest")
	return {"ok":true,"message":"능력치 투자를 저장했습니다."}

static func _failure(reason: String) -> Dictionary:
	return {"handled":true,"ok":false,"saved":false,"consumed":0,"reason":reason}

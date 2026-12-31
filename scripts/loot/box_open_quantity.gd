extends RefCounted
## A normal box request is limited by its physical balance. Prepare large
## random requests on private RNG state and recheck before a single commit.
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const USE=preload("res://scripts/loot/patch523_item_use.gd")
const CHANCE=preload("res://scripts/loot/box_original_chance523.gd")
const SUPPLIER=preload("res://scripts/loot/patch523_item_inventory.gd")
const CATALOG_STACK=STACK.CATALOG_STACK
const RETIRED_ITEMS=STACK.RETIRED_ITEMS
const D=STACK.D
const PERIOD=STACK.PERIOD
const NATIVE_FIELDS=STACK.NATIVE_FIELDS
const FRAME_HITCH=STACK.FRAME_HITCH
const SLICE_USEC := 2000
const PENDING := &"_opening_original_boxes"

# These require their own debit, lifetime, selection or possession rules.
static func _special(spec: Dictionary) -> bool:
	return spec.get("approx_reusable",false) or not spec.get("approx_possession_limits",[]).is_empty() \
		or spec.get("source_complex_card_reward",false) or spec.get("source_owned_lifetime_seconds",0)>0

static func limit(remaining: int, spec: Dictionary, _draws: int) -> int:
	return 1 if _special(spec) else remaining

static func quote(world: Node, uid: String, owned: Dictionary, spec: Dictionary) -> Dictionary:
	var maximum: int=limit(int(owned.remaining),spec,int(world.ui_preferences.get("patch523_reward_bag_draw_count",1)))
	return {"uid":uid,"remaining":owned.remaining,"receipt":owned.receipt.duplicate(true),"maximum":maximum,
		"save":world.base_save_path(),"name":str(owned.get("key",owned.record.name))}

## The box that was asked about: the same owned stack. Its size may change
## meanwhile (AUTO opens one, a drop joins it).
static func same_box(one: Dictionary, two: Dictionary) -> bool:
	return ["uid","receipt","save","name"].all(func(key: String) -> bool: return one.get(key)==two.get(key))

static func prompt(world: Node, offer: Dictionary) -> Dictionary:
	var accept: Callable=func(count: int) -> void:
		if count<1 or count>int(offer.maximum) or world.base_save_path()!=offer.save:return
		var reference: String=offer.name if offer.uid.is_empty() else offer.name+"@@@"+offer.uid
		world._activate_inventory_input(reference,false,{"box_quote":offer,"box_count":count})
	return ask(world,offer,accept)

# The viewer may have gone away before the preceding choice window exits.
# Do not retain a live dialog, or allow a second delivery from the same callback.
## `picked` > 0: the original 선택 보상 window already took the count.
static func ask(world: Node, offer: Dictionary, apply: Callable, picked: int=0) -> Dictionary:
	var controller: Variant=world.hud.get("original_main_ui_controller")
	var state: Dictionary={"done":false}
	var accept: Callable=func(count: int) -> void:
		if state.done or not is_instance_valid(world) or not world.is_inside_tree():return
		state.done=true
		if count<1 or count>int(offer.maximum) or world.base_save_path()!=offer.save:return
		apply.call(count)
	if picked>0:
		accept.call(picked)
		return {"handled":true,"silent":true}
	if is_instance_valid(controller) and controller.has_method("try_open_quantity") and controller.try_open_quantity(offer.maximum,accept).get("handled",false):
		return {"handled":true,"silent":true}
	return {"handled":true,"ok":false,"reason":"원본 수량 입력 창을 열 수 없습니다 · 상자 보존"}

## Merge only identical original rows. Separate openings still draw independently.
static func append_rewards(into: Array, rewards: Array, indices: Dictionary, copies: int=1) -> bool:
	for reward: Dictionary in rewards:
		var key: Dictionary=reward.duplicate()
		key.erase("amount")
		var amount: int=int(reward.get("amount",1))
		if amount<1 or amount!=reward.get("amount",1):return false
		@warning_ignore("integer_division")
		if copies<1 or amount>9007199254740991/copies:return false
		amount*=copies
		if not indices.has(key):
			indices[key]=into.size()
			into.append(reward.merged({"amount":amount},true))
			continue
		var row: Dictionary=into[indices[key]]
		if int(row.amount)>9007199254740991-amount:return false
		row.amount=int(row.amount)+amount
	return true

static func roll(spec: Dictionary, class_id: int, candidate: RandomNumberGenerator, draws: int, count: int) -> Dictionary:
	var rewards: Array=[]
	var indices: Dictionary={}
	var fixed: bool=spec.get("kind") in ["guaranteed_bag","source_event_box"]
	for opening: int in (1 if fixed else count):
		var selected: Dictionary=CHANCE.draw(spec,class_id,candidate,draws)
		if count<1 or not selected.get("ok",false):return {"ok":false}
		if count==1:return selected
		if not append_rewards(rewards,selected.rewards,indices,count if fixed else 1):return {"ok":false}
	return {"ok":not rewards.is_empty() or spec.get("unfilled_gives_nothing",false),"rewards":rewards}

## The yield boundary never holds a debited bag. Even if another game
## action consumes RNG or changes the owner, no partially rolled award can
## be saved. Only the original reward selector knows a single draw's rules.
static func prepare_random(world: Node, count: int, pick: Callable, finish: Callable) -> void:
	if world.has_meta(PENDING):return
	world.set_meta(PENDING,true)
	var rewards: Array=[]
	var indices: Dictionary={}
	var start:=Time.get_ticks_usec()
	for i: int in count:
		var part: Dictionary=pick.call()
		if not part.get("ok",false) or not append_rewards(rewards,part.rewards,indices):
			world.remove_meta(PENDING)
			world.hud.show_message(str(part.get("reason","상자 결과 확인 실패 · 상자 보존")))
			return
		if i+1<count and Time.get_ticks_usec()-start>=SLICE_USEC:
			await world.get_tree().process_frame
			if not is_instance_valid(world) or not world.is_inside_tree():return
			start=Time.get_ticks_usec()
	world.remove_meta(PENDING)
	finish.call(rewards)

static func _random_batch(world: Node, uid: String, owned: Dictionary, record: Dictionary, spec: Dictionary, class_id: int, draws: int, count: int, candidate: RandomNumberGenerator, origin: Dictionary) -> void:
	var offer:=quote(world,uid,owned,spec)
	# Combat rolls on world.rng while the draws are spread over frames; that
	# is no reason to refuse the opening (its candidate rolls on its own).
	var pick:=func() -> Dictionary:return CHANCE.draw(spec,class_id,candidate,draws)
	var finish:=func(rewards: Array) -> void:
		var current:Dictionary=STACK.proof(world,uid) if not uid.is_empty() else owned.merged({"remaining":int(world.inventory.get(offer.name,0))},true)
		if current.is_empty() or int(current.remaining)<count or not same_box(quote(world,uid,current,spec),offer) or current.record!=record or world._item_locked(offer.name,uid) or world._item_locked(offer.name) \
				or not _eligible(world,record,spec) or STACK.current_class(world)!=class_id or not world.ui_preferences.get("patch523_source_reward_bags_enabled",true) \
				or world.rng.seed!=candidate.seed or draws!=clampi(int(world.ui_preferences.get("patch523_reward_bag_draw_count",1)),1,10):
			world.hud.show_message("개봉 조건이 변경되었습니다 · 상자 보존")
			return
		var result:=_commit(world,uid,current,record,spec,rewards,candidate,origin,count)
		if result.get("ok",false):
			world.quest_auto.refresh_context(world)
			world.hud.refresh_inventory(world.inventory)
			if (result.get("cards",[]) as Array).is_empty():world.publish_bag_change_hud("box_open_quantity._random_batch")
			else:world._update_hud("box_open_quantity._random_batch")
		world.hud.show_message(str(result.get("message",result.get("reason","상자 보존"))))
	prepare_random(world,count,pick,finish)

static func _failure(reason: String) -> Dictionary:
	return {"handled":true,"ok":false,"saved":false,"consumed":0,"reason":reason}

# Only a new bag gesture can fall through to the ordinary single-item path.
# A stale keypad callback must never activate another stack (even one unit).
static func activate(world: Node, name_key: String, uid: String, record: Dictionary, input: Dictionary) -> Dictionary:
	var confirming: bool=input.has("box_quote")
	var stale: String="선택한 상자가 변경되었습니다 · 다시 선택하세요"
	var balance: Variant=world.inventory.get(name_key,0)
	if not STACK.integer(balance) or balance<1:
		return _failure(stale) if confirming else {}
	if world._item_locked(name_key) or (not uid.is_empty() and world._item_locked(name_key,uid)):
		return _failure("잠긴 상자입니다 · 잠금을 해제한 뒤 다시 선택하세요") if confirming else {}
	var owned: Dictionary={}
	if uid.is_empty() and not record.get("source_m_native_item",false):
		if record.get("name")!=name_key:return _failure(stale) if confirming else {}
		var action: Dictionary=CATALOG_STACK.action_record(world,record)
		if not action.is_empty() and CATALOG_STACK.holds_plain(world,name_key):
			owned={"ownership_kind":"catalog","record":action,"key":name_key,"remaining":int(balance),
				"receipt":{"source":record.source,"source_id":record.sourceId,"inventory_key":name_key,"item_class_id":action.source_item_class_id}}
	else:
		# Avoid another full profile lookup for potions and all other non-boxes.
		var kind: Variant=NATIVE_FIELDS.field_view(record,"source_use_spec",{}).get("kind")
		if kind not in ["source_selectable_reward","source_selectable_bag","guaranteed_bag","source_weighted_bag","mixed_rewards_bag","source_event_box"]:
			return _failure(stale) if confirming else {}
		if uid.is_empty():
			# Name-only native balances use the same first unlocked receipt or
			# legacy adoption as try_use. Never adopt or rebind on confirmation.
			if confirming:return _failure(stale)
			for id: String in world.item_instances:
				var row: Variant=world.item_instances[id]
				if row is Dictionary and row.get("name")==name_key and row.has(STACK.RECEIPT) and not world._item_locked(name_key,id):
					uid=id
					break
			if uid.is_empty():
				var original: Dictionary=STACK.profile(record)
				if original.get("kind") not in ["bag","selection"] or _special(original.spec) or not _eligible(world,record,original.spec):return {}
				if RETIRED_ITEMS.retired_reference(name_key) or RETIRED_ITEMS.QUEST_ONLY.matches_reference(record,name_key):return {}
				var adopted: Dictionary=STACK.adopt_plain_balance(world,name_key,record)
				if not adopted.get("ok",false):return _failure(stale)
				uid=str(adopted.id)
		owned=STACK.proof(world,uid)
		if owned.get("record",{}).get("name")!=name_key:owned={}
	if owned.is_empty() or int(owned.remaining)<1:return _failure(stale) if confirming else {}
	var profile: Dictionary=STACK.profile(owned.record)
	if profile.get("kind") not in ["bag","selection"] or (uid.is_empty() and profile.kind!="bag"):return _failure(stale) if confirming else {}
	if world.has_meta(PENDING):return _failure("상자 개봉 처리 중")
	var spec: Dictionary=CHANCE.spec(profile.spec)
	if _special(spec):return _failure(stale) if confirming else {}
	var named: Dictionary=world._find_catalog_item_record(name_key)
	if RETIRED_ITEMS.retired_reference(name_key) or RETIRED_ITEMS.record(named) or RETIRED_ITEMS.QUEST_ONLY.matches_reference(named,name_key):
		return _failure(RETIRED_ITEMS.REASON)
	var maximum: int=limit(int(owned.remaining),spec,int(world.ui_preferences.get("patch523_reward_bag_draw_count",1)))
	if not confirming and maximum==1 and profile.kind=="selection":return {}
	if not _eligible(world,owned.record,spec):
		if not confirming and maximum==1:return {}
		# The item's own refusal (e.g. its ItemClass names other classes), as a
		# single box and the quick slot give it; else the generic one.
		var refused: String=USE.eligibility(world,owned.record)
		return _failure(refused if not refused.is_empty() else "현재 상자를 사용할 수 없습니다 · 상자 보존")
	# A bag the opening would refuse (an unusable reward left in its pool, a
	# missing supplier, ...) says so now, as one tap and the quick slot do,
	# instead of offering a count first.
	if profile.kind=="bag":
		var refused_bag: String=STACK.bag_refusal(world,spec)
		if not refused_bag.is_empty():return _failure(refused_bag)
	if profile.kind=="selection":
		if confirming:return _failure(stale)
		var pending: Dictionary=STACK.try_use(world,name_key,uid,false)
		if pending.get("requires_original_selection",false) and pending.get("selection_groups",[]).size()<=1:
			pending["quantity_offer"]=quote(world,uid,owned,spec)
		return pending
	var count: Variant=1
	if confirming:
		count=input.get("box_count")
		# MAX opens what is left of the stack; a typed count must still be there.
		if STACK.integer(count) and count==input.box_quote.get("maximum"):count=mini(int(count),maximum)
		if maximum<1 or not STACK.integer(count) or count<1 or count>maximum or not same_box(quote(world,uid,owned,spec),input.box_quote):return _failure(stale)
	elif maximum>1 and not input.get("one",false):
		return prompt(world,quote(world,uid,owned,spec))
	# Match the native owner's aggregate balance check before any rolls.
	# Only for a box being opened, never on a frame tick or while prompting.
	var total: int=0
	for id: String in world.item_instances:
		var entry: Variant=world.item_instances[id]
		if not entry is Dictionary or entry.get("name")!=name_key:continue
		if uid.is_empty():return _failure(stale)
		if not entry.has(STACK.RECEIPT):continue
		var exact: Dictionary=STACK.proof(world,id)
		if exact.is_empty() or int(exact.remaining)>int(balance)-total:return _failure(stale)
		total+=int(exact.remaining)
	return _roll_batch(world,uid,owned,owned.record,spec,int(count))

## The quick slot, its AUTO and every other single use take one box. A box
## whose random reward has its original chance (box_original_chance523) opens
## here, by the same draw as the bag's quantity opening; {} leaves the item to
## the stack owner.
static func open_one(world: Node, name_key: String, uid: String, record: Dictionary) -> Dictionary:
	var action: Dictionary=record if record.get("source_m_native_item",false) else CATALOG_STACK.action_record(world,record)
	var spec: Variant=NATIVE_FIELDS.field_view(action,"source_use_spec",{})
	if not spec is Dictionary or not spec.get("approx_renormalized",false) or is_same(CHANCE.spec(spec),spec):return {}
	return activate(world,name_key,uid,record,{"one":true})

static func _eligible(world: Node, record: Dictionary, spec: Dictionary) -> bool:
	if STACK.busy or world.quest_service.save_blocked or not str(world.patch523_owner_state_problem).is_empty():return false
	if not world._patch523_item_allowed() or world.hp<=0 or world._option_awakening_busy():return false
	if RETIRED_ITEMS.record(record) or not USE.eligibility(world,record).is_empty():return false
	if not spec.get("can_use_when_invisible",false) and world.is_player_concealed():return false
	return float(world.item_use_cooldowns.get("m523:item:"+str(record.source_item_class_id),0.0))<=0

# Batch random rolls must validate the whole original pool, not only winners.
static func _roll_batch(world: Node,uid: String,owned: Dictionary,record: Dictionary,spec: Dictionary,openings: int) -> Dictionary:
	var described: bool = spec.get("kind") == "source_event_box"
	var weighted: bool = spec.get("kind") in ["source_weighted_bag","mixed_rewards_bag"]
	if spec.get("activation_status")!="unrestricted" or (not described and not weighted and spec.get("kind")!="guaranteed_bag"):return _failure("원본 상자 실행 정의 연결 필요")
	var requirements: Dictionary=spec.get("item_requirements",{})
	if requirements.get("targetting_type_id")!=1 or not str(requirements.get("service_region_code","")).is_empty():return _failure("원본 상자 사용 대상·서비스 조건 미지원")
	if weighted and not world.ui_preferences.get("patch523_source_reward_bags_enabled",true):return _failure("기존 원본 확률상자 선택 정책이 꺼져 있습니다 · 상자 보존")
	var class_id: int=STACK.current_class(world);var needs_class: bool=weighted
	for reward: Dictionary in spec.get("rewards",[]):
		if not reward.get("class_ids",[]).is_empty():needs_class=true
	if needs_class and class_id<=0:return _failure("정확한 현재 원본 직업 정체 연결 필요 · 클래스 풀을 합치지 않습니다")
	var quote_started: int = FRAME_HITCH.now()
	for reward: Dictionary in spec.get("rewards",[]):
		if not USE.class_matches(reward.get("class_ids",[]),class_id) and not class_id in spec.get("approx_class_pool",[]):continue
		if reward.get("entity_type_id")==0 and int(reward.get("probability_raw",0))<=0:continue
		if RETIRED_ITEMS.display_reward(reward): return _failure(RETIRED_ITEMS.REASON+" · 상자 보존")
		if reward.has("approx_card"):
			if STACK.card_binding(world,str(reward.approx_card.card_kind),int(reward.approx_card.card_id)).is_empty():return _failure("지급할 원본 카드 자료가 미설치 상태입니다 · 상자 보존")
			continue
		var definition: Dictionary=D.definition_id(str(PERIOD.canonical(int(reward.get("item_class_id",0)))))
		var item: Dictionary=D.variant_item(definition.get("native_record",{}),int(reward.get("bless_raw",0)))
		if item.is_empty() or definition.get("original_item",{}).get("TestItem")!=false or definition.get("excluded",false) or not NATIVE_FIELDS.field(item,"source_condition_pending",[]).is_empty():return _failure("전체 원본 보상 정체·사용 공급 조건 미연결 · 후보 제거 없이 상자 보존")
		var deadline: String=D.deadline_problem(item,int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540)))
		if not deadline.is_empty():return _failure(deadline)
		var ready: Dictionary=SUPPLIER.quote_grant(world,{"item_class_id":int(reward.item_class_id),"amount":int(reward.amount),"bless_raw":int(reward.bless_raw),"enchant":int(reward.enchant)})
		if not ready.get("ok",false):return _failure(str(ready.get("error","전체 원본 보상 공급자 연결 대기")))
	FRAME_HITCH.detail("item.box_reward_preflight",quote_started)
	var candidate_rng:=RandomNumberGenerator.new();candidate_rng.seed=world.rng.seed;candidate_rng.state=world.rng.state
	var origin: Dictionary
	if described:
		origin={"kind":"twilight_event_box_from_description","story_desc_id":spec.story_desc_id,"omitted_quest_ids":spec.omitted_quest_ids,"approximation":spec.approximation}
	else:
		origin={"kind":"current_original_native_bag","lucky_bag_class_id":spec.lucky_bag_class_id,"draw_count_origin":spec.get("draw_count_origin","all_source_IsGiven")}
	var draws:=clampi(int(world.ui_preferences.get("patch523_reward_bag_draw_count",1)),1,10)
	if weighted and openings>32:
		_random_batch(world,uid,owned,record,spec,class_id,draws,openings,candidate_rng,origin)
		return {"handled":true,"silent":true}
	var selected: Dictionary=roll(spec,class_id,candidate_rng,draws,openings)
	if not selected.get("ok",false):return _failure("원본 전체 보상 풀·선택 계약 불일치")
	return _commit(world,uid,owned,record,spec,selected.rewards,candidate_rng,origin,openings)

## `request` with the number the same stack holds now: a drop that joined it
## while the reward was being chosen is no reason to refuse.
static func current_request(world: Node, request: Dictionary) -> Dictionary:
	var owned: Dictionary=STACK.proof(world,str(request.get("physical_id",""))) if request.has(STACK.RECEIPT) else {}
	if owned.is_empty() or owned.receipt!=request[STACK.RECEIPT]:return request
	return request.merged({"expected_quantity":owned.remaining,"expected_remaining":int(owned.remaining)-int(request.quantity)},true)

static func prompt_selected(owner: WeakRef, pending: Dictionary, selection: int, picked: int=0) -> void:
	var world: Node=owner.get_ref()
	if not is_instance_valid(world) or not world.is_inside_tree():return
	var offer: Dictionary=pending.quantity_offer
	if world.base_save_path()!=offer.save:return
	var accept: Callable=func(count: int) -> void:
		var owned: Dictionary=STACK.proof(world,offer.uid)
		if count==offer.maximum and not owned.is_empty():count=mini(count,int(owned.remaining))
		if owned.is_empty() or world._item_locked(offer.name) or world._item_locked(offer.name,offer.uid) or int(owned.remaining)<count or owned.receipt!=offer.receipt:
			world.hud.show_message("선택한 상자가 변경되었습니다 · 다시 선택하세요")
			return
		var prior: Array=[]
		prior.resize(count-1)
		prior.fill(selection)
		var result: Dictionary=world.consumable_service.claim_owned_original_selection(pending.original_item,current_request(world,pending.ownership_request),selection,prior)
		world.hud.show_message(str(result.get("message",result.get("reason","선택 상자 보존"))))
	var response:=ask(world,offer,accept,picked)
	if not response.get("silent",false):world.hud.show_message(response.reason)

# Use a fresh single-box ownership/eligibility quote to validate every pick
# against the current original selection rows before the one atomic debit.
static func claim(world: Node, original: Dictionary, request: Dictionary, selection: Variant, prior: Array) -> Dictionary:
	# Leave quest receipts and grouped selectors with the original owner.
	if prior.is_empty() and (request.has("quest_reward_receipt") or selection is Array):
		return STACK.claim_original_selection(world,original,request,selection)
	if request.has("quest_reward_receipt"):return _failure("선택 수량이 변경되었습니다")
	var pending: Dictionary=STACK.quote_original_selection(world,original,request)
	if not pending.get("requires_original_selection",false):return pending
	var uid: String=request.physical_id
	var owned: Dictionary=STACK.proof(world,uid)
	if owned.is_empty():return _failure("선택 상자 보유 확인 필요")
	var record: Dictionary=USE.action_record(world,owned.record)
	var spec: Dictionary=NATIVE_FIELDS.full(record).get("source_use_spec",{})
	if prior.is_empty() and _special(spec):return STACK.claim_original_selection(world,original,request,selection)
	if prior.size()+1>limit(int(owned.remaining),spec,1):return _failure("선택 수량이 변경되었습니다")
	var combined: Array=[]
	var indices: Dictionary={}
	var count:=prior.size()+1
	var repeated:bool=prior.all(func(id):return id==selection)
	var ids: Array=[selection] if repeated else prior+[selection]
	var plans: Dictionary={}
	for choice_id: Variant in ids:
		if not STACK.integer(choice_id) or int(choice_id)<=0:return _failure("선택 행 확인 필요")
		if not plans.has(choice_id):
			var fresh: Array=STACK._match_original_choices(pending,{int(choice_id):true})
			if fresh.size()!=1:return _failure("원문 선택 행 불일치")
			var part: Dictionary=_plan_selection(world,spec,fresh[0])
			if not part.get("ok",false):return part
			plans[choice_id]=part.rewards
		if prior.is_empty():
			combined=plans[choice_id]
		elif not append_rewards(combined,plans[choice_id],indices,count if repeated else 1):
			return _failure("원문 보상 수량 확인 필요")
	var candidate:=RandomNumberGenerator.new()
	candidate.seed=world.rng.seed
	candidate.state=world.rng.state
	var origin: Dictionary={"kind":"current_original_selected_boxes","selection_entity_ids":ids}
	if prior.is_empty():
		# Keep the single-choice receipt shape, including initial enchant policy.
		var picked: Dictionary=combined.back()
		if picked.has("exact_choice_card"):
			origin={"kind":"current_original_selected_card","reward_id":spec.reward_id,"select_reward_id":spec.select_reward_id,"selection_entity_id":int(selection)}
		elif spec.kind=="source_selectable_bag":
			origin={"kind":"current_original_selected_bag_reward","lucky_bag_class_id":spec.lucky_bag_class_id,"selection_entity_id":int(selection),"select_count_origin":spec.get("select_count_origin","")}
		else:
			var kind: String="current_original_complex_selected_reward" if spec.get("source_complex_reward",false) else "current_original_selected_reward"
			origin={"kind":kind,"reward_id":spec.reward_id,"select_reward_id":spec.select_reward_id,"selection_entity_id":int(selection),"initial_enchant_origin":picked.initial_enchant_origin,"original_initial_enchant":picked.original_initial_enchant}
	return _commit(world,uid,owned,record,spec,combined,candidate,origin,count)

static func _plan_selection(world: Node,spec: Dictionary,selected: Dictionary) -> Dictionary:
	if selected.has("exact_choice_card"):
		return {"ok":true,"rewards":[selected]}
	var output: Dictionary=D.definition_id(str(PERIOD.canonical(int(selected.get("item_class_id",0)))))
	var item: Dictionary=D.variant_item(output.get("native_record",{}),int(selected.get("bless_raw",0)))
	if item.is_empty() or output.get("original_item",{}).get("TestItem")!=false or output.get("excluded",false) or not NATIVE_FIELDS.field(item,"source_condition_pending",[]).is_empty():return _failure("선택한 원문 보상 공급 정체·조건 연결 대기")
	var deadline: String=D.deadline_problem(item,int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540)))
	if not deadline.is_empty():return _failure(deadline)
	if spec.get("kind")=="source_selectable_bag":
		if not STACK.integer(selected.get("enchant")) or not STACK.integer(selected.get("amount")) or int(selected.amount)<1:return _failure("선택한 원본 상자 행의 수량·강화 값 확인 필요")
		return {"ok":true,"rewards":[selected]}
	var local_initial: bool=selected.get("enchant")==null and D.equipment(item)
	if local_initial and not world.ui_preferences.get("patch523_select_reward_initial_zero_enabled",true):return _failure("선택 장비 초기 +0 자체 규칙 사용 안함 · 상자 보존")
	selected["original_initial_enchant"]=selected.get("enchant")
	selected["initial_enchant_origin"]="twilight_configured_default_zero" if local_initial else "not_equipment_initial_enchant"
	selected["enchant"]=0 # Original Reward has no initial enchant field; policy is explicit above.

	var rewards: Array=[selected]
	if spec.get("source_complex_reward",false):
		var fixed: Array=spec.get("fixed_rewards",[])
		if fixed.size()!=1:return _failure("원문 확정 보상 자료 불일치 · 상자 보존")
		var guaranteed: Dictionary=fixed[0].duplicate(true)
		var guaranteed_definition: Dictionary=D.definition_id(str(STACK.whole(guaranteed.get("item_class_id"))))
		var guaranteed_item: Dictionary=D.variant_item(guaranteed_definition.get("native_record",{}),STACK.whole(guaranteed.get("bless_raw")))
		if guaranteed_item.is_empty() or guaranteed_definition.get("original_item",{}).get("TestItem")!=false or guaranteed_definition.get("excluded",false) or D.equipment(guaranteed_item) or not NATIVE_FIELDS.field(guaranteed_item,"source_condition_pending",[]).is_empty():return _failure("원문 확정 보상 공급 조건 미연결 · 상자 보존")
		var fixed_deadline: String=D.deadline_problem(guaranteed_item,int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540)))
		if not fixed_deadline.is_empty():return _failure(fixed_deadline)
		guaranteed["original_initial_enchant"]=null
		guaranteed["initial_enchant_origin"]="not_equipment_initial_enchant"
		guaranteed["enchant"]=0
		rewards.push_front(guaranteed)
	return {"ok":true,"rewards":rewards}


# A batch has one debit, one supplier proposal, one RNG snapshot and one
# protected write. Timed, reusable and quest boxes never enter here.
# Weight is still counted after acquisition. Slot capacity applies before saving.
const NO_SPACE_ONE := "가방 공간 부족 · 가방을 비운 뒤 다시 여세요"

static func _commit(world: Node,uid: String,owned: Dictionary,record: Dictionary,spec: Dictionary,rewards: Array,candidate_rng: RandomNumberGenerator,origin: Dictionary,openings: int) -> Dictionary:
	if openings<1 or _special(spec) or openings>limit(int(owned.remaining),spec,int(world.ui_preferences.get("patch523_reward_bag_draw_count",1))):
		return _failure("일괄 개봉 조건이 변경되었습니다")
	if openings>1:origin=origin.merged({"openings":openings})
	for reward: Dictionary in rewards:
		if RETIRED_ITEMS.display_reward(reward): return _failure(RETIRED_ITEMS.REASON+" · 상자 보존")
		if int(reward.amount)>world.hud.lineage_inventory_ui._slot_capacity() and not reward.has("approx_card") and not reward.has("exact_choice_card"):
			var definition:Dictionary=D.definition_id(str(PERIOD.canonical(int(reward.item_class_id))))
			if D.equipment(definition.get("native_record",{})):return _failure(NO_SPACE_ONE if openings==1 else "가방 공간 부족 · 수량을 줄여 다시 선택하세요")
	var phase: int=FRAME_HITCH.now()
	var request: Dictionary={"physical_id":uid,"quantity":openings,"expected_quantity":owned.remaining,"expected_remaining":int(owned.remaining)-openings,"source_native_stack_receipt":owned.receipt.duplicate(true)}
	var paid: Dictionary={}
	if owned.get("ownership_kind") == "catalog":
		var key: String = str(owned.key)
		var current: Dictionary = CATALOG_STACK.action_record(world,world._find_catalog_item_record(key))
		if current != record or STACK.profile(current).get("kind") != "bag" or world._item_locked(key) or not CATALOG_STACK.holds_plain(world,key) or int(world.inventory[key]) != int(owned.remaining):
			return _failure("기존 상자의 원본 식별·수량이 바뀌었습니다")
		var balance: Dictionary = world.inventory.duplicate()
		if int(balance[key])==openings:balance.erase(key)
		else:balance[key]=int(balance[key])-openings
		paid={"ok":true,"overrides":{"inventory":balance,"item_instances":world.item_instances}}
	else:
		paid=STACK.stage_debit(world,[request],true)
	if not paid.get("ok",false):return _failure(str(paid.get("reason",paid.get("error","원본 상자 입력 차감 소유자 연결 필요"))))
	phase=FRAME_HITCH.detail_next("item.box_debit",phase)
	var view:=STACK.SupplierView.new();view.host=world;view.inventory=paid.overrides.inventory;view.item_instances=paid.overrides.item_instances;view.gold=world.gold
	var grants: Array=[];var cards: Array=[]
	for reward: Dictionary in rewards:
		if reward.has("approx_card") or reward.has("exact_choice_card"):cards.append(reward);continue
		grants.append({"item_class_id":int(reward.item_class_id),"amount":int(reward.amount),"bless_raw":int(reward.bless_raw),"enchant":int(reward.enchant)})
	origin=origin.duplicate(true)
	origin.merge({"source_definition_archive":STACK.SOURCE.identity(),"input_physical_id":uid,"input_receipt":owned.receipt.duplicate(true),"input_ownership_kind":owned.get("ownership_kind","native"),"source_rewards":rewards.duplicate(true)})
	var awarded: Dictionary=SUPPLIER.stage(view,grants,origin,true) if not grants.is_empty() else {"ok":true,"overrides":paid.overrides.duplicate(true)}
	view.free()
	if not awarded.get("ok",false):return _failure(str(awarded.get("error","원본 상자 결과 지급 후보 연결 실패")))
	phase=FRAME_HITCH.detail_next("item.box_supply",phase)
	var payload: Dictionary=awarded.overrides
	if not payload.has("gold"):payload["gold"]=world.gold
	# TWILIGHT 근사 (2): a test card item reward is the card itself, given to the card owner.
	var card_outcomes: Array=[]
	if not cards.is_empty():
		var scratch: Object=preload("res://scripts/card_draw_fusion.gd").new()
		scratch.configure(world.catalog_db);scratch.import_state(world.card_draw_fusion.export_state())
		for reward: Dictionary in cards:
			var exact: bool=reward.has("exact_choice_card")
			var binding: Dictionary=reward.get("exact_choice_card",reward.get("approx_card",{}))
			var category: String=str(binding.card_kind)
			var card: Dictionary=STACK.card_binding(world,category,int(binding.card_id))
			if card.is_empty():return _failure("지급할 원본 카드 자료가 미설치 상태입니다 · 상자 보존")
			for copy: int in range(maxi(1,int(reward.get("amount",1)))):
				var identity: Dictionary={"source_snapshot":"patch523","item_class_id":int(reward.item_class_id),"card_id":int(binding.card_id),"buff_card_cannot_swap":false,"bless":int(reward.get("bless_raw",1)),"input_physical_id":uid,"input_receipt":owned.receipt.duplicate(true)}
				if exact:identity["selection_entity_id"]=int(reward.source_entity_id)
				else:identity["approximation"]="TWILIGHT_BAG_TEST_CARD_REWARD"
				var outcome: Dictionary=scratch.receive_source_card(category,card,identity)
				if not outcome.get("ok",false):return _failure(str(outcome.get("error","원본 카드 지급 실패"))+" · 상자 보존")
				card_outcomes.append({"category":category,"name":str(card.get("name","")),"exact_choice":exact})
		payload["card_draw_fusion"]=scratch.export_state()
	phase=FRAME_HITCH.detail_next("item.box_cards",phase)
	if not preload("res://scripts/loot/box_reward_slots.gd").fits(world,payload):
		return _failure(NO_SPACE_ONE if openings==1 else "가방 공간 부족 · 수량을 줄여 다시 선택하세요")
	var state: Dictionary=paid.overrides.consumable_state if paid.overrides.has("consumable_state") else world.consumable_service.export_state()
	# One opening id for this result (visual commit key); the result itself is
	# the granted items, not a kept journal row.
	var receipt_id: String=Crypto.new().generate_random_bytes(16).hex_encode()
	state.erase(STACK.BAG_USES);payload["consumable_state"]=state
	payload["item_use_cooldowns"]=USE.next_cooldowns(world,record,spec)
	payload["patch523_transaction_rng"]={"schema":1,"seed":str(candidate_rng.seed),"state":str(candidate_rng.state)}
	phase=FRAME_HITCH.detail_next("item.box_prepare",phase)
	# Leave the shared owner's writer, transition guards and backup policy intact.
	var saved: Error=STACK.sealed_save(world,payload)
	phase=FRAME_HITCH.detail_next("item.box_save",phase)
	if saved!=OK:
		return _failure(STACK.refused_save(world,"원본 상자 저장 실패·결과 미확정 · 정상 저장 불러오기 전 재개봉 중지"))
	world.inventory=payload.inventory;world.item_instances=payload.item_instances;world.gold=int(payload.gold);world.item_use_cooldowns=payload.item_use_cooldowns;world.consumable_service.import_state(state)
	SUPPLIER.note_committed_acquisitions(world,awarded.get("acquired_classes",{}))
	if payload.has("card_draw_fusion"):
		world.card_draw_fusion.import_state(payload.card_draw_fusion);world._invalidate_equipment_static()
		if world.get("card_collections")!=null:world.card_collections.invalidate()
		for card: Dictionary in card_outcomes:world.hud.append_log("원본 상자 카드 지급 · %s (%s)%s" % [card.name,card.category,"" if card.exact_choice else " · TWILIGHT 근사"])
	world.rng.seed=candidate_rng.seed;world.rng.state=candidate_rng.state;world.deferred_save.cancel()
	FRAME_HITCH.detail("item.box_adopt",phase)
	var sprite: int=int(spec.get("consume_effect_sprite_id",0))
	if sprite>0:world.option_awakening.combat.emit_sprite(sprite,world.player)
	var result: Dictionary={"handled":true,"ok":true,"saved":true,"consumed":openings,"physical_id":uid,"remaining_quantity":int(owned.remaining)-openings,"source_bag_receipt_id":receipt_id,"rewards":rewards,"cards":card_outcomes,"message":STACK.acquired_message(rewards,"원본 선택 보상을 지급했습니다" if spec.kind in ["source_selectable_reward","source_selectable_bag"] else "원본 상자 보상을 지급했습니다")}
	if spec.kind == "source_event_box":
		result.message = "발록 이벤트 상자 보상을 지급했습니다 · TWILIGHT 추정"
		if not spec.omitted_quest_ids.is_empty(): result.message += " · 종료된 퀘스트 이용권 제외"
	if rewards.is_empty():result.message=CHANCE.NOTHING
	return STACK.committed_use_context(result,record,sprite,sprite>0,"box_open_quantity._commit")

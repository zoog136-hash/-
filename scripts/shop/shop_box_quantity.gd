extends RefCounted
## Runtime only. Do not move this input adapter into the skill index's
## source523_cash_packages producer. A shop box is a name balance, not
## a native item receipt. Both use the same original bag amount keypad.
const Cash=preload("res://scripts/shop/source523_cash_packages.gd")
const Quantity=preload("res://scripts/loot/box_open_quantity.gd")
const STALE_BOX="선택한 상자가 변경되었습니다 · 다시 선택하세요"

static func card_bag(spec: Dictionary) -> bool:
	if spec.get("kind")!="bag" or spec.entries.is_empty():return false
	for row: Dictionary in spec.entries:
		if Cash.card_reference(int(row.item_class_id)).is_empty():return false
	return true

static func quote(world: Node, item: String, spec: Dictionary) -> Dictionary:
	if spec.get("kind") not in ["select","bag"] or card_bag(spec):return {}
	var stock: int=int(world.inventory.get(item,0))
	var maximum:=stock
	if maximum<2:return {}
	return {"uid":"","name":item,"cash_id":int(spec.item_class_id),"class_id":Cash.current_class(world),
		"save":world.base_save_path(),"remaining":stock,"maximum":maximum}

## MAX opens what is left when AUTO opened one meanwhile.
static func left_of(world: Node, offer: Dictionary, count: Variant) -> Variant:
	return maxi(1,mini(count,int(world.inventory.get(offer.name,0)))) if count is int and count==offer.maximum else count

## The same shop box with at least `count` left.
static func current_offer(world: Node, offer: Dictionary, count: int=1) -> bool:
	if not is_instance_valid(world) or Cash.busy or world._item_locked(offer.name) or world.hp<=0:return false
	if not world._patch523_item_allowed() or world._option_awakening_busy():return false
	var record: Dictionary=world._find_catalog_item_record(offer.name)
	if record.get("source")!=Cash.TAG or record.get("source_item_class_id")!=offer.cash_id:return false
	return int(world.inventory.get(offer.name,0))>=count and int(offer.class_id)==Cash.current_class(world) and offer.save==world.base_save_path()

static func activate(world: Node, item: String, record: Dictionary, uid: String, input: Dictionary) -> bool:
	var request: Dictionary=input.get("box_quote",{})
	if request.has("cash_id"):
		var count: Variant=left_of(world,request,input.get("box_count"))
		if world.has_meta(Quantity.PENDING) or item!=request.get("name") or not uid.is_empty() or not count is int or count<1 or count>request.maximum or not current_offer(world,request,count):
			Cash.refuse(world,STALE_BOX)
			return true
		var spec: Dictionary=Cash.definition(request.cash_id)
		if spec.kind=="select":
			Cash.refuse(world,STALE_BOX)
			return true
		var candidate:=RandomNumberGenerator.new()
		candidate.state=Cash.rng.state
		var state:int=candidate.state
		var fixed:bool=spec.entries.all(func(row):return row.given)
		var pick:=func() -> Dictionary:return Cash.roll_bag(spec,request.class_id,candidate)
		var finish:=func(rewards: Array) -> void:
			if not current_offer(world,request,count) or Cash.rng.state!=state:
				Cash.refuse(world,STALE_BOX)
				return
			var result:=commit(world,item,rewards,count)
			if result.get("ok",false):Cash.rng.state=candidate.state
			Cash.notify(world,result)
		if fixed:
			var roll:Dictionary=pick.call()
			var rewards:Array=[]
			if not roll.ok or not Quantity.append_rewards(rewards,roll.rewards,{},count):Cash.refuse(world,str(roll.get("reason",STALE_BOX)))
			else:finish.call(rewards)
		else:
			Quantity.prepare_random(world,count,pick,finish)
		return true
	if record.get("source")!=Cash.TAG:return false
	if not request.is_empty():
		Cash.refuse(world,STALE_BOX)
		return true
	if not input.get("ask_box_count",false) or not uid.is_empty() or int(world.inventory.get(item,0))<2:return false
	var offer:=quote(world,item,Cash.definition(int(record.source_item_class_id)))
	if offer.is_empty():return false
	if not current_offer(world,offer):
		Cash.refuse(world,"잠금 또는 사용 조건을 확인하세요 · 상자 보존")
		return true
	var spec:=Cash.definition(offer.cash_id)
	if spec.kind=="select":
		var rows:=Cash.options(spec,offer.class_id)
		if rows.is_empty():Cash.refuse(world,"현재 직업이 고를 수 있는 원본 구성품이 없습니다 · 아이템 보존")
		else:choose(world,item,rows,offer)
		return true
	var response:=Quantity.prompt(world,offer)
	if not response.get("silent",false):Cash.refuse(world,response.reason)
	return true

static func choose(world: Node, item: String, choices: Array, offer: Dictionary) -> void:
	if not current_offer(world,offer) or world.has_node("Source523CashSelect"):return
	var owner: Node=load("res://scripts/shop/source523_cash_select.gd").new()
	owner.configure(world,item,choices)
	owner.offer=offer
	world.add_child(owner)
	owner.present()

static func prompt_selected(host: WeakRef, offer: Dictionary, chosen: Dictionary, picked: int=0) -> void:
	var world: Node=host.get_ref()
	if not is_instance_valid(world) or not world.is_inside_tree() or world.base_save_path()!=offer.save:return
	var accept: Callable=func(count: int) -> void:
		count=left_of(world,offer,count)
		if not current_offer(world,offer,count):
			Cash.refuse(world,STALE_BOX)
			return
		var spec:=Cash.definition(offer.cash_id)
		if spec.kind!="select" or not chosen in Cash.options(spec,offer.class_id):
			Cash.refuse(world,STALE_BOX)
			return
		var rewards: Array=[]
		if not Quantity.append_rewards(rewards,[chosen],{},count):
			Cash.refuse(world,STALE_BOX)
			return
		Cash.notify(world,commit(world,offer.name,rewards,count))
	var response:=Quantity.ask(world,offer,accept,picked)
	if not response.get("silent",false):Cash.refuse(world,response.reason)

# The existing package owner stages one debit, validates every reward and
# calls one writer before publishing. Give it a detached view with the other
# count-1 debits already staged. The live inventory stays intact on failure.
class Batch extends Cash.NATIVE_STACK.SupplierView:
	var next_item_instance_id: int
	var problem: String=""
	var openings: int=1

	func _get(property: StringName) -> Variant:
		return host.get(property)

	func _find_catalog_item_record(item: String, source: String="") -> Dictionary:
		return host._find_catalog_item_record(item,source)

	func _enhancement_kind_for_record(record: Dictionary) -> String:
		return host._enhancement_kind_for_record(record)

	func _index_item_weights_appended(catalog: int, items: int) -> void:
		host._index_item_weights_appended(catalog,items)

	func _carrying_capacity() -> int:
		return host._carrying_capacity()

	func _save_game_durable(quiet: bool, staged: Dictionary) -> Error:
		if not preload("res://scripts/loot/box_reward_slots.gd").fits(host,staged):
			problem=preload("res://scripts/loot/box_open_quantity.gd").NO_SPACE_ONE if openings==1 else "가방 공간 부족 · 수량을 줄여 다시 선택하세요"
			return ERR_UNAVAILABLE
		var status: Error=host._save_game_durable(quiet,staged)
		if status==OK:
			host.inventory=staged.inventory
			host.item_instances=staged.item_instances
			host.next_item_instance_id=staged.next_item_instance_id
		return status

	func _update_hud(by: String = "outside") -> void:
		host._invalidate_equipment_static()
		host._update_hud(by)

	func publish_bag_change_hud(by: String) -> void:
		host.publish_bag_change_hud(by)

static func commit(world: Node, item: String, rewards: Array, count: int) -> Dictionary:
	if count==1 and not world.has_method("_save_game_durable"):return Cash.open(world,item,rewards)
	var stock: int=int(world.inventory.get(item,0))
	if count<1 or count>stock or rewards.is_empty():return {"ok":false,"reason":STALE_BOX}
	var view:=Batch.new()
	view.host=world
	view.openings=count
	view.inventory=world.inventory.duplicate()
	view.inventory[item]=stock-count+1
	view.gold=world.gold
	view.next_item_instance_id=world.next_item_instance_id
	view.item_instances=world.item_instances
	var result:=Cash.open(view,item,rewards)
	if not view.problem.is_empty():result={"ok":false,"reason":view.problem}
	view.free()
	return result

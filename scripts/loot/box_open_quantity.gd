extends RefCounted
## One bounded atomic transaction. No item/roll is consumed by the keypad.
## Bound both the number of openings and the maximum number of reward rows
## staged in one frame; the existing supplier validates each exact result.
const MAX_OPENINGS: int = 32
const MAX_ROWS: int = 64

static func limit(remaining: int, spec: Dictionary, draws: int) -> int:
	if spec.get("approx_reusable",false) or not spec.get("approx_possession_limits",[]).is_empty():return 1
	# Timed and multi-group/card selectors keep their original per-box flow.
	if spec.get("source_complex_card_reward",false) or spec.get("source_owned_lifetime_seconds",0)>0:return 1
	var rows: int = 0
	var weighted: bool = false
	var choice: bool = spec.get("kind") in ["source_selectable_bag","source_selectable_reward"]
	if choice:rows = 1 + spec.get("fixed_rewards",[]).size()
	else:
		for reward: Dictionary in spec.get("rewards",[]):
			if int(reward.get("entity_type_id",1))==0:weighted=true
			else:rows+=1
		if weighted:rows+=clampi(draws,1,10)
	return mini(remaining,mini(MAX_OPENINGS,maxi(1,floori(float(MAX_ROWS)/maxi(1,rows)))))

static func quote(world: Node, uid: String, owned: Dictionary, spec: Dictionary) -> Dictionary:
	var maximum: int=limit(int(owned.remaining),spec,int(world.ui_preferences.get("patch523_reward_bag_draw_count",1)))
	return {"uid":uid,"remaining":owned.remaining,"receipt":owned.receipt.duplicate(true),"maximum":maximum,
		"save":world.save_path(),"name":str(owned.get("key",owned.record.name))}

static func prompt(world: Node, offer: Dictionary) -> Dictionary:
	var controller: Variant=world.hud.get("original_main_ui_controller")
	var accept: Callable=func(count: int) -> void:
		if count<1 or count>int(offer.maximum) or world.save_path()!=offer.save:return
		var reference: String=offer.name if offer.uid.is_empty() else offer.name+"@@@"+offer.uid
		world._activate_inventory_input(reference,false,{"box_quote":offer,"box_count":count})
	if is_instance_valid(controller) and controller.has_method("try_open_quantity") and controller.try_open_quantity(offer.maximum,accept).get("handled",false):
		return {"handled":true,"silent":true}
	return {"handled":true,"ok":false,"reason":"원본 수량 입력 창을 열 수 없습니다 · 상자 보존"}

## Merge only identical original rows. Separate openings still draw independently.
static func append_rewards(into: Array, rewards: Array) -> bool:
	for reward: Dictionary in rewards:
		var key: Dictionary=reward.duplicate()
		key.erase("amount")
		var amount: int=int(reward.get("amount",1))
		if amount<1 or amount!=reward.get("amount",1):return false
		var merged: bool=false
		for row: Dictionary in into:
			var other: Dictionary=row.duplicate()
			other.erase("amount")
			if other!=key:continue
			if int(row.amount)>9007199254740991-amount:return false
			row.amount=int(row.amount)+amount
			merged=true
			break
		if not merged:into.append(reward.merged({"amount":amount},true))
	return true

static func roll(spec: Dictionary, class_id: int, candidate: RandomNumberGenerator, draws: int, count: int) -> Dictionary:
	var executor: Script=load("res://scripts/loot/patch523_item_use.gd")
	var rewards: Array=[]
	for opening: int in count:
		var selected: Dictionary=executor.call("select_rewards",spec,class_id,candidate,draws)
		if not selected.get("ok",false):return {"ok":false}
		if count==1:return selected
		if not append_rewards(rewards,selected.rewards):return {"ok":false}
	return {"ok":not rewards.is_empty(),"rewards":rewards}

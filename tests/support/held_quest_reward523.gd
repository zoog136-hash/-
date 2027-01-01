extends RefCounted
## The record of a reward kept under its own "[원본 보상]" key, as
## source_quest523.gd's reward_plan writes it for an item without an owner in the
## bag. Until 2027-01-01 gear, the craft coins and arrows were given like this:
## the older-save fixture of the quest reward tests.
static func held_record(reward: Dictionary, problem: String = "") -> Dictionary:
	var original: Dictionary = reward.get("source_item",{})
	var label: String = str(original.get("Name",""))
	return {"name":"[원본 보상] "+label,"source_display_name":label,"slot":"quest_reward","type":"원본 보상 보관","grade":"미확인","source":"lineagem_patch523","source_snapshot":"patch523",
		"sourceId":"m523:item:"+str(int(reward.RewardClassID)),"source_item_class_id":int(reward.RewardClassID),"source_original_item":original.duplicate(true),"source_pending_use":true,"quest_item":true,"weight":0,"droppable":false,"sellable":false,
		"desc":"원본 ID·수량을 보존한 보상입니다. 장착·사용 기능 연결 전까지 보관합니다.","source_bless_code_id":int(reward.ItemBlessCodeID),"source_use_immediately":bool(reward.UseImmediately),"source_reward_id":int(reward.ID),"source_binding_problem":problem}

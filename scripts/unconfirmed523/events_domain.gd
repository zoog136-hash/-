extends RefCounted
## Attendance/pass state and roulette presentation from the imported 523 tables.
## Inventory and persistence are committed by the host only after confirmation.

var _source: Object
var _servers: Dictionary = {}
var _attendance: Dictionary = {}
var _levels: Dictionary = {}
var _quests: Dictionary = {}
var _pools: Dictionary = {}
## str(ItemClassID) -> PackedInt64Array of (type, target) pairs, one pair per
## consume contract in ItemBonus order; _contracts() rebuilds the dictionaries
## (15,428 one-element arrays of dictionaries held ~12 MB).
var _item_contracts: Dictionary = {}
const ITEM_CONTRACTS = preload("res://scripts/unconfirmed523/item_contracts523.gd")
const RETIRED_ITEMS = preload("res://scripts/loot/retired_runtime_items523.gd")
var _luckybags: Dictionary = {}
## LuckyBagClassID key -> row positions of the shared LuckyBagEntityView
## (41,625 rows), read back on use instead of holding every row.
var _luckybag_positions: Dictionary = {}
var _class_limits: Dictionary = {}
var _item_bonuses: Dictionary = {}
var _quest_links: Dictionary = {}
var _quest_rewards: Dictionary = {}
var _quest_prerequisites: Dictionary = {}
var _npc_groups: Dictionary = {}
## The same grouping as the row dictionaries above, as row positions of the
## shared tables (ServerLimit, PassSystemLevel, QuestGoal, QuestPrerequisite,
## NpcClassForNpcGroup, GotChaEntityView), read back on use in table order.
## Filled instead of the row dictionary when the source reads that table
## through the shared store; a test/fixture source keeps the rows.
var _server_positions: Dictionary = {}
var _level_positions: Dictionary = {}
var _quest_link_positions: Dictionary = {}
var _quest_prerequisite_positions: Dictionary = {}
var _npc_group_positions: Dictionary = {}
var _pool_positions: Dictionary = {}

class FixtureChoicePlanner extends "res://scripts/unconfirmed523/source523.gd":
	# Tiny table-only test doubles reuse the production read-only planner.
	# Production Source already exposes reward_choices and never uses this path.
	var backing: Object
	func rows(table: String) -> Array: return backing.call("rows",table)
	func row(table: String, id: int) -> Dictionary: return backing.call("row",table,id)

func setup(source: Object) -> void:
	_source = source
	_servers.clear()
	_goal_kinds_by_quest.clear()
	_event_candidates.clear()
	_kept_rows.clear()
	_kept_generation = -1
	_validated_event_state_hash = 0
	_timestamps.clear()
	_server_memo.clear()
	_attendance_totals.clear()
	_attendance.clear()
	_levels.clear()
	_quests.clear()
	_pools.clear()
	_item_contracts.clear()
	_luckybags.clear()
	_luckybag_positions.clear()
	_class_limits.clear()
	_item_bonuses.clear()
	_quest_links.clear()
	_quest_rewards.clear()
	_quest_prerequisites.clear()
	_npc_groups.clear()
	_server_positions.clear()
	_level_positions.clear()
	_quest_link_positions.clear()
	_quest_prerequisite_positions.clear()
	_npc_group_positions.clear()
	_pool_positions.clear()
	# Each shared table is grouped by one column (same keys, same table order as
	# grouping its rows); the rows themselves are read back on use.
	var server_positions: Variant = _grouped_positions("ServerLimit", "ServerLimitSetID")
	if server_positions != null:
		_server_positions = server_positions
	else:
		for row in _rows("ServerLimit"):
			var key := str(int(row.get("ServerLimitSetID", 0)))
			if not _servers.has(key):
				_servers[key] = []
			_servers[key].append(row)
	for row in _rows("AttendanceReward"):
		var key := str(int(row.get("AttendanceVersionID", 0)))
		if not _attendance.has(key):
			_attendance[key] = []
		_attendance[key].append(row)
	var level_positions: Variant = _grouped_positions("PassSystemLevel", "PassSystemID")
	if level_positions != null:
		(level_positions as Dictionary).erase("0") # Source sentinel is not an actual pass tier.
		_level_positions = level_positions
	else:
		for row in _rows("PassSystemLevel"):
			var key := str(int(row.get("PassSystemID", 0)))
			if int(key) == 0:
				continue # Source sentinel is not an actual pass tier.
			if not _levels.has(key):
				_levels[key] = []
			_levels[key].append(row)
	var quest_lists: Array = _shared_columns("PassSystemQuest", ["PassSystemQuestListID", "QuestID"])
	if not quest_lists.is_empty():
		for index: int in (quest_lists[0] as Variant).size():
			var key := str(int(quest_lists[0][index]))
			if not _quests.has(key):
				_quests[key] = []
			_quests[key].append(int(quest_lists[1][index]))
	else:
		for row in _rows("PassSystemQuest"):
			var key := str(int(row.get("PassSystemQuestListID", 0)))
			if not _quests.has(key):
				_quests[key] = []
			_quests[key].append(int(row.get("QuestID", 0)))
	var link_positions: Variant = _grouped_positions("QuestGoal", "QuestID")
	if link_positions != null:
		_quest_link_positions = link_positions
	else:
		for link in _rows("QuestGoal"):
			_append(_quest_links, str(int(link.get("QuestID", 0))), link)
	var reward_links: Array = _shared_columns("QuestReward", ["QuestID", "RewardID"])
	if not reward_links.is_empty():
		for index: int in (reward_links[0] as Variant).size():
			_append(_quest_rewards, str(int(reward_links[0][index])), int(reward_links[1][index]))
	else:
		for link in _rows("QuestReward"):
			_append(_quest_rewards, str(int(link.get("QuestID", 0))), int(link.get("RewardID", 0)))
	var prerequisite_positions: Variant = _grouped_positions("QuestPrerequisite", "QuestID")
	if prerequisite_positions != null:
		_quest_prerequisite_positions = prerequisite_positions
	else:
		for link in _rows("QuestPrerequisite"):
			_append(_quest_prerequisites, str(int(link.get("QuestID", 0))), link)
	var group_positions: Variant = _grouped_positions("NpcClassForNpcGroup", "NpcClassID")
	if group_positions != null:
		_npc_group_positions = group_positions
	else:
		for link in _rows("NpcClassForNpcGroup"):
			_append(_npc_groups, str(int(link.get("NpcClassID", 0))), link)
	var pool_positions: Variant = _grouped_positions("GotChaEntityView", "GotChaClassID")
	if pool_positions != null:
		_pool_positions = pool_positions
	else:
		for row in _rows("GotChaEntityView"):
			var key := str(int(row.get("GotChaClassID", 0)))
			if not _pools.has(key):
				_pools[key] = []
			_pools[key].append(row)

	var bag_positions: Variant = _grouped_positions("LuckyBagEntityView", "LuckyBagClassID")
	if bag_positions != null:
		_luckybag_positions = bag_positions
	else:
		for entity in _rows("LuckyBagEntityView"):
			var key := str(int(entity.get("LuckyBagClassID", 0)))
			if not _luckybags.has(key):
				_luckybags[key] = []
			_luckybags[key].append(entity)
	var limit_columns: Array = _shared_columns("LuckyBagEntityClassLimit", ["LuckyBagEntityID", "ClassID"])
	if not limit_columns.is_empty():
		for index: int in (limit_columns[0] as Variant).size():
			var key := str(int(limit_columns[0][index]))
			if not _class_limits.has(key):
				_class_limits[key] = []
			_class_limits[key].append(int(limit_columns[1][index]))
	else:
		for limit in _rows("LuckyBagEntityClassLimit"):
			var key := str(int(limit.get("LuckyBagEntityID", 0)))
			if not _class_limits.has(key):
				_class_limits[key] = []
			_class_limits[key].append(int(limit.get("ClassID", 0)))
	# The ItemBonus scan (PC ~0.67 s per start) is kept as a device bake of
	# the verified original (item_contracts523.gd); same value and order.
	_item_contracts = ITEM_CONTRACTS.load_or_build(_source)
	# Built here, under the loading screen, instead of on the first kill or
	# blessing use (27 ms each on desktop).
	_build_event_candidates()

## A small candidate set from the verified shared columns keeps the common
## loader from expanding every Bonus row referenced by ItemBonus at startup.
func initial_state() -> Dictionary:
	return {"schema": 1, "attendance": {}, "passes": {}, "rng_state": "52338039", "roulette_pool": 0, "uses": {}, "quest_progress": {}, "quest_claims": {}, "latest_at": 0, "final_progress": {}}

func validate_state(value: Variant) -> String:
	if not value is Dictionary or not _whole(value.get("schema"), 1) or int(value.schema) != 1:
		return "출석/패스 저장 형식이 올바르지 않습니다."
	if not value.get("attendance") is Dictionary or not value.get("passes") is Dictionary or not value.get("uses", {}) is Dictionary:
		return "출석/패스 진행 정보가 손상되었습니다."
	if not _whole(value.get("latest_at", 0), 0):
		return "콘텐츠 진행 시각이 손상되었습니다."
	var final_error := _validate_final_progress(value.get("final_progress", {}))
	if not final_error.is_empty():
		return final_error
	if not value.get("rng_state") is String or not str(value.rng_state).is_valid_int():
		return "보상 난수 상태가 손상되었습니다."
	if not _whole(value.get("roulette_pool", 0), 0):
		return "룰렛 표시 상태가 손상되었습니다."
	if not value.get("quest_progress", {}) is Dictionary or not _claim_map(value.get("quest_claims", {})):
		return "패스 퀘스트 기록이 손상되었습니다."
	for quest_key in value.get("quest_progress", {}):
		if not quest_key is String or not value.quest_progress[quest_key] is Dictionary:
			return "패스 퀘스트 진행이 손상되었습니다."
		var token_error := _validate_quest_token(str(quest_key))
		if not token_error.is_empty():
			return token_error
		var quest_id := str(quest_key).get_slice(":", 1).to_int()
		var goals: Dictionary = {}
		for link in _quest_goal_links(str(quest_id)):
			goals[str(int(link.get("GoalID", 0)))] = _row("Goal", int(link.get("GoalID", 0)))
		for goal_key in value.quest_progress[quest_key]:
			if not goal_key is String or not goals.has(goal_key) or not _whole(value.quest_progress[quest_key][goal_key], 0) or int(value.quest_progress[quest_key][goal_key]) > int(goals[goal_key].get("Amount", 0)):
				return "패스 퀘스트 횟수가 손상되었습니다."
	for token in value.get("quest_claims", {}):
		var token_error := _validate_quest_token(str(token))
		if not token_error.is_empty():
			return token_error
		var quest_id := str(token).get_slice(":", 1).to_int()
		var progress: Dictionary = value.get("quest_progress", {}).get(token, {})
		for link in _quest_goal_links(str(quest_id)):
			var goal := _row("Goal", int(link.get("GoalID", 0)))
			if int(progress.get(str(int(goal.get("ID", 0))), 0)) != int(goal.get("Amount", 0)):
				return "패스 퀘스트 완료 기록이 진행도와 일치하지 않습니다."
	for use_key in value.get("uses", {}):
		if not use_key is String or not _whole(value.uses[use_key], 0):
			return "상자 사용 시간 기록이 손상되었습니다."
	for key in value.attendance:
		var progress: Variant = value.attendance[key]
		if not key is String or not progress is Dictionary:
			return "출석 기록이 손상되었습니다."
		if not _whole(progress.get("count"), 0) or not _whole(progress.get("last_day"), -1):
			return "출석 날짜/횟수가 손상되었습니다."
		if not _whole(progress.get("round", 0), 0):
			return "출석 회차가 손상되었습니다."
		if not _claim_map(progress.get("claims")):
			return "출석 수령 기록이 손상되었습니다."
		var version := _row("AttendanceVersion", str(key).get_slice(":", 0).to_int())
		if int(version.get("AttendanceTypeID", 0)) == 1:
			if int(progress.count) != progress.claims.size():
				return "출석 횟수와 수령 기록이 일치하지 않습니다."
			for index in range(1, int(progress.count) + 1):
				if not progress.claims.has(str(index)):
					return "출석 수령 순서가 손상되었습니다."
	for key in value.passes:
		var progress: Variant = value.passes[key]
		if not key is String or not str(key).is_valid_int() or not progress is Dictionary:
			return "패스 기록이 손상되었습니다."
		if not _whole(progress.get("experience"), 0) or not progress.get("base") is bool or not progress.get("premium") is bool:
			return "패스 경험치/구매 기록이 손상되었습니다."
		if bool(progress.premium) and not bool(progress.base):
			return "프리미엄 패스에 기본 패스가 없습니다."
		if not _claim_map(progress.get("claims")):
			return "패스 보상 수령 기록이 손상되었습니다."
		for claim in progress.claims:
			var parts := str(claim).split(":")
			if parts.size() != 2 or not str(parts[0]).is_valid_int() or str(parts[1]) not in ["base", "premium"]:
				return "패스 단계 수령 번호가 손상되었습니다."
			var tier := _row("PassSystemLevel", int(parts[0]))
			if int(tier.get("PassSystemID", 0)) != int(key) or not bool(progress.get(str(parts[1]), false)):
				return "패스 구매와 단계 수령 기록이 일치하지 않습니다."
	return ""

func view(context: Dictionary, state: Dictionary) -> Dictionary:
	var result := {"title": "출석 · 패스 · 룰렛", "notes": [], "rows": []}
	var error := validate_state(state)
	if not error.is_empty():
		result.notes.append(error)
		return result
	result.notes.append("523 원문 기준. 출석 버전과 서버별 대체 보상을 구분하며, 패스 경험치는 원문의 누적 기준입니다.")
	result.notes.append("출석 아인 Amount 0의 미확인 원식은 TWILIGHT 설정: 기본 %d × 기존 레벨 충전 배율로 대체합니다. 상자는 원문 가중치 1회 추첨, 선택 수 기본 1개를 사용합니다." % int(context.get("twilight_policy", {}).get("attendance_blessing_base", 200)))
	result.notes.append("룰렛 Step/Grade/Route/Type 확률은 연출용입니다. 카드 추첨은 기존 카드 메뉴에서 진행합니다.")
	for version in _rows("AttendanceVersion"):
		if int(version.get("AttendanceTypeID", 0)) not in [1, 2] or str(version.get("ServiceRegionCode", "")) != str(context.get("region", "KR")):
			continue
		var key := _attendance_key(version)
		for reward in _attendance.get(str(int(version.ID)), []):
			if not _server_ok(int(reward.get("ServerLimitSetID", 0)), context):
				continue
			var index := int(reward.get("RewardIndex", 0))
			var label := "일일 출석" if int(version.AttendanceTypeID) == 1 else "누적 출석"
			var request := {"action": "attendance_claim", "version_id": int(version.ID), "index": index}
			var reason := _attendance_reason(version, reward, context, state)
			var detail := _reward_summary(int(reward.RewardID), context)
			if int(reward.get("Goal", 0)) > 0:
				detail += " · 누적 출석 %d회" % int(reward.Goal)
			result.rows.append({"id": "attendance:%s:%s" % [key, index], "label": "%s %d회 (v%d)" % [label, index, int(version.Version)], "detail": "%s · %s" % [detail, "수령 가능" if reason.is_empty() else reason], "actions": [_reward_action("수령", request, int(reward.RewardID), context)] if reason.is_empty() else []})
	for pass_row in _rows("PassSystem"):
		if not _pass_available(pass_row, context).is_empty() or _pass_over(pass_row, context, state):
			continue
		var pass_id := int(pass_row.ID)
		var progress := _pass_progress(state, pass_id, context)
		var actions: Array = []
		for premium in [false, true]:
			var reason := _purchase_reason(pass_row, premium, context, state)
			if reason.is_empty():
				var price := _purchase_price(pass_row, premium)
				actions.append({"label": "%s (%d · 재화 %d)" % ["프리미엄 구매" if premium else "기본 패스 구매", int(price.get("amount", 0)), int(price.get("id", 0))], "request": {"action": "pass_purchase", "pass_id": pass_id, "premium": premium}, "costs": [{"kind": "currency", "id": int(price.get("id", 0)), "amount": int(price.get("amount", 0))}]})
		result.rows.append({"id": "pass:%d" % pass_id, "label": "패스 %d" % pass_id, "detail": "경험치 %d · 기본 %s · 프리미엄 %s · 구매 마감 %s" % [_pass_experience(pass_id, context, state), str(progress.base), str(progress.premium), _date_label(int(pass_row.get("PassPurchaseEndDateTimeID", 0)))], "actions": actions})
		var quest_lists: Array = [int(pass_row.get("PassSystemQuestListID", 0)), int(pass_row.get("PassSystemDailyQuestListID", 0))]
		var shown_quests: Dictionary = {}
		for list_id in quest_lists:
			for quest_id in _quests.get(str(list_id), []):
				if shown_quests.has(str(quest_id)):
					continue
				shown_quests[str(quest_id)] = true
				var quest := _row("QuestView", int(quest_id))
				var quest_reason := _pass_quest_reason(pass_row, quest, context, state)
				var quest_detail := _pass_quest_detail(pass_row, quest, context, state)
				var reward_labels: Array[String] = []
				for quest_reward_id in _quest_rewards.get(str(int(quest_id)), []):
					reward_labels.append(_reward_summary(int(quest_reward_id), context))
				if not reward_labels.is_empty():
					quest_detail += " · " + ", ".join(reward_labels)
				result.rows.append({"id": "pass-quest:%d:%d" % [pass_id, int(quest_id)], "label": "패스 %d 퀘스트 %d" % [pass_id, int(quest_id)], "detail": "%s · %s" % [quest_detail, "수령 가능" if quest_reason.is_empty() else quest_reason], "actions": [{"label": "경험치 수령", "request": {"action": "pass_quest_claim", "pass_id": pass_id, "quest_id": int(quest_id)}}] if quest_reason.is_empty() else []})
		for tier in _level_rows(str(pass_id)):
			for premium in [false, true]:
				var reason := _tier_reason(pass_row, tier, premium, context, state)
				var reward_id := int(tier.get("PremiumRewardID" if premium else "RewardID", 0))
				var threshold := "캐릭터 레벨 %d" % int(tier.Level) if int(pass_row.get("PassSystemTypeID", 0)) == 2 else "패스 경험치 %d" % int(tier.get("Experience", 0))
				result.rows.append({"id": "pass:%d:%d:%s" % [pass_id, int(tier.ID), str(premium)], "label": "%d 단계 %d %s" % [pass_id, int(tier.Level), "프리미엄" if premium else "기본"], "detail": "%s · %s · %s" % [_reward_summary(reward_id, context), threshold, "수령 가능" if reason.is_empty() else reason], "actions": [_reward_action("수령", {"action": "pass_claim", "pass_id": pass_id, "level_id": int(tier.ID), "premium": premium}, reward_id, context)] if reason.is_empty() else []})
	for item_key in _item_contracts:
		var item_id := int(item_key)
		var owned := _count(context.get("owned", {}), item_id)
		if owned <= 0:
			continue
		var item := _row("ItemClass", item_id)
		var contracts: Array = _contracts(item_key)
		var contract: Dictionary = contracts[0] if contracts.size() == 1 else {}
		var request := {"action": "consume_item", "item_id": item_id}
		var actions: Array = []
		var detail := "보유 %d · 원본 상자 1개 소비" % owned
		var reason := _item_reason(item_id, context, state)
		if reason.is_empty() and not contract.is_empty():
			var action := {"label": "열기", "request": request, "costs":[{"kind":"item","id":item_id,"amount":1}]}
			if int(contract.type) == 110:
				var reward_reason := _luckybag_reward_reason(int(contract.target), context)
				if not reward_reason.is_empty():
					action["disabled"] = true
					var display_reason := reward_reason
					if reward_reason.ends_with(": test_item"):
						display_reason = "시험용 보상 포함 · 현재 상자를 열 수 없습니다."
					elif reward_reason.ends_with(": item_expired"):
						display_reason = "만료된 보상 포함 · 현재 상자를 열 수 없습니다."
					detail += " · " + display_reason
				var entries := _eligible_bag(int(contract.target), context)
				var options: Array = []
				var total := 0
				for entity in entries:
					if int(entity.LuckyBagEntityTypeID) == 0:
						total += int(entity.get("Probability", 0))
					elif int(entity.LuckyBagEntityTypeID) == 3:
						options.append({"label": _item_label(int(entity.ItemClassID)), "value": int(entity.ID)})
				if not options.is_empty():
					action["required_choices"] = [{"key": "luckybag_selection", "options": options, "count": _selection_count(int(contract.target), context)}]
				detail += " · LuckyBag %d · 원문 가중치 합 %d · TWILIGHT 원문 가중치 1회 추첨" % [int(contract.target), total]
				if _has_final_reward(int(contract.target)):
					var rule := _final_rule(item_id, int(contract.target), context)
					if bool(rule.get("ok", false)):
						var progress: Dictionary = state.get("final_progress", {}).get(str(item_id), {})
						var displayed := int(progress.get("opened", 0)) % int(rule.uses) if str(rule.completion) == "cycle" else mini(int(progress.get("opened", 0)), int(rule.uses))
						detail += " · TWILIGHT 누적 사용 %d/%d · 완료 보상 %s" % [displayed, int(rule.uses), "수령 완료" if int(progress.get("completed", 0)) > 0 and str(rule.completion) == "once" else ("매 주기" if str(rule.completion) == "cycle" else "1회")]
					else:
						action["disabled"] = true
						detail += " · " + str(rule.get("error", "완료 보상 규칙 확인 필요"))
			else:
				action["reward_root_ids"] = [int(contract.target)]
			if (int(contract.type) == 110 and _has_final_reward(int(contract.target))) or _has_life_bonus(item_id):
				var units := _owned_units(item_id, context)
				if units.size() == 1:
					request["instance_id"] = str(units[0].instance_id)
				elif units.size() > 1:
					var instance_options: Array = []
					for index in range(units.size()):
						instance_options.append({"label": "보유 상자 %d · 수량 %d" % [index + 1, int(units[index].quantity_before)], "value": str(units[index].instance_id)})
					var requirements: Array = action.get("required_choices", [])
					requirements.append({"key": "instance_id", "label": "사용할 보유 상자", "options": instance_options, "count": 1, "min_count":1, "max_count":1, "value_shape":"scalar"})
					action["required_choices"] = requirements
				else:
					action["disabled"] = true
					detail += " · 사용 가능한 실제 개체 확인 필요"
			_attach_choice_metadata(action,context)
			actions.append(action)
		else:
			detail += " · " + reason
		result.rows.append({"id": "container:%d" % item_id, "label": _item_label(item_id), "detail": detail, "actions": actions})
	var pool_id := int(state.get("roulette_pool", 0))
	var pool_keys: Array = _pool_keys()
	if pool_id == 0 and not pool_keys.is_empty():
		pool_id = int(pool_keys[0])
	for key in pool_keys:
		result.rows.append({"id": "pool:%s" % key, "label": "GotCha 보상 풀 %s" % key, "detail": "%d개 보상 · 원문 가중치 합 %d" % [_pool_size(key), _pool_weight(key)], "actions": [{"label": "확률 보기", "request": {"action": "roulette_inspect", "pool_id": int(key)}}]})
	var selected_weight := _pool_weight(str(pool_id))
	for entity in _pool_rows(str(pool_id)):
		result.rows.append({"id": "pool-entity:%d" % int(entity.ID), "label": "풀 %d · 카드 %d" % [pool_id, int(entity.get("BuffCardID", 0))], "detail": "원문 가중치 %d / %d · Grade %d · Unit %d · Class %d" % [int(entity.get("Probability", 0)), selected_weight, int(entity.get("Grade", 0)), int(entity.get("UnitID", 0)), int(entity.get("ClassID", 0))], "actions": []})
	for table in ["RouletteDisplayOfGachaProbability", "RouletteDisplayOfMergeProbability"]:
		for row in _rows(table):
			result.rows.append({"id": "%s:%d" % [table, int(row.ID)], "label": "룰렛 연출 · %s" % ("추첨" if table == "RouletteDisplayOfGachaProbability" else "합성"), "detail": "Step %d · Grade %d · Route %d · Type %d · 원문 확률 %d" % [int(row.RouletteDisplayStepID), int(row.GradeID), int(row.RouletteDisplayRouteID), int(row.RouletteDisplayTypeID), int(row.Probability)], "actions": []})
	return result

## Read-only attendance projection for the original Attendance_All window:
## the same versions, server rows, requests and refusal reasons as view(),
## without the pass, container and roulette rows (no reward is resolved,
## rolled or granted here). One entry per AttendanceReward row of this
## region/server, in table order: {version_id, type_id, version, key, index,
## goal, reward_id, reward_type, item_class_id, amount, summary, claimed,
## reason, request}. `count` per version key is the daily attendance count.
func attendance_rows(context: Dictionary, state: Dictionary) -> Dictionary:
	var error := validate_state(state)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var rows: Array = []
	var counts: Dictionary = {}
	for version in _rows("AttendanceVersion"):
		if int(version.get("AttendanceTypeID", 0)) not in [1, 2] or str(version.get("ServiceRegionCode", "")) != str(context.get("region", "KR")):
			continue
		var key := _attendance_key(version)
		var progress := _attendance_progress(state, key, version, context)
		counts[key] = int(progress.get("count", 0))
		for reward in _attendance.get(str(int(version.ID)), []):
			if not _server_ok(int(reward.get("ServerLimitSetID", 0)), context):
				continue
			var index := int(reward.get("RewardIndex", 0))
			var source_reward := _row("Reward", int(reward.RewardID))
			var reward_type := int(source_reward.get("RewardTypeID", 0))
			rows.append({"version_id": int(version.ID), "type_id": int(version.AttendanceTypeID), "version": int(version.get("Version", 0)), "key": key,
				"index": index, "goal": int(reward.get("Goal", 0)), "reward_id": int(reward.RewardID), "reward_type": reward_type,
				"item_class_id": int(source_reward.get("RewardClassID", 0)) if reward_type == 2 else 0, "amount": int(source_reward.get("Amount", 0)),
				"icon_asset_id": _reward_icon_asset(source_reward) if reward_type != 2 else 0,
				"summary": _reward_summary(int(reward.RewardID), context), "claimed": progress.claims.has(str(index)),
				"reason": _attendance_reason(version, reward, context, state),
				"ended": _ended_reward(int(reward.get("RewardID", 0)), context),
				"request": {"action": "attendance_claim", "version_id": int(version.ID), "index": index}})
	return {"ok": true, "rows": rows, "counts": counts}

## Read-only pass projection for the original Pass_All window: the passes
## view() lists (available on this server and season), with the same
## purchase, tier and quest requests and refusal reasons. Nothing is
## resolved, rolled, bought or granted here. Per pass: {id, type_id, name,
## notice, notice2, experience, base, premium, season:[start,end] (the current
## rotation, unix), purchases:{false/true:{reason, request, price}}, tiers:[{level_id,
## level, experience, rewards:{false/true:{reward_id, reward_type,
## item_class_id, amount, summary, claimed, reason, request}}}],
## quests:{daily:[...], season:[...]} with {quest_id, title, detail,
## reward_exp, claimed, reason, request}}.
## include_quests=false leaves quests empty (a caller that shows them later).
func pass_rows(context: Dictionary, state: Dictionary, include_quests: bool = true) -> Dictionary:
	var error := validate_state(state)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var passes: Array = []
	for pass_row in _rows("PassSystem"):
		if not _pass_available(pass_row, context).is_empty() or _pass_over(pass_row, context, state):
			continue
		var pass_id := int(pass_row.ID)
		var mapped := _pass_ctx(pass_row, context)
		var progress := _pass_progress(state, pass_id, context)
		var span: Array = _pass_season_length(pass_row, context)
		var turn := int(mapped.get("pass_rotation", 0))
		var season: Array = [int(span[0]) + turn * int(span[1]), int(span[0]) + (turn + 1) * int(span[1])] if int(span[1]) > 0 else [0, 0]
		var purchases: Dictionary = {}
		for premium in [false, true]:
			purchases[premium] = {"reason": _purchase_reason(pass_row, premium, context, state), "price": _purchase_price(pass_row, premium),
				"request": {"action": "pass_purchase", "pass_id": pass_id, "premium": premium}}
		var tiers: Array = []
		for tier in _level_rows(str(pass_id)):
			var rewards: Dictionary = {}
			for premium in [false, true]:
				var reward_id := int(tier.get("PremiumRewardID" if premium else "RewardID", 0))
				var reward := _row("Reward", reward_id)
				var reward_type := int(reward.get("RewardTypeID", 0))
				rewards[premium] = {"reward_id": reward_id, "reward_type": reward_type, "item_class_id": int(reward.get("RewardClassID", 0)) if reward_type == 2 else 0,
					"amount": int(reward.get("Amount", 0)), "summary": _reward_summary(reward_id, context) if reward_id > 0 else "",
					"icon_asset_id": _reward_icon_asset(reward),
					"claimed": progress.claims.has(_tier_key(tier, premium)), "reason": _tier_reason(pass_row, tier, premium, context, state),
					"request": {"action": "pass_claim", "pass_id": pass_id, "level_id": int(tier.ID), "premium": premium}}
			tiers.append({"level_id": int(tier.ID), "level": int(tier.get("Level", 0)), "experience": int(tier.get("Experience", 0)), "rewards": rewards})
		tiers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.level) < int(b.level))
		var quests: Dictionary = {"season": [], "daily": []}
		for list in ([["season", int(pass_row.get("PassSystemQuestListID", 0))], ["daily", int(pass_row.get("PassSystemDailyQuestListID", 0))]] if include_quests else []):
			for quest_id in _quests.get(str(list[1]), []):
				var quest := _row("QuestView", int(quest_id))
				var experience := 0
				var experience_icon := 0
				for quest_reward_id in _quest_rewards.get(str(int(quest_id)), []):
					var quest_reward := _row("Reward", int(quest_reward_id))
					if int(quest_reward.get("RewardTypeID", 0)) == 172:
						experience += int(quest_reward.get("Amount", 0))
						if experience_icon == 0: experience_icon = _reward_icon_asset(quest_reward)
				quests[list[0]].append({"quest_id": int(quest_id), "title": str(_row("DescData_Korean", int(quest.get("TitleDescID", 0))).get("Description", "")),
					"detail": _pass_quest_detail(pass_row, quest, context, state), "reward_exp": experience, "reward_icon_asset_id": experience_icon,
					"mission_text": _pass_mission_text(pass_row, quest, context, state),
					"claimed": state.get("quest_claims", {}).has(_quest_token(pass_row, quest, context)), "reason": _pass_quest_reason(pass_row, quest, context, state),
					"eligible": _pass_quest_eligible(pass_row, quest, context),
					"request": {"action": "pass_quest_claim", "pass_id": pass_id, "quest_id": int(quest_id)}})
		passes.append({"id": pass_id, "type_id": int(pass_row.get("PassSystemTypeID", 0)), "priority": int(pass_row.get("DisplayPriority", 0)),
			"name": str(_row("DescData_Korean", int(pass_row.get("DescID", 0))).get("Description", "")),
			"notice": str(_row("DescData_Korean", int(pass_row.get("PassUIFirstBottomDescID", 0))).get("Description", "")).replace("\r", ""),
			"notice2": str(_row("DescData_Korean", int(pass_row.get("PassUISecondBottomDescID", 0))).get("Description", "")).replace("\r", ""),
			"image_node": str(pass_row.get("PassImageNode", "")), "experience": _pass_experience(pass_id, context, state),
			"base": bool(progress.get("base", false)), "premium": bool(progress.get("premium", false)), "season": season,
			"purchases": purchases, "tiers": tiers, "quests": quests})
	passes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.priority) < int(b.priority) if int(a.priority) != int(b.priority) else int(a.id) < int(b.id))
	return {"ok": true, "passes": passes}

## The original picture of a reward: Reward.RewardIconID -> Icon.AssetID
## (an AssetView id), or 0 when the reward names no icon.
## A reward without its own icon whose RewardType names a Currency row
## shows that currency's original icon (original Currency row link: the
## Einasad blessing, RewardType 5 "Einasad" -> Currency 174 "Einasad",
## IconID 1859 -> Icon -> AssetView 3773 Item/BlessPoint.png). Any other
## icon-less reward stays without a picture.
func _reward_icon_asset(reward: Dictionary) -> int:
	var icon_id := int(reward.get("RewardIconID", 0))
	if icon_id <= 0:
		var type_name := str(_row("RewardType", int(reward.get("RewardTypeID", 0))).get("Name", ""))
		if not type_name.is_empty():
			for currency in _rows("Currency"):
				if str(currency.get("Name", "")) == type_name:
					icon_id = int(currency.get("IconID", 0))
					break
	return int(_row("Icon", icon_id).get("AssetID", 0)) if icon_id > 0 else 0

## The original mission line: each goal's own text (Goal.DescID) with the
## progress the feature counts, "<text> ( n/amount )" as the client lays it out.
func _pass_mission_text(pass_row: Dictionary, quest: Dictionary, context: Dictionary, state: Dictionary) -> String:
	var progress: Dictionary = state.get("quest_progress", {}).get(_quest_token(pass_row, quest, context), {})
	var lines: Array[String] = []
	for link in _quest_goal_links(str(int(quest.get("ID", 0)))):
		var goal := _row("Goal", int(link.get("GoalID", 0)))
		var text := str(_row("DescData_Korean", int(goal.get("DescID", 0))).get("Description", ""))
		if text.is_empty(): continue
		lines.append("%s ( %d/%d )" % [text, int(progress.get(str(int(goal.get("ID", 0))), 0)), int(goal.get("Amount", 0))])
	return " · ".join(lines)

func propose(request: Dictionary, context: Dictionary, state: Dictionary) -> Dictionary:
	var error := validate_state(state)
	if not error.is_empty():
		return _failure(error)
	if int(context.get("now", 0)) < int(state.get("latest_at", 0)):
		return _failure("마지막 진행 시각보다 이전입니다. 기기 시각을 확인하세요.")
	var next := state.duplicate(true)
	next.latest_at = int(context.get("now", 0))
	match str(request.get("action", "")):
		"attendance_claim":
			if not _whole(request.get("version_id"), 1) or not _whole(request.get("index"), 1):
				return _failure("출석 요청 번호가 올바르지 않습니다.")
			var version := _row("AttendanceVersion", int(request.get("version_id", 0)))
			if version.is_empty():
				return _failure("출석 버전을 찾을 수 없습니다.")
			var matches: Array = []
			for reward in _attendance.get(str(int(version.ID)), []):
				if int(reward.get("RewardIndex", 0)) == int(request.get("index", 0)) and _server_ok(int(reward.get("ServerLimitSetID", 0)), context):
					matches.append(reward)
			if matches.size() != 1:
				return _failure("현재 서버의 출석 보상을 하나로 확정할 수 없습니다.")
			var reward: Dictionary = matches[0]
			error = _attendance_reason(version, reward, context, state)
			if not error.is_empty():
				return _failure(error)
			# A reward that can no longer be given must not hold the count: the
			# day is recorded without it and the next reward stays reachable.
			var ended := _ended_reward(int(reward.RewardID), context)
			var resolved := _resolve(int(reward.RewardID), request, context, next) if ended.is_empty() else {"ok": true, "rewards": []}
			if not bool(resolved.get("ok", false)):
				return resolved
			var key := _attendance_key(version)
			var progress := _attendance_progress(next, key, version, context)
			progress.claims[str(int(reward.RewardIndex))] = true
			if int(version.AttendanceTypeID) == 1:
				progress.count = int(progress.count) + 1
				progress.last_day = _local_day(context)
			next.attendance[key] = progress
			return _success(next, [], resolved.rewards)
		"pass_purchase":
			if not _whole(request.get("pass_id"), 1) or not request.get("premium", false) is bool:
				return _failure("패스 구매 요청이 올바르지 않습니다.")
			var pass_row := _row("PassSystem", int(request.get("pass_id", 0)))
			var premium := bool(request.get("premium", false))
			error = _purchase_reason(pass_row, premium, context, state)
			if not error.is_empty():
				return _failure(error)
			var price := _purchase_price(pass_row, premium)
			if not bool(price.get("ok", false)):
				return _failure(str(price.get("error", "패스 가격을 확인할 수 없습니다.")))
			var currency_id := int(price.id)
			var amount := int(price.amount)
			if _count(context.get("currencies", {}), currency_id) < amount:
				return _failure("패스 구매 재화가 부족합니다.")
			var progress := _pass_progress(next, int(pass_row.ID), context)
			progress["premium" if premium else "base"] = true
			next.passes[str(int(pass_row.ID))] = progress
			return _success(next, [{"kind": "currency", "id": currency_id, "amount": amount}], [])
		"pass_claim":
			if not _whole(request.get("pass_id"), 1) or not _whole(request.get("level_id"), 1) or not request.get("premium", false) is bool:
				return _failure("패스 수령 요청이 올바르지 않습니다.")
			var pass_row := _row("PassSystem", int(request.get("pass_id", 0)))
			var tier := _row("PassSystemLevel", int(request.get("level_id", 0)))
			var premium := bool(request.get("premium", false))
			error = _tier_reason(pass_row, tier, premium, context, state)
			if not error.is_empty():
				return _failure(error)
			var resolved := _resolve(int(tier.get("PremiumRewardID" if premium else "RewardID", 0)), request, context, next)
			if not bool(resolved.get("ok", false)):
				return resolved
			var progress := _pass_progress(next, int(pass_row.ID), context)
			progress.claims[_tier_key(tier, premium)] = true
			next.passes[str(int(pass_row.ID))] = progress
			return _success(next, [], resolved.rewards)
		"pass_quest_claim":
			if not _whole(request.get("pass_id"), 1) or not _whole(request.get("quest_id"), 1):
				return _failure("패스 퀘스트 요청이 올바르지 않습니다.")
			var pass_row := _row("PassSystem", int(request.pass_id))
			var quest := _row("QuestView", int(request.quest_id))
			error = _pass_quest_reason(pass_row, quest, context, state)
			if not error.is_empty():
				return _failure(error)
			var rewards: Array = []
			for reward_id in _quest_rewards.get(str(int(quest.ID)), []):
				var resolved := _resolve(int(reward_id), request, context, next)
				if not bool(resolved.get("ok", false)):
					return resolved
				for reward in resolved.rewards:
					if str(reward.get("kind", "")) != "pass_exp" or int(reward.get("id", 0)) != int(pass_row.ID):
						return _failure("현재 패스의 퀘스트 경험치 보상이 아닙니다.")
					rewards.append(reward)
			if rewards.is_empty():
				return _failure("원문 패스 퀘스트 보상이 없습니다.")
			if not next.has("quest_claims"):
				next.quest_claims = {}
			next.quest_claims[_quest_token(pass_row, quest, context)] = true
			return _success(next, [], rewards)
		"consume_item":
			if not _whole(request.get("item_id"), 1):
				return _failure("상자 번호가 올바르지 않습니다.")
			var item_id := int(request.get("item_id", 0))
			error = _item_reason(item_id, context, state)
			if not error.is_empty():
				return _failure(error)
			if _count(context.get("owned", {}), item_id) <= 0:
				return _failure("보유한 원본 상자가 없습니다.")
			var contract: Dictionary = _contracts(str(item_id))[0]
			var costs: Array = [{"kind": "item", "id": item_id, "amount": 1}]
			var unit: Dictionary = {}
			if (int(contract.type) == 110 and _has_final_reward(int(contract.target))) or _has_life_bonus(item_id):
				var binding := _bind_owned_unit(item_id, request, context)
				if not bool(binding.get("ok", false)):
					return binding
				unit = binding.unit
				costs = [{"kind": "item", "id": item_id, "amount": 1, "instance_id": str(unit.instance_id), "expected_quantity": int(unit.quantity_before)}]
			var resolved: Dictionary
			if int(contract.type) == 110:
				resolved = _open_luckybag(int(contract.target), request, context, next, unit)
			else:
				resolved = _resolve(int(contract.target), request, context, next)
			if not bool(resolved.get("ok", false)):
				return resolved
			_record_item_use(item_id, context, next)
			return _success(next, costs, resolved.rewards, resolved.get("assumptions", []))
		"roulette_inspect":
			if not _whole(request.get("pool_id"), 1):
				return _failure("추첨 풀 번호가 올바르지 않습니다.")
			var pool_id := int(request.get("pool_id", 0))
			if not _has_pool(str(pool_id)):
				return _failure("원문에 없는 GotCha 보상 풀입니다.")
			next.roulette_pool = pool_id
			return _success(next, [], [])
	return _failure("지원하지 않는 출석/패스 작업입니다.")

func add_pass_exp(state: Dictionary, pass_id: int, amount: int, context: Dictionary = {}) -> Dictionary:
	# Privileged host adapter for already resolved source rewards. Never exposed
	# through propose(), so arbitrary UI requests cannot mint experience.
	var error := validate_state(state)
	if not error.is_empty():
		return _failure(error)
	var pass_row := _row("PassSystem", pass_id)
	if pass_row.is_empty() or int(pass_row.get("PassSystemTypeID", 0)) != 12 or amount <= 0:
		return _failure("원문 시즌 패스 경험치 대상/수량이 올바르지 않습니다.")
	var next := state.duplicate(true)
	var progress := _pass_progress(next, pass_id, context)
	var current := int(progress.experience)
	if current > 9223372036854775807 - amount:
		return _failure("시즌 패스 경험치 범위를 초과합니다.")
	progress.experience = current + amount
	next.passes[str(pass_id)] = progress
	return _success(next, [], [])

func _attendance_reason(version: Dictionary, reward: Dictionary, context: Dictionary, state: Dictionary) -> String:
	if int(version.get("AttendanceTypeID", 0)) not in [1, 2]:
		return "개인 일일/누적 출석만 지원합니다."
	if str(version.get("ServiceRegionCode", "")) != str(context.get("region", "KR")) or not _server_ok(int(reward.get("ServerLimitSetID", 0)), context):
		return "현재 지역/서버의 보상이 아닙니다."
	var progress := _attendance_progress(state, _attendance_key(version), version, context)
	var index := int(reward.get("RewardIndex", 0))
	if progress.claims.has(str(index)):
		return "이미 수령했습니다."
	if int(version.AttendanceTypeID) == 1:
		if int(progress.last_day) >= _local_day(context):
			return "오늘 출석을 이미 수령했습니다."
		if index != int(progress.count) + 1:
			return "앞선 출석 보상부터 수령하세요."
	else:
		var daily := _paired_daily(version)
		var daily_count := int(_attendance_progress(state, _attendance_key(daily)).count) if not daily.is_empty() else 0
		if daily_count < int(reward.get("Goal", 0)):
			return "누적 출석 %d회 필요" % int(reward.get("Goal", 0))
	return ""

## TWILIGHT is offline: when a pass season has ended, the same season length
## repeats back to back from the source start. Each repetition has fresh
## purchases, experience, claims and quests. false = source dates only.
var rotate_ended_passes: bool = true

func _pass_season_length(pass_row: Dictionary, context: Dictionary) -> Array:
	var start_id := int(pass_row.get("SeasonStartDateTimeID", 0))
	var end_id := int(pass_row.get("SeasonEndDateTimeID", 0))
	if start_id == 0 or end_id == 0: return [0, 0]
	var start := _timestamp(start_id, context)
	var end := _timestamp(end_id, context)
	if start < 0 or end <= start: return [0, 0]
	return [start, end - start]

## Context whose clock is mapped back into the pass's source window.
## Idempotent: an already mapped context for the same pass is returned as is.
func _pass_ctx(pass_row: Dictionary, context: Dictionary) -> Dictionary:
	if int(context.get("pass_rotation_id", 0)) == int(pass_row.get("ID", -1)): return context
	var turn := 0
	var span: Array = _pass_season_length(pass_row, context)
	var now := int(context.get("now", 0))
	if rotate_ended_passes and int(span[1]) > 0 and now >= int(span[0]) + int(span[1]):
		turn = floori(float(now - int(span[0])) / float(span[1]))
	var mapped := context.duplicate()
	mapped["pass_rotation_id"] = int(pass_row.get("ID", 0))
	mapped["pass_rotation"] = turn
	mapped["real_now"] = now
	if turn > 0:
		mapped["now"] = now - turn * int(span[1])
		if mapped.has("nowUnix"): mapped["nowUnix"] = mapped["now"]
	return mapped

func _pass_rotation(pass_row: Dictionary, context: Dictionary) -> int:
	return int(_pass_ctx(pass_row, context).get("pass_rotation", 0))

func _pass_available(pass_row: Dictionary, context: Dictionary) -> String:
	if pass_row.is_empty() or not bool(pass_row.get("IsActive", false)):
		return "활성 패스가 아닙니다."
	if not _server_ok(int(pass_row.get("ServerLimitSetID", 0)), context):
		return "현재 서버의 패스가 아닙니다."
	return _window(int(pass_row.get("SeasonStartDateTimeID", 0)), int(pass_row.get("SeasonEndDateTimeID", 0)), _pass_ctx(pass_row, context))

## A repeated season of a pass the original took off sale (MarketPurchase
## OnSale false) can never be bought: it is over, not running, unless the
## player owns it in this season.
func _pass_over(pass_row: Dictionary, context: Dictionary, state: Dictionary) -> bool:
	if _pass_rotation(pass_row, context) <= 0:
		return false
	var purchase := _row("MarketPurchase_Korean", int(pass_row.get("MarketPurchaseID", 0)))
	if purchase.is_empty() or bool(purchase.get("OnSale", false)):
		return false
	var progress := _pass_progress(state, int(pass_row.ID), context)
	return not bool(progress.get("base", false)) and not bool(progress.get("premium", false))

func _purchase_reason(pass_row: Dictionary, premium: bool, context: Dictionary, state: Dictionary) -> String:
	context = _pass_ctx(pass_row, context)
	var reason := _pass_available(pass_row, context)
	if not reason.is_empty():
		return reason
	var progress := _pass_progress(state, int(pass_row.ID), context)
	if bool(progress.get("premium" if premium else "base", false)):
		return "이미 구매했습니다."
	if premium and not bool(progress.base):
		return "기본 패스 구매가 필요합니다."
	var end_id := int(pass_row.get("PassPurchaseEndDateTimeID", 0))
	if end_id != 0:
		var end := _timestamp(end_id, context)
		if end < 0:
			return "패스 구매 마감 시간을 확인할 수 없습니다."
		if int(context.get("now", 0)) >= end:
			return "패스 구매 기간이 끝났습니다."
	var purchase := _row("MarketPurchase_Korean", int(pass_row.get("PremiumMarketPurchaseID" if premium else "MarketPurchaseID", 0)))
	if purchase.is_empty() or not bool(purchase.get("OnSale", false)):
		return "현재 판매 중인 패스가 아닙니다."
	reason = _window(int(purchase.get("EffectiveFromId", 0)), int(purchase.get("EffectiveToId", 0)), context)
	if not reason.is_empty():
		return "패스 상품 판매 기간이 아닙니다."
	var price := _purchase_price(pass_row, premium)
	return "" if bool(price.get("ok", false)) else str(price.get("error", "패스 가격 오류"))

func _purchase_price(pass_row: Dictionary, premium: bool) -> Dictionary:
	var purchase := _row("MarketPurchase_Korean", int(pass_row.get("PremiumMarketPurchaseID" if premium else "MarketPurchaseID", 0)))
	var payment := _row("MarketPayment_Korean", int(purchase.get("MarketPaymentID", 0)))
	if payment.is_empty() or int(payment.get("MarketPaymentTypeID", 0)) != 4 or int(payment.get("UnitID", 0)) != 201 or int(payment.get("Amount", 0)) <= 0:
		return {"ok": false, "error": "원문 재화 결제 가격을 확인할 수 없습니다."}
	if _row("Currency", int(payment.get("ClassID", 0))).is_empty():
		return {"ok": false, "error": "원문 결제 재화를 찾을 수 없습니다."}
	return {"ok": true, "id": int(payment.ClassID), "amount": int(payment.Amount)}

func _tier_reason(pass_row: Dictionary, tier: Dictionary, premium: bool, context: Dictionary, state: Dictionary) -> String:
	context = _pass_ctx(pass_row, context)
	var reason := _pass_available(pass_row, context)
	if not reason.is_empty():
		return reason
	if tier.is_empty() or int(tier.get("PassSystemID", 0)) != int(pass_row.get("ID", -1)):
		return "패스와 단계가 일치하지 않습니다."
	var progress := _pass_progress(state, int(pass_row.ID), context)
	if not bool(progress.get("premium" if premium else "base", false)):
		return "해당 패스를 먼저 구매하세요."
	if progress.claims.has(_tier_key(tier, premium)):
		return "이미 수령했습니다."
	if int(pass_row.get("PassSystemTypeID", 0)) == 2:
		if int(context.get("level", 1)) < int(tier.get("Level", 0)):
			return "캐릭터 레벨 %d 필요" % int(tier.get("Level", 0))
		var list_id := int(tier.get("PassSystemQuestListID", 0))
		if list_id != 0 and not _quests.has(str(list_id)):
			return "성장 패스 선행 퀘스트 원문이 없습니다."
		for quest_id in _quests.get(str(list_id), []):
			if not _quest_completed(int(quest_id), context):
				return "성장 패스 퀘스트 %d 완료 필요" % int(quest_id)
	elif int(pass_row.get("PassSystemTypeID", 0)) == 12:
		if _pass_experience(int(pass_row.ID), context, state) < int(tier.get("Experience", 0)):
			return "패스 경험치 %d 필요" % int(tier.get("Experience", 0))
	else:
		return "지원하지 않는 패스 유형입니다."
	if int(tier.get("PremiumRewardID" if premium else "RewardID", 0)) <= 0:
		return "이 단계의 보상이 없습니다."
	return _ended_reward(int(tier.get("PremiumRewardID" if premium else "RewardID", 0)), context)

## A direct item reward that can never be given again (a removed item, or one
## past its original delete time): the reason, else "".
func _ended_reward(reward_id: int, context: Dictionary) -> String:
	var reward := _row("Reward", reward_id)
	if int(reward.get("RewardTypeID", 0)) != 2:
		return ""
	var item_id := int(reward.get("RewardClassID", 0))
	if RETIRED_ITEMS.item(item_id):
		return RETIRED_ITEMS.REASON
	if _source != null and _source.has_method("item_eligibility") and str(_source.call("item_eligibility", item_id, context).get("error", "")) == "item_expired":
		return "지급 기간이 끝난 아이템입니다."
	return ""

func _resolve(reward_id: int, request: Dictionary, context: Dictionary, next: Dictionary) -> Dictionary:
	if _source == null or not _source.has_method("resolve_reward"):
		return _failure("보상 해석기를 사용할 수 없습니다.")
	var selection: Variant = request.get("selection", {})
	if not selection is Dictionary:
		return _failure("선택 보상 지정이 올바르지 않습니다.")
	var reward := _row("Reward", reward_id)
	if str(request.get("action", "")) == "attendance_claim" and int(reward.get("RewardTypeID", 0)) == 5 and int(reward.get("Amount", -1)) == 0 and int(reward.get("RewardClassID", 0)) == 97121:
		var base: Variant = context.get("twilight_policy", {}).get("attendance_blessing_base", 200)
		if not _whole(base, 1):
			return _failure("TWILIGHT 출석 아인 설정이 올바르지 않습니다.")
		var level := int(context.get("level", 1))
		var multiplier := 1
		for threshold in [85, 87, 88, 89]:
			if level >= threshold:
				multiplier += 1
		return {"ok": true, "rewards": [{"kind": "blessing", "id": 0, "amount": int(base) * multiplier, "source_reward_id": reward_id, "policy": "TWILIGHT attendance_blessing_base"}]}
	var reward_context := context.duplicate(true)
	if str(request.get("action", "")) == "pass_claim":
		var pass_id := int(request.get("pass_id", 0))
		var pass_row := _row("PassSystem", pass_id)
		reward_context["pass_id"] = pass_id
		reward_context["pass_expires_at"] = _timestamp(int(pass_row.get("SeasonEndDateTimeID", 0)), context) if int(pass_row.get("SeasonEndDateTimeID", 0)) != 0 else 0
		var span: Array = _pass_season_length(pass_row, context)
		if int(reward_context.pass_expires_at) > 0: reward_context["pass_expires_at"] = int(reward_context.pass_expires_at) + _pass_rotation(pass_row, context) * int(span[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 52338039
	rng.state = int(next.rng_state)
	var resolved: Dictionary = _source.call("resolve_reward", reward_id, reward_context, selection, rng)
	if not bool(resolved.get("ok", false)):
		return _failure(str(resolved.get("error", "이 보상 유형을 적용할 수 없습니다.")))
	if not resolved.get("rewards") is Array:
		return _failure("보상 결과가 올바르지 않습니다.")
	next.rng_state = str(rng.state)
	return {"ok": true, "rewards": resolved.rewards.duplicate(true)}

func _window(start_id: int, end_id: int, context: Dictionary) -> String:
	var now := int(context.get("now", 0))
	if start_id != 0:
		var start := _timestamp(start_id, context)
		if start < 0:
			return "시작 시간을 확인할 수 없습니다."
		if now < start:
			return "아직 시작하지 않았습니다."
	if end_id != 0:
		var end := _timestamp(end_id, context)
		if end < 0:
			return "종료 시간을 확인할 수 없습니다."
		if now >= end:
			return "기간이 끝났습니다."
	return ""

## DateTimes_Korean id + UTC offset -> unix time. Both ways below read only the
## fixed table row and the offset; every pass/quest window check of an event
## repeated the same few dates (row read + calendar conversion each).
var _timestamps: Dictionary = {}

func _timestamp(id: int, context: Dictionary) -> int:
	var memo_key := Vector2i(id, _offset_minutes(context))
	if _timestamps.has(memo_key): return _timestamps[memo_key]
	var value := _timestamp_uncached(id, context)
	_timestamps[memo_key] = value
	return value

func _timestamp_uncached(id: int, context: Dictionary) -> int:
	if _source != null and _source.has_method("timestamp"):
		return int(_source.call("timestamp", id, context))
	var date := _row("DateTimes_Korean", id)
	if date.is_empty():
		return -1
	var parts := {"year": int(date.get("Year", 0)), "month": int(date.get("Month", 0)), "day": int(date.get("Day", 0)), "hour": int(date.get("Hour", 0)), "minute": int(date.get("Minute", 0)), "second": int(date.get("Second", 0))}
	if parts.year < 1970 or parts.month < 1 or parts.month > 12 or parts.day < 1 or parts.day > 31:
		return -1
	return int(Time.get_unix_time_from_datetime_dict(parts)) - _offset_minutes(context) * 60

func _date_label(id: int) -> String:
	if id == 0:
		return "원문 제한 없음"
	var date := _row("DateTimes_Korean", id)
	if date.is_empty():
		return "시간 원문 누락"
	return "%04d-%02d-%02d %02d:%02d (원문 로컬 시각)" % [int(date.Year), int(date.Month), int(date.Day), int(date.Hour), int(date.Minute)]

func _offset_minutes(context: Dictionary) -> int:
	var policy: Dictionary = context.get("time_policy", {})
	return int(policy.get("utc_offset_minutes", 540))

func _local_day(context: Dictionary) -> int:
	var policy: Dictionary = context.get("time_policy", {})
	return int(floor(float(int(context.get("now", 0)) + _offset_minutes(context) * 60 - int(policy.get("attendance_reset_hour", 5)) * 3600) / 86400.0))

## ServerLimitSetID + region + world -> allowed (fixed ServerLimit rows).
var _server_memo: Dictionary = {}

func _server_ok(set_id: int, context: Dictionary) -> bool:
	if set_id == 0:
		return true
	var memo_key := "%d|%s|%d" % [set_id, str(context.get("region", "KR")), int(context.get("world_no", 1))]
	if _server_memo.has(memo_key): return _server_memo[memo_key]
	var allowed := _server_ok_uncached(set_id, context)
	_server_memo[memo_key] = allowed
	return allowed

func _server_ok_uncached(set_id: int, context: Dictionary) -> bool:
	for server in _server_rows(str(set_id)):
		if str(server.get("ServiceRegionCode", "")) == str(context.get("region", "KR")) and int(server.get("WorldNo", -1)) == int(context.get("world_no", 1)):
			return true
	return false

func _attendance_key(version: Dictionary) -> String:
	return "%d:%d:%s" % [int(version.get("ID", 0)), int(version.get("Version", 0)), str(version.get("ServiceRegionCode", ""))]

## Only a daily attendance claim (AttendanceTypeID 1) writes last_day.
func attended_today(context: Dictionary, state: Dictionary) -> bool:
	for progress: Dictionary in state.get("attendance", {}).values():
		if int(progress.get("last_day", -1)) >= 0 and int(progress.last_day) >= _local_day(context):
			return true
	return false

## TWILIGHT is offline: the original replaces a finished attendance version
## with the next one, and no table holds a version after this one. The same
## round repeats instead (as an ended pass season does): once every daily
## reward is claimed, the next attendance day shows a fresh round, and its
## first claim starts the 누적 rewards anew. false = one round only.
var repeat_finished_attendance: bool = true
var _attendance_totals: Dictionary = {}

func _attendance_total(version: Dictionary, context: Dictionary) -> int:
	var memo_key := "%s|%s|%d" % [_attendance_key(version), str(context.get("region", "KR")), int(context.get("world_no", 1))]
	if not _attendance_totals.has(memo_key):
		var indexes: Dictionary = {}
		for reward in _attendance.get(str(int(version.ID)), []):
			if _server_ok(int(reward.get("ServerLimitSetID", 0)), context):
				indexes[int(reward.get("RewardIndex", 0))] = true
		_attendance_totals[memo_key] = indexes.size()
	return _attendance_totals[memo_key]

## The daily version a 누적 version counts (same version number and region).
func _paired_daily(version: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	for daily in _rows("AttendanceVersion"):
		if int(daily.get("AttendanceTypeID", 0)) == 1 and int(daily.get("Version", -1)) == int(version.get("Version", -2)) and str(daily.get("ServiceRegionCode", "")) == str(version.get("ServiceRegionCode", "")):
			found = daily
	return found

## The stored progress; with its version and the clock, the progress of the
## round open now ("round" is stored from the second round on).
func _attendance_progress(state: Dictionary, key: String, version: Dictionary = {}, context: Dictionary = {}) -> Dictionary:
	var stored: Dictionary = state.get("attendance", {}).get(key, {"count": 0, "last_day": -1, "claims": {}}).duplicate(true)
	if not repeat_finished_attendance or not context.has("now"):
		return stored
	var turn := int(stored.get("round", 0))
	match int(version.get("AttendanceTypeID", 0)):
		1:
			var total := _attendance_total(version, context)
			if total > 0 and stored.claims.size() >= total and _local_day(context) > int(stored.last_day):
				return {"count": 0, "last_day": int(stored.last_day), "claims": {}, "round": turn + 1}
		2:
			var daily := _paired_daily(version)
			var open := int(_attendance_progress(state, _attendance_key(daily)).get("round", 0)) if not daily.is_empty() else turn
			if open != turn:
				return {"count": 0, "last_day": -1, "claims": {}, "round": open}
	return stored

func _pass_progress(state: Dictionary, pass_id: int, context: Dictionary = {}) -> Dictionary:
	var fresh := {"experience": 0, "base": false, "premium": false, "claims": {}}
	var saved: Dictionary = state.get("passes", {}).get(str(pass_id), fresh)
	var turn := 0
	if context.has("now"):
		turn = _pass_rotation(_row("PassSystem", pass_id), context)
	elif saved.has("rotation"):
		turn = int(saved.rotation)
	if int(saved.get("rotation", 0)) != turn:
		saved = fresh
	var progress: Dictionary = saved.duplicate(true)
	if turn > 0: progress["rotation"] = turn
	return progress

func _pass_experience(pass_id: int, context: Dictionary, state: Dictionary) -> int:
	var progress := _pass_progress(state, pass_id, context)
	var supplied := _count(context.get("pass_exp", {}), pass_id)
	var counter := int(context.get("event_counters", {}).get("pass_exp:%d" % pass_id, 0))
	return maxi(int(progress.experience), maxi(supplied, counter))

func _quest_completed(quest_id: int, context: Dictionary) -> bool:
	var completed: Variant = context.get("completed_quests", {})
	if completed is Dictionary and bool(completed.get(str(quest_id), completed.get(quest_id, false))):
		return true
	return int(context.get("event_counters", {}).get("completed_quest:%d" % quest_id, 0)) > 0

func _tier_key(tier: Dictionary, premium: bool) -> String:
	return "%d:%s" % [int(tier.get("ID", 0)), "premium" if premium else "base"]

func _pool_total(pool: Array) -> int:
	var total := 0
	for entity in pool:
		total += int(entity.get("Probability", 0))
	return total

func _count(values: Variant, id: int) -> int:
	if not values is Dictionary:
		return 0
	return int(values.get(str(id), values.get(id, 0)))

func _claim_map(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key in value:
		if not key is String or not value[key] is bool or not bool(value[key]):
			return false
	return true

func _bonuses_for(item_id: int) -> Array:
	var result: Array = []
	if _source == null or item_id == 0: return result
	var links: Array = []
	if _source.has_method("find_rows"): links = _source.call("find_rows", "ItemBonus", "ItemClassID", item_id)
	else:
		for row: Variant in _source.call("rows", "ItemBonus"):
			var owner: Variant = row.get("ItemClassID") if row is Dictionary else null
			if (owner is int or owner is float) and float(owner) == float(item_id): links.append(row)
	for link in links:
		result.append(_row("Bonus", int(link.get("BonusID", 0))))
	return result

## ItemClassLimit rows of one item, in table order: the rows a scan of
## rows("ItemClassLimit") for that ItemClassID finds, through the source's
## indexed join (11,025 shared rows are not re-read per check) when it has one.
func _item_class_limits(item_id: int) -> Array:
	if _source == null: return []
	if _source.has_method("find_rows"): return _source.call("find_rows", "ItemClassLimit", "ItemClassID", item_id)
	var result: Array = []
	for limit in _rows("ItemClassLimit"):
		if int(limit.get("ItemClassID", 0)) == item_id: result.append(limit)
	return result

func _whole(value: Variant, minimum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == float(int(value)) and int(value) >= minimum

func _rows(table: String) -> Array:
	if _source == null:
		return []
	return _source.call("rows", table)

func _shared_column(table: String, field: String) -> Variant:
	if _source == null or not _source.has_method("shared_column"): return null
	return _source.call("shared_column", table, field)

## Columns of a shared table (all or nothing); [] when the table is read as rows.
func _shared_columns(table: String, fields: Array) -> Array:
	var result: Array = []
	for field: String in fields:
		var values: Variant = _shared_column(table, field)
		if values == null: return []
		result.append(values)
	return result

## Row positions of a shared table grouped by str(int(field)), keys in order of
## first appearance and positions in table order: the same groups as grouping
## rows(table) by that field. null when the table is not read through the
## shared store (then the owner keeps the rows themselves).
func _grouped_positions(table: String, field: String) -> Variant:
	var column: Variant = _shared_column(table, field)
	if column == null: return null
	var grouped: Dictionary = {}
	for index: int in column.size():
		var key := str(int(column[index]))
		if not grouped.has(key): grouped[key] = []
		(grouped[key] as Array).append(index)
	for key: String in grouped: grouped[key] = PackedInt32Array(grouped[key])
	return grouped

## The rows behind one key of a position index, read back in table order; the
## retained rows when that table was not shared.
func _positioned_rows(table: String, positions: Dictionary, key: String, retained: Dictionary) -> Array:
	if not positions.has(key): return retained.get(key, [])
	var result: Array = []
	for index: int in positions[key]: result.append(_source.call("shared_row_at", table, index))
	return result

## Entity rows of one lucky bag, in table order.
func _luckybag_rows(key: String) -> Array:
	return _positioned_rows("LuckyBagEntityView", _luckybag_positions, key, _luckybags)

func _luckybag_keys() -> Array:
	return _luckybag_positions.keys() if not _luckybag_positions.is_empty() else _luckybags.keys()

## ServerLimit rows of one ServerLimitSetID.
func _server_rows(key: String) -> Array:
	return _positioned_rows("ServerLimit", _server_positions, key, _servers)

## PassSystemLevel rows of one pass (never the PassSystemID 0 sentinel).
func _level_rows(key: String) -> Array:
	return _positioned_rows("PassSystemLevel", _level_positions, key, _levels)

## QuestGoal links of one quest.
func _quest_goal_links(key: String) -> Array:
	return _positioned_rows("QuestGoal", _quest_link_positions, key, _quest_links)

## Whether a quest has QuestPrerequisite links (the rows are never needed).
func _has_quest_prerequisites(key: String) -> bool:
	if _quest_prerequisite_positions.has(key): return not (_quest_prerequisite_positions[key] as PackedInt32Array).is_empty()
	return not _quest_prerequisites.get(key, []).is_empty()

## NpcClassForNpcGroup links of one NpcClassID.
func _npc_group_links(key: String) -> Array:
	return _positioned_rows("NpcClassForNpcGroup", _npc_group_positions, key, _npc_groups)

## GotCha pools: keys in table order of first appearance, members in table order.
func _pool_keys() -> Array:
	return _pool_positions.keys() if not _pool_positions.is_empty() else _pools.keys()

func _has_pool(key: String) -> bool:
	return _pool_positions.has(key) if not _pool_positions.is_empty() else _pools.has(key)

func _pool_rows(key: String) -> Array:
	return _positioned_rows("GotChaEntityView", _pool_positions, key, _pools)

func _pool_size(key: String) -> int:
	if _pool_positions.has(key): return (_pool_positions[key] as PackedInt32Array).size()
	return _pools.get(key, []).size()

## _pool_total() of one pool; summed from the shared Probability column when
## the pool is held as positions (the same values the rows carry).
func _pool_weight(key: String) -> int:
	if not _pool_positions.has(key): return _pool_total(_pools.get(key, []))
	var column: Variant = _shared_column("GotChaEntityView", "Probability")
	if column == null: return _pool_total(_pool_rows(key))
	var total := 0
	for index: int in _pool_positions[key]:
		total += int(column[index])
	return total

## Consume contracts of one item: [{"type": BonusTypeID, "target": Bonus Value}, ...]
## in ItemBonus order ([] for an item without one).
func _contracts(key: String) -> Array:
	var result: Array = []
	if not _item_contracts.has(key): return result
	var packed: PackedInt64Array = _item_contracts[key]
	for index: int in range(0, packed.size(), 2):
		result.append({"type": int(packed[index]), "target": int(packed[index + 1])})
	return result

func _row(table: String, id: int) -> Dictionary:
	if _source == null or id == 0:
		return {}
	if _kept_generation == DEFINITIONS.cache_generation():
		var kept: Variant = _kept_rows.get(table + ":" + str(id))
		if kept is Dictionary: return kept
	return _source.call("row", table, id)

## Rows of the pass quests that play events can advance: the read-only rows
## _event_candidates holds anyway. The save check of the pass progress reads
## them again on every pickup and save; the startup caches of those tables are
## released after loading, so the first pickup opened the quest table's index
## again (16 ms of a 35 ms pickup frame on PC).
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
var _kept_rows: Dictionary = {}
var _kept_generation: int = -1

func _keep_candidate_rows() -> void:
	_kept_rows.clear()
	for name: String in _event_candidates:
		for entry: Array in _event_candidates[name]:
			for candidate: Array in entry[1]:
				_kept_rows["QuestView:" + str(int(candidate[0].ID))] = candidate[0]
				for goal: Dictionary in candidate[1]:
					if goal.has("ID"): _kept_rows["Goal:" + str(int(goal.ID))] = goal
	_kept_generation = DEFINITIONS.cache_generation()

func _success(state: Dictionary, costs: Array, rewards: Array, assumptions: Array = []) -> Dictionary:
	return {"ok": true, "error": "", "state": state, "costs": costs, "rewards": rewards, "rng_state": state.rng_state, "assumptions": assumptions.duplicate(true)}

func _failure(error: String) -> Dictionary:
	return {"ok": false, "error": error}

## Boxes this service opens itself ("consume_item").
func consumes_item(item_id: int) -> bool:
	return _item_contracts.has(str(item_id))

func _item_reason(item_id: int, context: Dictionary, state: Dictionary = {}) -> String:
	if not _item_contracts.has(str(item_id)) or _contracts(str(item_id)).size() != 1:
		return "원문 소비 보상 연결을 하나로 확정할 수 없습니다."
	var item := _row("ItemClass", item_id)
	if item.is_empty() or bool(item.get("TestItem", false)):
		return "일반 플레이용 원본 상자가 아닙니다."
	if _source.has_method("item_eligibility"):
		var eligibility: Dictionary = _source.call("item_eligibility", item_id, context)
		if not bool(eligibility.get("ok", false)):
			return "원문 상자 제한을 충족하지 못해 보존합니다: " + str(eligibility.get("error", "unknown"))
	var region := str(item.get("ServiceRegionCode", ""))
	if not region.is_empty() and region != str(context.get("region", "KR")):
		return "현재 지역에서 사용할 수 없는 상자입니다."
	var level := int(context.get("level", 1))
	if level < int(item.get("LevelLimitMin", 0)) or (int(item.get("LevelLimitMax", 0)) > 0 and level > int(item.LevelLimitMax)):
		return "상자의 캐릭터 레벨 조건을 충족하지 못했습니다."
	var max_min := int(item.get("MaxLevelLimitMin", 0))
	var max_max := int(item.get("MaxLevelLimitMax", 0))
	if max_min > 0 or max_max > 0:
		if not _whole(context.get("max_level"), 1):
			return "최고 레벨 기록을 확인할 수 없어 상자를 보존합니다."
		var max_level := int(context.max_level)
		if max_level < max_min or (max_max > 0 and max_level > max_max):
			return "상자의 최고 레벨 사용 조건을 충족하지 못했습니다."
	var class_limits: Array = _item_class_limits(item_id)
	if not class_limits.is_empty():
		var permitted := false
		for candidate in class_limits:
			if int(candidate.get("ItemClassID", 0)) == item_id and int(candidate.get("ClassID", 0)) == int(context.get("class_id", 0)):
				permitted = true
		if not permitted:
			return "현재 직업이 사용할 수 없는 상자입니다."
	for bonus in _bonuses_for(item_id):
		var type_id := int(bonus.get("BonusTypeID", 0))
		match type_id:
			110, 5031, 5774:
				pass
			492:
				var expiry := _bonus_expiry(bonus, context)
				if expiry < 0:
					return "원문 삭제 시간을 확인할 수 없습니다."
				if int(context.get("now", 0)) >= expiry:
					return "삭제 시간이 지난 상자입니다."
			6714:
				if not _server_ok(int(bonus.get("Value", 0)), context):
					return "현재 서버에서 사용할 수 없는 상자입니다."
			11883, 5253:
				# UI visibility and prohibition on extending an expiry do not
				# themselves consume, grant or extend anything when opening.
				var type := _row("BonusType", type_id)
				var expected := "UIShowFilter" if type_id == 11883 else "CannotExtendDeleteTime"
				if str(type.get("Name", "")) != expected or int(bonus.get("Value", 0)) != 1 or int(bonus.get("BonusApplicationTypeID", 0)) != 0 or int(bonus.get("BonusApplicationTargetID", 0)) != 0:
					return "상자 표시/삭제 제한 메타데이터가 올바르지 않습니다."
			422:
				var life := _life_rule(item_id)
				if not bool(life.get("ok", false)):
					return str(life.get("error", "원문 상자 수명을 확인할 수 없습니다."))
				if _owned_units(item_id, context).is_empty():
					return "지급 시각과 원문 수명이 확인된 실제 상자가 필요합니다."
			451, 1022:
				var interval := int(bonus.get("Value", 0))
				var key := "item:%d" % item_id
				if type_id == 1022:
					key = "class:%d" % int(item.get("CategoryID", 0))
				if int(state.get("uses", {}).get(key, -1)) + interval > int(context.get("now", 0)):
					return "상자 재사용 대기 시간이 남았습니다."
			_:
				return "추가 원문 사용 조건(%d)을 해석할 수 없어 상자를 보존합니다." % type_id
	for limit in _rows("ItemUsageLimitGroup"):
		if int(limit.get("ItemClassID", 0)) != item_id:
			continue
		var group_id := int(limit.get("GroupID", 0))
		var group := _row("ItemUsageLimitGroupType", group_id)
		if group.is_empty():
			return "원문 상자 재사용 그룹을 확인할 수 없습니다."
		if int(state.get("uses", {}).get("group:%d" % group_id, -1)) + int(group.get("UsageInterval", 0)) > int(context.get("now", 0)):
			return "같은 그룹의 상자 재사용 대기 시간이 남았습니다."
	return ""

func _bonus_expiry(bonus: Dictionary, context: Dictionary) -> int:
	if int(bonus.get("BonusApplicationTypeID", 0)) == 298:
		return _timestamp(int(bonus.get("BonusApplicationTargetID", 0)), context)
	var raw := str(int(bonus.get("Value", 0)))
	if raw.length() != 10:
		return -1
	var parts := {"year": int(raw.substr(0, 4)), "month": int(raw.substr(4, 2)), "day": int(raw.substr(6, 2)), "hour": int(raw.substr(8, 2)), "minute": 0, "second": 0}
	if parts.year < 1970 or parts.month < 1 or parts.month > 12 or parts.day < 1 or parts.day > 31 or parts.hour > 23:
		return -1
	return int(Time.get_unix_time_from_datetime_dict(parts)) - _offset_minutes(context) * 60

func _record_item_use(item_id: int, context: Dictionary, state: Dictionary) -> void:
	if not state.has("uses"):
		state.uses = {}
	var now := int(context.get("now", 0))
	state.uses["item:%d" % item_id] = now
	var item := _row("ItemClass", item_id)
	state.uses["class:%d" % int(item.get("CategoryID", 0))] = now
	for limit in _rows("ItemUsageLimitGroup"):
		if int(limit.get("ItemClassID", 0)) == item_id:
			state.uses["group:%d" % int(limit.get("GroupID", 0))] = now

func _eligible_bag(bag_id: int, context: Dictionary) -> Array:
	var result: Array = []
	for entity in _luckybag_rows(str(bag_id)):
		var limits: Array = _class_limits.get(str(int(entity.get("ID", 0))), [])
		if not limits.is_empty():
			if int(context.get("class_id", 0)) not in limits:
				continue
		elif int(entity.get("LimitClass", 10000)) != 10000:
			continue
		result.append(entity)
	return result

func _luckybag_reward_reason(bag_id: int, context: Dictionary) -> String:
	# Shared read-only gate for the owned-bag view and committed opening. A
	# preview checks every eligible leaf without resolving or rolling rewards.
	for raw_entity in _luckybag_rows(str(bag_id)):
		if int(raw_entity.get("LimitClass", 10000)) != 10000 and not _class_limits.has(str(int(raw_entity.get("ID", 0)))):
			return "원문 보상 직업 제한을 해석할 수 없어 상자를 보존합니다."
	var entries := _eligible_bag(bag_id, context)
	if entries.is_empty() or _row("LuckyBagClass", bag_id).is_empty():
		return "현재 직업의 원문 상자 보상 풀이 없습니다."
	for entity in entries:
		if int(entity.get("ItemAmount", 0)) <= 0 or _row("ItemClass", int(entity.get("ItemClassID", 0))).is_empty():
			return "원문 상자 보상 아이템을 확인할 수 없습니다."
		if _source.has_method("item_eligibility"):
			var eligibility: Dictionary = _source.call("item_eligibility", int(entity.ItemClassID), context)
			if not bool(eligibility.get("ok", false)):
				return "상자 보상 제한을 충족하지 못해 보존합니다: " + str(eligibility.get("error", "unknown"))
	return ""

func _open_luckybag(bag_id: int, request: Dictionary, context: Dictionary, next: Dictionary, unit: Dictionary = {}) -> Dictionary:
	var reason := _luckybag_reward_reason(bag_id, context)
	if not reason.is_empty():
		return _failure(reason)
	var entries := _eligible_bag(bag_id, context)
	var guaranteed: Array = []
	var final_entries: Array = []
	var random_entries: Array = []
	var choices: Array = []
	var total := 0
	for entity in entries:
		match int(entity.get("LuckyBagEntityTypeID", -1)):
			0:
				var weight := int(entity.get("Probability", 0))
				if weight < 0:
					return _failure("원문 상자 가중치가 올바르지 않습니다.")
				if weight > 0:
					random_entries.append(entity)
					total += weight
			1:
				guaranteed.append(entity)
			2:
				final_entries.append(entity)
			3:
				choices.append(entity)
			_:
				return _failure("추가 원문 최종 보상 규칙을 확인할 수 없어 상자를 보존합니다.")
	if not choices.is_empty():
		var selected: Variant = request.get("luckybag_selection", [])
		if selected is int or selected is float:
			selected = [int(selected)]
		if not selected is Array or selected.size() != _selection_count(bag_id, context):
			return _failure("원하는 상자 보상을 명시적으로 선택하세요.")
		var seen: Dictionary = {}
		for raw_id in selected:
			if not _whole(raw_id, 1) or seen.has(str(int(raw_id))):
				return _failure("선택 보상이 중복되거나 올바르지 않습니다.")
			seen[str(int(raw_id))] = true
			var found := false
			for choice in choices:
				if int(choice.ID) == int(raw_id):
					guaranteed.append(choice)
					found = true
			if not found:
				return _failure("현재 상자/직업에서 고를 수 없는 보상입니다.")
	var final_plan: Dictionary = {}
	if not final_entries.is_empty():
		final_plan = _plan_final_reward(int(request.get("item_id", 0)), bag_id, final_entries, unit, context, next)
		if not bool(final_plan.get("ok", false)):
			return final_plan
		if bool(final_plan.get("due", false)):
			guaranteed.append_array(final_entries)
	if not random_entries.is_empty():
		var policy: Dictionary = context.get("twilight_policy", {})
		var mode := str(policy.get("luckybag_random_mode", "source_weights"))
		if mode not in ["source_weights", "strict_10000000"]:
			return _failure("TWILIGHT 상자 추첨 설정이 올바르지 않습니다.")
		if mode == "strict_10000000" and total != 10000000:
			return _failure("원문 확률 합이 확정되지 않아 상자를 보존합니다.")
		var rng := RandomNumberGenerator.new()
		rng.seed = 52338039
		rng.state = int(next.rng_state)
		# TWILIGHT policy: one weighted draw; retain the exact source weights,
		# out of 10,000,000: the unfilled part gives no random reward.
		var roll := rng.randi_range(1, maxi(total, 10000000))
		for entity in random_entries:
			roll -= int(entity.Probability)
			if roll <= 0:
				guaranteed.append(entity)
				break
		next.rng_state = str(rng.state)
	if guaranteed.is_empty() and random_entries.is_empty():
		return _failure("수령 가능한 원문 상자 보상이 없습니다.")
	var rewards: Array = []
	for entity in guaranteed:
		rewards.append({"kind": "item", "id": int(entity.ItemClassID), "amount": int(entity.ItemAmount), "enchant": int(entity.get("ItemEnchant", 0)), "bless_code": int(entity.get("ItemBlessCodeID", 1))})
	var assumptions: Array = []
	if not final_plan.is_empty():
		if not next.has("final_progress"):
			next.final_progress = {}
		next.final_progress[str(int(request.item_id))] = final_plan.progress
		assumptions.append(final_plan.assumption)
	return {"ok": true, "rewards": rewards, "assumptions": assumptions}

func _selection_count(bag_id: int, context: Dictionary) -> int:
	var policy: Dictionary = context.get("twilight_policy", {})
	var counts: Variant = policy.get("luckybag_selection_counts", {})
	return int(counts.get(str(bag_id), 1)) if counts is Dictionary else 1

func _item_label(item_id: int) -> String:
	var item := _row("ItemClass", item_id)
	return str(item.get("Name", "아이템 %d" % item_id))


func _reward_summary(reward_id: int, context: Dictionary = {}) -> String:
	# Description only: never resolve, select or roll a reward while viewing it.
	var reward := _row("Reward", reward_id)
	if reward.is_empty():
		return "보상 정보 확인 필요"
	var amount := int(reward.get("Amount", 0))
	var class_id := int(reward.get("RewardClassID", 0))
	match int(reward.get("RewardTypeID", 0)):
		1:
			return "경험치 %d" % amount
		2:
			return "%s ×%d" % [_item_label(class_id), amount]
		5:
			if amount == 0 and class_id == 97121:
				if not context.has("level"):
					return "TWILIGHT 축복 충전"
				var multiplier := 1
				for threshold in [85, 87, 88, 89]:
					if int(context.level) >= threshold:
						multiplier += 1
				return "TWILIGHT 축복 충전 %d" % (int(context.get("twilight_policy", {}).get("attendance_blessing_base", 200)) * multiplier)
			return "축복 충전 %d" % amount if amount > 0 else "축복 충전 (정보 확인 필요)"
		6:
			return "젬 ×%d" % amount
		101:
			return "무작위 보상"
		111:
			return "선택 보상"
		124:
			return "묶음 보상"
		172:
			return "패스 경험치 %d" % amount
		184:
			var bonus := _row("Bonus", class_id)
			var bonus_type := _row("BonusType", int(bonus.get("BonusTypeID", 0)))
			var name := str(bonus_type.get("Name", ""))
			if name.is_empty():
				return "보너스"
			var labels := {"ExperienceAdditionPercent": "획득 경험치", "AbsoluteExperienceAdditionPercent": "획득 경험치", "MeleeDamage": "근거리 대미지", "RangeDamage": "원거리 대미지", "MagicDamage": "마법 대미지", "HPPlus": "최대 HP", "MPPlus": "최대 MP"}
			var label := str(labels.get(name, name))
			var unit := _row("Unit", int(bonus_type.get("UnitID", 0)))
			if str(unit.get("Name", "")) == "Percentage":
				# Same verified fixed-point percentage namespace as source.bonus_stats.
				var percent := float(bonus.get("Value", 0)) / 10000.0
				var value_text := String.num(percent, 4)
				if "." in value_text:
					while value_text.ends_with("0"):
						value_text = value_text.trim_suffix("0")
					value_text = value_text.trim_suffix(".")
				return "보너스: %s %s%s%%" % [label, "+" if percent > 0 else "", value_text]
			return "보너스: %s" % label
	var type := _row("RewardType", int(reward.get("RewardTypeID", 0)))
	return "보상: %s" % str(type.get("Name", "정보 확인 필요"))

func _reward_action(label: String, request: Dictionary, reward_id: int, context: Dictionary = {}) -> Dictionary:
	var action := {"label": label, "request": request, "reward_root_ids":[reward_id]}
	_attach_choice_metadata(action,context)
	return action

func _attach_choice_metadata(action: Dictionary, context: Dictionary) -> void:
	var planned: Dictionary = presentation_choices(action,context)
	action["choice_plan"] = planned.duplicate(true)
	action["deferred_random"] = planned.get("deferred_random",[]).duplicate(true)
	if not bool(planned.get("ok",false)):
		action["disabled"] = true
		action["choice_error"] = str(planned.get("error","보상 선택 정보 확인 필요"))
		return
	if not planned.choices.is_empty(): action["required_choices"] = planned.choices.duplicate(true)

func presentation_choices(action: Dictionary, context: Dictionary, selection: Dictionary = {}) -> Dictionary:
	# This DTO contains unanswered choices only. The source planner follows the
	# explicitly chosen branch and defers random branches without resolving RNG.
	var roots: Variant = action.get("reward_root_ids",[])
	if not roots is Array: return _failure("invalid_reward_root_ids")
	var result: Dictionary = {"ok":true,"error":"","choices":[],"deferred_random":[],"reward_root_ids":roots.duplicate(true)}
	for requirement: Variant in action.get("required_choices",[]):
		if not requirement is Dictionary: return _failure("invalid_presentation_choice")
		if not str(requirement.get("key","")).begins_with("selection."):
			var retained: Dictionary = requirement.duplicate(true)
			retained["value_shape"] = "scalar" if str(retained.get("key","")) == "instance_id" else "array"
			result.choices.append(retained)
	var planner: Object = _source
	if not roots.is_empty() and (_source == null or not _source.has_method("reward_choices")):
		if _source == null or not _source.has_method("rows") or not _source.has_method("row"): return _failure("reward_choice_planner_unavailable")
		var fixture := FixtureChoicePlanner.new()
		fixture.backing = _source
		planner = fixture
	var seen: Dictionary = {}
	for raw_id: Variant in roots:
		if not _whole(raw_id,1) or seen.has(int(raw_id)): return _failure("invalid_reward_root_ids")
		var reward_id: int = int(raw_id)
		seen[reward_id] = true
		var planned: Variant = planner.call("reward_choices",reward_id,context,selection)
		if not planned is Dictionary or not planned.get("choices",[]) is Array or not planned.get("deferred_random",[]) is Array: return _failure("invalid_reward_choice_plan")
		if not bool(planned.get("ok",false)):
			return {"ok":false,"error":str(planned.get("error","reward_choice_planner_failed")),"choices":[],"deferred_random":planned.get("deferred_random",[]).duplicate(true),"reward_root_ids":roots.duplicate(true)}
		for requirement: Variant in planned.get("choices",[]):
			if not requirement is Dictionary or not requirement.get("options",[]) is Array: return _failure("invalid_reward_choice_plan")
			var choice: Dictionary = requirement.duplicate(true)
			choice["value_shape"] = "array"
			for option: Variant in choice.get("options",[]):
				if not option is Dictionary: return _failure("invalid_reward_choice_plan")
				option["label"] = _reward_summary(int(option.get("reward_id",0)),context)
			result.choices.append(choice)
		result.deferred_random.append_array(planned.get("deferred_random",[]).duplicate(true))
	return result

func _reward_choices(reward_id: int, context: Dictionary = {}) -> Array:
	# Compatibility for existing read-only audit callers. Actions retain errors
	# through choice_plan/choice_error rather than treating an error as no choice.
	var planned: Dictionary = presentation_choices({"reward_root_ids":[reward_id]},context)
	return planned.get("choices",[])

func _fixture_reward_choices(reward_id: int, depth: int = 0) -> Array:
	# Minimal source doubles used by focused tests need no production planner.
	if depth > 12:
		return []
	var reward := _row("Reward", reward_id)
	var result: Array = []
	if int(reward.get("RewardTypeID", 0)) == 111:
		var choice := _row("SelectReward", int(reward.get("RewardClassID", 0)))
		var options: Array = []
		for entity in _rows("SelectRewardEntity"):
			if int(entity.get("SelectRewardID", 0)) == int(reward.get("RewardClassID", 0)):
				var label := _reward_summary(int(entity.get("RewardID", 0)))
				options.append({"label": label, "value": int(entity.get("ID", 0))})
		result.append({"key": "selection.%d" % reward_id, "options": options, "count": int(choice.get("SelectMaxCount", 1)), "min_count": 1, "max_count": int(choice.get("SelectMaxCount", 1))})
	elif int(reward.get("RewardTypeID", 0)) == 124:
		for group in _rows("ComplexReward"):
			if int(group.get("ComplexRewardGroupID", 0)) != int(reward.get("RewardClassID", 0)):
				continue
			var options: Array = []
			for entity in _rows("ComplexRewardEntity"):
				if int(entity.get("ComplexRewardID", 0)) != int(group.get("ID", 0)):
					continue
				if int(group.get("ComplexRewardTypeID", 0)) == 14:
					options.append({"label": _reward_summary(int(entity.get("RewardID", 0))), "value": int(entity.get("ID", 0))})
				else:
					result.append_array(_fixture_reward_choices(int(entity.get("RewardID", 0)), depth + 1))
			if not options.is_empty():
				result.append({"key": "selection.%d" % int(group.ID), "options": options, "count": int(group.get("MaxCount", 1)), "min_count": 1, "max_count": int(group.get("MaxCount", 1))})
	return result

func event(event_data: Dictionary, context: Dictionary, state: Dictionary) -> Dictionary:
	# Only the real gameplay host calls this adapter. There is no completion
	# request that can manufacture quest counts.
	var mark: int = FRAME_HITCH.now()
	# The host passes back the state this adapter returned for the previous
	# event (built from a validated state, progress capped by each goal); the
	# same content (same hash) needs no second check. The check walked every
	# saved pass quest token per kill/pickup and grew all season.
	var error := "" if _validated_event_state_hash != 0 and state.hash() == _validated_event_state_hash else validate_state(state)
	mark = FRAME_HITCH.detail_next("events.validate", mark)
	if not error.is_empty():
		return _failure(error)
	if int(context.get("now", 0)) < int(state.get("latest_at", 0)):
		return _failure("이전 시각의 패스 진행 이벤트입니다.")
	if not _whole(event_data.get("amount", 1), 1) or not _whole(event_data.get("source_id", 0), 0):
		return _failure("패스 진행 이벤트가 올바르지 않습니다.")
	var next := state.duplicate(true)
	mark = FRAME_HITCH.detail_next("events.copy", mark)
	next.latest_at = int(context.get("now", 0))
	if not next.has("quest_progress"):
		next.quest_progress = {}
	# Only goals of these types can match an event (_goal_event_matches); for
	# any other kind (pickup, item_use ...) the scan below cannot change
	# progress, so it is skipped. Quests without a goal of the event's kind are
	# skipped the same way (each scan was ~100 ms per kill/pickup).
	var kind := str(event_data.get("kind", ""))
	if goal_kind_filter and not GOAL_TYPES_BY_KIND.has(kind):
		return _event_success(next)
	if goal_kind_filter:
		_indexed_event_scan(kind, event_data, context, state, next)
		FRAME_HITCH.detail("events.scan", mark)
		return _event_success(next)
	for pass_row in _rows("PassSystem"):
		if int(pass_row.get("PassSystemTypeID", 0)) != 12 or not _pass_available(pass_row, context).is_empty():
			continue
		var seen: Dictionary = {}
		for list_id in [int(pass_row.get("PassSystemQuestListID", 0)), int(pass_row.get("PassSystemDailyQuestListID", 0))]:
			for quest_id in _quests.get(str(list_id), []):
				if seen.has(str(quest_id)):
					continue
				seen[str(quest_id)] = true
				if goal_kind_filter and not _quest_has_goal_kind(str(quest_id), kind):
					continue
				var quest := _row("QuestView", int(quest_id))
				if not _pass_quest_eligible(pass_row, quest, context).is_empty():
					continue
				var token := _quest_token(pass_row, quest, context)
				if state.get("quest_claims", {}).has(token):
					continue
				var progress: Dictionary = next.quest_progress.get(token, {}).duplicate(true)
				for link in _quest_goal_links(str(quest_id)):
					var goal := _row("Goal", int(link.get("GoalID", 0)))
					if _goal_event_matches(goal, event_data, context):
						var key := str(int(goal.ID))
						progress[key] = mini(int(goal.get("Amount", 0)), int(progress.get(key, 0)) + int(event_data.get("amount", 1)))
				if not progress.is_empty():
					next.quest_progress[token] = progress
	FRAME_HITCH.detail("events.scan", mark)
	return _success(next, [], [])

const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
## hash() of the last state event() returned (0: none). See event().
var _validated_event_state_hash: int = 0

func _event_success(next: Dictionary) -> Dictionary:
	_validated_event_state_hash = next.hash()
	return _success(next, [], [])
## Event kind -> [[pass row, [[quest row, [goal rows]] ...]] ...]: the pass
## quests that can ever take this kind, i.e. the season pass rows (type 12,
## active) and their list quests (first list wins, as in the full scan) whose
## table-only eligibility holds (_static_quest_eligible) and that have a goal
## of the kind. Tables are fixed after setup(); clock, server, class and the
## per-goal match stay per event. The full scan walked every pass quest with
## ~10 table reads each (17-42 ms per kill on desktop).
var _event_candidates: Dictionary = {}

func _candidates_for(kind: String) -> Array:
	if _event_candidates.is_empty(): _build_event_candidates()
	return _event_candidates.get(kind, [])

## One pass over the pass quests fills the candidates of every event kind.
func _build_event_candidates() -> void:
	for name: String in GOAL_TYPES_BY_KIND: _event_candidates[name] = []
	for pass_row in _rows("PassSystem"):
		if int(pass_row.get("PassSystemTypeID", 0)) != 12 or not bool(pass_row.get("IsActive", false)):
			continue
		var by_kind: Dictionary = {}
		var seen: Dictionary = {}
		for list_id in [int(pass_row.get("PassSystemQuestListID", 0)), int(pass_row.get("PassSystemDailyQuestListID", 0))]:
			for quest_id in _quests.get(str(list_id), []):
				if seen.has(str(quest_id)):
					continue
				seen[str(quest_id)] = true
				# _quest_has_goal_kind fills the quest's kinds memo.
				var kinds: Array = []
				for name: String in GOAL_TYPES_BY_KIND:
					if _quest_has_goal_kind(str(quest_id), name): kinds.append(name)
				if kinds.is_empty():
					continue
				var quest := _row("QuestView", int(quest_id))
				if not _static_quest_eligible(pass_row, quest):
					continue
				var goals: Array = []
				for link in _quest_goal_links(str(quest_id)):
					goals.append(_row("Goal", int(link.get("GoalID", 0))))
				for name: String in kinds:
					if not by_kind.has(name): by_kind[name] = []
					(by_kind[name] as Array).append([quest, goals])
		for name: String in by_kind:
			(_event_candidates[name] as Array).append([pass_row, by_kind[name]])
	_keep_candidate_rows()

## The context-free part of _pass_quest_eligible (same checks, same tables).
func _static_quest_eligible(pass_row: Dictionary, quest: Dictionary) -> bool:
	if quest.is_empty() or int(quest.get("TypeID", 0)) != 102:
		return false
	var quest_id := int(quest.ID)
	var membership := false
	for list_id in [int(pass_row.get("PassSystemQuestListID", 0)), int(pass_row.get("PassSystemDailyQuestListID", 0))]:
		membership = membership or quest_id in _quests.get(str(list_id), [])
	if not membership or _has_quest_prerequisites(str(quest_id)) or int(quest.get("QuestResetType", 0)) not in [0, 11]:
		return false
	var links: Array = _quest_goal_links(str(quest_id))
	if links.is_empty():
		return false
	for link in links:
		var goal := _row("Goal", int(link.get("GoalID", 0)))
		if int(link.get("GoalPredicateTypeID", 0)) != 1 or int(goal.get("Amount", 0)) <= 0:
			return false
		if int(goal.get("GoalTypeID", 0)) not in [10, 17, 21, 62, 72, 142, 211, 324, 742, 851]:
			return false
	return true

## event()'s pass quest scan over the indexed candidates; the clock-, server-
## and class-dependent checks of _pass_quest_eligible run here per event.
func _indexed_event_scan(kind: String, event_data: Dictionary, context: Dictionary, state: Dictionary, next: Dictionary) -> void:
	var claims: Dictionary = state.get("quest_claims", {})
	var class_id := int(context.get("class_id", 0))
	var amount := int(event_data.get("amount", 1))
	for entry: Array in _candidates_for(kind):
		var pass_row: Dictionary = entry[0]
		if not _pass_available(pass_row, context).is_empty():
			continue
		var pass_context := _pass_ctx(pass_row, context)
		for candidate: Array in entry[1]:
			var quest: Dictionary = candidate[0]
			var goals: Array = candidate[1]
			if not _server_ok(int(quest.get("ServerLimitSetID", 0)), pass_context):
				continue
			if not _window(int(quest.get("StartTime", 0)), int(quest.get("EndTime", 0)), pass_context).is_empty():
				continue
			var other_class := false
			for goal: Dictionary in goals:
				var goal_class := int(goal.get("CharacterClassID", 0))
				if goal_class != 0 and goal_class != class_id:
					other_class = true
					break
			if other_class:
				continue
			var token := _quest_token(pass_row, quest, pass_context)
			if claims.has(token):
				continue
			var progress: Dictionary = next.quest_progress.get(token, {}).duplicate(true)
			for goal: Dictionary in goals:
				if _goal_event_matches(goal, event_data, context):
					var key := str(int(goal.ID))
					progress[key] = mini(int(goal.get("Amount", 0)), int(progress.get(key, 0)) + amount)
			if not progress.is_empty():
				next.quest_progress[token] = progress
const GOAL_TYPES_BY_KIND := {"kill":[62,72],"blessing_use":[10],"enchant_success":[17],"craft":[21],"card_compose":[142],"challenge_complete":[211],"party_dungeon_complete":[324],"card_buy_adena":[742],"fishing_success":[851]}
var _goal_kinds_by_quest: Dictionary = {}
## Test seam: false runs the full scan (the result must be identical).
var goal_kind_filter: bool = true

func _quest_has_goal_kind(quest_id: String, kind: String) -> bool:
	if not _goal_kinds_by_quest.has(quest_id):
		var kinds: Dictionary = {}
		for link in _quest_goal_links(quest_id):
			var goal_type := int(_row("Goal", int(link.get("GoalID", 0))).get("GoalTypeID", 0))
			for name: String in GOAL_TYPES_BY_KIND:
				if goal_type in GOAL_TYPES_BY_KIND[name]: kinds[name] = true
		_goal_kinds_by_quest[quest_id] = kinds
	return (_goal_kinds_by_quest[quest_id] as Dictionary).has(kind)

func _pass_quest_eligible(pass_row: Dictionary, quest: Dictionary, context: Dictionary) -> String:
	context = _pass_ctx(pass_row, context)
	var error := _pass_available(pass_row, context)
	if not error.is_empty():
		return error
	if int(pass_row.get("PassSystemTypeID", 0)) != 12 or quest.is_empty() or int(quest.get("TypeID", 0)) != 102:
		return "시즌 패스 전용 퀘스트가 아닙니다."
	var quest_id := int(quest.ID)
	var membership := false
	for list_id in [int(pass_row.get("PassSystemQuestListID", 0)), int(pass_row.get("PassSystemDailyQuestListID", 0))]:
		membership = membership or quest_id in _quests.get(str(list_id), [])
	if not membership:
		return "현재 패스의 퀘스트가 아닙니다."
	if not _server_ok(int(quest.get("ServerLimitSetID", 0)), context):
		return "현재 서버의 퀘스트가 아닙니다."
	error = _window(int(quest.get("StartTime", 0)), int(quest.get("EndTime", 0)), context)
	if not error.is_empty():
		return error
	if _has_quest_prerequisites(str(quest_id)):
		return "추가 선행 조건이 있는 패스 퀘스트입니다."
	if int(quest.get("QuestResetType", 0)) not in [0, 11]:
		return "원문 퀘스트 초기화 규칙을 확인할 수 없습니다."
	var links: Array = _quest_goal_links(str(quest_id))
	if links.is_empty():
		return "원문 퀘스트 목표가 없습니다."
	for link in links:
		var goal := _row("Goal", int(link.get("GoalID", 0)))
		if int(link.get("GoalPredicateTypeID", 0)) != 1 or int(goal.get("Amount", 0)) <= 0:
			return "추가 원문 목표 조건을 확인할 수 없습니다."
		if int(goal.get("GoalTypeID", 0)) not in [10, 17, 21, 62, 72, 142, 211, 324, 742, 851]:
			return "현재 플레이 범위에 연결되지 않은 패스 목표입니다."
		var class_id := int(goal.get("CharacterClassID", 0))
		if class_id != 0 and class_id != int(context.get("class_id", 0)):
			return "현재 직업의 목표가 아닙니다."
	return ""

func _pass_quest_reason(pass_row: Dictionary, quest: Dictionary, context: Dictionary, state: Dictionary) -> String:
	var error := _pass_quest_eligible(pass_row, quest, context)
	if not error.is_empty():
		return error
	var token := _quest_token(pass_row, quest, context)
	if state.get("quest_claims", {}).has(token):
		return "이미 경험치를 수령했습니다."
	var progress: Dictionary = state.get("quest_progress", {}).get(token, {})
	for link in _quest_goal_links(str(int(quest.ID))):
		var goal := _row("Goal", int(link.get("GoalID", 0)))
		if int(progress.get(str(int(goal.ID)), 0)) < int(goal.get("Amount", 0)):
			return "실제 플레이 목표를 진행하세요."
	return ""

func _quest_token(pass_row: Dictionary, quest: Dictionary, context: Dictionary) -> String:
	context = _pass_ctx(pass_row, context)
	var reset := "season"
	if int(quest.get("QuestResetType", 0)) == 11:
		var date := _row("DateTimes_Korean", int(quest.get("StartTime", 0)))
		var hour := int(context.get("time_policy", {}).get("pass_reset_hour", date.get("Hour", 5)))
		reset = str(int(floor(float(int(context.get("now", 0)) + _offset_minutes(context) * 60 - hour * 3600) / 86400.0)))
	var turn := int(context.get("pass_rotation", 0))
	if turn > 0: reset += "~" + str(turn)
	return "%d:%d:%s" % [int(pass_row.get("ID", 0)), int(quest.get("ID", 0)), reset]

func _goal_event_matches(goal: Dictionary, event_data: Dictionary, context: Dictionary) -> bool:
	var kind := str(event_data.get("kind", ""))
	var class_id := int(goal.get("GoalClassID", 0))
	var source_id := int(event_data.get("source_id", 0))
	match int(goal.get("GoalTypeID", 0)):
		62:
			return kind == "kill"
		72:
			if kind != "kill" or source_id <= 0:
				return false
			for link in _npc_group_links(str(source_id)):
				if int(link.get("NpcGroupID", 0)) == class_id and _server_ok(int(link.get("ServerLimitSetID", 0)), context):
					return true
		10:
			return kind == "blessing_use"
		17:
			return kind == "enchant_success"
		21:
			return kind == "craft"
		142:
			return kind == "card_compose" and source_id == class_id
		211:
			return kind == "challenge_complete"
		324:
			return kind == "party_dungeon_complete"
		742:
			return kind == "card_buy_adena" and source_id == class_id
		851:
			return kind == "fishing_success"
	return false

func _pass_quest_detail(pass_row: Dictionary, quest: Dictionary, context: Dictionary, state: Dictionary) -> String:
	var token := _quest_token(pass_row, quest, context)
	var progress: Dictionary = state.get("quest_progress", {}).get(token, {})
	var labels: Array[String] = []
	var names: Dictionary = {10: "아인 사용", 17: "장비 강화 성공", 21: "제작", 62: "몬스터 처치", 72: "지정 몬스터군 처치", 142: "카드 합성", 211: "시련 완료", 324: "파티 던전 완료", 742: "아데나 카드 구매", 851: "낚시 성공"}
	for link in _quest_goal_links(str(int(quest.get("ID", 0)))):
		var goal := _row("Goal", int(link.get("GoalID", 0)))
		labels.append("%s %d/%d" % [str(names.get(int(goal.get("GoalTypeID", 0)), "미연결 목표")), int(progress.get(str(int(goal.get("ID", 0))), 0)), int(goal.get("Amount", 0))])
	return " · ".join(labels)

func _append(target: Dictionary, key: String, value: Variant) -> void:
	if not target.has(key):
		target[key] = []
	target[key].append(value)

func _validate_quest_token(token: String) -> String:
	var parts := token.split(":")
	if parts.size() != 3 or not str(parts[0]).is_valid_int() or not str(parts[1]).is_valid_int():
		return "패스 퀘스트 식별자가 손상되었습니다."
	var pass_row := _row("PassSystem", int(parts[0]))
	var quest := _row("QuestView", int(parts[1]))
	if pass_row.is_empty() or quest.is_empty() or int(quest.get("TypeID", 0)) != 102:
		return "원문에 없는 패스 퀘스트 기록입니다."
	var member := false
	for list_id in [int(pass_row.get("PassSystemQuestListID", 0)), int(pass_row.get("PassSystemDailyQuestListID", 0))]:
		member = member or int(quest.ID) in _quests.get(str(list_id), [])
	if not member:
		return "패스와 퀘스트 저장 기록이 일치하지 않습니다."
	# "~n" marks the n-th local rotation of an ended season.
	var period := str(parts[2]).get_slice("~", 0)
	var turn_text := str(parts[2]).get_slice("~", 1) if str(parts[2]).contains("~") else "0"
	if not turn_text.is_valid_int() or int(turn_text) < 0 or (str(parts[2]).contains("~") and int(turn_text) == 0):
		return "패스 퀘스트 순환 회차가 손상되었습니다."
	if int(quest.get("QuestResetType", 0)) == 11:
		if not period.is_valid_int() or int(period) < 0:
			return "일일 패스 퀘스트 날짜가 손상되었습니다."
	elif period != "season":
		return "시즌 패스 퀘스트 기간이 손상되었습니다."
	return ""

func _has_final_reward(bag_id: int) -> bool:
	for entity in _luckybag_rows(str(bag_id)):
		if int(entity.get("LuckyBagEntityTypeID", -1)) == 2:
			return true
	return false

func _final_rule(item_id: int, bag_id: int, context: Dictionary) -> Dictionary:
	# The source declares delayed FinalReward rows but carries no numeric history
	# field. Korean story/shop descriptions prove 7 uses for 8951 (222101,
	# 222501,253943) and 10 for test item7091 (179491). Scope and repetition
	# below are explicit TWILIGHT policies, never inferred physical charges.
	var source_uses := 0
	if item_id == 8951 and bag_id == 1991:
		source_uses = 7
	elif item_id == 7091 and bag_id == 981:
		source_uses = 10
	var policy: Dictionary = context.get("twilight_policy", {})
	var rules: Variant = policy.get("luckybag_final_rules", {})
	if not rules is Dictionary:
		return _failure("TWILIGHT 완료 보상 설정이 올바르지 않습니다.")
	var configured: Variant = rules.get(str(bag_id), {})
	if not configured is Dictionary:
		return _failure("TWILIGHT 상자별 완료 보상 설정이 올바르지 않습니다.")
	if source_uses == 0 and configured.is_empty():
		return _failure("원문 완료 사용 횟수가 없어 명시적인 TWILIGHT 설정이 필요합니다.")
	var uses: Variant = configured.get("uses", source_uses)
	var completion := str(configured.get("completion", policy.get("luckybag_final_completion", "once")))
	var scope := str(configured.get("scope", policy.get("luckybag_final_scope", "source_item")))
	if not _whole(uses, 1) or int(uses) > 100000 or completion not in ["once", "cycle"] or scope != "source_item":
		return _failure("TWILIGHT 누적 사용/완료 보상 범위 설정이 올바르지 않습니다.")
	if source_uses > 0 and int(uses) != source_uses:
		return _failure("확인된 원문 완료 사용 횟수는 TWILIGHT 설정으로 변경할 수 없습니다.")
	if source_uses == 0 and str(configured.get("final_rewards", "")) != "all":
		return _failure("미확인 완료 보상의 지급 방식을 TWILIGHT 설정에서 명시하세요.")
	if source_uses > 0 and str(configured.get("final_rewards", "all")) != "all":
		return _failure("지원하지 않는 TWILIGHT 완료 보상 지급 방식입니다.")
	if item_id == 8951 and bag_id == 1991:
		var finals: Array = []
		for entity in _luckybag_rows("1991"):
			if int(entity.get("LuckyBagEntityTypeID", -1)) == 2:
				finals.append(entity)
		if finals.size() != 1 or int(finals[0].get("ID", 0)) != 19111 or int(finals[0].get("ItemClassID", 0)) != 8361 or int(finals[0].get("ItemAmount", 0)) != 4:
			return _failure("원문 7회 완료 보상 연결이 변경되어 상자를 보존합니다.")
	return {"ok": true, "uses": int(uses), "completion": completion, "scope": scope, "source_uses": source_uses, "final_rewards": "all"}

func _owned_units(item_id: int, context: Dictionary) -> Array:
	var result: Array = []
	var needs_life := _has_life_bonus(item_id)
	var life := _life_rule(item_id) if needs_life else {}
	if needs_life and not bool(life.get("ok", false)):
		return result
	var instances: Variant = context.get("instances", {})
	if not instances is Dictionary:
		return result
	for key in instances:
		var physical: Variant = instances[key]
		if not key is String or str(key).is_empty() or not physical is Dictionary:
			continue
		if int(physical.get("sourceID", 0)) != item_id or str(physical.get("instance_id", key)) != str(key):
			continue
		if bool(physical.get("locked", false)) or bool(physical.get("equipped", false)) or bool(physical.get("sealed", false)):
			continue
		var record: Dictionary = physical.get("record", {})
		var quantity: Variant = physical.get("quantity", physical.get("source_reward_quantity", record.get("source_reward_quantity", 1)))
		var bless: Variant = physical.get("bless_code", record.get("bless_code", 2 if bool(physical.get("blessed", false)) else 1))
		if not _whole(quantity, 1) or int(quantity) > 1000000000 or not _whole(bless, 1) or int(bless) > 3:
			continue
		# Preserve the record verbatim, including any issued receipt. Its proof
		# quantity is never decremented or reinterpreted as remaining inventory.
		var unit := {"instance_id": str(key), "source_item_id": item_id, "quantity_before": int(quantity), "bless_code": int(bless), "source_record": record.duplicate(true), "source_record_sha256": _receipt_digest(record)}
		if needs_life:
			var issued: Variant = physical.get("issued_at", record.get("issued_at"))
			var expiry: Variant = physical.get("expires_at", record.get("expires_at"))
			var seconds: Variant = physical.get("source_life_seconds", record.get("source_life_seconds"))
			if not _whole(issued, 0) or not _whole(expiry, 1) or not _whole(seconds, 1) or int(seconds) != int(life.seconds) or int(expiry) != int(issued) + int(life.seconds) or int(context.get("now", 0)) < int(issued) or int(context.get("now", 0)) >= int(expiry):
				continue
			var matches := true
			for field in ["issued_at", "expires_at", "source_life_seconds"]:
				if physical.has(field) and record.has(field) and physical[field] != record[field]:
					matches = false
			if not matches:
				continue
			unit["issued_at"] = int(issued)
			unit["expires_at"] = int(expiry)
			unit["source_life_seconds"] = int(seconds)
		if physical.has("quest_reward_receipt"):
			if not physical.quest_reward_receipt is Dictionary:
				continue
			unit["quest_reward_receipt"] = physical.quest_reward_receipt.duplicate(true)
			unit["quest_reward_receipt_sha256"] = _receipt_digest(physical.quest_reward_receipt)
		result.append(unit)
	return result

func _has_life_bonus(item_id: int) -> bool:
	for bonus in _bonuses_for(item_id):
		if int(bonus.get("BonusTypeID", 0)) == 422:
			return true
	return false

func _life_rule(item_id: int) -> Dictionary:
	var definitions: Array = []
	for bonus in _bonuses_for(item_id):
		if int(bonus.get("BonusTypeID", 0)) == 422:
			definitions.append(bonus)
	var type := _row("BonusType", 422)
	var unit := _row("Unit", int(type.get("UnitID", 0)))
	if definitions.size() != 1 or str(type.get("Name", "")) != "Life" or str(unit.get("Name", "")) != "Seconds":
		return _failure("원문 상자 수명 단위를 확인할 수 없어 보존합니다.")
	var bonus: Dictionary = definitions[0]
	if int(bonus.get("BonusApplicationTypeID", 0)) != 0 or int(bonus.get("BonusApplicationTargetID", 0)) != 0 or not _whole(bonus.get("Value"), 1):
		return _failure("조건부 상자 수명을 해석할 수 없어 보존합니다.")
	return {"ok": true, "seconds": int(bonus.Value)}

func _bind_owned_unit(item_id: int, request: Dictionary, context: Dictionary) -> Dictionary:
	var units := _owned_units(item_id, context)
	var requested: Variant = request.get("instance_id", "")
	if requested is Array:
		if requested.size() != 1 or not requested[0] is String:
			return _failure("사용할 실제 상자를 하나 선택하세요.")
		requested = requested[0]
	if not requested is String:
		return _failure("실제 상자 식별자가 올바르지 않습니다.")
	if str(requested).is_empty() and units.size() == 1:
		requested = str(units[0].instance_id)
	for unit in units:
		if str(unit.instance_id) == str(requested):
			return {"ok": true, "unit": unit}
	return _failure("사용 가능한 실제 상자를 선택하고 보유 상태를 다시 확인하세요.")

func _plan_final_reward(item_id: int, bag_id: int, finals: Array, unit: Dictionary, context: Dictionary, state: Dictionary) -> Dictionary:
	var rule := _final_rule(item_id, bag_id, context)
	if not bool(rule.get("ok", false)):
		return rule
	if unit.is_empty() or int(unit.get("source_item_id", 0)) != item_id:
		return _failure("완료 보상은 실제 보유 개체의 사용 기록이 필요합니다.")
	var key := str(item_id)
	var progress: Dictionary = state.get("final_progress", {}).get(key, {"bag_id": bag_id, "uses": int(rule.uses), "completion": str(rule.completion), "scope": "source_item", "opened": 0, "completed": 0, "units": {}}).duplicate(true)
	if int(progress.get("bag_id", 0)) != bag_id or int(progress.get("uses", 0)) != int(rule.uses) or str(progress.get("completion", "")) != str(rule.completion):
		return _failure("기존 완료 보상 진행과 설정이 달라 기록을 보존합니다.")
	var token := "%s:%d" % [str(unit.instance_id), int(unit.quantity_before)]
	if progress.units.has(token):
		return _failure("이미 사용한 실제 상자 단위입니다. 보유 상태를 다시 불러오세요.")
	progress.units[token] = unit.duplicate(true)
	progress.opened = int(progress.opened) + 1
	var completions := int(progress.opened) / int(rule.uses)
	if str(rule.completion) == "once":
		completions = mini(1, completions)
	var due := completions > int(progress.completed)
	progress.completed = completions
	var final_ids: Array = []
	for entry in finals:
		final_ids.append(int(entry.get("ID", 0)))
	return {"ok": true, "progress": progress, "due": due, "assumption": {"policy": "TWILIGHT", "rule": "observed_consumed_unit_counter", "source_item_id": item_id, "luckybag_class_id": bag_id, "source_required_uses": int(rule.source_uses), "configured_uses": int(rule.uses), "scope": "source_item", "completion": str(rule.completion), "final_entity_ids": final_ids, "source_fields_retained": true, "physical_charges_inferred": false}}

func _validate_final_progress(value: Variant) -> String:
	if not value is Dictionary:
		return "완료 보상 사용 기록이 손상되었습니다."
	for key in value:
		var progress: Variant = value[key]
		if not key is String or not str(key).is_valid_int() or int(key) <= 0 or not progress is Dictionary:
			return "완료 보상 상자 식별자가 손상되었습니다."
		if not _whole(progress.get("bag_id"), 1) or not _whole(progress.get("uses"), 1) or int(progress.uses) > 100000 or not _whole(progress.get("opened"), 0) or not _whole(progress.get("completed"), 0):
			return "완료 보상 누적 횟수가 손상되었습니다."
		if str(progress.get("completion", "")) not in ["once", "cycle"] or str(progress.get("scope", "")) != "source_item" or not progress.get("units") is Dictionary:
			return "완료 보상 범위 기록이 손상되었습니다."
		if progress.units.size() != int(progress.opened):
			return "완료 보상 사용 개체와 횟수가 일치하지 않습니다."
		var expected := int(progress.opened) / int(progress.uses)
		if str(progress.completion) == "once":
			expected = mini(1, expected)
		if int(progress.completed) != expected:
			return "완료 보상 지급 기록이 횟수와 일치하지 않습니다."
		var valid_contract := false
		for contract in _contracts(str(key)):
			valid_contract = valid_contract or (int(contract.get("type", 0)) == 110 and int(contract.get("target", 0)) == int(progress.bag_id))
		if not valid_contract or not _has_final_reward(int(progress.bag_id)):
			return "원문 완료 보상 상자와 저장 기록이 일치하지 않습니다."
		for token in progress.units:
			var unit: Variant = progress.units[token]
			if not token is String or not unit is Dictionary or not unit.get("instance_id") is String or str(unit.instance_id).is_empty() or int(unit.get("source_item_id", 0)) != int(key) or not _whole(unit.get("quantity_before"), 1) or not _whole(unit.get("bless_code"), 1) or int(unit.bless_code) > 3 or not unit.get("source_record") is Dictionary:
				return "완료 보상 사용 영수증이 손상되었습니다."
			if str(token) != "%s:%d" % [str(unit.instance_id), int(unit.quantity_before)] or str(unit.get("source_record_sha256", "")) != _receipt_digest(unit.source_record):
				return "완료 보상 개체 증거가 일치하지 않습니다."
			if unit.has("quest_reward_receipt") and (not unit.quest_reward_receipt is Dictionary or str(unit.get("quest_reward_receipt_sha256", "")) != _receipt_digest(unit.quest_reward_receipt)):
				return "완료 보상 원본 지급 영수증이 일치하지 않습니다."
	return ""

func _receipt_digest(record: Dictionary) -> String:
	# Godot JSON parsing turns integral numbers into floats. Normalize through
	# the same JSON representation before hashing so a save/reload is stable.
	return JSON.stringify(JSON.parse_string(JSON.stringify(record))).sha256_text()

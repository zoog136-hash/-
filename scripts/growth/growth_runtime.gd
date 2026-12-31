extends RefCounted
## Local single-save progression. Unknown source values fail closed, never become zero costs.
const Stats = preload("res://scripts/collections/equipment_collection_stats.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const NATIVE_STACK = preload("res://scripts/loot/current523_native_stack.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const REFUSAL = preload("res://scripts/ui/use_refusal_text.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
## 2026-12-10: 수호석 제작 is the original ItemCraft 71112 (② lookup, source
## d5192c3c). Its inputs and outputs are read from ItemCraftInput /
## ItemCraftOutputView at runtime; inputs are debited from receipted original
## stacks and the output is granted through the original supply. Rows that
## share a SlotIndex are alternatives: "craft_stone" takes the first that is
## held (ItemClassID order), "craft_stone_engraved" the last.
const CRAFT_STONE_RECIPE: int = 71112
const DATA = "res://data/growth/lineage_growth.json"
const GuardianSource = preload("res://scripts/growth/guardian_source.gd")
var guardian_source = GuardianSource.new()
var legacy_guardians: Array = []
const GuardianCombat=preload("res://scripts/growth/guardian_combat.gd")
var guardian_combat=GuardianCombat.new()
var guardian_local_rules: Dictionary={}
const Source523 = preload("res://scripts/growth/symbol_source523.gd")
const Travel = preload("res://scripts/growth/symbol_travel.gd")
const Combat = preload("res://scripts/growth/symbol_combat.gd")
const History = preload("res://scripts/growth/symbol_history.gd")
var source523 = Source523.new()
var travel = Travel.new()
var combat = Combat.new()
var history = History.new()
var world
# Nullable published source-material capability; no substitute consumer.
var development: bool = preload("res://scripts/boot/build_flags.gd").playtest() and "--growth-lab" in OS.get_cmdline_user_args()
var lab: Dictionary = {}
var config: Dictionary = {}
var state: Dictionary = fresh()
var totals: Dictionary = {}
# Keep the same accumulation order as a full rebuild. A symbol enchant can
# replace its stage row without projecting every guardian reward again.
var _effect_rows: Array[Dictionary] = []
var _effect_offsets_by_stat: Dictionary = {}
var _emblem_stage_offsets: Dictionary = {}
var _effect_inputs: Array = []
var rerolls: Dictionary = {} # Session only: leaving the screen restores base odds.
var busy: bool = false
var rng := RandomNumberGenerator.new()

static func fresh() -> Dictionary:
	return {"schema":1,"revision":0,"points":0,"emblems":{},"nodes":[],"representative":"","pending":{},"searches":{}}

func _init() -> void:
	guardian_local_rules=JSON.parse_string(FileAccess.get_file_as_string("res://data/growth/guardian_local_rules.json"))
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if parsed is Dictionary: config = parsed
	if not development: source523.apply(config)
	if development:
		lab = JSON.parse_string(FileAccess.get_file_as_string("res://data/growth/lab_profile.json"))
		state["profile"] = "development"
		config.guardian_switch_seconds = int(lab.representative_switch_seconds)
		for group: Dictionary in config.guardians:
			var previous: String = ""
			for row: Dictionary in group.nodes:
				row.prerequisites = [] if previous.is_empty() else [previous]
				row.cost = int(lab.node_cost)
				row.cards = int(lab.node_cards)
				row.card_rule = "single_winner_without_replacement"
				row.effects = {"max_hp:flat":int(lab.node_bonus_hp)}
				previous = row.id
	else:
		legacy_guardians = config.get("guardians",[]).duplicate(true)
		config.guardians = guardian_source.data.get("guardians",[])
	guardian_combat.configure(self)
	rng.randomize()

func empty_state() -> Dictionary:
	var result: Dictionary = fresh()
	if development: result["profile"] = "development"
	return result

func configure(host: Node) -> void:
	world = host
	travel.configure(self)
	combat.configure(self)
	history.configure(self)
	_rebuild()

func seed_lab() -> void:
	if not development: return
	state.points = int(lab.initial_points)
	for material: String in ["수호석","문양 초기화 두루마리","축복의 성수(중)"]:
		preload("res://scripts/loot/ownership_mark.gd").touch(world)
		world.inventory[material] = int(lab.initial_material_count)
	preload("res://scripts/loot/ownership_mark.gd").touch(world)
	world.inventory["축복의 열쇠"] = 5000

func cost_for(id: String, attempt: int) -> Variant:
	if development:
		var costs: Array = lab.costs_shilen if id == "shilen" else lab.costs_advanced if id in ["grankain","einhasad"] else lab.enhancement_costs
		return costs[attempt]
	var configured: Variant = config.enhancement_costs[attempt]
	return configured if configured != null else emblem(id).get("verified_costs",{}).get(str(attempt+1))

func emblem(id: String) -> Dictionary:
	for row: Dictionary in config.get("emblems",[]):
		if row.id == id: return row
	return {}

func node(id: String) -> Dictionary:
	if not development and guardian_source.has_node(id):
		return guardian_source.nodes[id]
	for group: Dictionary in config.get("guardians",[]):
		for row: Dictionary in group.nodes:
			if row.id == id: return row
	# Preserve pre-523 save IDs without guessing a correspondence to source slots.
	for group: Dictionary in legacy_guardians:
		for row: Dictionary in group.nodes:
			if row.id == id: return row
	return {}

func progress(id: String) -> Dictionary:
	return state.emblems.get(id,{"stage":0,"attempts":0,"spent":0,"guaranteed":false,"absolute":0}).duplicate(true)

func symbol_stage_limit() -> int:
	# Preserve the reviewed local/development profile when no source table is
	# installed. A present malformed table blocks transactions instead.
	if development or source523.data.is_empty() or not source523.data.has("enchant_levels"): return 30
	return source523.enchant_limit()

static func integer(value: Variant, low: int = 0, high: int = 1000000000) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value)) and value >= low and value <= high

func progress_error(id: String, p: Variant) -> String:
	if not p is Dictionary: return "문양 저장 구조 오류"
	var source_limit: int = symbol_stage_limit()
	# A damaged source registry must not erase an otherwise valid legacy save.
	var limit: int = source_limit if source_limit>0 else 30
	if not integer(p.get("stage"),0,limit) or not integer(p.get("attempts"),0,20) or not integer(p.get("spent")) or not p.get("guaranteed") is bool: return "문양 진행 값 오류"
	if not integer(p.get("absolute",0),0,5) or (p.get("absolute",0)>0 and p.stage!=limit): return "절대 옵션 단계 오류"
	if not development and p.get("absolute",0)>0: return "미검증 절대 옵션 저장"
	var grades: Variant = p.get("absolute_grades",[])
	if not grades is Array: return "절대 옵션 개방 목록 오류"
	var seen_grades: Array = []
	for grade: Variant in grades:
		if not integer(grade,1,5) or seen_grades.has(int(grade)) or p.stage != limit: return "절대 옵션 개방 목록 오류"
		if source523.absolute(id,int(grade)).is_empty(): return "알 수 없는 절대 옵션"
		seen_grades.append(int(grade))
	# The official Symbol guide confirms sequential activation; source
	# definitions alone did not. Preserve owned unsupported rewards as data.
	for grade: int in seen_grades:
		for prerequisite: int in range(1,grade):
			if not seen_grades.has(prerequisite): return "절대 옵션 선행 등급 누락"
	if p.stage < p.attempts or p.stage > p.attempts*3: return "문양 단계/횟수 불일치"
	return ""

func validate(value: Variant) -> String:
	if not value is Dictionary: return "성장 저장 형식 오류"
	if value.get("profile","verified") != ("development" if development else "verified"): return "일반/개발용 성장 저장을 혼용할 수 없습니다"
	if value.get("schema") != 1: return "지원하지 않는 성장 저장 버전"
	for key: String in ["points","revision"]:
		if not integer(value.get(key)): return "성장 저장 숫자 오류"
	if not value.get("emblems") is Dictionary or not value.get("nodes") is Array or not value.get("pending") is Dictionary or not value.get("searches") is Dictionary: return "성장 저장 구조 오류"
	for id: Variant in value.emblems:
		if not id is String or emblem(id).is_empty(): return "알 수 없는 문양 저장"
		var problem: String = progress_error(id,value.emblems[id])
		if not problem.is_empty(): return problem
	var history_error: String = history.validate(value)
	if not history_error.is_empty(): return history_error
	if not value.get("economy",{}) is Dictionary: return "성장 재화 이력 오류"
	var travel_error: String=Travel.validate(value.get("teleport_bookmarks",[]))
	if not travel_error.is_empty(): return travel_error
	for amount: Variant in value.get("economy",{}).values():
		if not integer(amount): return "성장 재화 이력 오류"
	var unique: Array = []
	for id: Variant in value.nodes:
		if not id is String or node(id).is_empty() or unique.has(id): return "수호성 슬롯 저장 오류"
		unique.append(id)
	if not value.get("representative") is String or (not value.representative.is_empty() and not value.nodes.has(value.representative)): return "대표 수호성 저장 오류"
	for id: Variant in value.searches:
		var search: Variant = value.searches[id]
		if not id is String or node(id).is_empty() or not search is Dictionary: return "수호성 시도 이력 오류"
		if not integer(search.get("cards"),2,100) or not integer(search.get("winner"),0,int(search.cards)-1) or not integer(search.get("attempts")) or not search.get("failed") is Array: return "수호성 카드 이력 오류"
		var seen: Array = []
		for card: Variant in search.failed:
			if not integer(card,0,int(search.cards)-1) or card == search.winner or seen.has(card): return "수호성 실패 카드 오류"
			seen.append(card)
	var levels: Variant = value.get("guardian_levels",{})
	if not levels is Dictionary: return "수호성 강화 저장 오류"
	for id: Variant in levels:
		if not id is String or not guardian_source.has_node(id) or not value.nodes.has(id) or not integer(levels[id],0,int(node(id).max_level)): return "수호성 강화 단계 오류"
	var representatives: Variant = value.get("guardian_representatives",{})
	if not representatives is Dictionary: return "수호성 대표 저장 오류"
	for category: Variant in representatives:
		var id: Variant = representatives[category]
		if not category is String or not id is String or not guardian_source.has_node(id) or not value.nodes.has(id) or node(id).kind != "invoke" or category != str(int(node(id).category_id)): return "수호성 분류별 대표 오류"
	for id: String in value.nodes:
		if not guardian_source.has_node(id): continue
		for prerequisite: String in node(id).prerequisites:
			if not value.nodes.has(prerequisite): return "수호성 선행 저장 오류"
	for id: String in value.searches:
		if not guardian_source.has_node(id): continue
		var search: Dictionary = value.searches[id]
		if int(search.cards) != int(node(id).cards) or int(search.attempts) != search.failed.size() + (1 if value.nodes.has(id) else 0): return "수호성 원본 카드 이력 오류"
	for field: String in ["guardian_spent","guardian_wallet","guardian_enchant_attempts","guardian_switch_until","guardian_cast_until","guardian_legacy_refund_uncertain"]:
		if not value.get(field,{}) is Dictionary:return "수호성 거래 원장 오류"
		for key: Variant in value.get(field,{}):
			if not key is String:return "수호성 거래 식별자 오류"
			var amount: Variant=value[field][key]
			if field=="guardian_legacy_refund_uncertain":
				if not amount is bool:return "수호성 이전 원장 오류"
			elif field.ends_with("_until"):
				if not (amount is int or amount is float) or not is_finite(float(amount)) or amount<0 or amount>100000000000:return "수호성 대기시간 오류"
			elif not integer(amount):return "수호성 거래 금액 오류"
	var pending: Dictionary = value.pending
	if not pending.is_empty():
		if not pending.get("node") is String or node(pending.node).is_empty() or value.nodes.has(pending.node) or not integer(pending.get("cards"),2,100) or not value.searches.has(pending.node) or pending.cards != value.searches[pending.node].cards: return "수호성 선택 저장 오류"
	return ""

func restore(value: Dictionary) -> void:
	state = value.duplicate(true)
	combat.last_hit_ms=-1
	# JSON numbers are floats; Array.has uses strict type identity in Godot.
	# Normalize card IDs so reloading cannot make a failed card selectable again.
	for search: Dictionary in state.searches.values():
		var failed: Array = []
		for card: Variant in search.failed: failed.append(int(card))
		search.failed = failed
	for p: Dictionary in state.emblems.values():
		var grades: Array = []
		for grade: Variant in p.get("absolute_grades",[]): grades.append(int(grade))
		if p.has("absolute_grades"): p.absolute_grades = grades
	rerolls.clear()
	_rebuild()
	# Restored growth records must invalidate the host's cached stat records.
	if world != null:
		world._invalidate_equipment_static()
		if world.get("skill_cooldowns") is Dictionary:sync_guardian_cooldowns()

func _rebuild() -> void:
	totals.clear()
	_effect_rows.clear()
	_effect_offsets_by_stat.clear()
	_emblem_stage_offsets.clear()
	_effect_inputs.clear()
	for id: String in state.emblems:
		var p: Dictionary = state.emblems[id]
		var stage: Dictionary = emblem(id).get("effects",[])[int(p.stage)]
		if development:
			_add_effects(stage)
			totals["max_hp:flat"] = float(totals.get("max_hp:flat",0))+5*int(p.get("absolute",0))
		else:
			_emblem_stage_offsets[id] = _effect_rows.size()
			_record_effects(stage)
			_record_effects(source523.absolute_effects(id,p.get("absolute_grades",[])))
	# 523 SKILLTREE_TOOLTIP PANEL_2: stats are always active; invoked skills
	# require a separate selection per category. Do not gate stats on that selection.
	if not development:
		for id: String in state.nodes:
			if guardian_source.has_node(id) and guardian_source.availability(node(id)).is_empty():
				_record_effects(guardian_source.effects(id,guardian_level(id)))
				_record_effects(guardian_source.ignore_effects(id,guardian_level(id)))
		_effect_inputs = _effect_state().duplicate(true)
		return
	# Preserve the isolated development profile's existing behavior.
	var representative: String = str(state.representative)
	if not representative.is_empty():
		for group: Dictionary in config.get("guardians",[]):
			var belongs: bool = false
			for row: Dictionary in group.nodes:
				if row.id == representative: belongs = true
			if belongs:
				for row: Dictionary in group.nodes:
					if state.nodes.has(row.id) and row.get("effects") is Dictionary: _add_effects(row.effects)

func _record_effects(effects: Dictionary) -> void:
	var offset: int = _effect_rows.size()
	_effect_rows.append(effects)
	for key: String in effects:
		if not _effect_offsets_by_stat.has(key): _effect_offsets_by_stat[key] = []
		_effect_offsets_by_stat[key].append(offset)
		_add_effect(key,effects[key])

func _effect_state() -> Array:
	return [state.emblems,state.nodes,state.get("guardian_levels",{}),Combat.estimates(),state.emblems.keys()]

func _replace_emblem_stage(id: String) -> void:
	var offset: int = _emblem_stage_offsets[id]
	var before: Dictionary = _effect_rows[offset]
	var after: Dictionary = emblem(id).effects[int(state.emblems[id].stage)]
	var changed: Dictionary = {}
	for key: String in before:
		if not after.has(key) or before[key] != after[key]: changed[key] = true
	for key: String in after:
		if not before.has(key): changed[key] = true
	_effect_rows[offset] = after
	_effect_inputs[0] = state.emblems.duplicate(true)
	for key: String in changed:
		var offsets: Array = _effect_offsets_by_stat.get(key,[])
		if not before.has(key):
			offsets.insert(offsets.bsearch(offset),offset)
			_effect_offsets_by_stat[key] = offsets
		elif not after.has(key): offsets.erase(offset)
		totals.erase(key)
		for source_offset: int in offsets:
			_add_effect(key,_effect_rows[source_offset][key])

func _add_effects(effects: Dictionary) -> void:
	for key: String in effects: _add_effect(key,effects[key])

func _add_effect(key: String, value: Variant) -> void:
	if key.begins_with("local_"):
		if Combat.estimates(): totals[key]=float(totals.get(key,0))+float(value)
		return
	if key in Stats.SUPPORTED or key in ["potion_flat:flat","potion_percent:percent","potion_cooldown:percent","blessing_consumption:percent","incoming_reduction:percent","mp_regeneration:flat","blessing_charge:percent","magic_heal:percent","hp_drain:flat","life:flat","critical_reduction:flat","stunned_reduction:flat","low_hp_reduction:percent","fear_resistance:percent","teleport_control:flag","pve_damage_reduction:percent"]:
		totals[key] = float(totals.get(key,0))+float(value)
	elif key in ["veil_proc:percent","melee_reduction_ignore:flat","ranged_reduction_ignore:flat","magic_reduction_ignore:flat","melee_evasion_ignore:flat","ranged_evasion_ignore:flat"]:
		totals[key] = float(totals.get(key,0))+float(value)
	# Original PvP rows (PvP-only, 2026-12-10): read by world._pvp_stat against
	# AI users only (PVP_STAT_CODES), never by monster combat.
	elif key in ["pvp_damage_reduction:percent","pvp_reduction_ignore:flat","pvp_reduction_ignore:percent","pvp_melee_evasion_ignore:flat","pvp_ranged_evasion_ignore:flat"]:
		totals[key] = float(totals.get(key,0))+float(value)

func guardian_group(id: String) -> Dictionary:
	for group: Dictionary in config.guardians:
		if group.id==id:return group
	return {}

func _star_name(id: String) -> String:
	for group: Dictionary in config.guardians:
		if int(group.get("category_id",0))==int(node(id).category_id):return str(group.name)
	return ""

func guardian_spent(category: int) -> int:
	var key: String=str(category)
	if state.get("guardian_spent",{}).has(key):return int(state.guardian_spent[key])
	var amount: int=0
	for id: String in guardian_source.nodes:
		var row: Dictionary=node(id)
		if int(row.category_id)!=category:continue
		amount+=int(state.searches.get(id,{}).get("attempts",0))*int(row.cost)
		for level: int in range(1,guardian_level(id)+1):amount+=int(guardian_source.upgrade(id,level).get("CurrencyCost",0))
	return amount # A lower bound; never invent unrecorded failed enchants.

func account_guardian(next: Dictionary,id: String,amount: int) -> void:
	var key: String=str(int(node(id).category_id))
	if not next.has("guardian_spent"):next.guardian_spent={}
	if not next.guardian_spent.has(key):
		if not next.has("guardian_legacy_refund_uncertain"):next.guardian_legacy_refund_uncertain={}
		var prior: bool=false
		for opened: String in state.nodes:
			if guardian_source.has_node(opened) and int(node(opened).category_id)==int(node(id).category_id):prior=true
		next.guardian_legacy_refund_uncertain[key]=prior
	next.guardian_spent[key]=guardian_spent(int(node(id).category_id))+amount

func guardian_refund(category: int) -> int:
	return int(floor(guardian_spent(category)*clampf(float(guardian_local_rules.get("reset",{}).get("refund_rate",1.0)),0,1)))

func guardian_level(id: String) -> int:
	return int(state.get("guardian_levels",{}).get(id,0))

func guardian_rewards(id: String) -> Array:
	return guardian_source.rewards(id,guardian_level(id)) if guardian_source.has_node(id) else []

func guardian_representative(category: int) -> String:
	return str(state.get("guardian_representatives",{}).get(str(category),""))

func bonus(key: String) -> float:
	var additional: float = world.growth96.bonus(key) if is_instance_valid(world) and world.get("growth96") != null else 0.0
	return float(totals.get(key,0)) + additional

func catalog_bonus(key: String) -> int:
	if key == "potionHealFlat": return int(bonus("potion_flat:flat"))
	if key == "potionHealPct": return int(bonus("potion_percent:percent"))
	if key == "pve_damage_reduction_pct": return int(bonus("pve_damage_reduction:percent"))
	return Stats.catalog_bonus(totals,key)

func stat_record() -> Dictionary:
	var record: Dictionary = Stats.record(totals)
	record["blessing_consumption_reduction_pct"] = bonus("blessing_consumption:percent")
	record["fear_resistance"] = bonus("fear_resistance:percent")
	return record

func probabilities(id: String) -> Array:
	var p: Dictionary = progress(id)
	if p.guaranteed: return [0.0,0.0,100.0]
	if rerolls.has(id): return rerolls[id].duplicate()
	return config.probabilities_by_target_stage[mini(29,int(p.stage))].duplicate()

## The original sentence of `table`#`id` (or the same words without the pack).
static func _original(table: String, id: int, fallback: String) -> String:
	return REFUSAL.original([table,id,fallback]).replace("\\n","\n").replace("\r","")

## `detail` names the cause for the log of a developer build.
static func _unavailable(detail: String = "") -> String:
	if not detail.is_empty() and preload("res://scripts/boot/build_flags.gd").developer_ui(): return detail
	return _original("UIErrorTextData_Korean",16572,"지금은 이용할 수 없습니다.")

func _points_short(need: int) -> String:
	return _original("UITextData_Korean",43094,"축복 포인트가 부족합니다.")+" (필요 %s / 보유 %s)" % [_number(need),_number(int(state.points))]

static func _number(value: int) -> String:
	return preload("res://scripts/ui/renewal_theme.gd").number_text(value)

static func _item_name(id: int) -> String:
	var named: String = IDENTITY.original_name(id)
	return named if not named.is_empty() else "재료"

func fail(message: String) -> Dictionary:
	return {"ok":false,"message":message}

func quote(action: String, id: String = "", count: int = 1) -> Dictionary:
	if config.is_empty(): return fail("성장 설정을 읽을 수 없습니다")
	if world == null: return fail("월드 연결 없음")
	var stage_limit: int = symbol_stage_limit()
	if action in ["enhance","reroll","reset","absolute","absolute_chance","save_emblem","restore_emblem"] and stage_limit<1: return fail(_unavailable("원본 문양 강화 단계 정의가 유효하지 않습니다 · 진행 보존"))
	var costs: Dictionary = {}
	var points: int = 0
	var gold_cost: int=0
	var debug_gem_cost: int=0
	var text: String = ""
	var consume_instance: String = ""
	var recharge_amount: int = 0
	var stack_debit: Array = []
	var craft_outputs: Array = []
	var transaction_day: int = -1
	if action in ["save_emblem","restore_emblem"]:
		var offer: Dictionary=history.quote(action,id)
		if offer.ok and int(offer.points)>int(state.points):return fail(_points_short(int(offer.points)))
		return offer
	match action:
		"enhance":
			if emblem(id).is_empty() or count not in [1,5]: return fail("잘못된 강화 요청")
			var p: Dictionary = progress(id)
			if p.stage >= stage_limit or p.attempts+count > 20: return fail("%d단계 또는 20회 강화 한도" % stage_limit)
			for i: int in range(int(p.attempts),int(p.attempts)+count):
				var cost: Variant = cost_for(id,i)
				if not integer(cost,1): return fail(_unavailable("%d회차 강화 비용 미확인 · 강화 보류" % (i+1)))
				points += int(cost)
			text = "문양 강화 %d회 · 최대 %d 축복 포인트\n%d단계 도달 시 종료, 미사용 비용은 차감하지 않습니다." % [count,points,stage_limit]
		"reroll":
			if emblem(id).is_empty() or progress(id).stage >= stage_limit or progress(id).attempts >= 20 or progress(id).guaranteed: return fail("확률 변경 불가")
			if not integer(config.get("reroll_cost"),1): return fail(_unavailable("확률 변경 비용 미확인"))
			if not development and source523.probability_rows(int(progress(id).stage)).is_empty(): return fail(_unavailable("원본 확률 범위 없음"))
			points = int(config.reroll_cost)
			text = "확률 변경 · 축복 포인트 %d (초기화 환급 제외)" % points
		"reset":
			if emblem(id).is_empty() or progress(id).attempts == 0: return fail("초기화할 강화 기록이 없습니다")
			if progress(id).stage >= stage_limit: return fail("완성한 %d단계 문양은 초기화할 수 없습니다" % stage_limit)
			if not integer(config.get("reset_cost"),1): return fail(_unavailable("초기화 두루마리 필요 수량 미확인 · 초기화 보류"))
			if development: costs["문양 초기화 두루마리"] = int(config.reset_cost)
			else:
				for instance_id: String in world.item_instances:
					var instance: Dictionary = world.item_instances[instance_id]
					if source523.reset_material(instance) and int(world.inventory.get(str(instance.name),0))>0:
						if world.has_method("_item_locked") and (world._item_locked(str(instance.name)) or world._item_locked(str(instance.name), instance_id)): continue
						consume_instance = instance_id
						costs[str(instance.name)] = 1
						break
				if consume_instance.is_empty(): return fail(_original("UIErrorTextData_Korean",20702,"문양 리셋을 위한 아이템이 없습니다."))
			text = _original("UITextData_Korean",48582,"문양을 초기화하시겠습니까?")+"\n강화에 쓴 축복 포인트 %s 환급 (확률 변경 비용 제외)" % _number(int(progress(id).spent))
			if not development:
				var daily: Dictionary=history.daily_offer(id)
				if not daily.ok:return daily
				transaction_day=int(daily.day)
				if int(daily.limit)>0: text+="\n오늘 초기화 %d/%d회 · 매일 05시 갱신" % [int(daily.used),int(daily.limit)]
		"buy_key":
			points = int(config.blessing_key_point_cost)
			text = "축복의 열쇠 1개 · 1,000 축복 포인트 (상점 지출은 강화 환급 제외)"
		"absolute", "absolute_chance":
			if emblem(id).is_empty() or progress(id).stage<stage_limit: return fail("%d단계 문양이 필요합니다" % stage_limit)
			if development:
				var tier: int = int(progress(id).get("absolute",0))
				if tier>=5: return fail("절대 옵션 V 달성")
				costs["축복의 열쇠"] = int(emblem(id).absolute_key_costs[tier])
				text = "절대 옵션 %d 확정 · 열쇠 %d개\n개발용 효과: HP +5 / 원작 효과 아님" % [tier+1,int(costs["축복의 열쇠"])]
			else:
				if count not in [1,2,3,4,5]: return fail("절대 옵션 등급 오류")
				if progress(id).get("absolute_grades",[]).has(count): return fail("이미 개방한 절대 옵션")
				# Same official sequential requirement for point and key routes.
				for prerequisite: int in range(1,count):
					if not progress(id).get("absolute_grades",[]).has(prerequisite): return fail("절대 옵션 %d을 먼저 개방하세요" % prerequisite)
				var block: String = source523.absolute_block(id,count)
				if not block.is_empty(): return fail(block)
				var payment: Dictionary = source523.absolute(id,count).payment
				if action == "absolute": costs["축복의 열쇠"] = int(payment.ForceOpenCost)
				else: points = int(payment.OpenCost)
				# 59364: the certain way (keys); 43144: points at {0} percent.
				text = _original("UITextData_Korean",59364,"문양 절대 옵션 강화를 진행하시겠습니까? \n강화 성공 확률 100%")+"\n축복의 열쇠 %d개 소모" % int(payment.ForceOpenCost) if action == "absolute" else _original("UITextData_Korean",43144,"문양 절대 옵션 강화를 진행 하시겠습니까?\n실패 시 축복 포인트가 소모되며, 강화 성공 확률은 {0}%입니다.").replace("{0}",String.num(float(payment.OpenProbability)/10000.0,2).trim_suffix(".0"))+"\n축복 포인트 %s 소모" % _number(points)
		"recharge","recharge_stack":
			var physical: bool = action == "recharge"
			var definition: Dictionary = source523.recharge(world.item_instances.get(id,{})) if physical else source523.plain_recharge(world,world._find_catalog_item_record(id))
			if definition.is_empty(): return fail("사용할 수 없는 충전 아이템입니다")
			if world.has_method("_item_locked") and (world._item_locked(str(definition.name)) or world._item_locked(str(definition.name), id)):
				return fail("잠긴 축복의 성수입니다")
			costs[definition.name] = 1
			recharge_amount = int(definition.amount)
			if physical: consume_instance = id
			text = "%s 1개 → 축복 포인트 %d" % [str(definition.name),int(definition.amount)]
		"holy_water":
			if not development: return fail("가방에서 충전할 아이템을 선택하세요")
			costs["축복의 성수(중)"] = 1
			text = "축복의 성수(중) 1개 → 축복 포인트 100"
		"craft_stone", "craft_stone_engraved":
			var recipe: Dictionary = _craft_stone_recipe(action == "craft_stone_engraved")
			if not recipe.get("ok", false): return fail(str(recipe.get("reason", _unavailable())))
			stack_debit = recipe.requests
			craft_outputs = recipe.outputs
			text = "수호석을 제작합니다.\n"+str(recipe.text)
		"activate":
			var row: Dictionary = node(id)
			if row.is_empty(): return fail("알 수 없는 슬롯")
			if not state.pending.is_empty(): return fail("진행 중인 카드 선택을 먼저 완료하세요")
			if state.nodes.has(id): return fail("이미 열린 슬롯")
			if not row.get("prerequisites") is Array or not integer(row.get("cost"),1) or not integer(row.get("cards"),2,100) or row.get("card_rule") != "single_winner_without_replacement" or not row.get("effects") is Dictionary: return fail(_unavailable("선행 슬롯·비용·카드 수·선택 규칙·효과 미확인 · 활성화 보류"))
			for prerequisite: String in row.prerequisites:
				if not state.nodes.has(prerequisite): return fail(_original("UITextData_Korean",45814,"선행 슬롯이 열리지 않아 활성화할 수 없습니다."))
			if guardian_source.has_node(id):
				var blocked: String = guardian_source.availability(row)
				if not blocked.is_empty(): return fail(blocked)
			else: costs["수호석"] = int(row.cost)
			var failed: Array = state.searches.get(id,{}).get("failed",[])
			text = ("수호석 %d개 · 남은 카드 %d장\n카드 선택 시 매 시도 재료를 소모합니다." if guardian_source.has_node(id) else "수호석 %d개 · 남은 카드 %d장\n실패 카드는 제거되며 매 시도 재료를 소모합니다.") % [int(row.cost),int(row.cards)-failed.size()]
			# Quote affordability now; actual source payment occurs on choose.
			if world != null and guardian_source.has_node(id) and int(world.inventory.get("수호석",0)) < int(row.cost): return fail("%s (필요 %d / 보유 %d)" % [REFUSAL.material("수호석"),int(row.cost),int(world.inventory.get("수호석",0))])
		"choose":
			if state.pending.is_empty() or count < 0 or count >= int(state.pending.cards): return fail("유효하지 않은 카드 선택")
			if state.searches[state.pending.node].failed.has(count): return fail("이미 실패한 카드입니다")
			var pending_id: String = str(state.pending.node)
			if guardian_source.has_node(pending_id):
				var blocked: String = guardian_source.availability(node(pending_id))
				if not blocked.is_empty(): return fail(blocked)
				costs["수호석"] = int(node(pending_id).cost)
			text = _original("UITextData_Korean",45714,"해당 카드를 선택하시겠습니까?")
			if costs.has("수호석"): text += "\n수호석 %d개를 소모합니다." % int(costs["수호석"])
		"guardian_leave":
			# 수호성 찾기 left before a card was paid: only the open choice goes.
			# The slot's cards (the winner, the failed ones) stay as they are.
			if state.pending.is_empty() or not guardian_source.has_node(str(state.pending.node)): return fail("진행 중인 카드 선택이 없습니다")
		"guardian_enchant":
			if not guardian_source.has_node(id) or not state.nodes.has(id): return fail("먼저 슬롯을 개방하세요")
			if not state.pending.is_empty(): return fail("진행 중인 카드 선택을 먼저 완료하세요")
			var row: Dictionary = node(id)
			var blocked: String = guardian_source.availability(row)
			if not blocked.is_empty(): return fail(blocked)
			var upgrade: Dictionary = guardian_source.upgrade(id,guardian_level(id)+1)
			if upgrade.is_empty(): return fail("강화할 수 없는 슬롯 또는 최대 단계")
			if int(upgrade.CurrencyID) != 822 or not integer(upgrade.CurrencyCost,1) or not integer(upgrade.Probability,0,1000000): return fail(_unavailable("강화 통화·확률 확인 필요"))
			costs["수호석"] = int(upgrade.CurrencyCost)
			text = "수호성 Lv.%d → %d · 수호석 %d개 · 성공률 %.2f%%\n실패 시 재료만 소모하며 단계는 유지됩니다. 강화 단계의 효과로 교체됩니다." % [guardian_level(id),guardian_level(id)+1,int(upgrade.CurrencyCost),float(upgrade.Probability)/10000.0]
		"guardian_cast":
			if not guardian_source.has_node(id) or not state.nodes.has(id) or node(id).kind!="active":return fail("개방된 사용 스킬이 필요합니다")
			var blocked: String=guardian_source.availability(node(id))
			if not blocked.is_empty():return fail(blocked)
			if world==null or world.hp<=0:return fail("살아 있을 때 사용할 수 있습니다")
			if world.has_method("_skill_zone_blocked") and world._skill_zone_blocked():return fail("이 지역에서는 스킬을 사용할 수 없습니다")
			# Over the 83% weight (weight_penalty523) a 사용 skill is refused as every
			# spell is; no guardian spell carries BonusType IgnoreWeightOver.
			var overweight: String=str(world.skill_weight_refusal({})) if world.has_method("skill_weight_refusal") else ""
			if not overweight.is_empty():return fail(overweight)
			if world.has_method("_skill_state_blocked") and world._skill_state_blocked():return fail(REFUSAL.original(REFUSAL.SPELL_STATE))
			var reward: Dictionary=guardian_rewards(id)[0]
			var spell: Dictionary=guardian_combat.profile(int(reward.spell.ID))
			var remaining: float=float(state.get("guardian_cast_until",{}).get(str(int(reward.spell.CastGroupID)),0))-Time.get_unix_time_from_system()
			if remaining>0:return fail(REFUSAL.cooldown_left(remaining))
			if world.hp>=world._effective_max_hp() and world.mp>=world._effective_max_mp():return fail("HP/MP가 가득 찼습니다")
			costs["명예 코인"]=int(reward.spell.SpellMaterialItemAmount)
			text="%s · 명예 코인 %d개 · HP %d / MP %d 회복" % [str(node(id).name),int(costs["명예 코인"]),int(spell.values.get("HPRestoration",0)),int(spell.values.get("MPRestoration",0))]
		"guardian_debug_gems":
			if not preload("res://scripts/boot/build_flags.gd").developer_ui():return fail("개발 빌드 전용 검증 재화")
			text=("검증용 다이아 %d 추가 · 개발 편의 기능" if preload("res://scripts/boot/build_flags.gd").developer_ui() else "수호성 다이아 %d 추가") % int(guardian_local_rules.development.gem_grant)
		"guardian_reset":
			var group: Dictionary=guardian_group(id)
			if group.is_empty():return fail("알 수 없는 수호성 분류")
			if not state.pending.is_empty():return fail("카드 선택을 먼저 완료하세요")
			if not guardian_source.availability(group).is_empty():return fail(_unavailable("서버별 제공 조건 확인 중"))
			if guardian_spent(int(group.category_id))==0:return fail("초기화할 비용 기록이 없습니다")
			var price: int=int(guardian_source.constant("InitializeCost"))
			if price<=0:return fail(_unavailable("원본 초기화 비용 오류"))
			var earned: int=maxi(0,int(world.inventory.get("다이아",0)))
			debug_gem_cost=maxi(0,price-earned)
			var debug_balance: int=int(state.get("guardian_wallet",{}).get("4",0)) if preload("res://scripts/boot/build_flags.gd").developer_ui() else 0
			if debug_gem_cost>debug_balance:return fail("다이아 부족 · 필요 %d / 게임 보유 %d" % [price,earned])
			if price>debug_gem_cost:costs["다이아"]=price-debug_gem_cost
			text=_original("UITextData_Korean",45804,"수호성을 초기화 하시겠습니까?")+"\n%s · 다이아 %s 소모 · 수호석 %s개 환급" % [str(group.name),_number(price),_number(guardian_refund(int(group.category_id)))]
			if debug_gem_cost>0:text+=("\n개발 검증 다이아 %d 사용 · 출시 재화와 별도" if preload("res://scripts/boot/build_flags.gd").developer_ui() else "\n수호성 다이아 %d 사용") % debug_gem_cost
			if not state.get("guardian_spent",{}).has(str(int(group.category_id))) or bool(state.get("guardian_legacy_refund_uncertain",{}).get(str(int(group.category_id)),false)):text+="\n기록이 없는 예전 강화 비용은 환급되지 않습니다."
		"representative":
			if not state.nodes.has(id) or node(id).get("kind") == "stat": return fail("개방된 스킬 슬롯을 선택하세요")
			if guardian_source.has_node(id):
				if node(id).kind != "invoke": return fail("발동 스킬 슬롯을 선택하세요 · 능력치는 상시 적용됩니다")
				var blocked: String = guardian_source.availability(node(id))
				if not blocked.is_empty(): return fail(blocked)
				var current: String = guardian_representative(int(node(id).category_id))
				if current == id: return fail("이미 대표 수호성입니다")
				var remaining: float=float(state.get("guardian_switch_until",{}).get(str(int(node(id).category_id)),0))-Time.get_unix_time_from_system()
				if remaining>0:return fail(_original("UITextData_Korean",45834,"수호성 변경 쿨타임 적용 중입니다. 변경까지 남은 시간:{0}").replace("{0}","%d초" % ceili(remaining)))
				text = _original("UITextData_Korean",45784,"대표 수호성 지정")+"\n%s\n다시 바꾸려면 %d초를 기다려야 합니다." % [str(node(id).get("name","")),int(guardian_source.constant("CoolTimeSec"))]
			else:
				if state.representative == id: return fail("이미 대표로 설정됨")
				# Unknown official cooldown must not be silently turned into free repeated switching.
				if not state.representative.is_empty() and config.get("guardian_switch_seconds") == null: return fail(_unavailable("대표 변경 대기시간 미확인 · 변경 보류"))
				text = _original("UITextData_Korean",45784,"대표 수호성 지정")
		_: return fail("지원하지 않는 요청")
	if world == null: return fail("월드 연결 없음")
	if points > int(state.points): return fail(_points_short(points))
	for item: String in costs:
		if action == "guardian_cast" and int(world.inventory.get(item,0)) < int(costs[item]): return fail(REFUSAL.material(item))
		if item == "축복의 열쇠" and int(world.inventory.get(item,0)) < int(costs[item]): return fail(_original("UITextData_Korean",59374,"축복의 열쇠가 부족합니다.")+" (필요 %s / 보유 %s)" % [_number(int(costs[item])),_number(int(world.inventory.get(item,0)))])
		if int(world.inventory.get(item,0)) < int(costs[item]): return fail("%s 부족 · 필요 %d / 보유 %d" % [item,int(costs[item]),int(world.inventory.get(item,0))])
	var quoted := {"ok":true,"message":text,"costs":costs,"points":points,"revision":state.revision,"gold_cost":gold_cost,"debug_gem_cost":debug_gem_cost,"consume_instance":consume_instance,"day":transaction_day}
	if recharge_amount > 0: quoted["recharge_amount"] = recharge_amount
	if not stack_debit.is_empty(): quoted["stack_debit"] = stack_debit
	if not craft_outputs.is_empty(): quoted["craft_outputs"] = craft_outputs
	return quoted

## Debit requests for `need` units of original ItemClass `id` across the
## held receipted stacks (stage_debit's five-field form); [] when short.
## ItemCraft 71112 from the installed original tables: debit requests for
## its inputs (one alternative per SlotIndex) and its outputs as supply grants.
func _craft_stone_recipe(engraved: bool) -> Dictionary:
	if SOURCE_ROWS.not_installed(): return {"ok":false, "reason":_unavailable("원본 제작 정의가 설치되지 않았습니다")}
	var inputs: Array = SOURCE_ROWS.related("ItemCraftInput", "ItemCraftID", CRAFT_STONE_RECIPE)
	var outputs: Array = SOURCE_ROWS.related("ItemCraftOutputView", "ItemCraftID", CRAFT_STONE_RECIPE)
	if inputs.is_empty() or outputs.is_empty(): return {"ok":false, "reason":_unavailable("원본 제작 #%d의 재료·결과 행이 없습니다" % CRAFT_STONE_RECIPE)}
	var slots: Dictionary = {}
	for row: Dictionary in inputs:
		if int(row.get("Enchant", 0)) != 0 or int(row.get("ItemHoningEpithetID", 0)) != 0 or int(row.get("Amount", 0)) <= 0:
			return {"ok":false, "reason":_unavailable("원본 제작 #%d 재료 조건 미지원 · 보존" % CRAFT_STONE_RECIPE)}
		var slot: int = int(row.get("SlotIndex", 0))
		if not slots.has(slot): slots[slot] = []
		slots[slot].append(row)
	var requests: Array = []
	var parts: Array[String] = []
	var slot_keys: Array = slots.keys()
	slot_keys.sort()
	for slot: Variant in slot_keys:
		var choices: Array = slots[slot]
		choices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.ItemClassID) < int(b.ItemClassID))
		if engraved: choices.reverse()
		var picked: Array = []
		var picked_row: Dictionary = {}
		for row: Dictionary in choices:
			picked = _original_stack_debit(int(row.ItemClassID), int(row.Amount), int(row.get("ItemBlessCodeID", 0)))
			if not picked.is_empty():
				picked_row = row
				break
		if picked.is_empty():
			var names: Array[String] = []
			for row: Dictionary in choices: names.append("%s ×%d" % [_item_name(int(row.ItemClassID)), int(row.Amount)])
			return {"ok":false, "reason":"재료가 부족합니다 · " + " 또는 ".join(names)}
		requests.append_array(picked)
		parts.append("%s ×%d" % [_item_name(int(picked_row.ItemClassID)), int(picked_row.Amount)])
	var grants: Array = []
	for row: Dictionary in outputs:
		if int(row.get("Enchant", 0)) != 0 or int(row.get("Amount", 0)) <= 0 or int(row.get("ClanItemClassID", 0)) != 0:
			return {"ok":false, "reason":_unavailable("원본 제작 #%d 결과 조건 미지원 · 보존" % CRAFT_STONE_RECIPE)}
		var bless: int = int(row.get("ItemBlessCodeID", 0))
		grants.append({"item_class_id":int(row.ItemClassID), "amount":int(row.Amount), "bless_raw":bless if bless > 0 else 1, "enchant":0})
	var made: Array[String] = []
	for grant: Dictionary in grants: made.append("%s ×%d" % [_item_name(int(grant.item_class_id)), int(grant.amount)])
	return {"ok":true, "requests":requests, "outputs":grants, "text":" + ".join(parts) + " → " + ", ".join(made)}

func _original_stack_debit(id: int, need: int, bless: int = 0) -> Array:
	var requests: Array = []
	if world == null: return requests
	var uids: Array = world.item_instances.keys()
	uids.sort()
	for uid: Variant in uids:
		if need <= 0: break
		var owned: Dictionary = NATIVE_STACK.proof(world, str(uid))
		if owned.is_empty() or int(owned.record.get("source_item_class_id", 0)) != id: continue
		if bless > 0 and int(owned.record.get("source_bless_raw", 1)) != bless: continue
		var take: int = mini(int(owned.remaining), need)
		if take <= 0: continue
		requests.append({"physical_id":str(uid), "quantity":take, "expected_quantity":owned.remaining,
			"expected_remaining":int(owned.remaining)-take, "source_native_stack_receipt":owned.receipt})
		need -= take
	return requests if need <= 0 else []

## The exact guardian_cast transaction (growth, inventory, hp, mp) being
## written. The save boundary (patch523_owner_transactions.nonquest_vital_owner)
## refuses staged HP/MP without an owner; only this one, while it is being
## saved, is this owner's.
var _cast_save: Dictionary = {}

func authorizes_vital_save(staged: Dictionary) -> bool:
	return not _cast_save.is_empty() and staged == _cast_save

func execute(action: String, id: String, count: int, revision: int, quote_day: int = -1) -> Dictionary:
	if busy or revision != int(state.revision): return fail("중복 또는 오래된 요청 · 다시 확인하세요")
	var offer: Dictionary = quote(action,id,count)
	if not offer.ok: return offer
	var stage_limit: int = symbol_stage_limit()
	if quote_day>=0 and int(offer.get("day",-1))!=quote_day:return fail("게임 일자가 바뀌었습니다 · 비용과 횟수를 다시 확인하세요")
	busy = true
	var upgrade_only: bool = action in ["enhance","guardian_enchant"]
	var next: Dictionary = state.duplicate(true)
	# These two attempts only edit scalar balances. Other growth actions
	# retain their existing staged inventory and physical-item handling.
	var inventory: Dictionary = world.inventory.duplicate(not upgrade_only)
	var instances: Dictionary = world.item_instances.duplicate(true) if not str(offer.consume_instance).is_empty() else {}
	var stack_state: Dictionary = {}
	if offer.has("stack_debit"):
		var paid: Dictionary = NATIVE_STACK.stage_debit(world, offer.stack_debit)
		if not paid.get("ok", false):
			busy = false
			return fail(str(paid.get("reason", "원본 주문서 소지 수량을 확인하세요")))
		inventory = paid.overrides.inventory
		instances = paid.overrides.item_instances
		stack_state = paid.overrides.consumable_state
	var acquired: Dictionary = {}
	if offer.has("craft_outputs"):
		var view := NATIVE_STACK.SupplierView.new()
		view.host = world; view.inventory = inventory; view.item_instances = instances; view.gold = int(world.gold)
		var staged: Dictionary = SUPPLY.stage(view, offer.craft_outputs, {"kind":"growth_craft_stone", "item_craft_id":CRAFT_STONE_RECIPE})
		view.free()
		if not staged.get("ok", false):
			busy = false
			return fail(str(staged.get("error", "원본 제작 결과 지급 준비 실패")) + " · 재료 보존")
		inventory = staged.overrides.inventory
		instances = staged.overrides.item_instances
		acquired = staged.get("acquired_classes", {})
	for item: String in offer.costs:
		inventory[item] = int(inventory.get(item,0))-int(offer.costs[item])
	var vital: Dictionary={}
	var message: String = "완료"
	var rolled: Array = []
	var enhancement_stages: Array[int] = []
	match action:
		"enhance":
			var p: Dictionary = progress(id)
			var jumps: Array = []
			for i: int in range(count):
				if p.stage >= stage_limit: break
				var odds: Array = probabilities(id) if count == 1 else config.probabilities_by_target_stage[mini(29,int(p.stage))].duplicate()
				if p.guaranteed: odds = [0.0,0.0,100.0]
				var roll: float = rng.randf()*100.0
				var jump: int = 1 if roll < float(odds[0]) else 2 if roll < float(odds[0])+float(odds[1]) else 3
				var cost: int = int(cost_for(id,int(p.attempts)))
				var previous_stage: int = int(p.stage)
				p.stage = mini(stage_limit,int(p.stage)+jump)
				enhancement_stages.append(int(p.stage))
				p.attempts += 1
				p.spent += cost
				next.points -= cost
				# Preserve TWILIGHT's existing event order, but never invent a 1%
				# route where the actual source stage explicitly supplies zero.
				var special: float = 0.01 if development else source523.special_rate(previous_stage,jump)
				p.guaranteed = jump >= 2 and rng.randf() < special
				_ledger(next,"enhancement_spent",cost)
				jumps.append(jump)
			next.emblems[id] = p
			message = "문양 %d단계 (%d/20회)" % [int(p.stage),int(p.attempts)]
			if preload("res://scripts/boot/build_flags.gd").developer_ui(): message += " · 강화 결과 %s" % str(jumps)
		"reroll":
			var base: Array = config.probabilities_by_target_stage[mini(29,int(progress(id).stage))]
			var two: float = maxf(0,float(base[1])+float(rng.randi_range(-10,10))/10.0)
			var three: float = maxf(0,float(base[2])+float(rng.randi_range(-10,10))/10.0)
			if not development:
				# Explicit local sampler: inclusive 0.1 percentage-point grid.
				# This derives candidate counts from each row; no fixed 21.
				two = 0.0; three = 0.0
				for row: Dictionary in source523.probability_rows(int(progress(id).stage)):
					var delta: int = int(row.DeltaEnchant)
					if delta not in [2,3]: continue
					var candidates: int = int((int(row.MaxProbability)-int(row.MinProbability))/1000)
					var chance: float = float(int(row.MinProbability)+rng.randi_range(0,candidates)*1000)/10000.0
					if delta == 2: two = chance
					else: three = chance
			rolled = [100.0-two-three,two,three]
			next.points -= int(offer.points)
			_ledger(next,"probability_spent",int(offer.points))
			message = "확률 변경 완료 · 문양 화면을 닫으면 기본 확률로 복귀"
		"save_emblem", "restore_emblem":
			message=history.stage(next,action,id,offer)
		"reset":
			if not development:history.stage_day(next,id,int(offer.day),true)
			next.points += int(progress(id).spent)
			_ledger(next,"refunded",int(progress(id).spent))
			next.emblems.erase(id)
			if not str(offer.consume_instance).is_empty(): instances.erase(str(offer.consume_instance))
			message = "강화 초기화 · 사용한 강화 포인트 환급 완료"
		"buy_key":
			next.points -= int(offer.points)
			_ledger(next,"shop_spent",int(offer.points))
			inventory["축복의 열쇠"] = int(inventory.get("축복의 열쇠",0))+1
		"absolute", "absolute_chance":
			var p: Dictionary = progress(id)
			if development:
				p.absolute = int(p.get("absolute",0))+1
				message = "개발용 절대 옵션 %d · HP +5 (원작 효과 아님)" % p.absolute
			else:
				next.points -= int(offer.points)
				_ledger(next,"absolute_spent",int(offer.points))
				var success: bool = action == "absolute" or rng.randf()*1000000.0 < float(source523.absolute(id,count).payment.OpenProbability)
				if success:
					var grades: Array = p.get("absolute_grades",[]).duplicate()
					grades.append(count)
					p["absolute_grades"] = grades
				message = "절대 옵션 %d 개방" % count if success else "절대 옵션 강화 실패"
			next.emblems[id] = p
		"holy_water":
			next.points += 100
			_ledger(next,"recharged",100)
		"recharge","recharge_stack":
			next.points += int(offer.recharge_amount)
			_ledger(next,"recharged",int(offer.recharge_amount))
			if action == "recharge": instances.erase(id)
		"craft_stone", "craft_stone_engraved": message = "수호석 제작 완료"
		"activate":
			var row: Dictionary = node(id)
			if not next.searches.has(id):
				next.searches[id] = {"cards":int(row.cards),"winner":rng.randi_range(0,int(row.cards)-1),"failed":[],"attempts":0}
			if not guardian_source.has_node(id): next.searches[id].attempts += 1
			next.pending = {"node":id,"cards":int(row.cards)}
			message = "카드를 선택하세요 · 선택 대기 상태 저장됨"
		"choose":
			var search: Dictionary = next.searches[next.pending.node]
			if guardian_source.has_node(str(next.pending.node)):
				account_guardian(next,str(next.pending.node),int(node(str(next.pending.node)).cost))
				search.attempts += 1
			var won: bool = count == int(search.winner)
			if won: next.nodes.append(str(next.pending.node))
			else: search.failed.append(count)
			message = "수호성 찾기 성공!" if won else "수호성 찾기 실패!"
			next.pending = {}
		"guardian_leave": next.pending = {}
		"guardian_enchant":
			var upgrade: Dictionary = guardian_source.upgrade(id,guardian_level(id)+1)
			account_guardian(next,id,int(upgrade.CurrencyCost))
			if not next.has("guardian_enchant_attempts"):next.guardian_enchant_attempts={}
			next.guardian_enchant_attempts[id]=int(next.guardian_enchant_attempts.get(id,0))+1
			var success: bool = rng.randi_range(0,999999) < int(upgrade.Probability)
			if success:
				if not next.has("guardian_levels"): next.guardian_levels = {}
				next.guardian_levels[id] = guardian_level(id)+1
			message = "수호성 강화 성공 · Lv.%d" % (guardian_level(id)+1) if success else "수호성 강화 실패 · 단계 유지"
		"guardian_cast":
			var reward: Dictionary=guardian_rewards(id)[0]
			var spell: Dictionary=guardian_combat.profile(int(reward.spell.ID))
			if not next.has("guardian_cast_until"):next.guardian_cast_until={}
			next.guardian_cast_until[str(int(reward.spell.CastGroupID))]=Time.get_unix_time_from_system()+float(reward.spell.CastDelay)/1000
			vital={"hp":mini(world._effective_max_hp(),world.hp+int(spell.values.get("HPRestoration",0))),"mp":mini(world._effective_max_mp(),world.mp+int(spell.values.get("MPRestoration",0)))}
			message="%s · HP +%d / MP +%d" % [str(node(id).name),int(vital.hp)-world.hp,int(vital.mp)-world.mp]
		"guardian_debug_gems":
			if not next.has("guardian_wallet"):next.guardian_wallet={}
			next.guardian_wallet["4"]=int(next.guardian_wallet.get("4",0))+int(guardian_local_rules.development.gem_grant)
		"guardian_reset":
			var group: Dictionary=guardian_group(id)
			var category: int=int(group.category_id)
			var key: String=str(category)
			inventory["수호석"]=int(inventory.get("수호석",0))+guardian_refund(category)
			if int(offer.debug_gem_cost)>0:next.guardian_wallet["4"]-=int(offer.debug_gem_cost)
			for row: Dictionary in group.nodes:
				next.nodes.erase(row.id);next.searches.erase(row.id)
				for field: String in ["guardian_levels","guardian_enchant_attempts"]:
					if next.has(field):next[field].erase(row.id)
			for field: String in ["guardian_spent","guardian_representatives","guardian_switch_until","guardian_legacy_refund_uncertain"]:
				if next.has(field):next[field].erase(key)
			message="수호성을 초기화했습니다. 수호석 %s개를 돌려받았습니다." % _number(guardian_refund(category))
		"representative":
			if guardian_source.has_node(id):
				message = (_original("UITextData_Korean",46492,"{0}({1}) 마법 발동 스킬 설정이 완료되었습니다.") if guardian_representative(int(node(id).category_id)).is_empty() else _original("UITextData_Korean",46482,"{0}({1}) 마법 발동 스킬 설정이 완료되었습니다. 기존 설정했던 스킬은 해제됩니다.")).replace("{0}",_star_name(id)).replace("{1}",str(node(id).get("name","")))
				if not next.has("guardian_representatives"): next.guardian_representatives = {}
				next.guardian_representatives[str(int(node(id).category_id))] = id
				if not next.has("guardian_switch_until"):next.guardian_switch_until={}
				next.guardian_switch_until[str(int(node(id).category_id))]=Time.get_unix_time_from_system()+float(guardian_source.constant("CoolTimeSec"))
			else: next.representative = id
	next.revision += 1
	var started: int = FRAME_HITCH.now()
	if not validate(next).is_empty():
		busy = false
		return fail("성장 상태 검증 실패")
	started = FRAME_HITCH.detail_next("growth.action_validate",started)
	var inventory_changed: bool = inventory != world.inventory
	var payload: Dictionary={"growth":next}
	if not upgrade_only or inventory_changed:payload["inventory"]=inventory
	payload.merge(vital,true)
	if int(offer.get("gold_cost",0))>0:payload.gold=world.gold-int(offer.gold_cost)
	if not str(offer.consume_instance).is_empty() or not stack_state.is_empty():payload["item_instances"]=instances
	if not stack_state.is_empty():payload["consumable_state"]=stack_state
	# A copy: a change made to the payload itself on the way would not match.
	if action == "guardian_cast": _cast_save = payload.duplicate(true)
	var error: Error = world._save_game(true,payload)
	_cast_save = {}
	started = FRAME_HITCH.detail_next("growth.action_save",started)
	if error != OK:
		busy = false
		# Nothing was adopted above, so growth itself never stops for a failed
		# save. The player reads it plainly when the file is untouched (#2053).
		if world.has_method("failed_save_left_file_unchanged") and world.failed_save_left_file_unchanged():
			return fail("저장에 실패했습니다. 재료는 그대로입니다.")
		return fail("저장 실패 · 재료와 성장 상태를 변경하지 않았습니다 (%d)" % error)
	var refresh_emblem_stage: bool = action == "enhance" and not development and _emblem_stage_offsets.has(id) and _effect_inputs == _effect_state()
	state = next
	if world.get("skill_cooldowns") is Dictionary:sync_guardian_cooldowns()
	# A 확률 변경 paid only in points changes the odds, not an item, an
	# effect or a vital: the bag keeps its (equal) contents and the
	# growth-only publish shows the same HUD as an upgrade.
	var odds_only: bool = action == "reroll" and not inventory_changed and vital.is_empty() and not payload.has("gold") and not payload.has("item_instances")
	if (not upgrade_only and not odds_only) or inventory_changed:world.inventory = inventory
	if payload.has("gold"):world.gold=int(payload.gold)
	if vital.has("hp"):
		world.hp=int(vital.hp);world.mp=int(vital.mp)
		guardian_combat.visuals.emit_spell(guardian_rewards(id)[0].spell,world.player,false)
		world.player.show_status_text(message)
	if not str(offer.consume_instance).is_empty() or not stack_state.is_empty(): world.item_instances = instances
	if not stack_state.is_empty():
		world.consumable_service.import_state(stack_state)
		NATIVE_STACK.clear_proof_cache()
	if not acquired.is_empty(): SUPPLY.note_committed_acquisitions(world, acquired)
	if action == "reroll": rerolls[id] = rolled
	elif action in ["enhance","reset","restore_emblem"]: rerolls.erase(id)
	if refresh_emblem_stage: _replace_emblem_stage(id)
	else: _rebuild()
	if (upgrade_only or odds_only) and world.has_method("_publish_growth_upgrade_hud"):
		world._publish_growth_upgrade_hud()
	else:
		world._invalidate_equipment_static()
		world.hp = mini(world.hp,world._effective_max_hp())
		world.mp = mini(world.mp,world._effective_max_mp())
		world._update_hud("growth_runtime.execute")
	FRAME_HITCH.detail("growth.action_publish",started)
	busy = false
	var result: Dictionary = {"ok":true,"message":message}
	if action == "enhance": result["enhancement_stages"] = enhancement_stages
	return result

func _ledger(next: Dictionary, key: String, amount: int) -> void:
	if not next.has("economy"): next["economy"] = {}
	next.economy[key] = int(next.economy.get(key,0))+amount

func magic_healing(amount: int) -> int:
	return maxi(0,int(round(float(amount)*(1.0+bonus("magic_heal:percent")/100.0))))

func incoming_damage(damage: int, critical: bool = false, stunned: bool = false, hp_before: int = -1, maximum_hp: int = -1, context: Dictionary = {}) -> int:
	var flat: int = int(bonus("critical_reduction:flat")) if critical else 0
	if stunned: flat += int(bonus("stunned_reduction:flat"))
	var percent: float = bonus("incoming_reduction:percent")
	# IntervalBonus42/category12 plus the official guide: HP<=30%, not
	# regeneration. Compare exact proportions, never floor 30.9% into range.
	if maximum_hp>0 and hp_before>=0 and hp_before*100<=maximum_hp*30:
		percent += bonus("low_hp_reduction:percent")
	return combat.incoming(damage,flat,percent,context)

func guardian_skill_record(key: String) -> Dictionary:
	if not key.begins_with("guardian:"):return {}
	var id: String=key.trim_prefix("guardian:")
	if not guardian_source.has_node(id) or not state.nodes.has(id) or node(id).kind!="active":return {}
	var reward: Dictionary=guardian_rewards(id)[0]
	var spell: Dictionary=guardian_combat.profile(int(reward.spell.ID))
	return {"id":key,"name":str(node(id).name),"class":"공용","origin":"TWILIGHT_GUARDIAN523","effect":"heal","activation":"active","mp":0,"cooldown":float(reward.spell.CastDelay)/1000,"heal":int(spell.values.get("HPRestoration",0)),"items":{"명예 코인":int(reward.spell.SpellMaterialItemAmount)}}

func sync_guardian_cooldowns() -> void:
	if world==null:return
	for id: String in state.nodes:
		var row: Dictionary=guardian_skill_record("guardian:"+id)
		if row.is_empty():continue
		var reward: Dictionary=guardian_rewards(id)[0]
		var left: float=maxf(0,float(state.get("guardian_cast_until",{}).get(str(int(reward.spell.CastGroupID)),0))-Time.get_unix_time_from_system())
		world.skill_cooldowns[str(row.id)]=left;world.skill_cooldowns[str(row.name)]=left

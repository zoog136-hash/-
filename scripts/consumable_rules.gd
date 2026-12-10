extends RefCounted
class_name TwilightConsumableRules

# Data-only rules for user consumables; no map, HUD, monster or animation dependencies.
# Lineage M reference: 2017 official powerbook (duration/effects), adjusted for offline game.
# TWILIGHT fixed balance table (30/10/5/2/1%), not falsely labeled as official NC rates.
# The 4th/5th stages are consciously TWILIGHT values until NC stage-specific rates can be verified.
const ELEMENT_CHANCES: Array[float] = [30.0, 10.0, 5.0, 2.0, 1.0]
const ELEMENT_NAMES: Dictionary = {"fire":"화령", "water":"수령", "earth":"지령", "wind":"풍령"}
const STAT_KEYS: Array[String] = ["STR", "DEX", "CON", "INT", "WIS", "CHA"]
const STATUS_CLEANSERS: Array[String] = ["상태이상 해제 물약", "상태 이상 해제 물약", "만능 해독제", "해독제", "해독 물약", "정화의 물약"]

static func normalize_name(item_name: String) -> String:
	return item_name.replace(" (각인)", "").replace("(각인)", "").strip_edges()

static func is_removed_item(item_name: String) -> bool:
	var normalized: String = normalize_name(item_name)
	return normalized in STATUS_CLEANSERS or normalized.contains("상태이상 해제 물약")

# Records without an original identity stay only while
# data/catalog/non_original_records_pending.json lists them. 2026-12-10:
# the TWILIGHT recovery potions, foods, combat scroll, random teleport scroll
# and elixirs were removed; their original items (e.g. #385, #855-857, #859,
# #2501, #313 and the original elixirs) use their own original owners
# (current523_native_stack / source523_item_effects / quest_regen523).
static func records() -> Array[Dictionary]:
	return [
		{"name":"드래곤의 루비", "grade":"고급", "type":"축복충전", "slot":"consumable", "kind":"ain_charge", "amount":30,
		 "desc":"아인하사드 축복 +30 · 85레벨부터 레벨별 충전 증가"},
		{"name":"드래곤의 사파이어", "grade":"희귀", "type":"축복충전", "slot":"consumable", "kind":"ain_charge", "amount":50,
		 "desc":"아인하사드 축복 +50 · 85레벨부터 레벨별 충전 증가"},
		{"name":"드래곤의 다이아몬드", "grade":"희귀", "type":"축복충전", "slot":"consumable", "kind":"ain_charge", "amount":100,
		 "desc":"아인하사드 축복 +100 · 85레벨부터 레벨별 충전 증가"},
		{"name":"드래곤의 고급 다이아몬드", "grade":"영웅", "type":"축복충전", "slot":"consumable", "kind":"ain_charge", "amount":500,
		 "desc":"아인하사드 축복 +500 · 85레벨부터 레벨별 충전 증가"},
		{"name":"드래곤의 성수", "grade":"영웅", "type":"축복충전", "slot":"consumable", "kind":"ain_charge", "amount":1500,
		 "desc":"45레벨 이상 · 아인하사드 축복 +1,500 · 경험치 +31,920,000"},
		{"name":"드래곤의 용옥", "grade":"희귀", "type":"축복버프", "slot":"consumable", "kind":"ain_orb",
		 "desc":"30일간 드래곤의 보호 · 축복 0에서도 EXP 400% / 아데나 150% · 캐릭터별 실제 시간 적용"},
		{"name":"귀환 주문서", "grade":"일반", "type":"이동주문서", "slot":"consumable",
		 "kind":"return", "desc":"가장 가까운 안전 마을로 귀환 (던전은 아덴 마을)"},
		{"name":"축복 부여 주문서", "grade":"희귀", "type":"강화주문서", "slot":"consumable",
		 "kind":"equipment_bless", "desc":"무기·방어구에 축복 옵션 부여 · 실패 시 장비 유지, 주문서 소모 · 성공률은 원본 523 축복 성공률(원본 미설치 시 TWILIGHT 임시값)"},
		{"name":"속성 강화 주문서", "grade":"고급", "type":"강화주문서", "slot":"consumable",
		 "kind":"element", "element":"", "desc":"일반 무기 최대 3단계 · 고강화 무기 추가 단계 · 실패 시 무기 유지 · 확률 일부 임시값"},
		{"name":"화령의 무기 강화 주문서", "grade":"고급", "type":"강화주문서", "slot":"consumable",
		 "kind":"element", "element":"fire", "desc":"무기 불 속성 강화 · 일반 최대 3단계 · 실패 시 무기 유지"},
		{"name":"수령의 무기 강화 주문서", "grade":"고급", "type":"강화주문서", "slot":"consumable",
		 "kind":"element", "element":"water", "desc":"무기 물 속성 강화 · 일반 최대 3단계 · 실패 시 무기 유지"},
		{"name":"지령의 무기 강화 주문서", "grade":"고급", "type":"강화주문서", "slot":"consumable",
		 "kind":"element", "element":"earth", "desc":"무기 땅 속성 강화 · 일반 최대 3단계 · 실패 시 무기 유지"},
		{"name":"풍령의 무기 강화 주문서", "grade":"고급", "type":"강화주문서", "slot":"consumable",
		 "kind":"element", "element":"wind", "desc":"무기 바람 속성 강화 · 일반 최대 3단계 · 실패 시 무기 유지"},
		{"name":"속성 변경 주문서", "grade":"희귀", "type":"강화주문서", "slot":"consumable", "kind":"element_change",
		 "desc":"동일 무기의 속성 단계 유지, 화/수/지/풍 속성 변경 (TWILIGHT 확정 규칙)"},
		{"name":"속성 초기화 주문서", "grade":"고급", "type":"강화주문서", "slot":"consumable", "kind":"element_reset",
		 "desc":"무기 속성 단계 및 속성 초기화 (TWILIGHT 확정 규칙)"}
	]

static var _definitions: Dictionary = {}

static func definition(item_name: String) -> Dictionary:
	# AUTO polls every 0.2 seconds. Build the fixed catalog once, keeping the
	# existing fresh-copy contract for callers that modify nested buff data.
	if _definitions.is_empty():
		for record: Dictionary in records():
			_definitions[str(record["name"])] = record
	var record: Dictionary = _definitions.get(normalize_name(item_name), {})
	return record.duplicate(true)

static func element_success_chance(current_level: int) -> float:
	return ELEMENT_CHANCES[current_level] if current_level >= 0 and current_level < ELEMENT_CHANCES.size() else 0.0

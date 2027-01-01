extends RefCounted
## Uses of original 523 items that no other owner runs: buffs with an effect
## the baked projection cannot type, the hero transformation scrolls, the
## detection scrolls, the second poison cure and the permanent 선각자 buffs.
## world._activate_inventory_impl asks here before the shared native owner.
## Not loaded from the item projection or the native stack: those are inputs
## of the sealed startup bakes and stay as they are.
##
## Every value is read from the item's own rows. The tables below only name
## which items are admitted and which of the projection's refusals the readers
## here (or in world.gd / monster.gd) answer.
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const PROJECTION = preload("res://scripts/loot/current523_native_item_projection.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const USE = preload("res://scripts/loot/patch523_item_use.gd")
const OWN = preload("res://scripts/quests/quest_reward_ownership.gd")
const QUEST_DEBIT = preload("res://scripts/quests/quest_reward_consumption.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")

const GROWTH_PREFIX := "m523-growth-item:"
const HELD_PREFIX := "[원본 보상] "

## 그랑카인의 신탁서: one fixed key, so a hit looks it up once
## (world._original_final_blow).
const GRANKAIN_ORACLE := 352344
const GRANKAIN_KEY := "그랑카인의 신탁서"
## 각성의 가루: monsters of its Land attack first while it runs.
const AWAKENING_POWDER := 236622
const AWAKENING_KEY := "각성의 가루"
const BUFFS: Array[int] = [GRANKAIN_ORACLE, 175672, 175682, 175692, 175702, AWAKENING_POWDER, 166704, 111242, 270482, 344681]

## 영웅 변신 주문서 -> the 변신 card with the same PolymorphSetID (its look and
## weapon limit; the numbers are the scroll's own BuffBonus rows). One form at
## a time (BuffGroup 14), so one key.
const FORM_KEY := "영웅 변신"
const FORMS := {124622:11732, 138801:12211, 155931:12721, 189584:18564, 221971:19391, 221981:19361, 289212:23052, 289222:22922,
	# Paid by quests 262~50021 only ([원본 보상]); their rows carry TestItem.
	398:76, 789:141, 797:102, 809:143, 811:142, 822:153, 890:140, 96294:10884, 116372:11472, 122162:11492, 122172:11004, 189664:18554}

## 시련의 보상상자(상): its LuckyBagClass 1841 lists six rewards, 10,000,000 in all.
const TRIAL_BOX := 8581
## Items marked TestItem that an original quest pays. They are used from the
## quest's own held piece and its receipt only, as the held cards are
## (quest_reward_ownership.held_test_card_spec); everywhere else a TestItem
## stays refused.
const QUEST_ONLY: Array[int] = [398, 789, 797, 809, 811, 822, 890, 96294, 116372, 122162, 122172, 189664, TRIAL_BOX]

const CURE := 248218
const CURE_BUFF := 27

## Detection scroll -> [SpellClassID, the learned skill whose existing detect
## owner (estimated_nodes523.detect) it runs].
const DETECTIONS := {2972:[30931, "디텍션"], 128923:[37384, "카운터 디텍션"], 302471:[37384, "카운터 디텍션"]}
const CELL_LENGTH := 48.0 # player_skills523: TargetAreaRadius * 48

## 선각자의 지침서 1~3부 -> [stage, BuffClassID].
const INSIGHTS := {146562:[1, 59822], 146572:[2, 59832], 146582:[3, 59842]}
const INSIGHT_STAGES := 3

## 혈맹 귀환 주문서: no local clan owns a hideout, so the original answer.
const HIDEOUT_SCROLLS: Array[int] = [762, 19493]
## 예배당 부적 선택 상자 (SelectReward, only used in the two 나그바스 areas) and
## the five amulets it offers: each moves to its NagvasArtifact's room and is
## kept (TeleportAmulet, IsActivatable) until its Life ends. The altars it also
## wakes for a clan (ActivateNagvasArtifact) have no owner in this game, so no
## altar is ever busy and all five choices stay open.
const AMULET_BOX := 215222
const AMULET_BOX_ROW := "NagvasArtifactAmuletBoxItem"
const CHAPEL_AMULETS: Array[int] = [215232, 215242, 215252, 215262, 215272]
const ARTIFACT_COOLDOWN := 62 # NagvasConstant NagvasArtifactUseCoolTime

## 라우풀 회복 주문서 (각인): ChangeAlignment +20,000.
const LAWFUL_SCROLL := 262498

## 지배의 탑 지배 주문서: everyone on 지배의 탑 정상, the reader and the AI users,
## is moved to 사신의 제단 (SpellClass 53763: TeleportToTerritory, IgnoreNoTeleport).
const GATHER_SCROLL := 160223
const GATHER_TRIES := 200

## 신념의 소환 막대 and 과거의 말하는 섬 소환석: scripts/dungeons/summoned_boss523.gd.
const SUMMONED_BOSS = preload("res://scripts/dungeons/summoned_boss523.gd")
const SUMMON_DONE := "%s · 보스가 나타났습니다"
## 과거의 말하는 섬 시간 충전석. The projection takes only stones whose group has
## ServiceTypeID 13; this one's is 52, which no table explains, and otherwise the
## same kind of group (TimeLimit 3600, MaxRechargeTime 28800).
const ISLAND_STONE := 290202

const NO_HIDEOUT := "아지트가 없습니다." # UIErrorTextData 661
const WRONG_AREA := "사용할 수 없는 지역입니다." # UIErrorTextData 29264

## consumable_state field: {"insight":0..3, "paused_transform":card record}.
const STATE_KEY := "source_original_item_uses"

## "pvp_source_item_amp_pct" only admits the row: the hit reads it with every
## other item buff's (world._pvp_stat, original_target_scope523.buff_pvp_damage).
const PERCENT_EFFECTS := {
	"FinalBlowProbability":"source_item_final_blow_pct", "FinalBlowAdditionalScale":"source_item_final_blow_scale",
	"PVPDamageReductionPercent":"pvp_damage_reduction_pct", "PVPPierceDamageReductionPercent":"pvp_source_item_amp_pct",
	"MoveSpeedBonus":"move_speed", "AttackSpeedBonus":"attack_speed", "CastSpeedBonus":"cast_speed"}
const VALUE_EFFECTS := {
	"PVPMeleeAdditionDamage":"pvp_melee_damage", "PVPRangeAdditionDamage":"pvp_ranged_damage", "PVPDamageReduction":"pvp_damage_reduction",
	"MeleeDamage":"melee_damage", "MeleeHit":"melee_accuracy"}
const REVEAL_EFFECTS := {"CanSenseInvisibility":"reveal_invisibility", "RevealDoppelPolymorphChange":"reveal_doppel", "RevealCamouflage":"reveal_camouflage"}
## Stated by the row and no typed effect: the attack-range limit of a form
## (form_range_cap) and the icon number of an abnormal state.
const LISTED_EFFECTS: Array[String] = ["MaxAttackRange", "StatusEffectID"]
## Item rows this owner answers itself.
const ITEM_ROWS: Array[String] = ["ValidLand", "ConsumeTerritoryClassID", "DependOnBuff"]

static var _profiles: Dictionary = {}
static var _profiles_generation: int = -1

static func item_id(record: Dictionary) -> int:
	return int(record.get("source_item_class_id", 0)) if record.get("source_m_native_item") == true else 0

static func handles(id: int) -> bool:
	return id in BUFFS or FORMS.has(id) or id == CURE or DETECTIONS.has(id) or INSIGHTS.has(id) or id in HIDEOUT_SCROLLS or id == AMULET_BOX or id in CHAPEL_AMULETS or id == GATHER_SCROLL or id == LAWFUL_SCROLL or id == ISLAND_STONE or id == TRIAL_BOX or SUMMONED_BOSS.BOSSES.has(id)

## {"kind", ...} of an admitted item whose own rows still say what its reader
## expects, else {}. Read once per item and definition pack.
static func profile(record: Dictionary) -> Dictionary:
	var id: int = item_id(record)
	return {} if id == 0 or not handles(id) or RETIRED.record(record) else profile_id(id)

static func profile_id(id: int) -> Dictionary:
	if not handles(id): return {}
	var generation: int = SOURCE.cache_generation()
	if generation != _profiles_generation:
		_profiles_generation = generation
		_profiles.clear()
	if not _profiles.has(id):
		var built: Dictionary = _build(id)
		if built.is_empty(): return {}
		built.make_read_only()
		_profiles[id] = built
	return _profiles[id]

static func _build(id: int) -> Dictionary:
	var definition: Dictionary = D.definition_id(str(id))
	var raw: Dictionary = definition.get("original_item", {})
	var quest_only: bool = id in QUEST_ONLY
	if quest_only and not ["LevelLimitMin", "LevelLimitMax", "MaxLevelLimitMin", "MaxLevelLimitMax"].all(func(field: String) -> bool: return raw.get(field) == 0): return {}
	if raw.is_empty() or raw.get("TestItem") != quest_only or raw.get("TargettingTypeID") != 1 or raw.get("ServiceRegionCode") != "": return {}
	var base: Dictionary = {"item_class_id":id, "can_use_when_invisible":raw.get("CanUseWhenInvisible") == true,
		"consume_delay_ms":int(_item_value(definition, "ItemConsumeDelay")), "sprite_id":int(_item_value(definition, "ItemConsumeEffectSpriteID")),
		"infinite":_item_value(definition, "InfiniteAmount") == 1}
	if id == TRIAL_BOX:
		var box: Dictionary = PROJECTION.reward_bag(definition, false)
		return base.merged({"kind":"box", "spec":box}) if box.get("activation_status") == "unrestricted" and definition.get("class_rows", []).is_empty() else {}
	if id == AMULET_BOX: return _amulet_box(definition, base)
	if id in CHAPEL_AMULETS: return _amulet(definition, base)
	if id == LAWFUL_SCROLL:
		var points: int = int(_item_value(definition, "ChangeAlignment"))
		return base.merged({"kind":"alignment", "points":points}) if points > 0 else {}
	if id == GATHER_SCROLL: return _gather(definition, base)
	if id == ISLAND_STONE: return _island_stone(definition, base)
	if SUMMONED_BOSS.BOSSES.has(id): return _summon(id, definition, base)
	if id in HIDEOUT_SCROLLS:
		if _item_value(definition, "TeleportTypeID") != 3: return {}
		return base.merged({"kind":"hideout"})
	if INSIGHTS.has(id): return _insight(id, definition, base)
	if DETECTIONS.has(id): return _detection(id, definition, base)
	if id == CURE:
		if _item_value(definition, "BuffClassID") != CURE_BUFF or int(SOURCE.row("BuffClass", CURE_BUFF).get("BuffGroupID", 0)) != 3: return {}
		return base.merged({"kind":"cure"})
	var spec: Dictionary = _buff_spec(id, definition)
	if spec.is_empty(): return {}
	if FORMS.has(id):
		var card: Dictionary = SOURCE.row("BuffCard", int(FORMS[id]))
		var form: int = _buff_value(int(spec.buff_class_id), "PolymorphSetID")
		if form <= 0 or form != _buff_value(int(card.get("BuffClassID", 0)), "PolymorphSetID"): return {}
		return base.merged({"kind":"form", "spec":spec, "card_id":int(FORMS[id]), "range_cap":_buff_value(int(spec.buff_class_id), "MaxAttackRange")})
	return base.merged({"kind":"buff", "spec":spec})

## The one direct value of an item's own bonus row, or 0.
static func _item_value(definition: Dictionary, name: String) -> Variant:
	for row: Dictionary in definition.get("item_bonus", []):
		var bonus: Dictionary = row.get("bonus", {})
		if row.get("bonus_type", {}).get("Name") == name and row.get("IsPossession") == false and bonus.get("BonusApplicationTypeID") == 0: return int(bonus.get("Value", 0))
	return 0

static func _buff_value(buff: int, name: String) -> int:
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		if SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name") == name: return int(bonus.get("Value", 0))
	return 0

static func _insight(id: int, definition: Dictionary, base: Dictionary) -> Dictionary:
	var stage: int = INSIGHTS[id][0]
	var buff: int = INSIGHTS[id][1]
	var required: int = 0
	for other: Array in INSIGHTS.values():
		if int(other[0]) == stage - 1: required = int(other[1])
	if _item_value(definition, "BuffClassID") != buff or _item_value(definition, "BuffDurationInfinite") != 1 or _item_value(definition, "RequiredBuffClassID") != required: return {}
	return base.merged({"kind":"insight", "stage":stage, "levels":_buff_value(buff, "PVPSpellByLevelAdditionLevel")})

static func _detection(id: int, definition: Dictionary, base: Dictionary) -> Dictionary:
	var spell: Dictionary = SOURCE.row("SpellClass", int(DETECTIONS[id][0]))
	if _item_value(definition, "SpellClassID") != int(DETECTIONS[id][0]) or int(spell.get("TargettingTypeID", 0)) != 1 or int(spell.get("TargetAreaRadius", 0)) <= 0: return {}
	return base.merged({"kind":"detection", "skill":str(DETECTIONS[id][1]), "radius":float(spell.TargetAreaRadius) * CELL_LENGTH, "cast_sprite_id":int(spell.get("CasterEffectSpriteID", 0))})

## The projection's own spec with the effects it could not type added. A
## refusal nothing here answers keeps the item unusable.
static func _buff_spec(id: int, definition: Dictionary) -> Dictionary:
	var spec: Dictionary = PROJECTION.timed_buff(definition).duplicate(true)
	if spec.is_empty() or int(spec.get("duration_seconds", 0)) <= 0: return {}
	var answered: Dictionary = {"no_supported_buff_effects":true}
	for name: String in ITEM_ROWS: answered["unsupported_item_bonus:" + name] = true
	var group: Dictionary = spec.source_buff_group
	# IsAllowPriority with no overlap: one buff of the group, the higher
	# priority first (world.speed_buff_outranked), as for every other group.
	if group.get("IsAllowOverlap") == false and group.get("IsAllowPriority") == true and group.get("IsEraseBySpellLevel") == false: answered["unsupported_buff_priority_or_spell_level_rule"] = true
	var typed: Dictionary = spec.typed_effects
	var valid_lands: Array = []
	for row: Dictionary in spec.source_buff_bonus:
		var name: String = str(row.bonus_type.get("Name", ""))
		var refused: Array = spec.blocked_reasons.filter(func(reason: String) -> bool: return reason in ["unsupported_buff_effect:" + name, "conditional_buff_effect:" + name])
		if refused.is_empty(): continue
		if row.CharacterLevel != 0 or row.CharacterClass != 0 or row.MinSpellLevel != 0: return {}
		var bonus: Dictionary = row.bonus
		var value: int = int(bonus.Value)
		var direct: bool = bonus.BonusApplicationTypeID == 0 and bonus.BonusApplicationTargetID == 0
		if direct and PERCENT_EFFECTS.has(name) and value % 10000 == 0: typed[PERCENT_EFFECTS[name]] = int(typed.get(PERCENT_EFFECTS[name], 0)) + value / 10000
		elif direct and VALUE_EFFECTS.has(name): typed[VALUE_EFFECTS[name]] = int(typed.get(VALUE_EFFECTS[name], 0)) + value
		elif direct and REVEAL_EFFECTS.has(name) and value == 1: typed[REVEAL_EFFECTS[name]] = 1
		elif direct and name == "MeleeCritical" and row.unit.get("Name") == "ValuePercent": typed["source_item_melee_critical_pct"] = value
		elif name == "SpecialResistance" and value % 10000 == 0 and str(SOURCE.row("BonusApplicationType", int(bonus.BonusApplicationTypeID)).get("Name", "")) == "SpecialResistanceType" \
				and str(SOURCE.row("SpecialResistanceType", int(bonus.BonusApplicationTargetID)).get("Name", "")) == "Stun": typed["stun_resistance"] = value / 10000
		elif name == "SpellHitProbabilityBase" and FORMS.has(id) and row.unit.get("Name") == "Percentage" \
				and str(SOURCE.row("BonusApplicationType", int(bonus.BonusApplicationTypeID)).get("Name", "")) == "SpellClass": spec["spell_hit"] = {str(int(bonus.BonusApplicationTargetID)):float(value) / 10000.0}
		elif direct and name == "ValidLand": valid_lands.append(value)
		elif direct and name == "ActivateBuffByLand": spec["active_land_id"] = value
		elif name == "NpcTendencyToAggressiveByLand" and value == 1 and str(SOURCE.row("BonusApplicationType", int(bonus.BonusApplicationTypeID)).get("Name", "")) == "Land": spec["aggressive_land_id"] = int(bonus.BonusApplicationTargetID)
		elif not (name == "PolymorphSetID" and FORMS.has(id)) and name not in LISTED_EFFECTS: return {}
		for reason: String in refused: answered[reason] = true
	if not spec.blocked_reasons.all(func(reason: String) -> bool: return answered.has(reason)): return {}
	if typed.is_empty() and not spec.has("aggressive_land_id"): return {}
	if not valid_lands.is_empty(): spec["valid_land_ids"] = valid_lands
	# A "use only here" area (ConsumeTerritoryTypeId 1). Forbidden areas are not
	# applied to buffs (user decision 2026-12-08).
	var area: int = int(_item_value(definition, "ConsumeTerritoryClassID"))
	if area > 0 and int(SOURCE.row("ConsumeTerritoryClass", area).get("ConsumeTerritoryTypeId", 0)) == 1: spec["use_area_class_id"] = area
	spec["activation_status"] = "unrestricted"
	spec["blocked_reasons"] = []
	return spec

## The 변신 scroll or area rule a timed buff adds to the shared buff rules.
static func buff_problem(world: Node, spec: Dictionary) -> String:
	if spec.has("valid_land_ids") and current_land(world) not in spec.valid_land_ids: return WRONG_AREA
	if spec.has("use_area_class_id") and not _inside(world, int(spec.use_area_class_id)): return WRONG_AREA
	return STACK.buff_rule_problem(world, spec)

static func _inside(world: Node, area_class_id: int) -> bool:
	var areas: Variant = STACK.EFFECTS.consume_areas([area_class_id])
	return areas is Array and STACK.EFFECTS._inside(world, areas, world.player.global_position)

static func current_land(world: Node) -> int:
	return int(world.field_map.definition.get("source_land_id", 0)) if world.current523_aden_source_active() and world.field_map is OriginalPlayableField else 0

static func active_key(id: int, record: Dictionary) -> String:
	if FORMS.has(id): return FORM_KEY
	return {GRANKAIN_ORACLE:GRANKAIN_KEY, AWAKENING_POWDER:AWAKENING_KEY}.get(id, str(FIELDS.field(record, "source_display_name")))

static func _refuse(reason: String) -> Dictionary:
	return {"handled":true, "ok":false, "saved":false, "consumed":0, "reason":reason}

## The item behind a bag reference: a native 523 stack, a held quest reward or
## a growth reward token. 0 for anything this owner does not run.
static func _identify(world: Node, item_name: String, uid: String, record: Dictionary) -> int:
	var id: int = item_id(record)
	if item_name.begins_with(GROWTH_PREFIX):
		var text: String = item_name.trim_prefix(GROWTH_PREFIX)
		id = int(text) if text.is_valid_int() else 0
	elif item_name.begins_with(HELD_PREFIX):
		var held: Dictionary = world.item_instances.get(uid, {})
		id = int(held.get("quest_reward_receipt", {}).get("item_class_id", 0)) if held.get("quest_reward_receipt") is Dictionary else 0
	if id in QUEST_ONLY and not item_name.begins_with(HELD_PREFIX): return 0
	return id if handles(id) else 0

## The bag's use of one item. {} = not an item of this owner.
static func try_use(world: Node, item_name: String, uid: String, record: Dictionary) -> Dictionary:
	var id: int = _identify(world, item_name, uid, record)
	if id == 0: return {}
	var rule: Dictionary = profile_id(id)
	if rule.is_empty(): return {}
	var native: Dictionary = record if item_id(record) == id else D.variant_item(D.definition_id(str(id)).get("native_record", {}), 1)
	if id in QUEST_ONLY: native = {"name":item_name, "source_display_name":IDENTITY.original_name(id), "source_item_class_id":id, "source_bless_raw":1}
	var use: Dictionary = {"id":id, "name":item_name, "uid":uid, "record":native, "rule":rule}
	var problem: String = _common_problem(world, use)
	if not problem.is_empty(): return _refuse(problem)
	match str(rule.kind):
		"box": return _open_box(world, use)
		"hideout": return _refuse(NO_HIDEOUT + " · 주문서 보존")
		"buff": return _use_buff(world, use)
		"form": return _use_form(world, use)
		"cure": return _use_cure(world, use)
		"alignment": return _use_alignment(world, use)
		"detection": return _use_detection(world, use)
		"insight": return _use_insight(world, use)
		"recharge": return _use_recharge(world, use)
		"summon": return _use_summon(world, use)
		"amulet_box": return _open_amulet_box(world, use)
		"amulet":
			problem = _amulet_problem(world, use)
			return _amulet_result(world, use, world.content523_enter_land(int(rule.land_id), rule.bounds, world.MAP523_ARRIVAL_WAIVE)) if problem.is_empty() else _refuse(problem)
		"gather":
			problem = _gather_problem(world, use)
			var altar: Vector2 = _gather_point(world, rule) if problem.is_empty() else Vector2.INF
			if problem.is_empty() and not altar.is_finite(): problem = NO_LANDING
			return _gather_all(world, use, altar) if problem.is_empty() else _refuse(problem)
	return {}

static func _common_problem(world: Node, use: Dictionary) -> String:
	if STACK.busy or world.quest_service.save_blocked or not str(world.patch523_owner_state_problem).is_empty(): return "원본 소비 저장 보호 중 · 물리 수량 보존"
	if not world._patch523_item_allowed() or world.hp <= 0 or world._option_awakening_busy(): return "현재 사용·생존 상태 조건 미충족"
	if int(world.inventory.get(use.name, 0)) < 1: return "아이템이 없습니다"
	if world._item_locked(use.name) or world._item_locked(use.name, use.uid): return "잠긴 아이템입니다"
	var problem: String = USE.eligibility(world, use.record)
	if not problem.is_empty(): return problem
	if not use.rule.can_use_when_invisible and world.is_player_concealed(): return "원본 조건: 은신 중 사용할 수 없습니다"
	return "원본 아이템 재사용 대기" if float(world.item_use_cooldowns.get(cooldown_key(use.id), 0.0)) > 0.0 else ""

static func cooldown_key(id: int) -> String: return "m523:item:" + str(id)

## One unit of the selected stack as staged save fields. Nothing is changed.
static func _debit(world: Node, use: Dictionary) -> Dictionary:
	var item_name: String = use.name
	var uid: String = use.uid
	if item_name.begins_with(GROWTH_PREFIX):
		return STACK._stage_growth_reward_debit(world, item_name, uid, use.id, D.definition_id(str(use.id)))
	if item_name.begins_with(HELD_PREFIX):
		var held: Dictionary = OWN.proof(world, uid)
		if not held.get("ok", false) or held.source_use_immediately or int(held.item_class_id) != int(use.id) or int(held.bless_code_id) != 1: return {"ok":false, "reason":"선택한 원본 보상 영수증 불일치 · 아이템 보존"}
		if use.id in QUEST_ONLY: return _quest_only_debit(world, held)
		return QUEST_DEBIT.stage(world, [{"physical_id":uid, "quantity":1, "expected_quantity":int(held.quantity), "expected_remaining":int(held.quantity) - 1,
			"quest_reward_receipt":world.item_instances[uid].quest_reward_receipt.duplicate(true)}], str(SOURCE.identity().source_sha256))
	if uid.is_empty(): uid = _first_stack(world, item_name)
	if uid.is_empty(): uid = str(STACK.adopt_plain_balance(world, item_name, world._find_catalog_item_record(item_name)).get("id", ""))
	var owned: Dictionary = STACK.proof(world, uid) if not uid.is_empty() else {}
	if owned.is_empty() or item_id(owned.record) != int(use.id): return {"ok":false, "reason":"선택 물리 개체·잠금·소지 수량 확인 필요 · 아이템 보존"}
	var paid: Dictionary = STACK.stage_debit(world, [{"physical_id":uid, "quantity":1, "expected_quantity":owned.remaining, "expected_remaining":int(owned.remaining) - 1, "source_native_stack_receipt":owned.receipt}], true)
	if paid.get("ok", false): paid["native_uid"] = uid
	return paid

## One unit of a held TestItem reward through the quest ledger; the common
## debit (quest_reward_ownership.prepare_debit) admits only ordinary items.
static func _quest_only_debit(world: Node, held: Dictionary) -> Dictionary:
	var uid: String = held.physical_id
	var key: String = held.inventory_key
	var inventory: Dictionary = world.inventory.duplicate()
	var instances: Dictionary = world.item_instances.duplicate()
	var state: Dictionary = world.quest_service.export_state()
	var problem: String = load("res://scripts/loot/inventory_item_delete.gd").quest_debit(world, state, uid, 1, "twilight_original_item_uses523")
	if not problem.is_empty() or not world.quest_service.validate_saved_state(state).is_empty(): return {"ok":false, "reason":"선택한 원본 보상 영수증 불일치 · 아이템 보존"}
	inventory[key] = int(inventory[key]) - 1
	if inventory[key] == 0: inventory.erase(key)
	if int(held.quantity) == 1: instances.erase(uid)
	else:
		instances[uid] = instances[uid].duplicate()
		instances[uid].source_reward_quantity = int(held.quantity) - 1
	return {"ok":true, "overrides":{"inventory":inventory, "item_instances":instances, "quest_state":state}}

class Bag extends Node:
	var host: Node
	var inventory: Dictionary
	var item_instances: Dictionary
	var gold: int
	func _get(key: StringName) -> Variant: return host.get(key)
	func _catalog_item_from_source_id(id: String) -> Dictionary: return host._catalog_item_from_source_id(id)

## Draws the box's one reward; box, reward and the used random state are one save.
static func _open_box(world: Node, use: Dictionary) -> Dictionary:
	var problem: String = STACK.bag_refusal(world, use.rule.spec)
	if not problem.is_empty(): return _refuse(problem)
	var generator := RandomNumberGenerator.new()
	generator.seed = world.rng.seed
	generator.state = world.rng.state
	var drawn: Dictionary = USE.select_rewards(use.rule.spec, STACK.current_class(world), generator)
	var paid: Dictionary = _debit(world, use)
	if not drawn.ok or not paid.ok: return _refuse(str(paid.get("reason", "원본 상자 보상을 확인할 수 없습니다 · 상자 보존")))
	var supplier: Script = load("res://scripts/loot/patch523_item_inventory.gd")
	var bag := Bag.new()
	bag.host = world
	bag.inventory = paid.overrides.inventory
	bag.item_instances = paid.overrides.item_instances
	bag.gold = world.gold
	var grants: Array = drawn.rewards.map(func(reward: Dictionary) -> Dictionary: return {"item_class_id":int(reward.item_class_id), "amount":int(reward.amount), "bless_raw":int(reward.bless_raw), "enchant":0 if reward.enchant == null else int(reward.enchant)})
	var given: Dictionary = supplier.stage(bag, grants, {"kind":"current_original_native_bag", "lucky_bag_class_id":use.rule.spec.lucky_bag_class_id}, true)
	bag.free()
	if not given.get("ok", false): return _refuse(str(given.get("error", "원본 상자 보상을 지급할 수 없습니다")) + " · 상자 보존")
	var payload: Dictionary = given.overrides
	if world.carried_weight.over(world, payload.inventory): return _refuse("기존 소지 무게 한도 초과 · 상자와 전체 결과 보존")
	payload["quest_state"] = paid.overrides.quest_state
	payload["patch523_transaction_rng"] = {"schema":1, "seed":str(generator.seed), "state":str(generator.state)}
	if STACK.sealed_save(world, payload) != OK: return _refuse(STACK.refused_save(world, "원본 상자 저장 실패·결과 미확정 · 정상 저장 불러오기 전 재개봉 중지"))
	if not world.quest_service.import_state(payload.quest_state):
		world.quest_service.save_blocked = true
		return _refuse("사용 저장 후 퀘스트 장부 확인 필요 · 정상 불러오기 필요")
	world.inventory = payload.inventory
	world.item_instances = payload.item_instances
	world.gold = int(payload.gold)
	world.rng.state = generator.state
	world.deferred_save.cancel()
	supplier.note_committed_acquisitions(world, given.get("acquired_classes", {}))
	return {"handled":true, "ok":true, "saved":true, "consumed":1, "effect_kind":"box", "message":STACK.acquired_message(drawn.rewards, "원본 상자 보상을 지급했습니다")}

## Craft materials a quest pays as a held piece: nothing uses them by hand. The
## one recipe of 8271 (ItemCraft 2351) has a TestItem on both sides and is closed.
const HELD_MATERIALS: Dictionary = {
	96014:"정상의 가호를 만드는 재료입니다 · 직접 사용할 수 없습니다",
	8271:"직접 사용하지 않는 재료입니다 · 지금은 이 재료로 만들 수 있는 것이 없습니다"}

## Why a held quest reward that no owner uses does nothing.
static func held_note(world: Node, uid: String) -> String:
	var receipt: Variant = world.item_instances.get(uid, {}).get("quest_reward_receipt")
	var id: int = int(receipt.get("item_class_id", 0)) if receipt is Dictionary else 0
	if HELD_MATERIALS.has(id): return HELD_MATERIALS[id]
	# DeleteTime is YYYYMMDDhh; every one of these ended years ago.
	var ended: int = int(_item_value(D.definition_id(str(id)), "DeleteTime")) if id > 0 else 0
	if ended > 0: return "사용 기간이 끝난 아이템입니다 (%d.%02d.%02d까지)" % [ended / 1000000, ended / 10000 % 100, ended / 100 % 100]
	return "원본 보상 보관 중 · 사용 조건 또는 연결 확인 필요"

## Pays one unit (an InfiniteAmount item pays nothing) and applies `fields`.
## A native stack commits in memory and joins the coalesced play save, as every
## other consumable does (user decision 2026-11-21); a held quest reward, a
## growth token and `durable` changes are saved first.
static func _commit(world: Node, use: Dictionary, fields: Dictionary, durable: bool = false) -> Dictionary:
	var payload: Dictionary = {}
	var native_uid: String = ""
	if not use.rule.infinite:
		var paid: Dictionary = _debit(world, use)
		if not paid.get("ok", false): return _refuse(str(paid.get("reason", "원본 아이템 차감 확인 필요 · 아이템 보존")))
		payload = paid.overrides
		native_uid = str(paid.get("native_uid", ""))
	if fields.has("item_state"):
		var state: Dictionary = payload.get("consumable_state", {}) if payload.has("consumable_state") else world.consumable_service.export_state()
		if (fields.item_state as Dictionary).is_empty(): state.erase(STATE_KEY)
		else: state[STATE_KEY] = fields.item_state
		payload["consumable_state"] = state
	for key: String in ["active_item_buffs", "equipped_catalog"]:
		if fields.has(key): payload[key] = fields[key]
	var delay: float = float(use.rule.consume_delay_ms) / 1000.0
	if delay > 0.0:
		var cooldowns: Dictionary = world.item_use_cooldowns.duplicate()
		cooldowns[cooldown_key(use.id)] = delay
		cooldowns[use.name] = delay
		payload["item_use_cooldowns"] = cooldowns
	if durable or (native_uid.is_empty() and not use.rule.infinite):
		if world._save_game(true, payload) != OK: return _refuse(STACK.refused_save(world, "원본 물리 소비 저장 실패·결과 미확정 · 다시 불러오기 전 저장·재사용 중지"))
	if payload.has("quest_state") and not world.quest_service.import_state(payload.quest_state):
		world.quest_service.save_blocked = true
		return _refuse("사용 저장 후 퀘스트 장부 확인 필요 · 정상 불러오기 필요")
	for key: String in ["inventory", "item_instances", "item_use_cooldowns", "active_item_buffs", "equipped_catalog"]:
		if payload.has(key): world.set(key, payload[key])
	if payload.has("active_item_buffs"): world.settle_buff_groups()
	if payload.has("consumable_state"): world.consumable_service.import_state(payload.consumable_state)
	if durable or (native_uid.is_empty() and not use.rule.infinite): world.deferred_save.cancel()
	else: world._request_play_save()
	if int(use.rule.sprite_id) > 0: world.option_awakening.combat.emit_committed_item_sprite(int(use.rule.sprite_id), world.player, D.definition_id(str(use.id)).get("original_item", {}))
	return {"handled":true, "ok":true, "saved":true, "consumed":0 if use.rule.infinite else 1, "physical_id":native_uid, "effect_kind":str(use.rule.kind)}

static func _named(use: Dictionary) -> String: return str(FIELDS.field(use.record, "source_display_name"))

## The buffs after this one starts: the same buff and, without overlap, the
## others of its group leave.
static func _with_buff(world: Node, use: Dictionary) -> Dictionary:
	var spec: Dictionary = use.rule.spec
	var source: Dictionary = spec.source_buff_class
	var overlap: bool = spec.source_buff_group.get("IsAllowOverlap", false)
	var value: Dictionary = spec.typed_effects.duplicate(true)
	var seconds: float = float(spec.duration_seconds)
	value.merge({"remaining":seconds, "duration":seconds, "source_buff_class":source.duplicate(true), "source_buff_group":spec.source_buff_group.duplicate(true), "source_item_class_id":int(use.id), "source_snapshot":"patch523"})
	for key: String in ["valid_land_ids", "active_land_id", "aggressive_land_id"]:
		if spec.has(key): value["source_" + key] = spec[key].duplicate() if spec[key] is Array else spec[key]
	if spec.has("spell_hit"): value["source_spell_hit"] = spec.spell_hit.duplicate()
	STACK.buff_runtime_fields(world, spec, value)
	var buffs: Dictionary = world.active_item_buffs.duplicate()
	for key: String in buffs.keys():
		var old: Variant = buffs[key].get("source_buff_class") if buffs[key] is Dictionary else null
		if old is Dictionary and (old.get("ID") == source.ID or (not overlap and old.get("BuffGroupID") == source.BuffGroupID)): buffs.erase(key)
	buffs[active_key(use.id, use.record)] = value
	return buffs

static func _use_buff(world: Node, use: Dictionary) -> Dictionary:
	var problem: String = buff_problem(world, use.rule.spec)
	if not problem.is_empty(): return _refuse(problem)
	var result: Dictionary = _commit(world, use, {"active_item_buffs":_with_buff(world, use)})
	if not result.ok: return result
	_stats_changed(world)
	tick(world)
	result["effect_kind"] = "buff"
	result["message"] = "%s · 원본 버프 %s" % [_named(use), world._format_seconds_short(float(use.rule.spec.duration_seconds))]
	return result

static func _stats_changed(world: Node) -> void:
	world._invalidate_equipment_static()
	world._refresh_speed_modifiers()
	world.hp = mini(world.hp, world._effective_max_hp())
	world.mp = mini(world.mp, world._effective_max_mp())

static func _use_cure(world: Node, use: Dictionary) -> Dictionary:
	if not world.player.is_poisoned(): return _refuse("해제할 기존 플레이어 독 없음 · 해독제 보존 (TWILIGHT 보존 정책)")
	var result: Dictionary = _commit(world, use, {})
	if not result.ok: return result
	world.player.clear_poison()
	result["message"] = "원본 해독제 · 기존 플레이어 독 해제"
	return result

static func _use_alignment(world: Node, use: Dictionary) -> Dictionary:
	var users: Variant = world.get("ai_users")
	if users == null: return _refuse("원본 사용 효과 미지원 · 아이템 보존")
	var stages: Variant = world.get("alignment_buff")
	var held: Array = [stages.stage(), stages.weapon_damage()] if stages != null else []
	var before: int = users.state.alignment(users.PLAYER)
	users.state.set_alignment(users.PLAYER, before + int(use.rule.points))
	var after: int = users.state.alignment(users.PLAYER)
	if after == before: return _refuse("성향치가 이미 최대입니다 · 주문서 보존")
	# Raised before the payment: one that saves at once saves both.
	var result: Dictionary = _commit(world, use, {})
	if not result.ok:
		users.state.set_alignment(users.PLAYER, before)
		return result
	# As after a PvP kill: a new stage changes AC and potions, a chaotic weapon's
	# step its damage only.
	if stages != null:
		if stages.stage() == held[0]: stages.publish_weapon_step(held[1])
		else: world._update_hud("original_item_uses523._use_alignment")
	result["message"] = "%s · 성향치 %+d (%s)" % [_named(use), after - before, users.STATE.alignment_label(after)]
	return result

static func _use_detection(world: Node, use: Dictionary) -> Dictionary:
	var skills: Variant = world.original_skills
	var learned: Dictionary = skills.catalog.record_for(use.rule.skill) if skills != null else {}
	if learned.is_empty(): return _refuse("원본 사용 효과 미지원 · 아이템 보존")
	var skill: Dictionary = skills.catalog.resolve(learned)
	if skill.get("mode") != "detect": return _refuse("원본 사용 효과 미지원 · 아이템 보존")
	skill = skill.duplicate(true)
	skill["radius"] = use.rule.radius
	var found: int = skills.estimated_nodes.hidden_targets(skill).size()
	var result: Dictionary = _commit(world, use, {})
	if not result.ok: return result
	skills.estimated_nodes.detect(skill)
	if int(use.rule.cast_sprite_id) > 0: world.option_awakening.combat.emit_committed_item_sprite(int(use.rule.cast_sprite_id), world.player, D.definition_id(str(use.id)).get("original_item", {}))
	result["message"] = "%s · 숨어있는 대상 %d명 탐지" % [_named(use), found]
	return result

# --- 예배당 부적 -------------------------------------------------------------

static func _amulet_box(definition: Dictionary, base: Dictionary) -> Dictionary:
	var spec: Dictionary = PROJECTION.selectable_reward(definition).duplicate(true)
	var area: int = int(_item_value(definition, "ConsumeTerritoryClassID"))
	if spec.is_empty() or area <= 0 or _item_value(definition, AMULET_BOX_ROW) != 1: return {}
	if not spec.blocked_reasons.all(func(reason: String) -> bool: return reason in ["unsupported_item_bonus:" + AMULET_BOX_ROW, "unsupported_item_bonus:ConsumeTerritoryClassID"]): return {}
	if spec.rewards.is_empty() or not spec.rewards.all(func(reward: Dictionary) -> bool: return int(reward.item_class_id) in CHAPEL_AMULETS): return {}
	spec["activation_status"] = "unrestricted"
	spec["blocked_reasons"] = []
	return base.merged({"kind":"amulet_box", "spec":spec, "area":area})

static func _amulet(definition: Dictionary, base: Dictionary) -> Dictionary:
	var artifact: Dictionary = {}
	for row: Dictionary in definition.get("item_bonus", []):
		if row.bonus_type.get("Name") == "ActivateNagvasArtifact": artifact = SOURCE.row("NagvasArtifact", int(row.bonus.get("BonusApplicationTargetID", 0)))
	var room: Dictionary = SOURCE.row("Territories", int(artifact.get("TeleportTerritoriesID", 0)))
	var area: int = int(_item_value(definition, "ConsumeTerritoryClassID"))
	if room.is_empty() or area <= 0: return {}
	return base.merged({"kind":"amulet", "area":area, "land_id":int(room.LandID), "bounds":[int(room.StartX), int(room.StartY), int(room.EndX), int(room.EndY)],
		"infinite":true, "consume_delay_ms":int(SOURCE.row("NagvasConstant", ARTIFACT_COOLDOWN).get("Value", 0))}, true)

static func _box_pending(world: Node, uid: String) -> Dictionary:
	var owned: Dictionary = STACK.proof(world, uid)
	if owned.is_empty() or item_id(owned.record) != AMULET_BOX: return _refuse("선택 물리 개체·잠금·소지 수량 확인 필요 · 아이템 보존")
	var rule: Dictionary = profile_id(AMULET_BOX)
	if rule.is_empty() or not _inside(world, int(rule.area)): return _refuse(WRONG_AREA + " · 상자 보존")
	return STACK.selection_pending(world, uid, owned, owned.record, rule.spec)

static func _open_amulet_box(world: Node, use: Dictionary) -> Dictionary:
	var uid: String = use.uid if not str(use.uid).is_empty() else _first_stack(world, use.name)
	if uid.is_empty(): uid = str(STACK.adopt_plain_balance(world, use.name, use.record).get("id", ""))
	var pending: Dictionary = _box_pending(world, uid)
	if not pending.get("requires_original_selection", false): return pending
	world.consumable_service.open_owned_original_selection(use.name, pending)
	return {"handled":true, "ok":false, "silent":true}

## consumable_service.claim_owned_original_selection for this box: the choice
## is checked again and paid with the box in the native owner's one save.
static func claim_box(world: Node, request: Dictionary, selection: Variant) -> Dictionary:
	var uid: String = str(request.get("physical_id", ""))
	var pending: Dictionary = _box_pending(world, uid)
	if not pending.get("requires_original_selection", false): return pending
	if pending.ownership_request != request or not STACK.integer(selection): return _refuse("선택 보상 소유 증명 불일치 · 상자 보존")
	if not world._patch523_item_allowed() or world.hp <= 0 or world._item_locked(box_name(), uid) or world._item_locked(box_name()): return _refuse("현재 사용·잠금·생존 조건 미충족 · 상자 보존")
	var chosen: Array = STACK._match_original_choices(pending, {int(selection):true})
	if chosen.size() != 1: return _refuse("현재 원문 직업·선택 행 ID 선택 불일치")
	var reward: Dictionary = chosen[0]
	reward["enchant"] = 0
	var spec: Dictionary = profile_id(AMULET_BOX).spec
	var generator := RandomNumberGenerator.new()
	generator.seed = world.rng.seed
	generator.state = world.rng.state
	var owned: Dictionary = STACK.proof(world, uid)
	return STACK.commit_owned_rewards(world, uid, owned, owned.record, spec, [reward], generator, {"kind":"current_original_selected_reward", "reward_id":spec.reward_id, "select_reward_id":spec.select_reward_id, "selection_entity_id":int(selection)}, {})

static func box_name() -> String: return str(D.definition_id(str(AMULET_BOX)).get("native_record", {}).get("name", ""))

static func _first_stack(world: Node, item_name: String) -> String:
	for uid: String in world.item_instances:
		var entry: Dictionary = world.item_instances[uid]
		if entry.get("name") == item_name and entry.has(STACK.RECEIPT) and not world._item_locked(item_name, uid): return uid
	return ""

## An amulet's and the 지배 주문서's use moves through the map loader
## (world._item_requests_map_loading).
static func travels(record: Dictionary) -> bool: return item_id(record) in CHAPEL_AMULETS or item_id(record) == GATHER_SCROLL

static func _amulet_problem(world: Node, use: Dictionary) -> String:
	if not _inside(world, int(use.rule.area)): return WRONG_AREA + " · 부적 보존"
	if world.patch523_npc_spells.blocks("CannotTeleport") or world.player.is_stunned() or world.player.is_feared() or world.player.is_held() or float(world.portal_cooldown) > 0.0: return "현재 상태에서는 순간이동할 수 없습니다 · 부적 보존"
	return ""

static func _amulet_result(world: Node, use: Dictionary, moved: Dictionary) -> Dictionary:
	if not moved.get("ok", false): return _refuse(str(moved.get("reason", "이동 실패")) + " · 부적 보존")
	var result: Dictionary = _commit(world, use, {})
	if result.ok: result["message"] = "%s · 이동했습니다" % _named(use)
	return result

## try_use for an amulet behind the loading cover.
static func try_use_loading(world: Node, item_name: String, uid: String, record: Dictionary) -> Dictionary:
	if not travels(record): return try_use(world, item_name, uid, record)
	var rule: Dictionary = profile(record)
	var use: Dictionary = {"id":item_id(record), "name":item_name, "uid":uid, "record":record, "rule":rule}
	if rule.is_empty(): return {}
	var problem: String = _common_problem(world, use)
	var gathers: bool = str(rule.kind) == "gather"
	if problem.is_empty(): problem = _gather_problem(world, use) if gathers else _amulet_problem(world, use)
	if not problem.is_empty(): return _refuse(problem)
	if gathers:
		var altar: Vector2 = _gather_point(world, rule)
		if not altar.is_finite(): return _refuse(NO_LANDING)
		var gathered: Dictionary = await world.travel_map_point(altar, _gather_all.bind(world, use, altar))
		return gathered if gathered.has("handled") else _refuse(NO_LANDING)
	return _amulet_result(world, use, await world.content523_enter_land_loading(int(rule.land_id), rule.bounds, world.MAP523_ARRIVAL_WAIVE, {"gold":world.gold}))

# --- 지배의 탑 지배 주문서 ---------------------------------------------------

const NO_LANDING := "이동할 자리를 찾지 못했습니다 · 주문서 보존"

static func _gather(definition: Dictionary, base: Dictionary) -> Dictionary:
	var to: Dictionary = {}
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", int(_item_value(definition, "SpellClassID"))):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		to[str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name", ""))] = int(bonus.get("Value", 0))
	var altar: Dictionary = SOURCE.row("Territories", int(to.get("TeleportToTerritory", 0)))
	var area: int = int(_item_value(definition, "ConsumeTerritoryClassID"))
	if altar.is_empty() or area <= 0 or int(altar.LandID) != int(to.get("TeleportTargetLand", 0)): return {}
	return base.merged({"kind":"gather", "area":area, "land_id":int(altar.LandID), "bounds":[int(altar.StartX), int(altar.StartY), int(altar.EndX), int(altar.EndY)]})

static func _gather_problem(world: Node, use: Dictionary) -> String:
	if current_land(world) != int(use.rule.land_id) or not _inside(world, int(use.rule.area)): return WRONG_AREA + " · 주문서 보존"
	if world.patch523_npc_spells.blocks("CannotTeleport") or world.player.is_stunned() or world.player.is_feared() or world.player.is_held() or world.player.movement_locked or not world.charge_skill.is_empty() or float(world.portal_cooldown) > 0.0: return "현재 상태에서는 순간이동할 수 없습니다 · 주문서 보존"
	return ""

## A free cell of the altar's rectangle; INF when none was drawn.
static func _gather_point(world: Node, rule: Dictionary) -> Vector2:
	for i: int in GATHER_TRIES:
		var point: Vector2 = world.content523_cell_point(Vector2i(world.rng.randi_range(int(rule.bounds[0]), int(rule.bounds[2])), world.rng.randi_range(int(rule.bounds[1]), int(rule.bounds[3]))))
		if point.is_finite() and world._is_walkable_world(point): return point
	return Vector2.INF

## Paid first: a refused payment moves nobody.
static func _gather_all(world: Node, use: Dictionary, altar: Vector2) -> Dictionary:
	var result: Dictionary = _commit(world, use, {})
	if not result.ok: return result
	world.consumable_service._teleport_player(altar)
	if world.get("ai_users") != null: world.ai_users.gather(_gather_point.bind(world, use.rule))
	result["message"] = "%s · 모두 사신의 제단으로 이동했습니다" % _named(use)
	return result

# --- 보스 소환 막대·소환석, 시간 충전석 --------------------------------------

static func _summon(id: int, definition: Dictionary, base: Dictionary) -> Dictionary:
	var npc: int = int(SUMMONED_BOSS.BOSSES[id])
	var boss: Dictionary = SOURCE.row("NpcClass", npc)
	var area: Dictionary = SUMMONED_BOSS.place(id)
	var set_id: int = 0
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", int(_item_value(definition, "SpellClassID"))):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		if SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name") == "NpcSummonSetID": set_id = int(bonus.Value)
	if set_id <= 0 or boss.is_empty() or boss.get("TestNPC") != false or area.is_empty(): return {}
	return base.merged({"kind":"summon", "npc":npc, "rect":area.rect, "land_id":int(area.land)})

static func _use_summon(world: Node, use: Dictionary) -> Dictionary:
	if not _inside(world, int(_item_value(D.definition_id(str(use.id)), "ConsumeTerritoryClassID"))): return _refuse(WRONG_AREA + " · 아이템 보존")
	var problem: String = SUMMONED_BOSS.refusal(world, int(use.rule.npc), use.rule.rect)
	if not problem.is_empty(): return _refuse(problem + " · 아이템 보존")
	# Called before the payment, so that every save that holds the paid item also
	# holds the boss (as _use_alignment). It stands up in a later frame.
	SUMMONED_BOSS.call_boss(world, int(use.rule.npc), use.rule.rect)
	var result: Dictionary = _commit(world, use, {})
	if not result.ok:
		SUMMONED_BOSS.call_off(world, int(use.rule.npc))
		return result
	result["message"] = SUMMON_DONE % _named(use)
	return result

static func _island_stone(definition: Dictionary, base: Dictionary) -> Dictionary:
	var spec: Dictionary = PROJECTION.source_time_recharge(definition).duplicate(true)
	if spec.is_empty() or spec.blocked_reasons != ["time_recharge_group_unsupported:%d" % int(spec.group_id)] or int(spec.group.get("TimeLimit", 0)) <= 0 or int(spec.group.get("MaxRechargeTime", 0)) <= 0: return {}
	spec["activation_status"] = "unrestricted"
	spec["blocked_reasons"] = []
	return base.merged({"kind":"recharge", "spec":spec})

static func _use_recharge(world: Node, use: Dictionary) -> Dictionary:
	var uid: String = use.uid if not str(use.uid).is_empty() else _first_stack(world, use.name)
	if uid.is_empty(): uid = str(STACK.adopt_plain_balance(world, use.name, use.record).get("id", ""))
	var owned: Dictionary = STACK.proof(world, uid) if not uid.is_empty() else {}
	if owned.is_empty() or item_id(owned.record) != int(use.id): return _refuse("선택 물리 개체·잠금·소지 수량 확인 필요 · 아이템 보존")
	return STACK.use_time_recharge(world, uid, owned, owned.record, use.rule.spec)

# --- 선각자의 깨달음 (permanent) ---------------------------------------------

static func valid_state(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not value is Dictionary: return result
	var stage: Variant = value.get("insight", 0)
	if (stage is int or stage is float) and float(stage) == floorf(float(stage)) and stage > 0: result["insight"] = mini(int(stage), INSIGHT_STAGES)
	if value.get("paused_transform") is Dictionary and not (value.paused_transform as Dictionary).is_empty(): result["paused_transform"] = (value.paused_transform as Dictionary).duplicate(true)
	return result

static func state_of(world: Node) -> Dictionary: return world.consumable_service.original_item_uses

## PVPSpellByLevelAdditionLevel of the held stage (one buff of the group).
static func pvp_status_levels(world: Node) -> int:
	var service: Variant = world.get("consumable_service")
	if not service is Node: return 0
	var stage: int = int(service.original_item_uses.get("insight", 0))
	if stage <= 0: return 0
	for id: int in INSIGHTS:
		if int(INSIGHTS[id][0]) == stage: return int(profile_id(id).get("levels", 0))
	return 0

static func _use_insight(world: Node, use: Dictionary) -> Dictionary:
	var stage: int = int(state_of(world).get("insight", 0))
	if stage >= int(use.rule.stage): return _refuse("선각자의 깨달음 %d단계 적용 중 · 아이템 보존" % stage)
	if stage < int(use.rule.stage) - 1: return _refuse("선각자의 깨달음 %d단계 필요 · 아이템 보존" % (int(use.rule.stage) - 1))
	var state: Dictionary = state_of(world).duplicate(true)
	state["insight"] = int(use.rule.stage)
	var result: Dictionary = _commit(world, use, {"item_state":state}, true)
	if result.ok: result["message"] = "선각자의 깨달음 %d단계 · PVP 스킬 성공 가상 레벨 +%d" % [int(use.rule.stage), int(use.rule.levels)]
	return result

# --- 영웅 변신 주문서 --------------------------------------------------------

static func form_active(world: Node) -> bool: return world.active_item_buffs.has(FORM_KEY)

## The 변신 card whose look and weapon limit the running form uses, or {}.
static func form_record(world: Node) -> Dictionary:
	var buff: Variant = world.active_item_buffs.get(FORM_KEY)
	var card_id: int = int(FORMS.get(int(buff.get("source_item_class_id", 0)), 0)) if buff is Dictionary else 0
	if card_id == 0: return {}
	for card: Dictionary in world.catalog_db.get("변신", []):
		if int(card.get("source_card_id", -1)) == card_id and card.get("source") in ["lineagem_base508", "lineagem_patch523"]: return card
	return {}

## The running form's own hit chance (%) for one original spell.
static func form_spell_hit(world: Node, spell_id: int) -> float:
	var buff: Variant = world.active_item_buffs.get(FORM_KEY)
	var spells: Variant = buff.get("source_spell_hit") if buff is Dictionary else null
	return float(spells.get(str(spell_id), 0.0)) if spells is Dictionary else 0.0

## MaxAttackRange of the running form's own rows in cells: 0 without one, -1
## when no form runs.
static func form_range_cap(world: Node) -> int:
	if world.active_item_buffs.is_empty() or not form_active(world): return -1
	return int(profile_id(int(world.active_item_buffs[FORM_KEY].get("source_item_class_id", 0))).get("range_cap", 0))

## The worn 변신 card waits while the form runs (one buff of BuffGroup 14) and
## is worn again when it ends; its own scroll keeps its end time.
static func _use_form(world: Node, use: Dictionary) -> Dictionary:
	var problem: String = buff_problem(world, use.rule.spec)
	if not problem.is_empty(): return _refuse(problem)
	var catalog: Dictionary = world.equipped_catalog.duplicate()
	var state: Dictionary = state_of(world).duplicate(true)
	var worn: Variant = catalog.get("변신", {})
	if worn is Dictionary and not (worn as Dictionary).is_empty(): state["paused_transform"] = (worn as Dictionary).duplicate(true)
	catalog["변신"] = {}
	var result: Dictionary = _commit(world, use, {"active_item_buffs":_with_buff(world, use), "equipped_catalog":catalog, "item_state":state}, true)
	if not result.ok: return result
	_stats_changed(world)
	world._apply_transform_visual(form_record(world))
	result["effect_kind"] = "buff"
	result["message"] = "%s · 원본 버프 %s" % [_named(use), world._format_seconds_short(float(use.rule.spec.duration_seconds))]
	return result

## The form ended or another card was chosen. `restore` wears the waiting card
## again when it is still owned; after its scroll has run out, the card before it.
static func end_form(world: Node, restore: bool = true) -> void:
	var state: Dictionary = state_of(world).duplicate(true)
	var paused: Dictionary = state.get("paused_transform", {})
	state.erase("paused_transform")
	world.consumable_service.original_item_uses = state
	world.active_item_buffs.erase(FORM_KEY)
	if "변신" in world.PRIMARY_CARD_SCROLL.expired_categories({"변신":paused}, int(Time.get_unix_time_from_system())):
		paused = world.PRIMARY_CARD_SCROLL.previous_card(world, "변신", paused)
	var card: Dictionary = paused if restore and _wearable(world, paused) else {}
	if not card.is_empty(): world.equipped_catalog["변신"] = card
	_stats_changed(world)
	world._apply_transform_visual(world.equipped_catalog.get("변신", {}))
	world._request_play_save()

static func _wearable(world: Node, card: Dictionary) -> bool:
	if card.is_empty() or not (world.equipped_catalog.get("변신", {}) as Dictionary).is_empty(): return false
	return card.get("source_snapshot", "") != "patch523" or world._patch523_card_available("변신", card)

## Once per second (world._tick_item_buffs) and after a use: ends the buffs
## bound to a Land the player has left, returns the waiting 변신 card and tells
## the monsters whether 각성의 가루 runs here. A few key lookups when nothing
## of this owner runs. True when a buff left or a card came back.
static func tick(world: Node) -> bool:
	var changed: bool = false
	var land: int = -1
	var provoked: bool = false
	if not world.active_item_buffs.is_empty():
		for key: String in world.active_item_buffs.keys():
			var buff: Variant = world.active_item_buffs[key]
			if not buff is Dictionary: continue
			if buff.has("source_valid_land_ids") and not world.MAP_LOADING.busy(world):
				if land < 0: land = current_land(world)
				# 0: the original field is not open (loading a save).
				if land > 0 and not buff.source_valid_land_ids.any(func(id: Variant) -> bool: return int(id) == land):
					world.active_item_buffs.erase(key)
					world.hud.append_log("%s 버프 종료" % key)
					changed = true
		var powder: Variant = world.active_item_buffs.get(AWAKENING_KEY)
		if powder is Dictionary and float(powder.get("remaining", 0.0)) > 0.0 and int(powder.get("source_active_land_id", 0)) == int(powder.get("source_aggressive_land_id", -1)):
			provoked = current_land(world) == int(powder.source_aggressive_land_id)
	TwilightMonster.awakened_land523 = provoked
	var worn: bool = not (world.equipped_catalog.get("변신", {}) as Dictionary).is_empty()
	if form_active(world):
		if worn: # Another 변신 card replaced the form.
			end_form(world, false)
			changed = true
	elif state_of(world).has("paused_transform"):
		end_form(world)
		changed = true
	if changed: world._invalidate_equipment_static()
	return changed

## equipment523_can_reveal: "invisibility", "camouflage" or "doppel".
static func reveals(world: Node, flag: String) -> bool:
	return not world.active_item_buffs.is_empty() and world._timed_item_buff_total("reveal_" + flag, world.active_item_buffs) > 0

## 그랑카인의 신탁서 field while it runs, else 0.
static func grankain(active: Dictionary, field: String) -> int:
	var buff: Variant = active.get(GRANKAIN_KEY)
	return int(buff.get(field, 0)) if buff is Dictionary and float(buff.get("remaining", 0.0)) > 0.0 else 0

## What AUTO checks and runs for one of these items, or {}.
static func auto_spec(record: Dictionary) -> Dictionary:
	var rule: Dictionary = profile(record)
	match str(rule.get("kind", "")):
		"cure": return {"kind":"cure", "source_item_id":int(rule.item_class_id), "can_use_when_invisible":rule.can_use_when_invisible}
		"buff", "form":
			var buff: Dictionary = rule.spec.source_buff_class
			return {"kind":"native_buff", "source_item_id":int(rule.item_class_id), "buff_id":int(buff.ID),
				"exclusive_group_id":0 if rule.spec.source_buff_group.get("IsAllowOverlap", false) else int(buff.BuffGroupID),
				"blocked_groups":rule.spec.get("cannot_use_buff_groups", []), "native_spec":rule.spec, "reusable_buff":false, "original_item_use":true}
	return {}

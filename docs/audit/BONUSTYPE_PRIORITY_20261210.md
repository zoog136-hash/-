# 처리 없는 BonusType 우선순위 (2026-12-10)

근거: `docs/audit/ORIGINAL_GAP_AUDIT_20261210.md`(#1539)의 BonusType 측정이다. main 11fa1e96, 원본 tables d5192c3c 기준이다.

- 원본 행이 실제로 쓰는 BonusType은 1,109개다.
- 그중 코드에 이름이나 숫자 ID가 없는 타입은 **728개**이고, 이 타입을 쓰는 Bonus 연결 행은 14,267개다.
- 이 문서에는 이름·ID·행 수만 적었다. 원본 행 내용은 옮기지 않았다.

## 순위를 정한 방법
- **P1**: 흔한 플레이에서 모든 플레이어에게 닿는다.
  - 대상: 전투 수치, 스킬 성공·지속, 회복, 드롭, 경험치, 버프 지속, 물약·치유
  - 경로: 플레이어가 실제로 얻는 출처(장비 ItemBonus, 버프 BuffBonus, 스킬 SpellBonus, 카드, 컬렉션)
- **P2**: 특정 직업·스킬 구조·조건부 효과·장비 일부에만 닿는다. 또는 이미 다른 경로로 일부 처리됐을 수 있어 확인이 먼저 필요하다.
- **P3**: 틈새 콘텐츠다(낚시, 공성 전용, 표시용).
- 같은 단계 안에서는 연결 행 수와 출처의 도달 범위로 정렬했다.
- "하는 일"은 타입 이름과 출처 표에서 추론한 것이다. 구현 전에 원본 팩에서 Unit, BonusApplicationType/Target, 값 범위를 확인해야 한다.
- "연결 위치"는 같은 출처를 이미 읽는 코드다. 새 소비자는 그곳에서 같은 Bonus → BonusType → Unit/UIUnit 규칙으로 읽는다.

## 상위 60개 (행 수 순서로 측정된 집합에 단계를 매김)

| 단계 | ID | BonusType | 행 | 출처 | 하는 일(추론) | 연결 위치 |
|---|---|---|---|---|---|---|
| P1 | 8541 | DecreaseCounterBarrierProbability | 1626 | BuffBonus | 버프 동안 대상의 카운터 배리어 발동 확률을 낮춘다 | 카운터 배리어 판정: NPC 쪽 monsters/patch523_npc_extensions.gd:291과 플레이어 counter 프로필 |
| P1 | 4231 | IncreaseDebuffDuration | 493 | SpellBonus | 스킬이 거는 디버프의 지속 시간을 늘린다 | 스킬 상태 적용: scripts/skills/skill_service.gd, player_skills523.gd |
| P1 | 642 | MaxAttackRange | 344 | BuffBonus | 버프 동안 최대 공격 사거리를 바꾼다 | 공격 사거리: world 일반 공격과 skill_service 사거리 판정 |
| P1 | 8238 | IncreaseCasterSpellProb | 256 | BuffBonus | 시전자 스킬 성공 확률을 올린다 | 스킬 성공 판정: skill_service(상태 확률) |
| P1 | 8972 | DecreaseCasterSpellProb | 240 | BuffBonus 214, ItemBonus 26 | 시전자 스킬 성공 확률을 낮춘다(장비 26행 포함) | 위와 같음, 장비분은 current523_native_item_projection TYPED |
| P1 | 3602 | NpcItemDropProbabilityMultiple | 208 | BuffBonus | 버프 동안 몬스터 아이템 드롭 확률을 배수로 바꾼다 | scripts/loot/patch523_monster_drops.gd 확률 계산 |
| P1 | 2092 | SpellPhysicalDamageAdditionHit | 114 | SpellBonus | 물리 스킬 대미지의 추가 명중 | skill_service.physical_hit_chance |
| P1 | 88 | MagicBonus | 112 | BuffBonus | 마법 관련 수치 보너스(SP 계열로 추정, 확인 필요) | 버프 스탯 합산: 플레이어 버프 상태 → world._effective_* |
| P1 | 156 | MPConsume | 110 | BuffBonus | 버프 동안 스킬 MP 소모를 바꾼다 | skill_service MP 비용 |
| P1 | 122 | ChainBuffDuration | 105 | BuffBonus | 연쇄 버프의 지속 시간 | 버프 적용기: timed_buff 투영 + 버프 상태 |
| P1 | 121 | ChainBuffClassID | 104 | BuffBonus | 버프 종료나 발동 때 이어서 거는 버프 | 위와 같음 |
| P1 | 7172 | ExperienceAdditionPercentByLand | 88 | BuffBonus | 특정 지역에서만 경험치 % 추가 | world 경험치 지급과 현재 Land 판정 |
| P1 | 7481 | DamageScale | 58 | ChargeEffectBonus | 충전(차지) 효과의 대미지 배율 | ChargeEffectBonus 소비자: 차지 스킬 경로 |
| P2 | 6333 | IgnoreCannotCastSkill | 461 | SpellBonus | 시전 불가 상태(침묵 등)를 무시하고 시전한다 | skill_service 시전 가능 판정 |
| P2 | 8181 | IgnoreRemoveSelectedByOverlapBuffInCasterBuff | 258 | SpellBonus | 겹치는 버프가 기존 버프를 지우는 규칙의 예외 | 버프 중첩 규칙(스킬 버프 적용기) |
| P2 | 7691 | RemoveBuffGroup | 125 | BuffBonus 69, SpellBonus 56 | 특정 버프 그룹을 제거한다 | 버프 상태 제거 |
| P2 | 9863 | IgnoreCounterRevengeEvasion | 90 | SpellBonus 84, BuffBonus 6 | 반격·복수 회피를 무시한다 | 반격 회피 판정 |
| P2 | 7571 | ShieldID | 90 | BuffBonus | 버프가 거는 보호막 정의 | 피해 흡수 단계: world 피격 처리 |
| P2 | 9338 | IgnoreEraseBuffOnCast | 74 | SpellBonus | 시전 때 버프가 지워지는 규칙을 무시한다 | 시전 처리 |
| P2 | 4051 | IgnoreHPHealDecreasePercent | 72 | SpellBonus | 회복 감소 % 디버프를 무시한다 | 치유 계산: world 회복, 스킬 회복 |
| P2 | 5212 | IgnoreHPHealPenalty | 69 | SpellBonus | 회복 페널티를 무시한다 | 위와 같음 |
| P2 | 4732 | HPRegenOverWeightProbability | 67 | BuffBonus | 무게 초과 때 HP 자연 회복 확률 | world HP 자연 회복 |
| P2 | 2484 | MPRegenOverWeightProbability | 167 | BuffBonus 162, ItemBonus 5 | 무게 초과 때 MP 자연 회복 확률 | world MP 자연 회복 |
| P2 | 6964 | IgnoreCounterBarriorProb | 64 | SpellBonus | 카운터 배리어 확률을 무시한다 | 카운터 배리어 판정 |
| P2 | 6974 | IgnoreDodgeProb | 59 | SpellBonus | 대상의 회피(닷지) 확률을 무시한다 | 명중 판정 |
| P2 | 6232 | SpellDebuffInterval | 59 | SpellBonus | 디버프 틱 간격 | 상태 지속 피해 |
| P2 | 6252 | SpellDebuffCastFear | 56 | SpellBonus | 공포 디버프 부여 | 상태 적용 |
| P2 | 6272 | SpellDebuffFearMoveRange | 56 | SpellBonus | 공포 상태의 이동 범위 | 상태 이동 처리 |
| P2 | 4473 | IgnoreCannotHealed | 56 | SpellBonus | 회복 불가 상태를 무시한다 | 치유 계산 |
| P2 | 5753 | IgnoreCannotSpellBuffed | 56 | SpellBonus | 버프 불가 상태를 무시한다 | 버프 적용기 |
| P2 | 3793 | AttackedDarkDamageScale | 57 | BuffBonus | 암흑 속성 피격 대미지 배율 | 속성 피해 단계 |
| P2 | 221 | IgnoreFarBarrior | 54 | ItemBonus | 원거리 방벽을 무시한다(장비) | 장비 투영 TYPED, 원거리 판정 |
| P2 | 3732 | RequiredEquipSlotID | 44 | BuffBonus 35, SpellBonus 9 | 특정 장비 슬롯 착용 조건 | 스킬·버프 사용 조건(skill_catalog 무기 조건 옆) |
| P2 | 13032 | ElementalPierce | 44 | ItemSmeltBonus 40, ItemBonus 4 | 속성 저항 관통 | 속성 피해 단계, 제련 smith_smelt |
| P2 | 10182 | JudgementCalculateHit | 43 | BuffBonus | 판정 명중 계산 방식 | 명중 판정 |
| P2 | 12341 | DecreaseCasterSpellBuffGroupProb | 52 | BuffBonus | 특정 버프 그룹 스킬의 성공 확률을 낮춘다 | 스킬 성공 판정 |
| P2 | 7111 | SpellRangeByWeapon | 63 | SpellBonus | 무기에 따른 스킬 사거리 | 스킬 사거리 |
| P2 | 6081 | RemoveSelectedBySpell | 61 | SpellBonus | "적 타겟팅 해제": 시전자를 쫓던 적이 놓아준다(player_skills523.lets_go) | 스킬 시전 |
| P2 | 8322 | TargetClassID | 1461 | SpellBonus | 스킬이 적용되는 대상 클래스 | 스킬 대상 선택(스킬 정의 투영) |
| P2 | 13632 | TargetLimitCountOrder | 76 | SpellBonus | 다중 대상 순서와 제한 | 범위 스킬 대상 선택 |
| P2 | 7921 | SampleTargetMinCount | 48 | SpellBonus 47, ChargeEffectBonus 1 | 표본 대상 최소 수 | 범위 스킬 대상 선택 |
| P2 | 10601 | AutoTargetingIfNoTarget | 57 | ChargeEffectBonus 56, SpellBonus 1 | 대상이 없을 때 자동 지정 | 스킬 대상 선택 |
| P2 | 12152 | SpellEmptyDamage | 64 | SpellBonus | 대상 없이 쓴 스킬의 대미지 처리 | 스킬 대미지 |
| P2 | 8312 | SequenceSpellPlate | 267 | SpellBonus | 연속 스킬 판(시퀀스) 정의 | 스킬 시퀀스 처리 |
| P2 | 6571 | SpellLevelFrom | 195 | SpellBonus | 스킬 레벨의 출처 | 스킬 레벨 계산 |
| P2 | 10472 | ChangeAttackExceptInvokeID | 79 | SpellBonus | 일반 공격 변경 시 제외할 발동 | 공격 변경, 발동 처리 |
| P2 | 2022 | EnchantScrollGroupID | 200 | ItemBonus | 주문서의 강화 대상 그룹 | 강화 주문서 투영. 숫자 ID로 이미 처리됐을 수 있어 확인 필요 |
| P2 | 8352 | EnchantScrollGroupIDByBlessCode | 46 | ItemBonus | 축복 코드별 강화 대상 그룹 | 위와 같음 |
| P2 | 5924 | BuffClassIDByBuffCoinAmount | 122 | ItemBonus | 버프 코인 수량에 따른 버프 | 아이템 사용 투영 |
| P2 | 2312 | MaterialClassID | 84 | ItemBonus | 재료 아이템 지정 | 제작·아이템 사용 |
| P2 | 57 | LearnSpellClassID | 60 | ItemBonus | 스킬 학습(스킬북) | 스킬북 사용. 다른 경로로 처리됐을 수 있어 확인 필요 |
| P2 | 9883 | BuffCardDeckType | 52 | SpellBonus 33, ItemBonus 19 | 카드 덱 종류 | 카드 덱 처리 |
| P3 | 3054 | NoHostile | 69 | SpellBonus | 적대 판정 제외 | 대상 판정 |
| P3 | 7901 | HideMovePath | 54 | SpellBonus | 이동 경로 표시를 숨긴다(표시용) | 표시 |
| P3 | 933 | CannotUseSiegeZone | 250 | SpellBonus 244, ItemBonus 6 | 공성 지역 사용 불가(공성 전용) | 공성 미구현 |
| P3 | 10841 | FishingPower | 69 | ItemBonus 57, BuffBonus 12 | 낚시 | 낚시 미구현 |
| P3 | 10861 | FishingCoefficientWeighting | 67 | ItemBonus 56, BuffBonus 11 | 낚시 | 낚시 미구현 |
| P3 | 10851 | FishingWaitTimeDecPercent | 57 | ItemBonus | 낚시 | 낚시 미구현 |
| P3 | 10881 | FishingExpAmplifier | 57 | ItemBonus | 낚시 | 낚시 미구현 |
| P3 | 10951 | FishingLengthManualBenefit | 57 | ItemBonus | 낚시 | 낚시 미구현 |

## 상위 60개 밖(668개)
- 이 세션에는 원본 팩이 없다. 그래서 61위 이하 668개의 ID·이름·행 수·출처는 적지 못했다.
- 감사 문서가 말하는 전체 목록 all_cov.json은 저장소에 없다(찾아본 결과).
- 원본 팩이 있는 세션에서 전체 목록을 만드는 방법(감사 문서와 같은 측정):
  1. 원본 BonusType 표의 모든 행에 대해, Bonus.BonusTypeID로 그 타입을 쓰는 Bonus 행을 모은다.
  2. 그 BonusID를 참조하는 모든 *Bonus 연결 표(ItemBonus, SpellBonus, BuffBonus, ItemEnchantBonus, ChargeEffectBonus, BuffStackBonus, ItemSmeltBonus, IntervalBonus 등)의 행 수를 출처별로 센다.
  3. `scripts/**/*.gd`에 타입 이름이 문자열 리터럴("Name")로 나오지 않고, 숫자 ID로 분기하는 7개(71, 78, 89, 139, 4652, 4922, 7243)에도 들지 않으면 '처리 없음'으로 친다.
  4. 결과를 이 표와 같은 열로 내보내고 같은 규칙으로 P1~P3을 매긴다. 이 문서는 그 결과로 바꾼다.
- 감사 문서의 출처별 합계를 보면, 처리 없는 타입을 쓰는 행의 대부분은 SpellBonus 7,198과 BuffBonus 5,582다. 남은 668개도 스킬·버프 경로가 우선일 가능성이 높다.

## 함께 볼 것
- InvokeOption 쪽 공백(플레이어 버프·카드·컬렉션의 Defence_* 발동)은 BonusType이 아니라 InvokeOptionType 숫자 분기의 문제다. 감사 문서 'InvokeOptionType (정정)' 절을 보라.
- 강화 행의 PierceDamageReductionPercent·PVEPierce·Ignore*Percent는 별도 과제다. 다섯 시스템 사설 팩 갱신으로 ②가 출시 후에 진행한다.

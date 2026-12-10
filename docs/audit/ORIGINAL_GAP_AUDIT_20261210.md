# 원본 대비 전수 감사 (2026-12-10)

- 대상: main `11fa1e96`. 원본 523 테이블은 `pack-63fb1355`의 tables(source.zip, SHA 고정)를 썼다.
- 범위: 코드의 비원본 표시(근사·임시·미확정·fallback·approx·TODO·placeholder·"TWILIGHT 근사/규칙" 등), 하드코딩 상수, 상수를 반환하는 판정, PvP↔PvE 투영, 원본 표·BonusType·InvokeOptionType 연결.
- 방법: 영역 4개(전투 수치 / 드랍·화폐·상점 / 맵·안전지대·스폰 / UI 진입·제작·퀘스트)를 각각 읽기 전용으로 감사했다. 원본 표 연결은 스크립트로 전수 측정했다. 원본은 표·컬럼·타입 이름과 ID·행 수만 인용하고 행 내용은 옮기지 않는다.
- 분류: **(a) 원본대로 고칠 것**(원본 표가 동작을 정의함) / **(b) 사용자 결정 필요**(원본 데이터가 없거나 의도적인 설계) / (c) 무해(주석·표시·렌더링, 개수만 셈).

## 요약

| 영역 | (a) 원본대로 수정 | (b) 사용자 결정 | (c) 무해 |
|---|---|---|---|
| 전투 수치 | 20 | 19 | 약 70줄 |
| 드랍·화폐·상점·사망 | 14 | 21 | 약 190줄 |
| 맵·안전지대·스폰 | 17 | 26 | 약 220줄 |
| UI 진입·제작·퀘스트 | 17 | 14 | 17 |
| **합계** | **68** | **80** | |

### 원본 표 연결(측정)
- 원본 표 1,065개 중 행이 있는 표는 1,015개다. **코드가 읽지 않는 표는 355개(44,672행)**이며 대부분 클라이언트 표시용이다. 게임 규칙에 관련된 미사용 표: `ClassLevelDenominator` 392(레벨 스케일링 → 하드코딩), `MaxBonusByCharacterClass` 462(직업별 상한 → 하드코딩), `ItemAdditionalWeaponTypeBonus` 489(무기 종류별 아이템 보너스, 미구현), `Formula`/`FormulaEntity` 109, `ExchangeSystem*`(아이템 교환 기능 없음), `CompetitionDungeonItemDropView` 4,727 등.
- **BonusType**: 원본 행이 쓰는 1,109개 중 **728개는 코드에 이름도 ID도 없다**. 이 타입들을 쓰는 연결 행은 14,267개다(SpellBonus 7,198 / BuffBonus 5,582 / ItemBonus 1,232 / ChargeEffectBonus 118 …). 이름이 있어도 잘못 적용될 수 있으므로(아래 전투 a-1, a-2) 필요조건일 뿐이다.
- **InvokeOptionType**: 숫자 ID로 분기한다. 플레이어 쪽 처리 타입은 17개이고, 나머지 51개 타입은 플레이어 버프·카드·컬렉션 경로에서 동작하지 않는다.
- 지시받은 표의 컬럼 연결은 대부분 완료돼 있다(TerritoriesVillage 7/7, NpcItemDropView 5/5, ItemCraftView 23/25, MerchantGoods 31/32, SpellClass 58/64 …). **빠진 것은 표가 아니라 값의 의미(타입 처리)와 일부 행 필터다.**

### 영역별 영향 큰 (a) 항목
- **전투**:
  - 관통 감소 무시(PierceDamageReductionPercent, ItemEnchantBonus 1,114행)가 % 대미지 증가로 계산된다. PVE 관통도 같다.
  - 플레이어 스킬이 자기 SpellBonus 무시 플래그(IgnoreDamageReductionCalculation 235 / IgnoreMagicResistance 332)를 읽지 않는다.
  - MR이 마법 대미지를 줄이지 않는다.
  - DG/ER을 DEX로만 계산하고 AC 기반 원본 상수는 미사용이다.
  - 레벨 스케일링과 상한이 하드코딩돼 있다.
  - AfterReduction 배율이 감소 전에 적용된다.
  - 회피 무시가 명중에 더해진다.
  - 스킬 패시브에서 PvP 감소가 PvE에 적용된다.
- **드랍·화폐**:
  - 지갑 5종 밖의 화폐 행 587개는 굴려지지 않는다(코인 드랍 누락과 같은 계열).
  - 퀘스트 조건 드랍 78행이 항상 건너뛰어진다.
  - 원본 판매 목록 밖 아이템도 지어낸 가격으로 NPC 판매가 된다(아데나 무한 공급원).
  - 상점 상품을 이름 키워드로 거른다.
  - 아이템 교환 기능이 없다.
  - 바닥 아이템이 600초에 사라진다(원본 1800).
  - 사망 복구 비용·기간이 원본 상수와 다르다.
- **맵·안전지대**:
  - 아덴 안전지대는 TerritoriesVillage로 이미 수정됐다. 다만 HUD에 "안전 지역"이 표시되지 않는다.
  - 사망 시 재시작 위치가 그 Land의 입구다(원본은 리스타트 마을).
  - 523 몬스터가 전부 선공이다(NpcClass.Tendency 무시).
  - Land 시간 제한이 초기화되지 않는다.
  - 순간이동·귀환이 NoTeleport/CannotEscape를 무시한다.
  - 예약 스폰 팩 1,380개가 스폰되지 않는다.
  - 보스 판별을 이름 라벨로 해서 685 중 92만 보스가 된다.
  - Land 내부 규칙(NoBuffGroup 등)이 적용되지 않는다.
  - 원본에 없는 보스 광폭화가 있다.
- **UI·제작·퀘스트**:
  - 퀘스트 목록이 60행에서 잘린다.
  - QuestType 9종(1,607 퀘스트, 44%)을 열람하거나 수락할 수 없다.
  - 패스·출석 창에 진입점이 없다.
  - 제작 창 카테고리가 원본 Main/Sub/Sub2가 아니라 결과 슬롯 기준이다.
  - 제련 제작 33개가 갈 곳이 없다.
  - CannotReveal 퀘스트가 표시된다.
  - 퀘스트의 ServerLimitSetID를 확인하지 않는다.

### 사용자 결정이 필요한 대표 (b)
- 원본에 드랍 확률과 수량이 없다. NpcItemDropView에는 품목만 있다. 현재 사냥 아데나는 사실상 0이며, 새 저장은 아데나 1억으로 시작한다.
- 몬스터 수와 리스폰 주기는 원본 표에 없다.
- 명중·치명 공식, 몬스터 배율(지시 사항), 스킬 대미지 스케일링, 공개 가이드 기반 스킬 수치 332개.
- 퀘스트 한 번 탭 완료(QuestGoal 4,245행 생략).
- 제작 제한 면제 107개와 타 서버 제작 131개 삭제.
- Formula/FormulaEntity는 타입 정의 표가 없어 해석이 필요하다.
- 원본 메뉴 버튼 31개 중 8개가 진입점이 없다(친구, 랭킹, 낚시, PvP 도감, 우편, 신고, 공성 관리, 토템).

### 사용자 결정 (2026-12-10, 메인 전달)
- **기본 원칙**: 이미 정한 것은 유지한다. 원본 데이터가 없는 값은 현재 값을 유지한다.
- **사냥 아데나**: 원본 아데나(ItemClass 26) 드랍 행이 있는 NPC에 레벨 비례 규칙을 적용한다. 담당: 버그수정 세션. 원본 NpcClass에는 Level 컬럼이 없으므로, 레벨은 NpcSpawnPack의 NpcLevel(스폰 레벨, 게임의 `monster_level`)을 쓴다. 경험치 규칙(2026-11-14)과 같은 값이다.
- **시작 아데나**: 새 저장의 시작 아데나 1억(`world.gd:664`)을 **0**으로 바꾼다.
- **거래소**: NPC 다이아 시장을 유지한다. 원본 교환 시스템(ExchangeSystem*)은 만들지 않는다.
- **메뉴**: 우편을 추가한다. PvP 도감은 AI 유저 대상으로 추가한다. 낚시는 삭제한다. 친구·랭킹·신고·공성 관리·토템은 넣지 않는다. 원본 HUD와 겹치는 TWILIGHT 전용 타일은 제거하고, 몬스터 도감 타일은 꺼 둔다. 담당: UI 콜드 세션.
- **상점 패키지**: "패키지는 다 판매해." 원본 Package 진열 106행 전체를 판매 상태로 보이고 구매할 수 있게 한다. 패키지 탭에는 원본 판매 기간 종료(EffectiveFrom/To)와 KR1 서버 세트 제한을 적용하지 않는다(2026-12-10 사용자 결정). 다른 탭은 원본 규칙을 따른다. 패키지 구성품이 날짜 삭제 표기("-MM/DD 삭제") 때문에 retired로 막히지 않게 하는 처리는 날짜와 무관하게 bake/등록에서 한다. 담당: 원본 전용 세션.
- 위 결정에 해당하는 (b) 행은 결정된 것으로 보고, 나머지 (b)는 기본 원칙(현재 값 유지)을 따른다.

각 절의 표 열은 `file:line | 원본과 다른 점 | 원본 근거 | 영향 | 분류`이다. 수정 배정은 메인이 한다.


---

# 2) 원본 표 연결 전수 (main 11fa1e96, 원본 tables d5192c3c)
측정 방법: scripts/**/*.gd에서 표 이름·컬럼 이름·BonusType/InvokeOptionType 이름이 문자열 리터럴("Name")로 나오는지 확인했다(컬럼은 `.Col` 접근도 포함). 숫자 ID로 분기하는 BonusType 7개(71, 78, 89, 139, 4652, 4922, 7243)는 처리된 것으로 쳤다. **필요조건일 뿐이다**: 이름이 코드에 있어도 잘못 적용될 수 있고(예: 관통 감소 무시를 추가 대미지로 계산), 이름이 없으면 그 타입은 확실히 아무 효과가 없다.
## 표
- 원본 표 1065개 중 행이 있는 표 1015개. 코드가 읽는 표 660개, **읽지 않는 표 355개(행 합계 44,672)**.
- 읽지 않는 표 중 게임 규칙에 관련된 것(행 수): CompetitionDungeonItemDropView 4727, GameClassSpellGroupCostView 1200, SpellNode 1007, InfluenceWarReward 1006, QuestTutorialSequence 516, ItemAdditionalWeaponTypeBonus 489, SymbolBonusView 485, MaxBonusByCharacterClass 462, NpcProductionGenerationOutput 402, ClassLevelDenominator 392, BuffGradeProbabilityBuffClass 285, PassSystemQuestList 272, ChallengeRankReward 201, BattleArenaRewardGroup 176, MiniGameTreasure 118, BuffGradeProbability 114, Formula 109, FormulaEntity 109, LandGroupAttribute 107, HideToolTipBonus 100, NpcProductionCombinationInput 92, SiegeConstantData 88, ClanRaidRankGradeReward 84, RankBonusSetBonus 53
- 나머지는 대부분 클라이언트 표시용(이름 마스킹, 오류 메시지, 스프라이트 애니메이션, 내비게이션, 튜토리얼, 공성·월드 서버 콘텐츠)이다. 전체 목록은 all_cov.json에 있다.
- 지시한 표의 컬럼 연결: TerritoriesVillage 7/7, NpcItemDropView 5/5, GachaCraft 2/2, ItemCraftMainCategory 3/3, ItemCraftSubCategory 2/3(SortOrder 미사용), ItemCraftSub2Category 2/3(SortOrder), ItemCraftView 23/25(CraftDashBoardTypeID, IsPopup), MerchantGoods 31/32(AutoOrderMax), InvokeOption 22/25(ShownInvokerOnly, Target/AttackerEffectSpriteGroupID), SpellClass 58/64(EffectLightRadius, **IsOverlappedDamageReduction**, LearningPriority, IncludeOccupyTarget, IsChangable, AttackerActionTypeID), ItemBonus 4/4, ItemEnchantBonus 5/5, Bonus 5/5. → **표·컬럼 자체는 대부분 읽힌다. 빠진 것은 값의 의미(BonusType·InvokeOptionType 처리)다.**
## BonusType
- BonusType 1,282개 중 원본 행이 실제로 쓰는 타입 1,109개. 코드에 이름이나 ID가 있는 타입 381개, **처리가 없는 타입 728개(이 타입을 쓰는 Bonus 연결 행 14,267)**.
- 출처 표별로 보면 처리 없는 타입을 쓰는 행: SpellBonus 7,198/50,484, BuffBonus 5,582/34,623, ItemBonus 1,232/89,702, ChargeEffectBonus 118/267, BuffStackBonus 70/734, ItemSmeltBonus 40/311, IntervalBonus 10/130, BuffCardExpeditionSynergyBonus 7/7, ItemEnchantBonus 4/16,558, RankBonusSetBonus 4/53, SymbolAbsoluteBonusView 3/46, ItemBookCollectionSlotBonus 1/1,544, ItemIdentityGroupBonus 1/1
- 코드가 읽지 않는 BonusID 출처 표: ItemAdditionalWeaponTypeBonus 489, SymbolBonusView 485, HideToolTipBonus 100, RankBonusSetBonus 53, ExchangeSystemOutput 19, ItemIdentityGroupBonus 1.

### 처리 없는 BonusType 상위 60개 (ID, 이름, 연결 행, 출처별)
| ID | BonusType | 행 | 출처 |
|---|---|---|---|
| 8541 | DecreaseCounterBarrierProbability | 1626 | BuffBonus 1626 |
| 8322 | TargetClassID | 1461 | SpellBonus 1461 |
| 4231 | IncreaseDebuffDuration | 493 | SpellBonus 493 |
| 6333 | IgnoreCannotCastSkill | 461 | SpellBonus 461 |
| 642 | MaxAttackRange | 344 | BuffBonus 344 |
| 8312 | SequenceSpellPlate | 267 | SpellBonus 267 |
| 8181 | IgnoreRemoveSelectedByOverlapBuffInCasterBuff | 258 | SpellBonus 258 |
| 8238 | IncreaseCasterSpellProb | 256 | BuffBonus 256 |
| 933 | CannotUseSiegeZone | 250 | SpellBonus 244, ItemBonus 6 |
| 8972 | DecreaseCasterSpellProb | 240 | BuffBonus 214, ItemBonus 26 |
| 3602 | NpcItemDropProbabilityMultiple | 208 | BuffBonus 208 |
| 2022 | EnchantScrollGroupID | 200 | ItemBonus 200 |
| 6571 | SpellLevelFrom | 195 | SpellBonus 195 |
| 2484 | MPRegenOverWeightProbability | 167 | BuffBonus 162, ItemBonus 5 |
| 7691 | RemoveBuffGroup | 125 | BuffBonus 69, SpellBonus 56 |
| 5924 | BuffClassIDByBuffCoinAmount | 122 | ItemBonus 122 |
| 2092 | SpellPhysicalDamageAdditionHit | 114 | SpellBonus 114 |
| 88 | MagicBonus | 112 | BuffBonus 112 |
| 156 | MPConsume | 110 | BuffBonus 110 |
| 122 | ChainBuffDuration | 105 | BuffBonus 105 |
| 121 | ChainBuffClassID | 104 | BuffBonus 104 |
| 7571 | ShieldID | 90 | BuffBonus 90 |
| 9863 | IgnoreCounterRevengeEvasion | 90 | SpellBonus 84, BuffBonus 6 |
| 7172 | ExperienceAdditionPercentByLand | 88 | BuffBonus 88 |
| 2312 | MaterialClassID | 84 | ItemBonus 84 |
| 10472 | ChangeAttackExceptInvokeID | 79 | SpellBonus 79 |
| 13632 | TargetLimitCountOrder | 76 | SpellBonus 76 |
| 9338 | IgnoreEraseBuffOnCast | 74 | SpellBonus 74 |
| 4051 | IgnoreHPHealDecreasePercent | 72 | SpellBonus 72 |
| 10841 | FishingPower | 69 | ItemBonus 57, BuffBonus 12 |
| 3054 | NoHostile | 69 | SpellBonus 69 |
| 5212 | IgnoreHPHealPenalty | 69 | SpellBonus 69 |
| 4732 | HPRegenOverWeightProbability | 67 | BuffBonus 67 |
| 10861 | FishingCoefficientWeighting | 67 | ItemBonus 56, BuffBonus 11 |
| 6964 | IgnoreCounterBarriorProb | 64 | SpellBonus 64 |
| 12152 | SpellEmptyDamage | 64 | SpellBonus 64 |
| 7111 | SpellRangeByWeapon | 63 | SpellBonus 63 |
| 6081 | RemoveSelectedBySpell | 61 | SpellBonus 61 |
| 57 | LearnSpellClassID | 60 | ItemBonus 60 |
| 6232 | SpellDebuffInterval | 59 | SpellBonus 59 |
| 6974 | IgnoreDodgeProb | 59 | SpellBonus 59 |
| 7481 | DamageScale | 58 | ChargeEffectBonus 58 |
| 3793 | AttackedDarkDamageScale | 57 | BuffBonus 57 |
| 10601 | AutoTargetingIfNoTarget | 57 | ChargeEffectBonus 56, SpellBonus 1 |
| 10851 | FishingWaitTimeDecPercent | 57 | ItemBonus 57 |
| 10881 | FishingExpAmplifier | 57 | ItemBonus 57 |
| 10951 | FishingLengthManualBenefit | 57 | ItemBonus 57 |
| 4473 | IgnoreCannotHealed | 56 | SpellBonus 56 |
| 6252 | SpellDebuffCastFear | 56 | SpellBonus 56 |
| 5753 | IgnoreCannotSpellBuffed | 56 | SpellBonus 56 |
| 6272 | SpellDebuffFearMoveRange | 56 | SpellBonus 56 |
| 221 | IgnoreFarBarrior | 54 | ItemBonus 54 |
| 7901 | HideMovePath | 54 | SpellBonus 54 |
| 12341 | DecreaseCasterSpellBuffGroupProb | 52 | BuffBonus 52 |
| 9883 | BuffCardDeckType | 52 | SpellBonus 33, ItemBonus 19 |
| 7921 | SampleTargetMinCount | 48 | SpellBonus 47, ChargeEffectBonus 1 |
| 8352 | EnchantScrollGroupIDByBlessCode | 46 | ItemBonus 46 |
| 3732 | RequiredEquipSlotID | 44 | BuffBonus 35, SpellBonus 9 |
| 13032 | ElementalPierce | 44 | ItemSmeltBonus 40, ItemBonus 4 |
| 10182 | JudgementCalculateHit | 43 | BuffBonus 43 |

## InvokeOptionType (정정)
- 이름 기준 측정(61/68 타입 미처리)은 **과대 추정**이다. 코드는 InvokeOptionTypeID **숫자**로 분기한다(전투 감사 확인).
- 플레이어 쪽 처리 타입: 1, 2, 3, 4(10으로 처리), 5, 6, 9, 10, 18(성물 1개), 26, 27(가디언), 38, 42, 61, 64, 72. 11(Defence_CounterBarrier)은 NPC 쪽만 처리한다.
- 플레이어 쪽 미처리 타입: 7, 8, 12–17, 19–22, 24, 25, 28–33, 35–37, 39–41, 44–55, 57–60, 62, 63, 65–67, 69, 71, 73, 74.
- 장비 강화 발동은 거의 처리된다(미지원 32행: Attack_Spell 31, Gain_Experience 1).
- **실제 공백은 플레이어 버프·카드·컬렉션 경로(BuffBonus, IntervalBonus)의 발동이다.** 예: Defence_DebuffTimeDecreasePercent 773, Evade_Spell 108, Defence_Spell 73, Defence_AddBonusValue 67, Defence_Reinforce 64, Defence_SpellDamageDecreasePercent 48. 상세는 전투 수치 절.

---

# TWILIGHT combat-number audit vs original 523 tables (checkout origin/main 11fa1e96, read-only)

Scope: scripts/skills, player.gd, monster.gd, equipment523, refine523, honing, growth, titles, collections, cards (stat effects), combinations, equipment_blessing.gd, loot stat projection, plus the damage/defense path in world.gd (and the two helpers it calls from scripts/combat and scripts/crafting).

**Counts:** (a) fix to original = **20** rows | (b) needs user decision = **19** rows | (c) harmless (skipped) = about 70 marker lines: UI/log/description text, `is_zero_approx`/`is_equal_approx`, rendering/VFX approximations, and abstract base-class stubs (`honing/durable_attempt.gd` `_authorize`/`_adopt_payload`, `source_card_operation_presentation.available`, `skill_awakening_partial_effects.play_source`). Of the 503 raw marker hits (근사/추정/approx/fallback/…), everything not listed below is either one of the grouped rows or (c).

How the originals were checked: `ConstantData` constants are cited by **ID** only. BonusType, InvokeOptionType and ClassLevelDenominatorType are cited by type name. No row contents are copied. "Unused" means the table, type or constant name does not appear anywhere in `scripts/`, `data/` or `tools/`.

## (a) Fix to original

| file:line | what differs from original | original basis (table/column/type) | impact | class |
|---|---|---|---|---|
| scripts/loot/current523_native_item_projection.gd:73; world.gd:1691-1696 | `PierceDamageReductionPercent` is projected to `damage_amp_pct`: a damage multiplier applied **before** reduction instead of a reduction-ignore. The same "ignore counted as damage" bug that was already fixed for Ignore*Percent. | BonusType PierceDamageReductionPercent (ItemEnchantBonus 1114 rows, ItemBonus 11, BuffBonus 7, TotemResonance 4, ItemBookCollectionSlotBonus 1); ConstantData 55122, 55474 (pierce scale / ignore control, both unused) | Very high: every enchanted original item with this row gives % damage against all targets, including ones with 0 reduction | a |
| world.gd:1692-1695; cards/collection_runtime.gd:398-401; monsterbook/monsterbook523_runtime.gd:328-331 | `PVEPierceDamageReductionPercent` is treated as a PvE damage-% increase, not as PvE reduction-ignore | BonusType PVEPierceDamageReductionPercent (BuffBonus 49, ItemEnchantBonus 28, ItemBookCollectionSlotBonus 7, ItemSmeltBonus 5, MonsterBookLevelBonus 4, BuffCardCollectionBonus 2) | High: flat % damage against every monster | a |
| ↳ 정정 (2026-12-10, 메인 승인) | 위 행은 (a)가 아닙니다. 원본 문구(BonusType 11124, 'PVE 대미지 증가'; docs/PATCH523_CRAFTING_EQUIPMENT.md v10)를 우선해 **대미지 증가로 유지**하고, 몬스터 대상에만 적용합니다(#1533에서 카드·컬렉션·몬스터북 반영). 강화 행의 '모든 대상' 적용은 ②의 출시 후 강화 행 팩 갱신에서 몬스터 대상만으로 고칩니다. | BonusType PVEPierceDamageReductionPercent 원본 문구 | 해당 없음(정정) | 정정 |
| honing/honing523_service.gd:11-16, 112; world.gd:1647-1649 | The honing epithet's PierceDamageReductionPercent is applied as "+5% damage" on every hit (header says TWILIGHT 근사) | ItemHoningEpithetBonus → BonusType PierceDamageReductionPercent | Medium: a honed mythic weapon gets +5% damage instead of reduction-ignore | a |
| skills/skill_service.gd:1400 | `referenceReductionIgnore` (reduction ignore from a public-reference profile) is **added to damage**, and only for 3 hardcoded classes | BonusType PierceDamageReduction / Pierce{Melee,Range,Magic}DamageReduction; the correct path already exists (`world._damage_reduction_ignore` → `status.damage_after_reduction`) | Medium: flat extra damage even against targets with 0 reduction | a |
| crafting/patch523_equipment_combat.gd:219-230 → world.gd:1645; data/crafting/patch523_enhancement_policy.json:91-93 | The fear-conditional flat reduction-ignore goes to the consumer `existing_flat_damage_projection`, i.e. it is added as flat damage | Original fear-conditional Pierce*DamageReduction row (field `source_fear_flat_reduction_ignore`) | Low-medium: extra damage against feared targets | a |
| world.gd:14148, 14154; data/skills/source_approx523.json receivers PierceMeleeEvasion/PierceRangeEvasion; data/growth/symbol_combat_policy.json provenance | Evasion-ignore (PierceMeleeEvasion, PierceRangeEvasion, `*_evasion_ignore` from equipment, growth, item buffs and skills) is **added to accuracy** (worth 0.7%/pt) instead of lowering the target's DG/ER (1%/pt). Card collections do it the correct way (`collection_runtime.avoidance_after_pierce`), so the code is also inconsistent. | BonusType PierceMeleeEvasion / PierceRangeEvasion (also 140 ItemAdditionalWeaponTypeBonus rows) | Medium: hit chance is wrong, and the ignore applies even against 0-evasion targets | a |
| skills/skill_service.gd:1443-1459; data/skills/source_approx523.json invokes.types; cards/relic_spell_invoke.gd:5,7 | `Attack_DamageScaleAfterReduction` and `Attack_ConditionDamageScaleAfterReduction` are handled exactly like `Attack_DamageScale`: the multiplier is applied in `outgoing_damage`, i.e. **before** `target_damage` reduction | InvokeOptionType 4 / 18 (the "AfterReduction" in the type name); 37 + 4 InvokeOption rows | Medium: the multiplier gets shrunk by target reduction, and flat reduction is applied once to an already-scaled hit | a |
| data/skills/source_approx523.json receivers `PVPDamageReduction` → `pveDamageReduction` (consumed at skill_service.gd:1659) | PvP damage reduction on approximated skill passives is still projected onto PvE (the note says "사용자 결정 2026-11-16"). This contradicts the 2026-12-07/12-10 PvP-only rule that was applied everywhere else. | BonusType PVPDamageReduction | Medium: monsters' hits are reduced by PvP-only values | a |
| data/skills/source_approx523.json receivers MeleeDamageReductionPercent / DamageReductionPercent → `receivedReductionPct`; skill_service.gd:1652-1653 | The melee-only % reduction is applied to **all** incoming kinds (ranged and magic too). The general and PVE % are summed into one bucket with an 80% cap. | BonusType MeleeDamageReductionPercent (typed), DamageReductionPercent, PVEDamageReductionPercent | Medium: magic and ranged hits are reduced by melee-only passives | a |
| skills/skill_service.gd:1074-1100, 1396-1424; skills/player_skills523.gd:1280-1338 | Player SpellClass skills never read their own `IgnoreDamageReductionCalculation`, `IgnoreCalculateReductionPercent` or `IgnoreMagicResistance` SpellBonus rows. Only the equipment and option spell executors do (native_option_combat, set_invoke, patch523_equipment_spells). | SpellBonus BonusType IgnoreDamageReductionCalculation (235 rows), IgnoreMagicResistance (332), IgnoreCalculateReductionPercent (19) | High for casters: the affected skills still miss on MR and are still reduced | a |
| skills/player_skills523.gd:258-285 (approx invokes), 534; growth/guardian_combat.gd:74-116; cards/native_option_combat.gd:129-154; crafting/patch523_enchantment_projection.gd:122,143; progression/totem_combat.gd:94,159; loot/current523_weapon_invokes.gd | **InvokeOption dispatch check (coordinator request).** Dispatch is by numeric InvokeOptionTypeID, not by name. Player-side handlers exist only for types 1, 2, 3, 5, 6, 9, 10, 4 (as 10), 18 (one relic), 26, 27 (guardian), 38, 42, 61, 64 and 72. Type 11 (Defence_CounterBarrier) is handled only on the **NPC** side (monsters/patch523_npc_extensions.gd:291); the player's counter barrier is a public-reference "counter" profile, not the table. Not dispatched anywhere for the player: 7, 8, 12-17, 19-22, 24, 25, 28-33, 35-37, 39-41, 44-55, 57-60, 62, 63, 65-67, 69, 71, 73, 74. On the approximated passive path every type not in source_approx523.json is listed as "ignored". Equipment enchant invokes are mostly covered (data/equipment/original_invoke_unsupported523.json leaves 31 Attack_Spell rows and 1 Gain_Experience row). | InvokeOptionType 1-74; player containers: BuffBonus (e.g. Defence_DebuffTimeDecreasePercent 773, Defence_Spell 73, Defence_Reinforce 64, Evade_Spell 108, Defence_AddBonusValue 67, Defence_SpellDamageDecreasePercent 48, Attack_ReinforceNormalAttack 18, ElementalArrow 20, Attack_Reinforce 15, IllusionCounterEvasion 14, Die_TriggerSpell 10), IntervalBonus (Defence_Spell 34, Defence_DebuffTimeDecreasePercent 17, Defence_PoisonDamage 12, Defence_CounterBarrier 8), ItemBonus (Defence_DebuffTimeDecreasePercent 3), DominationStoneSetBonus (Die_TriggerSpell 2) | High: most defensive procs on skills, cards and collections are inert | a |
| world.gd:14460-14495 (`_effective_ac/_effective_dg/_effective_er`) | DG = (DEX-10)/4 and ER = (DEX-10)/2 from DEX steps only, plus record fields; AC gets a DEX/3 bonus. The original derives melee/range evasion from armor class with an inflection point, under/over-AC denominators, a cap, and a range-hit penalty. | ConstantData 54533, 54543, 54553, 54563, 54573, 54583, 54593, 54603, 54613, 54623 (all unused); ClassLevelDenominatorType EvasionRate, ArmorClass | High: the player's avoidance curve is not original | a |
| world.gd:3098-3102, 14511-14521; combat/physical_resolution.gd:10-12 | MR = 10 + level + 2·WIS (TWILIGHT). MR only changes magic **hit chance** and never lowers magic damage. | ConstantData 53461, 52353 (MR damage-decrease constants, unused); ClassLevelDenominatorType BaseMagicResist, MagicResist | High: magic damage both ways (player↔monster) | a |
| world.gd:14144-14160, 14192-14205, 14460, 14700-14720; (coordinator table list) | Level terms are hardcoded: +1 accuracy per level, +10 melee / +5 ranged base hit, crit base 2, HP from CON·10. The per-class level denominators are never read. | ClassLevelDenominator (392 rows, 15 classes; unused), ClassLevelDenominatorType MeleeDamage, MeleeHit, MeleeCritical, RangeDamage, RangeHit, RangeCritical, MagicDamage, MagicHit, MagicCritical, ArmorClass, MaxHP, MaxMP, BaseClassHP/MP, HPRegen/MPRegen, PierceMagicShieldPercent | High: every class's level scaling | a |
| world.gd:14205 (crit clamp 0-50), 14431 (crit-resist clamp 50), 16125/16131 and 14598 (% reduction cap 90), skill_service.gd:1653 (80%), monster.gd:477-481 | Hardcoded per-stat caps. The original has class-specific maxima per bonus type. | MaxBonusByCharacterClass (462 rows; unused): MeleeCritical, RangeCritical, MagicCritical, DamageReduction, MeleeHit/RangeHit/MagicHit, MeleeEvasion/RangeEvasion, MagicResist, AttackSpeedBonus, CastSpeedBonus, Pierce*DamageReduction, PVP*, SpellPower, SpecialResistance … (41 types × 11 classes) | Medium-high: caps are too low or too high per class. Critical caps now read the original Melee/Range/MagicCritical rows (#1554). 뇌신·마검사 상한 50 유지(원본 행 없음, 2026-12-10 사용자 결정) | a |
| (no consumer; coordinator table list) | Item bonuses that depend on the equipped weapon type are not implemented at all | ItemAdditionalWeaponTypeBonus (489 rows, 17 ItemClass, BonusIDs: PierceMeleeEvasion 100, MeleeDamage 100, HitSpecialResistance 92, Strength 40, PierceRangeEvasion 40, RangeDamage 40, Dexterity 24, …) | Medium: those 17 items miss most of their stats | a |
| titles/title_runtime523.gd:147-156 + data/titles/local_policy523.json:10-13; cards/collection_policy.gd:3 + collection_runtime.gd:419-431; crafting/patch523_final_blow.gd | Weapon block and final blow have **two different local models**: titles leave 50% damage on a block and use a 2.0× final blow; collections use 100% block and a 1.5× final blow. Both ignore the original constants. | ConstantData 52843 (weapon-block divider), 53021 (final-blow base scale); BonusType WeaponBlock, FinalBlowProbability, FinalBlowAdditionalScale, FinalBlowAdditionalDmg, FinalBlowResistance | Medium: the result depends on which source granted the chance | a |
| equipment_blessing.gd:19-28, 82-89 | When a record has no `patch523_blessing_bonus`, the blessing bonus comes from a hardcoded per-grade table (+1/+3/+6 damage, AC, HP…), not from the original. The success % placeholder (l.15-18) is used only when the pack is absent. | ItemBlessBonus / ItemBlessCode (BlessSuccessRate for rates) | Low-medium: affects only records not projected from the pack | a |
| monster.gd:1894-1898 | `hit_armor_class()` clamps a native NPC's AC to ≤ 0, so positive original AC (worse armor) is read as 0 | NpcClass.AC (715 rows > 0) | Low-medium: those NPCs are harder to hit than in the original | a |
| scripts/combat/physical_resolution.gd; world.gd:14591-14602, 16117-16132 | Unused original constants that change the reduction step: a below-zero % reduction fix rate, PC-target reduction, holy-vs-undead weakness, resistance maxima | ConstantData 53743, 52241, 53954, 51871, 55752 | Low-medium (interpretation is needed per constant, but the values exist) | a |

## (b) Needs user decision (no original data, or deliberate design)

| file:line | what differs from original | original basis (table/column/type) | impact | class |
|---|---|---|---|---|
| world.gd:4959-4980 | Monster hit chance ×3 (normal) / ×5 (boss), capped at 95%. Monster raw damage ×2 (user directives 2026-12-07 and 12-08). | none (balance override on top of NpcClass/NpcAttack) | Very high: all incoming combat | b |
| combat/physical_resolution.gd:5-12; world.gd:4919, 13988-13997 | The hit formula `75 + 0.7·(acc − |AC|) − avoidance`, clamped to 5-95%, is TWILIGHT's own (file header says "TWILIGHT's existing formulas"). The original pieces exist (row a: DG/ER constants) but no full hit formula is extracted. | ConstantData DG/ER constants; Formula (opaque) | Very high | b |
| world.gd:14192-14205, 14433-14456; monster.gd:477-481 | Crit rate = 2 + (stat−16)/5, crit chance = rate − resistance, crit damage = ×1.5 of the whole hit; NPC default crit 5 | BonusType CriticalWeaponDamageMultiplier (1 BuffBonus row) suggests a weapon-based crit; no formula table | High | b |
| world.gd:14138-14160, 14219-14400, 14700-14720 | All STR/DEX/INT/CON/WIS step bonuses (damage /2, hit 1:1, status +5 base and /3, magic damage 5+INT/2, SP base/divisor from runtime_defaults, HP CON·10) are hardcoded | BonusType StatFormular / StatFormulaBonusGroupID point to **Formula / FormulaEntity** (109 rows; FormulaTypeID has no definition table, arguments are opaque parameters; unused) | High | b |
| world.gd:14404-14411; skills/status_service.gd:166-199; data/skills/status_rules.json ("CUSTOM_BALANCE"); data/equipment523/policy.json:59-61 | Two different status-chance formulas (`50 + acc − res + 0.5·Δlevel` vs `base 0.6 × (1 − res%)`), a stunHit cap of 0.20, and boss chance/duration ×0.35 (×0.35 again for equipment debuffs) | BonusType HitSpecialResistance / SpecialResistance (values original, formula absent) | High: CC on bosses and monsters | b |
| world.gd:16125-16131, 14598; skill_service.gd:1653, 1664; growth/half_elixir_runtime.gd:336; growth/symbol_combat.gd:41; collection_runtime.gd:391-393; elemental_rules.gd:11-16 | % reduction caps of 90%, 80% and 80% (physicalResistance); elemental resistance clamped to −80..85%, bonus to −90..300%; amplification cap 300% (world.gd:1695) | MaxBonusByCharacterClass covers some caps (see a); the rest have no data | Medium | b |
| skills/skill_service.gd:1079-1090; player_skills523.gd:1333-1338 | Skill damage = original base + dice only. It never scales with SP, INT or weapon damage. Default power is 20 when there is no row. `equipment_level_damage_percent` defaults to 2%/level. | SpellBonus SpellDamageBase/Dice (used); AdditionalSpellDamageStatScale (6 rows, unused); no full spell formula | High for skill classes | b |
| data/skills/reference_profiles523.json (332 `lmref_*` profiles); skills/reference_profiles523.gd:14; player_skills523.gd:232, 1437-1440, 1667; skill_service.gd:1070; world.gd:1640-1641 | Skill numbers taken from public guide pages (status_chance, debuffs, reach, ignore…). PC-only target kinds are allowed against NPCs (`PVP_TARGET_TO_NPC`, `OFFLINE_PLAYER_TARGET_TO_NPC`). Class-gated stats (ranged pierce only for 요정, vs-stunned only for 기사). Where a SpellClass is bound, this should become (a). | SpellClass / SpellBonus / BuffBonus where bound; TargetKind 52 | High: many skills | b |
| data/skills/source_approx523.json rules + invokes; player_skills523.gd:177-215, 294-300, 464-600; skill_service.gd:1550-1570; estimated_nodes523.gd | Interpretation rules for passives with no execution contract: CharacterLevel threshold rows, toggles always on, `Attack_DamageScale` Param1 < 1 read as 1 + x, the Evade_IncreaseHPByStrOrInt formula, AttackedMeleeDamageScale used as a single "taken" multiplier for all kinds, and 8 locally-designed composite skills | BuffBonus / InvokeOption values original; semantics absent | Medium-high | b |
| cards/collection_policy.gd:3-18; collection_runtime.gd:390-524; growth/symbol_combat.gd:11-40 + data/growth/symbol_combat_policy.json | "Estimates" on by default: 1 damage per Death point, 1 heal per Life point, magic-penetration / physical-magic-defense / reduction-efficiency factors of 1.0, NPC ignore % by boss kind, a 1 s damage-damp window, a ranged-burst hit threshold | BonusType Lfe/Dth-related, DamageDampOption, PierceMagicResist … (values original, formula absent); ConstantData has death/life maxima only | Medium | b |
| cards/halphas_combat_adapter.gd:26 | The Halphas "dark" status halves hit chance (×0.5 default) | none | Low-medium | b |
| monster.gd:454-495 | Monster defaults when a record lacks fields: accuracy = level + 10 + atk·0.25, MR = 10 + level + def, crit 5, status resistance 5 + level/10, AC from level/def | NpcClass Str/Dex/Int/AC/MR, NpcAttribute, NpcSpecialResistance (no accuracy formula in tables) | Medium (native NPCs mostly supply AC/MR) | b |
| loot/item_invoke_replacement523.gd:2-12 | Mythic-weapon invoke slots are drawn once at acquisition, with no redraw (draw timing and cost are not in the tables) | ItemInvokeReplacement / EntityView / Bonus | Low | b |
| honing/honing523_service.gd:11-14 | +10 and higher uses the +9 probability row; failure keeps the weapon | ItemHoningProbability (rows end at 9) | Low | b |
| refine523/bless_refine523_rules.gd:15-21, 65, 129, 144-328; refine523/bless_refine523_service.gd:271-354 | Linear probability between Min/Max amounts, 0 exponent below safe, helper-safe reading, special input slot, advanced dissolve (all 근사) | RefineInput / RefineOutput / BlessPowder* (endpoints original, interpolation absent) | Low (crafting odds) | b |
| equipment523/set_effects.gd:436, data/equipment523/policy.json:65-72 | Set drain = 1 HP/MP per point; highest HP-interval stage chosen; cast-delay divisor 1000 | ItemSetBonus AttackDrain*, IntervalBonus | Low | b |
| titles/title_runtime523.gd:290-335; title_view523.gd:93,120-121 | Title donation and quest success rates are self-defined ("원본 확률 미확정") | Appellation*/SubTitleDonationProbability (denominator not defined) | Low (not damage) | b |
| (no consumer; coordinator table list) | Rank bonus sets are not implemented (no ranking server offline) | RankBonusSetBonus (53 rows) | Low | b |
| world.gd:4973-4980 note + `monster_damage_scale` | Fixtures pin the monster damage scale to 1.0 while the game always uses 2.0, so the tests do not exercise shipped numbers | n/a | Low (test validity) | b |

Notes for the coordinator:
- **Formula / FormulaEntity:** FormulaTypeID has no type table, and its IDs collide with BonusType IDs that have unrelated meanings. The arguments are numeric parameters only. Constants 54712, 55368 and others reference FormulaIDs. These formulas cannot be implemented without the server-side formula semantics, so they are (b).
- **The "61 of 68 InvokeOptionType names never appear in code" figure is misleading.** Most dispatch is numeric, and `data/cards/base508_option_extensions.json` mentions every name, but that file is only data and has no dispatcher. The real coverage is the type list in the InvokeOption row of section (a).

---

# Audit: drops & currency, shops, exchange, gacha (repo checkout 11fa1e96, read-only)

Area: `scripts/loot/` (drop/reward/currency/stack parts only), `scripts/loot_drop.gd`, `scripts/shop/`, `scripts/exchange/`, `scripts/death/`, `scripts/ainhasad_service.gd`, `scripts/card_draw_fusion.gd`, `scripts/card_pack_items.gd`, `scripts/crafting/patch523_gacha_craft.gd`, and the drop/currency parts of `scripts/monster.gd` and `scripts/world.gd`.
Original basis: `/home/user/packwork/tables_x/content/*.json`. Only table/column names, IDs and counts are quoted here.

## Counts

| class | count |
|---|---|
| (a) fix to original: the original table defines it | **14** |
| (b) needs a user decision: the original tables have no value, or an earlier user decision overrides the original | **21** |
| (c) harmless, comment-only, or code that never runs | **~190** marker hits (of the 225 hits from the marker grep in this scope) plus the 6 items in the last section |

Key fact for this area: `NpcItemDropView` (46,854 rows, 4,848 NPCs) has only the columns `ID, NpcClassID, ItemClassID, Bless, RequiredQuestID`. It records **which items each NPC can drop. It has no drop chance and no quantity.** So every drop chance and every drop amount in the game comes from TWILIGHT code. These are class (b), but several of them have a large effect.

## (a) Fix to original

| file:line | what differs from original | original basis (table/column) | impact | class |
|---|---|---|---|---|
| scripts/loot/patch523_monster_drops.gd:1333 (`resolve`: `if int(row.RequiredQuestID) != 0 ... continue`), scripts/loot_drop.gd:346-363 (accepts `quest_eligibility` and never passes it on), scripts/world.gd:4886 (passes meta `base508_drop_quest_eligibility`) | Every drop row that has a quest condition is **always skipped**, even while that quest is active. The skip never changes. | NpcItemDropView.RequiredQuestID: 78 rows | Quest-item drops never happen, so those quests cannot be finished by hunting | a |
| scripts/loot/patch523_monster_drops.gd:906-917 (`current_native_stack_consumer_pending`), :1315-1321 (`currency_identity_name`: only IDs 26/3242/3252/3631/246058) | Drop rows are silently dropped when their item has no "stack consumer" in the game. Currency rows outside those 5 IDs (for example ItemClass 195371 and 7049, and event currencies) do not drop unless the stack supplier accepts them. | NpcItemDropView + ItemClass.CategoryID (Currency). 587 currency rows fall outside the 5 IDs. The total of rows with other item types needs a runtime count. | Many original drop rows are silently never rolled. This is the same kind of bug as the earlier "coin drops missing" one. | a |
| scripts/loot/patch523_monster_drops.gd:1342-1344 | Rows with `Bless` 0 are rejected as unsupported. Rows with Bless 2/3 on items that are not native stack items are also rejected. | NpcItemDropView.Bless (344 rows have Bless=0), ItemBlessCode | Missing drop variants | a |
| scripts/world.gd:4903-4906 with scripts/ainhasad_service.gd:103-106 (`protected_drops`) | At Einasad stage 0, equipment is dropped from the loot when its **name** lacks the engraved-item keyword. The original rule is about tradability. | EinasadBenefit (BenefitType 22 GetItem) + ItemClass.IsTradable / IsPersonalTradable | Wrong items are kept or dropped when the blessing gauge is empty | a |
| scripts/shop/source523_shop_runtime.gd:1146-1147 | MerchantGoods sell rows with any of `LimitStartTime/LimitEndTime/LimitStartHour/LimitEndHour` ≠ 0 are refused ("시간 조건 해석 필요"). | MerchantGoods.LimitStartTime/EndTime/StartHour/EndHour: 36 sell rows | Time-limited NPC goods can never be bought | a |
| scripts/shop/source523_shop_runtime.gd:1217 + source523_npc_definitions.gd:169 (`equipment_mode:"normal_zero_only"`), :1229 (blessed/cursed consumable stacks refused) | Blessed and cursed rows sold by NPCs are refused. | MerchantGoods.ItemBlessCodeID 2/3: 41 sell rows (25 + 16) | Blessed/cursed shop goods are missing | a |
| scripts/shop/source523_shop_runtime.gd:1225 | NPC goods are refused by an **item-name keyword check** (period/delete/event words) unless they go through the native supplier. | ItemClass lifetime/TestItem columns (StartTime/EndTime/DeleteTime via ItemData). 1,077 of 2,988 sell rows contain these words (upper bound). | Possibly hundreds of valid shop rows hidden | a |
| scripts/world.gd:7411-7450 (`_sell_shop_item`) → scripts/warehouse/inventory_automation.gd:180 → scripts/shop/local_buyback.gd:43 + scripts/shop/buyback_rates.gd:5 (`GRADE_BUYBACK` 40…80,000); scripts/warehouse/inventory_source523.gd:332; scripts/ui/inventory_automation_settings.gd:245 | Items that are **not on the original BuyList** can still be sold to an NPC. The price comes from an invented per-grade table (+10% per enchant level). Automatic selling uses the same fallback. | MerchantGoods DialogActionTypeID=2 (BuyList, 1,340 rows) × ItemClass.Cost × Percentage. Items not listed are not sellable. | An unlimited adena source the original does not have; the economy is inflated | a |
| scripts/card_draw_fusion.gd:23-24, 318-326 (PITY_GRADES/PITY_LIMIT path when `original_points` is false) | A failed fusion builds up local pity. At 20 failures it grants a **random target-grade card**. | BuffCardRuleMergeView.RewardFailPoint / OnFailReward / FailRewardPurchaseID (decks 1/2/98, grades 3-5) | Wrong fail reward whenever the original-points lane is not active | a |
| scripts/card_draw_fusion.gd:299 (only FUSION_WEIGHTS is used) | `MysterySuccessProbability` is never read. A mystery fusion succeeds at the plain SuccessProbability. | BuffCardRuleMergeView.MysterySuccessProbability (non-zero in 15 rows) | Mystery-card fusion odds are wrong (if that path exists) | a |
| (no script) | The original exchange system is not wired: **no script references it**. | ExchangeSystemRule (6), ExchangeSystemInput (4), ExchangeSystemOutput (19, with Probability/IsGuaranteed), ExchangeSystemConstant (6), ExchangeSystemInputBonus* | An item-exchange feature is missing completely | a |
| scripts/loot/ground_loot_manager.gd:14 (`LIFETIME 600.0`) | Ground items disappear after 600 s. | ConstantData LandDropItemCheckNeglectTime=1800, LandDropItemCheckPeriod=600 | Drops vanish 3× sooner than the original | a |
| scripts/death/runtime.gd:396 (`adena_per_gem` 1000 from data/config/death523_policy.json), :392 (`item_recovery_adena` 10000 flat), source_rules.gd:221 | Item-loss restoration uses a flat 10,000 adena and a local 1000 adena:1 diamond rate. | Experience.RewardRestorationCost (per level, e.g. Lv30 1,384 … Lv90 504,657); ConstantData RestorationCostRefValue=24 (semantics unverified) | Wrong death-recovery cost at every level. This is (a) only if RewardRestorationCost is confirmed to be the item-recovery cost. | a |
| scripts/death/runtime.gd:384,397 (24 h, then +1 diamond/hour) | The restoration time limit and extension come from the local policy. | ConstantData RestorationLimitTime=1440, RestorationLimitTimeExtend=4320 (min). Neither is read. | The extension window and cost differ | a |

## (b) Needs user decision

| file:line | what differs from original | original basis (table/column) | impact | class |
|---|---|---|---|---|
| scripts/loot_drop.gd:423-430, scripts/loot/patch523_monster_drops.gd:1361,1539 (`quantity_policy:"host_one"`, `"quantity":1`), scripts/monster.gd:515 (`gold_reward = record.gold`, 0 for source NPCs) | **Adena from monsters**: source NPCs give 0 adena on kill. Adena (ItemClass 26) drops only from the single "currency" roll (28% field / 65% boss), always **quantity 1**. Adena also shares one uniform pick with the coins. The Einasad/equipment/growth adena multipliers in world.gd:4413-4422 multiply `gold_reward` = 0, so they do nothing for source NPCs. | NpcItemDropView lists ItemClass 26 for 2,335 NPCs (2,477 rows). On 1,216 of those NPCs adena shares the slot with another currency. There is no amount column anywhere (EinasadBenefit Adena %, NpcClass has no gold field). | **Highest economy impact**: hunting yields almost no adena | b |
| scripts/loot_drop.gd:9-30 (`BOSS_/NORMAL_EQUIPMENT_RATES`, potion 45/90%, material 28/65%), :18-23 (3 boss gear rolls, 4 passes, max 10 items) | All drop chances are hardcoded. Several are user decisions dated 2026-12-07. | NpcItemDropView has no chance column | Drop feel overall | b |
| scripts/loot/patch523_monster_drops.gd:951-976 (`item_kind`, RARE_MATERIAL_GRADES, `특수`→`희귀` alias) | Source consumables and graded materials are routed through the gear-grade roll (0.1% at the common grade). This covers the most frequent original drop rows, the enchant scrolls (ItemClass IDs at the top of the per-item drop-row count). | NpcItemDropView (≈4,930 rows for the two basic enchant scrolls) | Enchant scrolls and recipe books become very rare | b |
| scripts/loot/patch523_monster_drops.gd:1524-1528 (`pick`: uniform over items, then uniform over bless variants) | A blessed or cursed variant is exactly as likely as the normal variant of the same item. | NpcItemDropView.Bless 2/3: 2,986 rows | Blessed and cursed drops are over-represented | b |
| scripts/loot/patch523_monster_drops.gd:168-187 + current523_source_spawns STATIONARY_BOSSES (63981→64802) | One boss rolls another NpcClass's drop rows. | NpcItemDropView has no rows for NPC 63981 | 1 boss | b |
| scripts/titles/title_runtime523.gd:63 (`powder_drop_percent` 10) | A powder drop at a local 10% chance | no table | 1 drop type | b |
| scripts/loot/current523_native_stack.gd:2533 (`patch523_reward_bag_draw_count` default 1), :3084 (mystery card = equal draw), :2507 (possession limits), :2728 (reusable bag) | Box/lucky-bag rules: draw count, equal draw for mystery cards, and possession limits are local rules. | LuckyBagClass (only AbleMultiple), LuckyBagEntityView.Probability; no draw count | Box contents | b |
| scripts/card_pack_items.gd:7-14 + scripts/card_draw_fusion.gd:10 (`DRAW_WEIGHTS` 9359/550/90/1), world.gd:5598-5612 | Six invented draw-ticket items with invented grade weights are still usable from saves. | GotChaEntityView.Probability (14,447 rows) is the original draw pool; these tickets have no ItemClass row | Legacy gacha with non-original odds | b |
| scripts/shop/source523_inventory_tickets.gd:17-18 (MAX_MARKET_DRAWS 110), :281 and source523_cash_packages.gd:178-186 (extra skill cards inserted into the original GotCha pools), :273-285 (+1 bonus card per 10-card pack) | Changes to the original gacha pools and counts (user decisions 2026-11-29, 523.1260) | GotChaEntityView.Probability/GotChaClassID, MarketProduct.Amount | Gacha odds and counts differ from the original | b |
| scripts/crafting/patch523_gacha_craft.gd:25-44,137-141 | Recipe-book craft: falls back to class 1 rows when no rows exist for the player's class; the ChangeCost reroll list is not modelled; ItemBlessCode 0 is given as 1; the BoundItemProbability reading is weakly sourced. | GachaCraft.ChangeCost, GachaCraftOutput.ClassID / BoundItemProbability (541 rows >0), GachaCraftBoundItem | Odds for unusual classes; reroll feature missing | b |
| scripts/exchange/trade523_market.gd:1-50, 283-292, 576, 727-737 | The exchange is an invented NPC-stocked market. Prices are estimated (`HIGH_GRADE_MULTIPLIERS`, `DEFAULT_ESTIMATED_UNIT`, data/exchange/frozen_reference_units.json), blessed scrolls cost a fixed 100 diamonds, and stock restocks daily. | The original exchange is player-to-player; there is no price table (ItemTradeMarketPolicyValue only) | Lets players buy any item for diamonds | b |
| scripts/shop/source523_shop_runtime.gd:1127-1131 (LimitServerCount→personal), :1133-1135 (LimitBuffCardID = card owned), :1026 (`siege_running` always false), :1036-1038 + :1137-1141 (clan merchant ignores clan columns), :994 (71 merchants without NPC not sold), :1095-1111 (class filter at general store) | Local readings of MerchantGoods conditions (mostly earlier user decisions) | MerchantGoods.LimitServerCount (184), LimitBuffCardID (79), AvailableSiegeTime/LimitNotInSiegeTime (647), Clan* columns (685) | Wider availability than the original | b |
| scripts/shop/source523_shop_runtime.gd:585, 633-635, 705 | Purchases are refused within 48 h of a sale-window edge (timezone not settled), when the reset hour of a limit unit is unknown, or when more than one currency source applies. | DateTimes_Korean, MarketRestriction*, CurrencyKey | Some cash/market goods cannot be bought | b |
| scripts/shop/source523_shop_runtime.gd:788-801 (all cash offers converted) and source523_shop_economy.gd:20-37 (Cost×Percentage/100, ceil, tax 0) | Real-money offers are sold for in-game currency; the NPC final price rounding and tax are local. | MarketPurchase / ItemClass.Cost / MerchantGoods.Percentage | Economy (user decision 2026-12-09) | b |
| scripts/ainhasad_service.gd:7-9 (EXP_PER_BLESSING_POINT 42000, regen 120 s, cap 200), :25-32 + 115-132 (daily ExtraRecharge, EinasadReduction as %), :40-58 (charge multiplier fallback) | The blessing consumption rate and regeneration are invented. EinasadVariable rows 4 (120), 133 (200) and 82 (59142) are unnamed and could be the originals. | EinasadVariable (unnamed types), LevelEinasadBlessRecharge.ExtraRecharge, Experience.EinasadReduction | How fast the blessing runs out, which sets the adena/exp multipliers | b |
| scripts/ainhasad_service.gd:14 (DRAGON_ORB_PRICE 1,000,000) + world.gd:7326,7478 + shop_catalog.gd:8-9 (GOODS empty) + source523_shop_runtime.gd:744,1220 | The monthly protection-orb purchase is a dead end. The legacy shop has no goods, and the 523 shop refuses the item with "use the existing dedicated shop". | The orb item IDs have Cost 0 and no MerchantGoods row | The feature cannot be reached | b |
| scripts/world.gd:664 (`var gold: int = 100000000 # Playtest-only starting funds`) | A new save starts with 100,000,000 adena **in every build**. Only `_grant_playtest_aden` (5586) is gated by a playtest flag. | The original new-character adena is 0 / starter kit | The economy is broken from the start in release builds | b |
| scripts/monster.gd:515 (non-source actors `maxi(10, HP/3)`) | Legacy non-source actors get an invented adena reward. | — | Only for any remaining legacy actors | b |
| scripts/death/runtime.gd:100,321 (free recovery fixed at 2/day) | Free restorations per day | Experience.FreeRestorationCount = 3 for Lv1-69, 2 for Lv70+ (policy file says "user fixed at 2") | One free recovery is missing for Lv30-69 | b |
| scripts/death/source_rules.gd:210-216 (`fallback_loss_percent` 5% for Lv97+ placeholder rows) | Death EXP loss above Lv96 | Experience.ExperienceLossOnDie (placeholder values at Lv97+) | High-level death loss | b |
| scripts/death/runtime.gd:234 + policy `item_loss_percent` 5.0, `death_stat_*` | The item-loss chance comes from the policy file. It equals 5 today, while Experience.DropRate is only used as a 0/non-0 gate. | Experience.DropRate (5 at Lv31+, 0 at Lv1-30); ConstantData MaxDeathAttribute=50 | Values agree now, but they will drift if the table changes | b |

## (c) Harmless or comment-only (counted, not listed in full)

- About 190 marker hits are rendering fallbacks, save-safety messages ("미확정" save-state problems in current523_native_stack.gd and source523_ground_acquisition.gd), the `fallback` dialog name in source523_cash_select.gd, a deterministic id fallback (card_draw_fusion.gd:58), the UI text that labels rates as TWILIGHT rules (patch523_monster_drops.gd:1577), and the `approx_*` field names in trade523_market.gd.
- scripts/loot/currency_drops.gd:69-98 `roll()` has **no caller**. Its diamond drop of 1-10 on every non-Aden map is code that never runs. `ensure_items` still adds local currency records.
- scripts/loot_drop.gd:57-123,139-343 (the L1J, coverage and crafting tables and the name-based potion fallback) never run; roll_detailed returns [] for monsters that are not source NPCs.
- scripts/card_draw_fusion.gd:15-22: FUSION_WEIGHTS and FUSION_MATERIALS are hardcoded but match BuffCardRuleMergeView (decks 1/2/98) SuccessProbability/100 and SourceAmount.
- scripts/ainhasad_service.gd:60-77 `charge_amount`: hardcoded 30/50/100/500/1500, which match Bonus type EinasadBlessAbsolute / EinasadVariable#42 (6000).
- scripts/loot/native_stack_merge.gd:32 `APPROX_MAX_STACK` 9999: no 523 row lacks MaxStackAmount.
- Unused tables with no gameplay owner in this area: CompetitionDungeonItemDropView (4,727 rows; no competition dungeon), MarketBatchCurrency (2). ItemDropBySpecialDungeonView is used only for the "where to get it" display.

---

# Audit: maps, safe zones, world and spawn rules (맵·안전지대)

Repo: /home/user/twl-audit @ 11fa1e96 (origin/main), read-only. Original tables: /home/user/packwork/tables_x/content/ (523 JSON).
Only table/column names, IDs and counts from the original tables are quoted here.

## Counts
- **(a) fix to original: 17 groups**
- **(b) needs user decision: 26 groups** (5 of these already have a recorded user decision; they are listed so the decision can be confirmed)
- **(c) harmless / comment-only / rendering / other-area: ~220 marker lines** (of the 275 marker hits in scope; this includes ~45 `TWILIGHT 근사` lines in world.gd that belong to items/cards/enhancement, plus fallback variable names, the "미확정" save-safety messages, render/visual fallbacks and A* `heuristic` constants)

Already fixed (checked, not counted): the Aden town safe zone. `current523_aden_source_field.gd:443-475` `is_safe()` now reads `TerritoriesVillage` (IsVillage, LandID = the field's Land, inclusive Start..End). All 523 fields inherit it, and its consumers are player damage, monster aggro/patrol, spawn, AI-user PvP, clan raid and the death exemption. `Territories.IsVillage` (651 rows) and `TerritoriesVillage` (651 rows, 50 Lands, 18 on Land 4) have the same IDs, so nothing is lost there.
Markers `no_territory` and `원문 필드 보류` as a field name: `no_territory` has no hits. `원문 필드 보류` is only a refusal message (see B26).

## (a) Fix to original

| file:line | what differs from original | original basis (table/column) | impact | class |
|---|---|---|---|---|
| scripts/death/runtime.gd:467-470 (`resurrect` → `world._spawn_position()`), scripts/world.gd:2777-2779, scripts/maps/current523_aden_play_controller.gd:539,566,1637, current523_host.gd:73 | Restart after death goes to the current field's `data.spawn_position`, which is the landing cell where the player entered this Land (portal or teleport arrival), not to a restart village. Dying in a dungeon or field revives you at its entrance. The message says "현재 지역 시작 지점에서 부활" | `Locations` "[리스타트 좌표]" rows (the game already uses 467-477 and the regional ones in current523_return_destination.gd); `TerritoriesVillage`; also `AutoScheduleCategory.RestartLocationID`, `InfluenceWarTeam.RestartTerritoriesID` (unread) | HIGH: every death | a |
| scripts/monster.gd:872 (`ai.get("aggressive",true)`), :856/:907 (radius 550/760); records from scripts/monsters/base508_monster_context.gd / base508_monster_spawn_port.gd:9-40 carry no `ai` key | Every current-523 field monster is aggressive. Passive and active come from nothing in the record. The game's own map UI already reads `NpcClass.Tendency >= 2` as aggressive (current523_map_areas.gd:133) and spawn filtering uses Tendency (current523_source_spawns.gd:77), but combat AI ignores it | `NpcClass.Tendency` (Tendency 1: 1,595 classes); `NpcClass.AI` unresolved (patch523_npc_catalog.gd:715) | HIGH: passive monsters attack the player; the UI and the actual behaviour contradict each other | a |
| scripts/maps/current523_map_time_pool.gd:2,10,128; current523_aden_play_options.gd:10,21 (`OWN_BOUNDED_SOURCE_LIMIT_NO_AUTO_RESET_V1` default) | Land time limits are debited but never reset. `ContentsResetScheduleTypeID` is only validated, never applied, so once a timed Land's pool is spent it stays closed except through a 시간 충전석 recharge | `LandTimeLimitGroup.ContentsResetScheduleTypeID` / `TimeLimit` / `MaxRechargeTime` (176 groups: 143 type 1, 28 type 11, 5 others); `LandTimeLimit` (317 Lands) | HIGH: time-limited hunting Lands lock out permanently | a |
| scripts/consumable_service.gd:551-594 (`_use_random_teleport_impl` / `_random_destination`), scripts/maps/current523_aden_source_field.gd:477-503 (`random_landing`); scripts/loot/item_possession523.gd:37-66 (`lands()` has no consumer) | The 순간이동 주문서 / random teleport never checks NoTeleport, and the landing never checks NoTeleportCome. Because nothing blocks teleport, the 지배 부적 "IgnoreNoTeleport" exception (item_possession523) is computed but never used | `LandAttribute` type 8 NoTeleport (703 Lands, Value 1 on 700), type 13 NoTeleportCome (46 rows), type 234 NeverTeleport; `ItemBonus` IgnoreNoTeleport | HIGH: free teleport inside Lands such as the 오만의 탑 floors, where the original requires the amulet | a |
| scripts/maps/current523_aden_play_controller.gd:1142 (`TELEPORT_AREA_WAIVE`), :1420-1428 (departure check in `_return_to_aden_impl`) | 귀환 (button and every return scroll) waives NoTeleport, NoTeleportCome, NeverTeleport and CannotEscape at departure, so you can always escape | `LandAttribute` type 592 CannotEscape (5 rows), 8 NoTeleport (703), 234 NeverTeleport | MED-HIGH: escape from no-escape Lands (boss and event Lands) | a |
| scripts/maps/current523_source_spawns.gd:150 (`catalog.has_spawn_hold(pack_id)` → "scheduled_pack"), patch523_world_links.gd:306 | Spawn packs that have a schedule never spawn at all. The weekly open window and day/night are not evaluated, and `NaturallyDisappear` is unread | `NpcSpawnPackSchedulePeriod` (1,380 packs: WeeklyOpenTimeGroupID, NaturallyDisappear), `DaynightSpawnPack` (43 packs); 1,376 `NpcSpawnPackTerritory` relations dropped | MED: timed or night monsters missing | a |
| scripts/maps/current523_source_spawns.gd:157 (`ServerLimitSetID != 0 → continue`) vs scripts/npc/source523_town_npc_inputs.gd:22-24,46-49 (town NPCs resolve the set as KR world 1) | Monster spawn views with a server set are always dropped, while town NPCs resolve the same set against KR/world 1. The two rules are inconsistent, and loot already has `current523_server_profile.gd` | `NpcSpawnPackNpcClassView.ServerLimitSetID` (3,758 views ≠0; 66 resolve to KR world 1), `ServerLimit` (ServerLimitSetID, WorldNo, ServiceRegionCode) | LOW-MED | a |
| scripts/death/runtime.gd:476-477; data/config/death523_policy.json `restart_hp_fraction` 0.5 / `restart_mp_fraction` 0.2 | Restart HP/MP come from a TWILIGHT policy file | `ConstantData` DeadRestartHP (ID 51742; value differs from 0.5/50) | MED: every revive | a |
| scripts/death/runtime.gd:233 (`item_loss_percent`), :256 (`DropRate` only used as a >0 gate); death523_policy.json `item_loss_percent` 5.0 | The item-loss chance on death is a flat 5% at every level | `Experience.DropRate` (per level, 2 distinct values) | MED: item loss rate | a |
| scripts/death/runtime.gd:222 (`death_stat_custom_cap` 50) + the per-point reductions 1%/1% and max 90% in death523_policy.json | The death-stat cap is the local 50, not the original constant (the comment admits "no server reduction formula") | `ConstantData` MaxLifeDeathStatValue (52681, differs from 50), MaxDeathAttribute (52691, unread) | LOW-MED | a |
| scripts/death/source_rules.gd:208 (`if level < 30: return 0`), :6 (`REVIEWED_ITEM_EXEMPTION_LEVEL 30`) | The no-penalty level for experience is hardcoded 30. The source constant is read only for items | `ConstantData` NoDeathPenaltyLevel (11071, currently = 30); `DeathPenaltyExpGrade1-4` (42/52/62/72) unread | LOW (same value today) | a |
| scripts/maps/current523_source_field.gd:145-157, current523_aden_source_field.gd:439-440 (`"type":"neutral"` always; Aden name constant "아덴 523 · 지역 의미 미확정"); consumers world.gd:14810-14813, field_minimap.gd:421, renewal_map.gd:77 | `region_at()` never returns type "safe" even where `is_safe()` is true, so the HUD never shows "· 안전 지역" and the minimap/region UI treat towns as neutral | `TerritoriesVillage` (same rows `is_safe` uses) | LOW (UI), but this is the visible half of the Aden safe-zone bug | a |
| scripts/monsters/monster_ai_policy.gd:11-13,60-72; scripts/monster.gd:820-825 (on by default, no data file sets `enrage`) | Invented boss enrage at 35% HP: attack interval ×0.82, chase ×1.10 | none (boss skills are NpcSpell/NpcAttack driven); no table has an enrage rule | MED: every boss fight is harder than the original | a |
| scripts/growth/symbol_travel.gd:69 + current523_aden_source_field.gd:39 (`uses_original_gameplay_rules()` always false); current523_source_portal_provider.gd:112 (NoBookmark skipped) | 기억 장소 can be saved anywhere on 523 Lands because the predicate is a constant false | `LandAttribute` type 2 NoBookmark (1,023 rows) | LOW-MED | a |
| scripts/content523/content523.gd:24-32 ("not enforced inside (no owner)"); world.gd:16245-16252, 16313-16328 (waive lists); no consumers for NoExperience / NoCreateMonster / RemoveBuffOnLeave / NoInvokeOption / IsAlwaysDay / NoPolymorph | In-Land play rules are only entry gates. Inside the Land nothing applies them (except death 3/4/494/878/1122 and NpcBuff) | `LandAttribute` types 612 NoExperience (3), 1 NoCreateMonster (41; 1 active), 174 RemoveBuffOnLeave (79), 31 GivenSpellClassID (120), 202 NoBuffGroup (1,611), 1091 NoInvokeOption (400), 1022 IsAlwaysDay (4), 301 NoParty (26) | MED: buff/option bans in special Lands are missing | a |
| scripts/maps/current523_map_teleport.gd:14-16,30 (only MIN_LEVEL_TYPE judged; others "listed but locked") | MaxLevel prerequisites lock the destination instead of being judged | `LandTeleportPrerequisite` → `Prerequisite.PrerequisiteTypeID` (278 rows: 267 MinLevel, 8 MaxLevel, 2 RequiredWorldBossRaid, 1 ItemInDefaultBag) | LOW: 8 destinations wrongly locked | a |
| scripts/maps/current523_source_spawns.gd:81-85 (`_boss` = name contains "[필드보스"), :101-108 (6 hand-listed STATIONARY_BOSSES) | Boss status comes from a name label. Boss classes without the label spawn as normal monsters with a 60-120 s respawn, normal drops and no boss mark | `UIBossNpcClass` (685 NpcClassIDs; only 92 carry the "[필드보스" label), `NpcClass.HighPrioritySelectable` | MED | a |

## (b) Needs user decision

| file:line | what differs from original | original basis (table/column) | impact | class |
|---|---|---|---|---|
| scripts/maps/current523_source_spawns.gd:15-20,169-194 (`CELLS_PER_ACTOR` 800, 1..6 per relation, `MAX_PER_VIEW` 4, `MAX_TERRITORY_CELLS` 200000 drops 2 relations) | Monster count per territory is a TWILIGHT density rule | No instance counts in 523 (`NpcSpawnPackTerritory.Probability` is 0 on 14,406/14,423; `NpcClass.LimitedSpawnCount` unread) | MED: field density | b |
| current523_source_spawns.gd:23,34-38,194,205; data/monsters/renewed_map_spawn_rules.json | Normal respawn 60-120 s; boss timer 8 h (Aden) / 24 h (other Lands) on the wall clock | Server-side; no 523 column (boss packs are not in `NpcSpawnPackSchedulePeriod`) | MED | b |
| current523_source_spawns.gd:27,63-68 (`EXCLUDED_TERRITORY_TAGS`) | Territories tagged [QUEST]/[퀘스트]/[메인]/[깃발전]/[스케줄]/[이벤트] never spawn, and neither do villages | `Territories.Name` tags: 3,694 relations excluded (85 village) | MED: quest/event monsters absent | b |
| current523_source_spawns.gd:70-79 (`_enemy` heuristic: Exp 0 and (Tendency<2 or "[" in name) excluded; NON_HUNT_CATEGORIES) | Heuristic filter on spawn views | `NpcClass.Exp/Tendency`, `NpcCategory.IsAttackable` (11,614 views have Exp 0) | LOW-MED (interacts with the aggression item in (a)) | b |
| current523_source_spawns.gd:98-104 (63981 rolls 64802's drop rows) | Substituted drop group for a boss with no drop rows | `NpcItemDropView` (none for 63981) | LOW | b |
| scripts/monster.gd:842,856,872,907,940; field_population.gd:1080 (aggro 550/760 px, leash 1050, ×1.7 chase) | Hardcoded sight/leash radii | `NpcClass.AI` (integer not resolved) | MED | b |
| scripts/maps/current523_return_destination.gd:10-24,38-50 (11 mainland + 9 regional hardcoded Location→Village pairs; every other Land → 기란; Euclidean nearest, "tie rule unknown"); current523_aden_play_controller.gd:467-475 (return button without a scroll → always 기란); `native_return_relation_verified:false` | 귀환 destination rule | `Locations` [리스타트 좌표] + `TerritoriesVillage`; server rule absent; `Match.SafetyZoneLandTeleportID`, `AutoScheduleCategory.RestartLocationID` unread | MED | b |
| scripts/maps/current523_start_village.gd:2-22 | New-character start, fallback and plain return go to 기란 (Locations 473 / TV 1367) | user decision 2026-11-17 (recorded) | LOW | b (decided) |
| current523_source_portal_provider.gd:108-110,151-190 (`OWN_ALWAYS_OPEN_V1` default waives CloseTime; `ROTATE_ENDED_EVENT_LANDS = true` reopens ended event Lands on a local rotation) | Time and date gates of Lands are ignored or rotated | `LandAttribute` 144 CloseTime (100 rows/Lands), `LandTimeLimitGroup.StartDateTimeID/EndDateTimeID`, `DateTimes_Korean` | MED | b |
| world.gd:16245-16328 (DUNGEON523_ENTRY_WAIVE, ITEM523_TELEPORT_WAIVE, ITEM523_SCROLL_ARRIVAL_WAIVE, MAP523_ARRIVAL_WAIVE); current523_aden_play_controller.gd:1140,1153,1192 (RESUME/CONTENT/WALK_IN_WAIVE); content523.gd:29-34; current523_start_village.gd:28 | Entry gates waived per route: BlockLoginEnter (267), NoReusableSoloLand (4), FlagTerritory (11), Underwarter (6), TakeDeathPenaltyFromNPC on entry, AlwaysWakeNpc, WeaponDisable, IdleTime, … | `LandAttribute` / `LandAttributeType`; partly user decisions 2026-11-15/22/26 | MED | b (partly decided) |
| scripts/growth/guardian_combat.gd:127-128; content523.gd:24-26 | NoSpell is not implemented | `LandAttribute` 164 NoSpell (1,424 rows, 503 Lands); user decision 2026-12-08 (recorded) | MED | b (decided) |
| content523.gd:29-32; death/source_rules.gd:16-22 (only 3/4/494/878/1122 read) | Player item drop on death in PvP Lands is not applied | `LandAttribute` 633 PlayerOwnItemDropOnDie (479), 281/361/371/381 PlayerItemDrop* (2 each), 1061 NoPurplePushOnDie (214), 434-652 SiegeItemDrop* | MED (PvP/siege only) | b |
| death/runtime.gd:320-321,424-425 (free recoveries = 2/day); death523_policy.json provenance | Fixed 2 free restorations | `Experience.FreeRestorationCount` (per level, 2 distinct values); the provenance says the user fixed 2 | LOW | b (decided) |
| death/source_rules.gd:207-218 (loss projected onto the TWILIGHT EXP curve; 5% fallback if a row is missing or "placeholder 97+"), :220-221 (cost fallback level²×12) | Death exp loss is projected rather than the raw value | `Experience.ExperienceLossOnDie/CumulativeExperience/RestorationCost` | MED | b |
| data/config/death523_policy.json (item_recovery_adena, adena_per_gem, extended_gem_per_hour, slots 5/45, reset 05:00 KST) | Recovery economy | `RewardRestorationCost`, `UIMarketPurchase` (partly read); rest is server-side | LOW-MED | b |
| scripts/npc/source523_town_npc_inputs.gd:18-24,97-117 | Town NPCs: KR world 1 stands in for the server; SpawnManually NPCs always placed; event/random/fishing/clan/hideout/Halloween NPCs placed; position = territory box centre | `EarthObjectSpawn` (1,523: SpawnManually, ServerLimitSetID, DirectionID, UIMapAreaID; no X/Y); user "근사치로 다 넣어" 2026-11-16 | LOW | b (decided) |
| scripts/clan523/clan523_raid.gd:12-19,168,223,330 | Clan raid boss appears next to the player on the current field, not on the raid Land; always rank 1 | `LandAttribute` 72 ClanRaid (12), `ClanRaidClass`, `ClanBossRaidView`, `ConstantData` ClanRaidFinishReturnTime (unread) | LOW-MED | b |
| scripts/ai_users/ai_user_service.gd:360-361 (PvP = both outside a village) | No PvP/war zone types: siege, war zones and flag territories are unread; PvP is only against AI users | `WarZoneTerritories` (6), `SiegeZoneData` (45), `ConquestWarTerritories` (24, cut table), `WarZoneHotTime*`, `LandAttribute` 561 FlagTerritory (11), 123 InnerCastle (5), 321 NoBloodPledgeTarget (12), 133 IgnoreMannerMode (46) | MED (content missing) | b |
| scripts/maps/current523_map_areas.gd:12-21,56-71,108 | Area of a tapped cell / spawn region = nearest area box centre | No link table (`UIMapArea`); `UIMapAreaEarthObjectType` unread | LOW | b |
| scripts/maps/current523_world_map_input.gd:96-123 | World-map offer from a shared picture is approximated | `UIMapWorld` / `UIMapImageInfo` | LOW | b |
| current523_aden_play_options.gd:14; current523_map_travel_payment.gd:8-12; current523_aden_play_controller.gd:939,962,1090 | Manual portal travel costs a TWILIGHT 100,000 adena; walk-in Portal is free | The `Portal` table has no fee; `LandTeleport.TeleportCost` applies only to map teleports | LOW | b |
| current523_map_teleport.gd:27-29 | Hadin (다이아) rows ordered after adena rows (+10) | No order field; `LandTeleport.CurrencyID` 4 (23 rows); CurrencyID 21 (5) and 0 (15) not listed | LOW | b |
| current523_map_time_pool.gd:31-35,85; current523_aden_play_controller.gd:116 | 시간 충전석 recharge model ("근거 약함") | `LandTimeRecharger`, `LandTimeLimitGroup.MaxRechargeTime` | LOW | b |
| content523.gd:38-45,191,224,429,460; escaros523.gd:147-170 | Escaros round = DurationMinutes/rounds (6 min), all-day cycle, local weekly rank 1 | `EscarosZone` (7), WeeklyOpenTime*, Escaros reward tables | LOW-MED | b |
| scripts/expedition/* (estimated_simulation.gd:3; local_runtime.gd:118 MinLevel default 5, :166,:223,:320; source_catalog.gd:419-454 "미확정"; reward_bridge.gd:9) | Expedition run rules, local diamonds, revive cost and box draws are TWILIGHT estimates; ServerLimitsetID applicability unknown | `MagicDollExpeditionSpot` (29 rows; ResurrectionLimit, ServerLimitsetID) | LOW-MED | b |
| scripts/maps/current523_source_field.gd:55-101 (refusals); current523_aden_play_controller.gd:1107,1363; current523_map_teleport.gd:106 ("원문 필드 보류" / "대상 원문 필드 보류") | Lands are held back when their catalog record is not `policy_status == "classified"` or has `excluded_content`, has no verified placeable S32 chunk, or has an invalid or blocked entry cell. Travel there is refused (nothing is invented). Which Lands are excluded is a policy choice in the private catalog | `Land` (1,065 rows: AssetPath, ContentInstanceID) | MED: some destinations are unreachable | b |
| scripts/dungeons/dungeon_extras523.gd:3-13; dungeon_play_service.gd:2,810; local_tower_host.gd:2; competition_dungeon523.gd:2,12,129 | TWILIGHT local dungeon/tower rules: speed mode ×2, local ranking, Orim chapter achievements with no reward, role-based aggression, competition lobby visit with only a level check | `TrialTowerConstant`, `CompetitionDungeon*`, `UIOrimsTrailStage` | LOW-MED | b |

## Not read at all in this area (for completeness)
`TerritoriesMessage`, `OptimizedTerritoryView` (rendering hint), `AutoScheduleLandTeleport.IsSafetyZone/IsWeaponBreakArea`, `LandTeleport.AllowInterTeleport` (73 true) / `NoTicketSpend` (1 true), `Land.ExcludeManner`, `UIMapQuickTeleportItem`, `LandGroupAttribute` (tools only), `NpcClass.LimitedSpawnCount`, `NpcSpawnPackSchedulePeriod.NaturallyDisappear`, `ConstantData` DeathPenaltyExpGrade1-4 / DeadRestartHP / MaxLifeDeathStatValue / MaxDeathAttribute / PartyMemberReturnAllowTime / ClanRaidFinishReturnTime, and `LandAttribute` types 341 CollapseDamage, 898 MaxPlayerCountByRegion, 921 IdleTime (waived only).

---

# Audit: UI entry points, crafting, quest display vs original Lineage M 523 tables

Repo: /home/user/twl-audit @ 11fa1e96 (origin/main). Read-only audit, no repo files changed.
Original tables: /home/user/packwork/tables_x/content/*.json. Original UI scene list: /home/user/packwork/meta (member/zip listings).

**Counts:** (a) fix to original = **17** · (b) needs user decision = **14** · (c) harmless/comment/rendering = **17** (counted only, listed briefly at the end)

Paths are relative to the repo root. Row counts are from the 523 tables (IDs/counts only).

## (a) Fix to original

| # | file:line | What differs from original | Original basis (table/column) | Impact | class |
|---|---|---|---|---|---|
| A1 | scripts/ui/original_ui/source_main_production_window.gd:3-11, 49 (`TABS`), 341-355 (`_recipes`), 1137-1140 (`select_recipe`); scripts/crafting/patch523_rules_projection.gd:737-738 (`category`) | The 제작 window's 장비/기타 tabs and the category list use 4 TWILIGHT categories (무기/방어구/장신구/재료, plus 물약, which no 523 recipe ever gets, so its filter is always empty). The category comes from the result item's slot. The original ItemCraftView Main/Sub/Sub2 categories are not used. The 장비/기타 tabs don't filter by MainCategoryID, so Event/Limited/Server/Forge crafts also show up under 장비/기타. The source tabs (이벤트/한정/서버한정) also use the "every TWILIGHT category" list. | ItemCraftView.MainCategoryID / SubCategoryID / Sub2CategoryID; ItemCraftMainCategory (6 rows), ItemCraftSubCategory (248; 48 used), ItemCraftSub2Category (314; 85 used) | Equipment(1) = 797 crafts with 4 sub / 33 sub2 categories; Other(21) = 524 crafts with 21 sub / 43 sub2. The UI shows neither. About 300 crafts from main 31/41/51/68/0 show up a second time under 장비/기타. The category browsing the player sees is invented. | a |
| A2 | scripts/ui/original_ui/source_main_forge_window.gd:13-15; scripts/crafting/craft_tabs523.gd:8-24 (no 68 constant); source_main_production_window.gd:53 (`SOURCE_TABS` has no forge) | The Forge (대장간) 제작 tab (Forge_Panel_Item_Craft, Btn_Craft) is left empty, and the production window has no Forge tab. Forge crafts only show up under the TWILIGHT 장비/기타 categories or in search. | ItemCraftMainCategory 68 "Forge"; ItemCraftView MainCategoryID 68 = 33 crafts (SubCategory 2838) | 33 original forge crafts are not in their original window. | a |
| A3 | scripts/ui/original_ui/source_main_quest_window.gd:9-12, 65 (`MAX_ROWS=60`), 180-207 (`_text_rows`), 214-216 | The quest list is capped at 60 rows with no paging. Acceptable rows come first, then waiting rows. Completed rows are added only if fewer than 60 open rows exist, so completed rows disappear. The original chapter grouping is not used (the comment admits "the client lists the current chapter"). This is the "quest window shows only part of the quests" bug; it is narrowed, not fixed. | QuestView.QuestLevelID (1-6) + QuestLevel (6 rows: MinLevel/MaxLevel bands); QuestView TypeID 1 = 1,017 rows (573/73/143/107/0/121 per level band), TypeID 3 = 591 | Most main/common quests (and all completed ones once 60+ are open) are never visible. | a |
| A4 | scripts/ui/original_ui/source_runtime_presenter.gd:31-50 (`register_content` refuses MainMenu_Attendance/Pass; `register_event_content` has **no caller** in scripts/); source_event_controller.gd; renewal_hud.gd:2191-2199 (`ORIGINAL_MENU_CELLS` cells (2,2), (2,3) = "") | The Pass and Attendance windows have code (source_pass_*/source_attendance_* adapters, event controller) but no entry point. Their original menu cells are left blank. unconfirmed523/events_domain records progress, but nothing can show it or claim from it. | MainMenuUIButtons 86 (MainMenu_Attendance.csb), 96 (MainMenu_Pass.csb); UI/PassScene.csb, UI/AttendanceScene.csb; PassSystem 64, PassSystemQuestList 272, PassSystemQuest 1,258, AttendanceVersion 6, AttendanceReward 58 | Two whole original menu features are unreachable. The 1,258 pass quests (QuestType 92/102) can't be seen or claimed. | a |
| A5 | scripts/quests/source_quest523.gd:29 (`LINKED_TYPES`), 226, 405; scripts/quests/source_quest523_projection.gd:106 (`category` "other"); source_main_quest_window.gd:37 (`TABS` has no "other") | Nine quest types are refused for everyone ("연계 콘텐츠의 획득 조건 확인 필요") and are put in category "other". The original quest window has no "other" tab, so they are never listed. This includes HUD-visible types. | QuestType.OnHud = true for 71 Account (51 rows) and 81 WorldCharacters (5); 92/102 Pass (1,258); 143 DominationStone (225); 131 Promotion (17, PromotionQuest 13 rows, table unused); 162/172/182 hidden (51) | 1,607 original quests (44% of 3,621) are unreachable. The Account/WorldCharacters quests that the original shows in the quest UI/HUD are missing. | a |
| A6 | scripts/domination/domination_stone_source.gd:80 ("progress is not connected"); source_main_domination_stone_window.gd:17 | The weekly domination tower quests are shown, but their progress/completion is not connected. They are also refused by A5. | DominationStoneQuest 221 rows, DominationStoneQuestGroup, DominationStoneQuestRerollCost; QuestType 143 (225 quests) | The DominationStone quest tab is display-only. | a |
| A7 | scripts/quests/* (no reader of `CannotReveal` / `bHideUntilGetReward`; grep finds them only in titles/title_source523.gd) | Quest rows that the original hides until revealed, or until the reward is obtained, are listed like any other row. | QuestView.CannotReveal (TypeID 3: 208, 143: 225, 58: 128); QuestView.bHideUntilGetReward (TypeID 4: 8) | 208 hidden "일반" quests and 8 hidden achievements show up in the quest list. | a |
| A8 | scripts/quests/source_quest523.gd gate() 395-445; source_quest523_projection.gd (no ServerLimitSetID check) | The quest gate never checks the server set. Crafting does the opposite: it deletes other-server rows (projection `other_server_only`). | QuestView.ServerLimitSetID non-zero on 317 quests (92: 101, 121: 81, 4: 27, 71: 22, 58: 21, 3: 20, ...) + ServerLimit | Other-server-only quests can be listed and accepted in the 메인/일반/업적 tabs (e.g. 27 achievement + 81 account-achievement + 20 common rows). | a |
| A9 | scripts/ui/original_ui/source_main_quest_window.gd:23, 37, 255-266; source_quest_controller.gd:8 (`PROJECTS`) | The 업적 and 일반 tabs both reuse the Quest_Tab_Main page. The original Quest_Tab_Achievement (ProjectNode 1256) and Quest_Tab_Daily (460) pages are never built. | UI/Quest/Quest_Tab_Achievement.csb, Quest_Tab_Daily.csb (QuestScene projects) | Achievement/daily quests appear in the main-quest layout, not their original page (achievement grouping/progress is lost). | a |
| A10 | scripts/ui/original_ui/source_main_production_window.gd:14 ("Not connected: the class filter") | The production window's class filter is not connected, so recipes for every class are listed. | ItemCraftView ItemClassID → ItemClassLimit (class of the result); production window class filter node | The equipment list is padded with other classes' gear. | a |
| A11 | scripts/crafting/craft_tabs523.gd, source_main_production_window.gd (`_recipes` "existing registry order") | Recipes are shown in registry order. The original sort/group tables are not read. | ItemCraftView.CraftGroupTypeID (361 crafts in ItemCraftGroupType 97 groups, with SortOrder); CraftableItemSortOrder (12); UniqueCraftableItem (17); Sub/Sub2Category.SortOrder | List order and same-group grouping don't match the original. CraftableItemSortOrder/UniqueCraftableItem are unread (0 references). | a |
| A12 | scripts/ui/original_ui/source_main_half_elixir_window.gd:12, 102 (`Elixir_Tab_Recipe` exclude), 219-235 | The 엘릭서 제조 tab page is never built. Tapping it jumps to the production window on the *first* ElixirCraft recipe only. | ElixirCraft (2 rows, Priority) → ItemCraftID 120124 / 122114 (ItemCraftView MainCategoryID 0, so in no production tab) | The second elixir recipe can only be found by search or under a TWILIGHT category. The original tab list is missing. | a |
| A13 | scripts/ui/original_ui/source_main_card_awakening_window.gd:17-20 | The 각성서/조각 제작 entry in the card awakening window is not connected, and neither is 발동 확률. | Original Change_Upgrade window; crafts exist in ItemCraftView (각성서 제작 261638~261668 etc.) | The player has to go through the generic 제작 window instead of the original in-window route. | a |
| A14 | scripts/ui/original_ui/source_main_memory_window.gd:15, 151-153 | The 기억 장소 이름 변경 button says "지원하지 않습니다", even though the TWILIGHT travel page (scripts/growth/symbol_travel_view.gd:20) does store names. | Memory window Btn rename (MemoryScene) | An original button opens nothing although the feature exists. | a |
| A15 | scripts/ui/original_ui/source_main_production_window.gd:1169-1175 (`_replace`, TWILIGHT 근사) | The 대체 (substitute) button cycles through held candidates. The original opens a substitute picker. | ItemCraftInput rows sharing a SlotIndex (alternatives); original substitute popup | The player can't directly pick an un-held alternative. The ~120-book 각성서 조각 slot needs many taps. | a |
| A16 | scripts/ui/renewal_hud.gd:1759-1769; scripts/world.gd:5783-5790 | 비법서 제작 opens only by using a ScrollGachaCraft book from the bag, and only when book_id>0 and the pack is present. With the pack but no window, the book use is refused with a message. This matches the original entry point (PR #1525). What's left: the ComposeScene material grid is approximated (see B6). | ItemCategory 233 ScrollGachaCraft; GachaCraft (28), GachaCraftGroupProbability, GachaCraftOutput, ItemBonus 2302-2332 | Mostly fixed. Re-check that every one of the 28 GachaCraft books resolves to a bag stack (book use is refused if NATIVE_FIELDS category != ScrollGachaCraft or the stack has no uid). | a |
| A17 | scripts/ui/renewal_hud.gd:2350-2353 (menu filter); project.godot:19 `twilight/monsterbook/progression_enabled=false`; renewal_hud.gd:4829 | The 몬스터 도감 menu tile is removed by a project setting that defaults to false. The original menu cell (7,1) stays blank. | MainMenuUIButtons 286 (MainMenuTypeID 266, MainMenu_MonsterBook.csb, IsVisible=true); MainMenuOpenLevel 0 | An original window is hidden by an always-false predicate. Check with the user whether the pause is intended (git: PR #1279). If not intended, remove the gate. | a |

A5 퀘스트 유형 기록(2026-12-10):
- DominationStone 143: 지배석 창 퀘스트 탭에서 표시(원본 장면 DominationStone_Tab_Quest, DominationStoneQuest 표).
- Promotion 131: 미해석(장면 없음, Atlas_Promotion 아틀라스만 존재, PromotionQuest 표 미사용) → 비표시.
- Account 71·WorldCharacters 81: OnHud=true이나 원본 HUD 추적 장면이 팩에 없음 → 보류.

## (b) Needs user decision

| # | file:line | What differs from original | Original basis (table/column) | Impact | class |
|---|---|---|---|---|---|
| B1 | scripts/quests/quest_service.gd:4-6; source_main_quest_window.gd:13 (수락 = 즉시 완료) | Quests complete with one tap. Goals are shown but not required (except level goals). Covered by a user playtest rule. | QuestGoal 4,245 rows (GoalPredicateTypeID), Goal/GoalType | Every quest goal (kill/collect/etc.) is skipped. Confirm the rule still stands. | b |
| B2 | scripts/quests/source_quest523.gd:30-45 (`PERIOD_DECISION`, `REPEAT_PERIODS` TWILIGHT 근사), 404-410 | Quest start/end windows are removed by user decision. QuestResetType 11/21 are mapped to daily 05:00 / weekly Wednesday 05:00. Other reset types and LimitHours/LimitWeeklyOpenTimeGroup rows are refused. | QuestView.StartTime/EndTime, QuestResetType (11: 955, 21: 276, 32: 3, 42: 1), MaxDailyRepeat, LimitHours / LimitWeeklyOpenTimeGroup (58: 128, 71: 3, 81: 3, 3: 2) | 2 common quests blocked. The reset timing is an approximation. | b |
| B3 | scripts/quests/source_quest523_projection.gd:131-140 | Guild quests (TypeID 31) and quests with clan/siege/pet/arena/ziggurat goals are excluded. Original has Quest_Tab_Guild. | QuestType 31; GoalType names; ClanQuest* tables | Online content, out of scope by decision. | b |
| B4 | scripts/progression/growth96_achievements.gd:1-30; source_main_quest_window.gd:155-178 | GrowthMotivation reward rows are injected into the 업적 tab as quest rows. The title is made up ("%d 레벨 경험치 %d%% 달성"; GrowthMotivation.DescID is 0). | GrowthMotivation / GrowthMotivationReward (original has its own presentation) | A TWILIGHT placement of an original reward list. | b |
| B5 | scripts/crafting/patch523_craft_approx.gd:10-30, 64-75, 82; patch523_rules_projection.gd:540-550, 584, 654-658 | Crafting rule approximations and decisions: clan share paid to the player; server set 274 (no ServerLimit rows) treated as KR1; ClassID 0 = all classes; TestItem diamond substitutes kept; honing epithet not required; count-limit / time-window / NoRepeat waived (user decision 2026-11-16); other-server-only sets deleted. | ItemCraftOutputView ClanItemClassID/ClanAmount (31 crafts); ItemCraftView.ServerLimitSetID (set 274: 20); ItemCraftRestriction 16,462 rows; CraftTimeTypeID/EffectiveFrom/To; NoRepeat; ItemCraftInput.ItemHoningEpithetID (6 집행검 crafts) | 107 crafts opened with limits waived, 131 deleted, ~60 run under approximations. Mostly already decided: re-confirm and record. | b |
| B6 | scripts/ui/original_ui/source_main_gacha_craft_window.gd:19-23 | The original material grid (QuickSlotEdit_SlotSet) is missing from the 523 client, so tapping Inventory_Slot1 registers the book's material instead. | Compose_Inventory SlotSet; Bonus 2312/2322 | The original resource is absent. Keep, or block until the asset exists? | b |
| B7 | scripts/crafting/patch523_gacha_craft.gd:25-44, 136-150 | 비법서 rules: a group with no row for the player's class uses the knight (ClassID 1) rows (weak basis); BoundItemProbability is read as the chance of the bound item; TestItem/dummy rows are dropped and the group renormalized; ItemBlessCodeID 0 is treated as normal. | GachaCraftOutput.ClassID / BoundItemProbability (541 rows >0), GachaCraftBoundItem | 120 of 145 GachaCraft groups have no row for some class (no ClassID 0), so the knight fallback is common for newer classes. | b |
| B8 | scripts/ui/renewal_hud.gd:2191-2199 (`ORIGINAL_MENU_CELLS` blanks) | Original menu cells with no entry at all: Friend (3,2), Ranking (3,4), Fishing (3,5), PvpBook (4,1), Post (4,3), Totem (5,4; user-deleted 2026-12-08), Report (6,2), SiegeManage (6,3). Their scenes (FishingScene, PostScene, RankingScene, PVPBookScene, ReportScene, SiegeManageScene) are never referenced. Fishing code is gone, but docs/FISHING523.md still describes a fishing menu. | MainMenuUIButtons rows 136/156/166/176/196/256/286/296 (MainMenuTypeID 136, 156, 166, 176, 196, 256, 286, 296) | 8 of 31 original menu buttons are missing. Mostly online systems; Fishing and Post (mail rewards) are possible offline. | b |
| B9 | scripts/ui/renewal_hud.gd:2207-2211 (`MENU_EXTRA_GROUPS`), 2338-2349 | About 27 TWILIGHT-only menu tiles sit below the original 7×5 block: class_select, ai_users, promo_code, save/save_export, status_board, content523, quick_change/summon, card_swap, death523, bless_refine523, forge523, combinations, etc. Some duplicate original HUD buttons (inventory, skills, quests, map). | MainMenuUIButtons (31 rows only) | The menu has more entries than the original. Some open TWILIGHT-only screens (AI 유저, 클래스 선택 instead of ClassChangeScene/ClassGenderChangeScene/ClassMasteryChangeScene). | b |
| B10 | scripts/ui/original_ui/source_main_schedule_window.gd:14-16 | The Schedule window's schedule list, time budgets, 1/2/3 SET, 무접속 플레이 and auto-register are left empty. The tile routes to the auto-combat options. | MainMenuUIButtons 236 (MainMenu_Schedule.csb); AutoSchedule* tables | An original window opens with its main feature empty. | b |
| B11 | scripts/ui/original_ui/source_main_stat_window.gd:12-14, 180-182 | 스탯 초기화 says "지원하지 않습니다". 엘릭서/확장 counters are left out. | Stat window Btn reset (original stat reset item/cost) | An original button opens nothing. Need to decide whether stat reset is in scope. | b |
| B12 | scripts/ui/original_ui/source_main_card_fusion_window.gd:12-13; source_main_skill_card_window.gd:32-34; source_main_mystery_card_window.gd:13-14; source_main_card_dispatch_window.gd:398, 649-651; source_main_doll_explore_window.gd:195, 297-299 | Window features without a TWILIGHT rule: 확정 합성, 4th mileage gauge, 합성 시도 보상 gauges, 희귀/전설/신화 mystery challenges; some dispatch/explore buffs are refused with "지원하지 않습니다". | BuffCard* / mileage tables (per window) | Original buttons do nothing. Each needs an owner decision on whether the original rule is available. | b |
| B13 | scripts/ui/original_ui/source_main_dungeon_window.gd:36; source_main_memory_window.gd:15; source_main_emblem_window.gd:8-11 | Party dungeons excluded (user decision 2026-11-12). Clan memory places and the clan text-mark tab are not connected. | PartyDungeonMenu; clan tables | Online content excluded by decision. | b |
| B14 | scripts/growth/half_elixir_view.gd:86; half_elixir_runtime.gd:286; growth_runtime.gd:531 | Half-elixir extension failure deduction and probability denominator, and guardian category reset refund scope, are TWILIGHT settings ("원작 확정 공식이 아닙니다"). | HalfElixirBonusExtend / HalfElixirExtendCost; SkillTree reset tables | Rule approximations disclosed in the UI. Needs an owner decision (probably the growth auditor's area). | b |

## (c) Harmless / comment-only / rendering (count only: 17)

- renewal_hud.gd:1743: the 제작 subtitle still says "자체 제작식". No TWILIGHT recipes are loaded (world.gd:788; data/crafting/twilight_recipes.json, 414 rows, is unused).
- patch523_gacha_craft.gd:30-35: stale header ("candidate list/ChangeCost reroll not modelled"). They are modelled at lines 183-256.
- source_main_half_elixir_window.gd:12: stale "Not connected: 엘릭서 제조" (it redirects; see A12).
- docs/FISHING523.md: stale menu description (see B8).
- source_main_production_window.gd:16-21: Btn_Sort 제작 가능 우선 default (TWILIGHT 근사, presentation order).
- source_main_production_window.gd:14-15: limits/period texts, 출처 popup, keypad and effect layers not shown.
- renewal_crafting.gd (pack-free board, including the "비법서 제작" toggle at line 61): only used without the original pack.
- renewal_quests.gd: pack-free quest list (has a 기타 tab); only used without the pack.
- source_main_routine_page.gd:8 and source_main_status_board.gd:9: 바로 가기 not connected (RoutineView TeleportTerritoriesID = 0, so the original has no destination either).
- source_main_status_board.gd:9: category pictures not in the pack scope.
- source_main_gacha_craft_result_window.gd:18: Fx_Compose_Spine not connected (hidden in the original).
- source_main_currency_window.gd:8: acquisition places / tooltip left empty.
- source_main_mastery_window.gd: radial gauge TWILIGHT 근사 (rendering).
- 숙련도 교체(MarketPurchase 95441): 기능 로직은 #1593. 진입 보류(A3, 2026-12-10 사용자 결정): 95441 MarketDisplay 행 없음.
- renewal_settings.gd:326-358: camera zoom 근사 (presentation).
- hud.gd:1265: class sheet fallback picture (rendering).
- source_main_menu_tiles.gd:24: no tile member for totems (user-deleted). Sections without a client tile keep their TWILIGHT tile.
- growth_view.gd:99, 206, 220-221, 564: disclosure labels only (the rules are covered by B14 / other auditors).

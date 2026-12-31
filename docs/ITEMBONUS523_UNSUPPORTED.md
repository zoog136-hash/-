# 원본 523 장비 ItemBonus 중 게임이 스탯으로 연결하지 않는 BonusType (2026-12-09)

조사 대상: 원본 523 팩 `tables/source.zip`(정의 tables SHA d5192c3c…)의 `ItemBonus → Bonus → BonusType → Unit/UIUnit` 행.
판정 기준은 **실제 Main**(원본 팩 설치, Godot 4.7.2)에서 등록된 원본 장비 기록 2,786개의 `source_unhandled_bonuses`입니다.
즉 네이티브 투영(`current523_native_item_projection.gd`)이 기록 필드로 옮기지 못한 행입니다. 그 뒤 실행 시점에 원본 행을 다시 읽는 소유자가 있는지 코드에서 확인했습니다.
이 문서에는 ID, 이름, 개수만 적었습니다. 원본 바이너리나 그림은 들어 있지 않습니다.

## 단위와 나눗수 근거

| Unit | UIUnit Denominator | 근거(이미 지원되는 같은 단위의 행) |
|---|---|---|
| 1 Value | 0 (원값 그대로 표시) | 9091 수호의 가더 `DamageReduction` 1 → 기록 `damage_reduction` 1, `ArmorClass` 1 → `def` 1 |
| 3 Percentage | 10000 ("%") | 9091 `SpecialResistance`(Stun) 50000 → `stun_resistance` 5. 2802 암령의 장갑 `ElementalResistance`(Earth) 40000 → `element_resist_earth` 4. 혈맹 뿔피리 `PVPDamageReductionPercent`도 Value/10000 |

## 이미 지원되는 방어 계열 (미지원 아님)

다음 행은 투영이 기존 필드로 이미 옮기고, 전투가 그 필드를 읽습니다.
- `ElementalResistance`: 불/물/바람/땅/전체 → `element_resist_*` → `world._player_element_resistance`
- `SpecialResistance`(Stun/Hold/Fear/Poison/Silence) → `*_resistance` → 몬스터 상태이상 판정
- `DamageReduction`, `PVEDamageReduction`, `ElementalDamageReduction`, `*DamageReductionPercent` 등

2802와 9091이 빠졌던 이유는 이 행들이 아닙니다. 퀘스트 장비 소유자(`quest_equipment523.gd`)의 행 허용 목록이 이 행들을 받지 않았기 때문입니다.
그래서 퀘스트 소유자가 투영과 같은 규칙으로 이 행들을 받도록 고쳤습니다(아래 "2802/9091" 참고).

## (a) 원본 정의로 의미가 분명한 미지원 타입

### (a-1) 방어 계열: 이번 PR에서 연결함

| BonusType (ID, 설명) | 단위/나눗수 | 장비 수 | 대표 | 연결 |
|---|---|---|---|---|
| RangeDamageReduction (2192, "원거리 대미지 리덕션") | Value, Denominator 0 → 5 = 5 | 2 | 185343 신념의 가더, 185363 신념의 가더 (각인) | `ranged_damage_reduction`. 원거리 피격에서만 고정 감소하며, 대미지 리덕션과 같은 고정 감소 단계에서 뺍니다(`world._resolve_player_hit`) |
| PVPDamageReductionPercent (7818, "PVP 대미지 감소") | Percentage, Denominator 10000 → 50000 = 5% | 8 | 253282 에이르의 구원, 253292 에이르의 구원 (각인), 322062 스모커의 전투 스톤, 333184 군터의 전투 스톤 | 기존 PvP 전용 `pvp_damage_reduction_pct`(`world._pvp_stat`, 2026-12-07 사용자 결정에 따라 AI 유저 상대만)에 더합니다 |

구현: `scripts/loot/equipment_original_defense523.gd`가 실행 시점에 기록의 미처리 행을 원본 행으로 다시 읽습니다.
투영과 `native_item_templates` 시작 모델은 봉인되어 있어 바꾸지 않았습니다.
기존 상세 능력치 창(`renewal_status.gd`)에는 원거리 리덕션이나 PvP 감소 같은 비교 가능한 항목이 없습니다. 그래서 UI에는 추가하지 않았습니다.

### (a-2) 방어 계열: 동빙·석화·수면·암흑 내성

**2026-12-25: 판정에 연결.** 원본 몬스터 주문이 거는 석화·암흑·수면·동빙이 이 내성으로도 굴립니다(`patch523_npc_combat.worn_resistance()`). 100% 이상이면 걸리지 않습니다. 발록의 핏빛 투구의 암흑 면역(BuffClass 79021)도 더합니다. 아래는 연결 전의 기록입니다.

**사용자 결정(2026-12-10): 출시 후 상태이상 구현.** 지금은 아래 네 가지 내성 수치를 능력치로 기록하고 상세 능력치 창 "내성" 묶음에 표시합니다.
- 키: `ice_resistance`(동빙 내성), `stone_resistance`(석화 내성), `sleep_resistance`(수면 내성), `dark_resistance`(암흑 내성).
- 이름은 원본 `SpecialResistanceType` DescID(동빙·석화·수면·암흑)를 따릅니다.
- 읽는 곳: `equipment_original_defense523.SPECIAL_RESISTANCE`.
- 단위: Percentage /10000. 예를 들어 44812 = 100000 → 10입니다.

아직 이 수치를 쓰는 판정은 없습니다. 동빙·석화·수면·암흑 상태이상은 게임 팩 출시 뒤 원본 몬스터 스킬·버프 정의를 근거로 별도로 구현합니다. 아래 "막힌 이유"는 그 상태이상 판정에 대한 설명입니다.

| BonusType / 대상 | 단위 | 장비 수 | 대표 | 막힌 이유 |
|---|---|---|---|---|
| SpecialResistance / Ice (1) | Percentage /10000 (100000 = 10%) | 2 | 44812 마요 얼음 부츠, 85673 (각인) | 플레이어가 받는 상태이상은 스턴/침묵/홀드/공포/독/출혈뿐입니다(`world._resolve_player_hit`). 동빙·석화·수면·암흑은 몬스터가 플레이어에게 거는 판정 자체가 없습니다. 새 상태이상을 만들어야 하므로 사용자 결정이 필요합니다 |
| SpecialResistance / Lapidification (2) | 〃 (200000~300000) | 3 | 515 메두사 방패, 643 대장군의 목걸이, 9381 메두사 방패 (각인) | 〃 |
| SpecialResistance / Sleep (4) | 〃 (80000) | 2 | 658 심연의 반지, 8751 (각인) | 〃 |
| SpecialResistance / Dark (5) | 〃 (500000) | 8 | 215472 나그바스의 투구, 215482 나그바스의 망토, 215492 나그바스의 부츠, 215502 나그바스의 각반 | 〃 |

### (a-3) 다른 계열(공격·편의·콘텐츠): 의미는 분명함, 이번 범위 밖

| BonusType | 장비 수 | 비고 |
|---|---|---|
| IgnoreDamageReductionPercent / IgnoreMelee·Range·MagicDamageReductionPercent / IgnorePVPDamageReductionPercent | 15 / 8·4·4 / 16 | 대상 감소율 무시(공격 쪽). 몬스터 쪽 수신자 정책이 필요합니다 |
| PierceMagicResist ("MR 무시") | 1 | 186824 "mr 유물" 1종(시험용으로 보이는 이름) |
| HPPlusPercent | 1 | 245728 |
| Fishing* 6종 | 5~6 | 낚시는 잘라낸 기능입니다 |
| TeleportControl, DecreaseTeleportMPPercent, DiscountTeleportCurrency, AdditionalUIFeatureForTeleportControl | 1 | 314541 |
| MPRegenOverWeightProbability ("MP회복 페널티 무시") | 4 | 무게 초과 시 회복 정책 |
| AvailableAuction | 2 | 경매 기능 없음 |

## (b) 의미가 불분명한 타입 (연결하지 않음)

| BonusType | 장비 수 | 불분명한 점 |
|---|---|---|
| IgnoreResistIgnoreDamageReductionPercent ("대미지 감소 효율 무시") | 8 (366438 에바의 귀걸이 외) | 무엇의 "무시"를 무시하는지, 공격 쪽인지 방어 쪽인지 정의에서 정해지지 않음 |
| HitSpecialResistanceScale ("상태 이상 적중 증폭") / SpecialResistanceTypeGroup 24 | 1 (328244 [테스트] 동종봉 반지 (각인)) | 테스트 아이템. 그룹 14(328364 글루딘의 환희)는 2026-12-31 결정으로 스턴·침묵·홀드·공포 적중 +5%로 읽는다(`equipment_original_defense523.gd`) |
| DecreaseCasterSpellProb / SpellClass 47422·58892·104632 (Value 10000000) | 8 (271258 실렌의 완력 외) | 설명 문자열이 없고, 시전자 확률의 척도가 불분명 |
| PierceMagicShieldPercent (Character / SpecialResistanceType 6) | 29 / 2 | 설명 없음. 값 1~10의 단위 불분명 |
| ReinforceSpellHitProbabilityBaseIncludingTransformSpell / SpellClass 6223 | 20 | 특정 주문 적중 강화. 기준 확률 불분명 |
| IgnorePercentOfMoveSpeedDecrease (1000000) | 16 | 2026-12-25 연결: 몬스터의 이동 감속을 그 비율만큼 무시(원본 툴팁 "둔화 효과 면역") |
| IgnoreFarBarrior ("관통 효과") | 46 | 원거리 방벽 판정이 게임에 없음 |
| AlignmentWeaponDamageBonus (BonusApplicationType Value -6000) | 10 | 2026-12-25 사용자 결정으로 연결: 카오틱 성향 6,000마다 무기 대미지 +1, 최대 +5 (TWILIGHT 해석, `alignment_buff523.gd` `chaotic_steps()`). 식을 적은 원본 행은 없음 |
| InfiniteBuff (522), CannotEquipItemIdentityGroup, MaxEquipCount, ChangeGradeID, ValidLand, VanishPercent / VanishMaxDamageHPPercent, KarmaLife, ItemEquipEffectSpriteID | 1~57 | 조건·시각 효과이거나 원본 서버 규칙이 필요 |

정적 조사(테스트 아이템 제외 전체 장비)에서는 `IgnoreActiveVoidFieldEffect`(5)와 `IgnoreRefectAmmoAttack`(1)도 보였습니다. 이 둘은 실제 Main에 등록된 장비에는 없습니다.

## 다른 실행 시점 소유자가 있는 미처리 행 (참고)

아래 행은 투영 기록에서는 미처리로 남습니다. 다만 코드에 원본 행을 읽는 소유자가 있습니다.
- RegenHP/RegenMP/AbsoluteRegenMP/AttackDrainHP/MP: `patch523_passive_items.gd`
- BuffClassID/PolymorphSetID: `equipment_buff523.gd`
- Constitution/Wisdom/CharismaScale, ElementalCriticalProbability, TargetDamageBonus: 투영의 runtime 읽기
- FinalBlow*: `patch523_final_blow.gd`
- InvokeOption/ItemInvokeReplacementID: 발동 소유자
- EquipSpellClassID: `player_skills523.gd`
- DeleteTime/Life: 수명 소유자
- Enchant*GroupID: 인챈트 규칙
- Ammo*/ShotWithoutArrow: 화살
- StorableOnEnchant, FixedDesc, RewardGroupTypeID, KarmaDeath, EinasadBlessAbsolutePercent, IncreaseNpcItemDropAmount, HPRestoration: 이름을 참조하는 소유자. 장비 행까지 읽는지는 이번에 다시 확인하지 않았습니다
- WeaponErodeProof: 내구도 정책이 없어서 플래그만 보존합니다

## 2026-12-24에 연결한 착용 수치

아래 표와 부록의 해당 행은 더 이상 미지원이 아니다. 기록(투영)은 그대로 두고 실행 시점에 읽는다. 시험: `tests/rules523_worn_main_test.gd`.

| BonusType | 적용 |
|---|---|
| KarmaLife (생명) | LFE에 더한다. 합계는 ConstantData 52701(50)까지 |
| HPPlusPercent (최대 HP) | 최대 HP %. 값 5 = 5% |
| PierceMagicShieldPercent (마법 관통) | 장비·강화 단계(ItemEnchantBonus)·무기 종류 행·카드·반엘릭서를 더해, 카드 컬렉션이 쓰던 규칙(대상 MR을 그만큼 % 무시)으로 적용. 케레니스의 팔찌의 스턴 대상 행(178523·178533)은 뜻이 없어 제외 |
| IncreaseNpcItemDropAmount (아데나 드롭량), EinasadBlessAbsolutePercent (축복 충전 보너스) | 처치 아데나 %, 축복 충전량 % |
| MPRegenOverWeightProbability (MP회복 페널티 무시) | 무게 50% 이상에서 막히는 MP 회복 중 그 비율을 남긴다(멘탈 포커스와 합산) |
| InfiniteBuff 522 (착용 시 1단 가속 유지) | 이동·공격 속도 25%. BuffGroup 27이라 초록 물약·헤이스트와 겹치지 않고, 순위(10)가 높은 장비 쪽만 적용 |
| MaxEquipCount | 야히의 반지는 1개만 착용 |
| IgnorePVPDamageReductionPercent | PvP 전용 `pvp_reduction_ignore_pct`에 더한다. AI 유저에게는 PvP 피해 감소 %가 없어 지금은 피해가 달라지지 않는다 |

RegenHP·RegenMP는 주는 곳(강화·세트·컬렉션·카드·도감·성장·조합, 음식·물약·주문서 버프)과 관계없이 무게 50%부터 멈춘다. 버프도 멈춘다고 적은 원본 문구는 없고, 같은 RegenHP·RegenMP 행이라 같게 본 추론이다(2026-12-25 결정, 되돌리는 곳은 `world._tick_item_buffs`). 마셔서 바로 차는 회복은 제한이 없다. AbsoluteRegenHP·AbsoluteRegenMP와 사용자 지정 30초 +5(`docs/TWILIGHT_UNIQUE_HP_MP_RULES.md`)는 계속된다(`scripts/loot/regen_weight523.gd`).

여전히 미연결: HitSpecialResistanceScale(그룹 14의 구성원과 기준값이 표에 없음), DecreaseCasterSpellProb(셰이프 체인지 등 플레이어를 변신시키는 유저 주문 대상이며 그런 주문을 쓰는 상대가 없음).

## 2802 / 9091 (퀘스트 장비)

| ItemClass | 원본 행 | 적용 |
|---|---|---|
| 2802 암령의 장갑 (각인) | Strength 1, ElementalResistance Earth 40000, RegenMP 1 | STR 1, 땅 저항 4%(땅 속성 피격 감소), MP 회복 1(기존 `patch523_passive_items` 소유자) |
| 9091 수호의 가더 (각인) | ArmorClass 1, DamageReduction 1, SpecialResistance Stun 50000, CanEquipWithTwoHanded 1 | AC 1, 대미지 리덕션 1, 스턴 내성 5%, 양손 장비와 함께 착용 가능 |

`quest_equipment523.effects_supported()`는 위 행들을 투영과 같은 함수(`elemental_fields`/`status_field`)로 계산하고, 기록 값과 정확히 같을 때만 받습니다.
매핑되지 않은 대상(동빙·석화 등)이 있는 아이템은 계속 보류합니다.
퀘스트 장비 수치는 PR #1498(원본 규칙 모델 입력)이 병합되어야 실제로 적용됩니다.

## 부록: 실제 Main의 미처리 장비 행 전체 (BonusType / 대상별)

| BonusType | ID | 설명 | 적용 대상 | 단위 | 장비 수 | 값×행수 | 대표 |
|---|---|---|---|---|---|---|---|
| EnchantEquipGroupID | 2032 | 장비용 인챈트 확률 묶음 | Character | ItemEnchantEquipGroupID (Unit 10302), UIUnit Denominator - | 1834 | 1×419, 101×4, 11×608, 111×24 | 27 일본도 (각인), 230 강철 부츠, 231 강철 장갑, 240 기사의 면갑 (각인) |
| EnchantBonusGroupID | 71 | 인챈트 보너스 그룹 | Character | EnchantBonusGroupID (Unit 15), UIUnit Denominator 0 | 2622 | 1×430, 10×2, 102×2, 10372×1 | 27 일본도 (각인), 230 강철 부츠, 231 강철 장갑, 240 기사의 면갑 (각인) |
| WeaponErodeProof | 152 | 무기 손상 방지 | Character | TrueFalse (Unit 20), UIUnit Denominator 0 | 917 | 1×917 | 248 다마스커스 검 (각인), 253 마나의 지팡이, 298 난쟁이족 도끼, 304 도끼 |
| RegenMP | 7 | MP 회복(틱) | Character | Value (Unit 1), UIUnit Denominator 0 | 378 | 1×141, 10×12, 11×2, 12×9 | 252 마나 망토, 422 미스릴 단검, 424 마력의 단검, 479 명상의 지팡이 |
| AttackDrainMP | 442 | MP 흡수 | Character | Value (Unit 1), UIUnit Denominator 0 | 38 | 1×24, 3×12, 5×2 | 253 마나의 지팡이, 424 마력의 단검, 484 강철 마나의 지팡이, 487 제로스의 지팡이 |
| AmmoEffectSpriteID | 108 | 임시 | Character | SpriteID (Unit 21), UIUnit Denominator 0 | 10 | 2989×3, 66×7 | 337 은 화살 (각인), 369 스팅 (각인), 389 화살 (각인), 477 미스릴 화살 (각인) |
| PierceMagicShieldPercent | 5072 | 마법 관통 | Character | ValuePercent (Unit 211), UIUnit Denominator 1 | 29 | 1×13, 10×2, 2×8, 3×6 | 371 바포메트의 지팡이, 485 데몬의 지팡이, 486 얼음 여왕의 지팡이, 487 제로스의 지팡이 |
| PierceMagicShieldPercent | 5072 | 마법 관통 | SpecialResistanceType 6 Stun | ValuePercent (Unit 211), UIUnit Denominator 1 | 2 | 2×2 | 178523 케레니스의 팔찌, 178533 케레니스의 팔찌 (각인) |
| AttackDrainHP | 432 | HP 흡수 | Character | Value (Unit 1), UIUnit Denominator 0 | 58 | 1×24, 2×5, 3×29 | 425 바람칼날의 단검, 426 생명의 단검, 443 파멸의 대검, 4711 파멸의 대검 (각인) |
| ItemInvokeReplacementID | 5904 | - | Character | ItemInvokeReplacementID (Unit 10953), UIUnit Denominator - | 48 | 104×2, 114×2, 124×2, 134×2 | 425 바람칼날의 단검, 450 진명황의 집행검, 461 가이아의 격노, 488 수정 결정체 지팡이 |
| AlignmentWeaponDamageBonus | 482 | 성향 추가 대미지 | Value -6000 | Value (Unit 1), UIUnit Denominator 0 | 10 | 1×10 | 446 붉은 기사의 대검, 460 악몽의 장궁, 508 진노의 크로우, 4741 붉은 기사의 대검 (각인) |
| AvailableAuction | 2632 | - | Character | TrueFalse (Unit 20), UIUnit Denominator 0 | 2 | 1×2 | 453 흑빛의 활, 9531 데스 블레이드 |
| IgnoreFarBarrior | 221 | 관통 효과 | Character | TrueFalse (Unit 20), UIUnit Denominator 0 | 46 | 1×46 | 457 파괴의 장궁, 459 흑왕궁, 460 악몽의 장궁, 461 가이아의 격노 |
| InfiniteBuff | 4892 | - | Character | BuffClassID (Unit 16), UIUnit Denominator 0 | 4 | 522×4 | 474 광전사의 도끼, 514 에바의 방패, 129483 에바의 방패 (각인), 157371 광전사의 도끼 (각인) |
| InvokeOption | 3091 | 발동: | InvokeOption 681 | Percentage (Unit 3), UIUnit Denominator 10000 | 77 | 160000×8, 170000×6, 180000×44, 200000×5 | 489 강철 이도류, 490 구리빛 이도류, 491 그림자 이도류, 492 다마스커스 이도류 |
| InvokeOption | 3091 | 발동: | InvokeOption 741 | Percentage (Unit 3), UIUnit Denominator 10000 | 42 | 220000×15, 250000×6, 280000×7, 300000×6 | 500 강철 크로우, 501 구리빛 크로우, 502 그림자 크로우, 503 흑빛의 크로우 |
| InvokeOption | 3091 | 발동: | InvokeOption 611 | Percentage (Unit 3), UIUnit Denominator 10000 | 65 | 5000×65 | 96364 사냥꾼의 라이플, 96374 강철 캐넌, 96394 금빛의 라이플, 96404 더블 캐넌 |
| InvokeOption | 3091 | 발동: | InvokeOption 7923 | Percentage (Unit 3), UIUnit Denominator 10000 | 1 | 10000×1 | 181443 만우절 휘장 |
| InvokeOption | 3091 | 발동: | InvokeOption 7933 | Percentage (Unit 3), UIUnit Denominator 10000 | 1 | 10000×1 | 181443 만우절 휘장 |
| InvokeOption | 3091 | 발동: | InvokeOption 16961 | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 80000×2 | 286641 발록의 핏빛 망토, 286651 발록의 핏빛 망토 (각인) |
| InvokeOption | 3091 | 발동: | InvokeOption 16971 | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 80000×2 | 286641 발록의 핏빛 망토, 286651 발록의 핏빛 망토 (각인) |
| InvokeOption | 3091 | 발동: | InvokeOption 16981 | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 80000×2 | 286641 발록의 핏빛 망토, 286651 발록의 핏빛 망토 (각인) |
| InvokeOption | 3091 | 발동: | InvokeOption 16991 | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 80000×2 | 286641 발록의 핏빛 망토, 286651 발록의 핏빛 망토 (각인) |
| InvokeOption | 3091 | 발동: | InvokeOption 16951 | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 1000000×2 | 286661 발록의 핏빛 투구, 286671 발록의 핏빛 투구 (각인) |
| ReinforceSpellHitProbabilityBaseIncludingTransformSpell | 7211 | 적중 | SpellClass 6223 | Percentage (Unit 3), UIUnit Denominator 10000 | 20 | 100000×4, 120000×2, 150000×2, 300000×2 | 498 포효의 이도류, 499 붉은그림자의 이도류, 508 진노의 크로우, 30773 포효의 이도류 (각인) |
| RegenHP | 13 | HP 회복(틱) | Character | Value (Unit 1), UIUnit Denominator 0 | 225 | 1×115, 11×2, 2×20, 3×39 | 513 무관의 방패, 520 어둠의 로브, 525 무관의 갑옷, 531 안타라스의 완력 |
| SpecialResistance | 145 | 내성 | SpecialResistanceType 2 Lapidification | Percentage (Unit 3), UIUnit Denominator 10000 | 3 | 200000×1, 300000×2 | 515 메두사 방패, 643 대장군의 목걸이, 9381 메두사 방패 (각인) |
| SpecialResistance | 145 | 내성 | SpecialResistanceType 4 Sleep | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 80000×2 | 658 심연의 반지, 8751 심연의 반지 (각인) |
| SpecialResistance | 145 | 내성 | SpecialResistanceType 1 Ice | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 100000×2 | 44812 마요 얼음 부츠, 85673 마요 얼음 부츠 (각인) |
| SpecialResistance | 145 | 내성 | SpecialResistanceType 5 Dark | Percentage (Unit 3), UIUnit Denominator 10000 | 8 | 500000×8 | 215472 나그바스의 투구, 215482 나그바스의 망토, 215492 나그바스의 부츠, 215502 나그바스의 각반 |
| PolymorphSetID | 67 | 변신 | Character | PolymorphSetID (Unit 13), UIUnit Denominator 0 | 5 | 0×5 | 526 데스나이트의 갑옷, 527 커츠의 갑옷, 29531 데스나이트의 갑옷 (각인), 29571 커츠의 갑옷 (각인) |
| MPRegenOverWeightProbability | 2484 | MP회복 페널티 무시 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 4 | 200000×4 | 530 리치 로브, 34961 리치 로브 (각인), 161093 리치의 각성 로브, 174773 리치의 각성 로브 (각인) |
| BuffClassID | 78 | 버프 종류 | Character | BuffClassID (Unit 16), UIUnit Denominator 0 | 49 | 11351×2, 23×3, 51683×2, 55014×2 | 570 투명 망토, 9391 수중 부츠 (각인), 9521 수중 부츠, 54793 영웅 변신 반지 (진 데스나이트 레드) |
| StorableOnEnchant | 8712 | 창고 보관 가능 | Value 250000 | Value (Unit 1), UIUnit Denominator 0 | 35 | 7×25, 8×10 | 629 룸티스의 붉은빛 귀걸이, 630 룸티스의 보랏빛 귀걸이, 631 룸티스의 푸른빛 귀걸이, 632 룸티스의 검은빛 귀걸이 |
| StorableOnEnchant | 8712 | 창고 보관 가능 | Value 500000 | Value (Unit 1), UIUnit Denominator 0 | 10 | 4×10 | 140701 영웅의 빛나는 완력 견갑, 140711 영웅의 빛나는 민첩 견갑, 140721 영웅의 빛나는 지식 견갑, 152712 영웅의 빛나는 완력 티셔츠 |
| ShotWithoutArrow | 452 | 무형 화살 | Character | ItemClassID (Unit 4), UIUnit Denominator 0 | 2 | 2712×2 | 853 사이하의 활, 5331 사이하의 활 (각인) |
| DeleteTime | 492 | 정해진 시간에 삭제 | Character | Time (Unit 162), UIUnit Denominator - | 434 | 2018080105×1, 2019040305×13, 2019050105×2, 2019051505×2 | 34552 큰집의 솥뚜껑 (각인), 34562 작은집의 뒤집개 (각인), 34572 우리 집 보자기 (각인), 97804 파괴의 조준경 (각인) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 35112 | Time (Unit 162), UIUnit Denominator - | 1 | 0×1 | 230152 뇌신의 팔찌 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 35052 | Time (Unit 162), UIUnit Denominator - | 17 | 0×17 | 259588 아덴 기사단의 투구 (기간제), 259598 아덴 기사단의 한손검 (기간제), 259608 아덴 기사단의 체인소드 (기간제), 259618 아덴 기사단의 이도류 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 34802 | Time (Unit 162), UIUnit Denominator - | 17 | 0×17 | 266942 아덴 기사단의 창 (기간제), 267082 아덴 기사단의 갑옷 (기간제), 267092 아덴 기사단의 장갑 (기간제), 267102 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 68343 | Time (Unit 162), UIUnit Denominator - | 17 | 0×17 | 281323 아덴 기사단의 창 (기간제), 281463 아덴 기사단의 갑옷 (기간제), 281473 아덴 기사단의 장갑 (기간제), 281483 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 84502 | Time (Unit 162), UIUnit Denominator - | 35 | 0×35 | 287522 아덴 기사단의 창 (기간제), 287662 아덴 기사단의 갑옷 (기간제), 287672 아덴 기사단의 장갑 (기간제), 287682 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 107001 | Time (Unit 162), UIUnit Denominator - | 35 | 0×35 | 299851 아덴 기사단의 창 (기간제), 299991 아덴 기사단의 갑옷 (기간제), 300001 아덴 기사단의 장갑 (기간제), 300011 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 118261 | Time (Unit 162), UIUnit Denominator - | 36 | 0×36 | 304801 아덴 기사단의 창 (기간제), 304941 아덴 기사단의 갑옷 (기간제), 304951 아덴 기사단의 장갑 (기간제), 304961 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 132771 | Time (Unit 162), UIUnit Denominator - | 35 | 0×35 | 315171 아덴 기사단의 창 (기간제), 315311 아덴 기사단의 갑옷 (기간제), 315321 아덴 기사단의 장갑 (기간제), 315331 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 142152 | Time (Unit 162), UIUnit Denominator - | 1 | 0×1 | 320404 거짓말 같은 샤르나의 변신 반지 (각인) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 157763 | Time (Unit 162), UIUnit Denominator - | 35 | 0×35 | 324183 아덴 기사단의 창 (기간제), 324323 아덴 기사단의 갑옷 (기간제), 324333 아덴 기사단의 장갑 (기간제), 324343 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 178892 | Time (Unit 162), UIUnit Denominator - | 35 | 0×35 | 333982 아덴 기사단의 창 (기간제), 334102 아덴 기사단의 갑옷 (기간제), 334112 아덴 기사단의 장갑 (기간제), 334122 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 197974 | Time (Unit 162), UIUnit Denominator - | 35 | 0×35 | 340044 아덴 기사단의 창 (기간제), 340154 아덴 기사단의 갑옷 (기간제), 340164 아덴 기사단의 장갑 (기간제), 340174 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 217644 | Time (Unit 162), UIUnit Denominator - | 36 | 0×36 | 350684 아덴 기사단의 창 (기간제), 350794 아덴 기사단의 갑옷 (기간제), 350804 아덴 기사단의 장갑 (기간제), 350814 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 206861 | Time (Unit 162), UIUnit Denominator - | 1 | 0×1 | 356474 세레나의 낚싯대 |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 245332 | Time (Unit 162), UIUnit Denominator - | 34 | 0×34 | 357662 아덴 기사단의 창 (기간제), 357772 아덴 기사단의 갑옷 (기간제), 357782 아덴 기사단의 장갑 (기간제), 357792 아덴 기사단의 부츠 (기간제) |
| DeleteTime | 492 | 정해진 시간에 삭제 | DateTime 277182 | Time (Unit 162), UIUnit Denominator - | 36 | 0×36 | 367762 아덴 기사단의 창 (기간제), 367872 아덴 기사단의 갑옷 (기간제), 367882 아덴 기사단의 장갑 (기간제), 367892 아덴 기사단의 부츠 (기간제) |
| AmmoExplosionSpriteID | 2052 | - | Character | SpriteID (Unit 21), UIUnit Denominator 0 | 4 | 16430×4 | 75174 은 탄환 (각인), 110724 미스릴 탄환 (각인), 110734 오리하루콘 탄환 (각인), 179693 상급 오리하루콘 탄환 (각인) |
| HPRestoration | 23 | 체력 회복 | Character | Value (Unit 1), UIUnit Denominator 0 | 2 | 3×2 | 96454 블리오, 96904 블리오 (각인) |
| AbsoluteRegenMP | 651 | MP 절대회복 | Character | Value (Unit 1), UIUnit Denominator 0 | 14 | 12×13, 4×1 | 117694 할로윈 호박 갑옷 (각인), 143783 발키리의 배지 (각인), 143893 발키리의 고급 배지 (각인), 155984 버서커의 배지 (각인) |
| KarmaDeath | 3103 | 죽음 | Character | Value (Unit 1), UIUnit Denominator 0 | 45 | 1×1, 2×1, 3×40, 5×2 | 120692 오시리스의 양손검, 120702 오시리스의 단검, 120712 오시리스의 지팡이, 120722 오시리스의 이도류 |
| Life | 422 | 시간제한 | Character | Seconds (Unit 17), UIUnit Denominator 0 | 22 | 10800×14, 21600×1, 36000×6, 7200×1 | 121543 군터의 유물 (각인), 121553 군터의 고급 유물 (각인), 143783 발키리의 배지 (각인), 143893 발키리의 고급 배지 (각인) |
| VanishMaxDamageHPPercent | 175 | 증발 시 HP 대비 퍼센트 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 1 | 800000×1 | 126272 악운의 단검 (무너지는 섬 전용) |
| VanishPercent | 176 | 성공시 증발 확률 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 1 | 500000×1 | 126272 악운의 단검 (무너지는 섬 전용) |
| ValidLand | 3651 | ValidLand | Character | LandID (Unit 10684), UIUnit Denominator - | 2 | 44611×1, 44621×1, 44631×1, 44641×1 | 126272 악운의 단검 (무너지는 섬 전용), 134534 수박 모자 |
| TargetDamageBonus | 2461 |  추가 대미지 | NpcGroup 11063 | Value (Unit 1), UIUnit Denominator 0 | 2 | 40×2 | 127793 드래곤 슬레이어, 129653 드래곤 슬레이어 (각인) |
| RewardGroupTypeID | 3474 | - | Character | RewardGroupTypeID (Unit 10734), UIUnit Denominator - | 5 | 273×2, 284×2, 294×1 | 143893 발키리의 고급 배지 (각인), 156004 버서커의 고급 배지 (각인), 173244 발센의 문장 (각인), 185732 발센의 문장 (각인) |
| IgnoreDamageReductionPercent | 4952 | 대미지 감소 무시 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 15 | 20000×5, 40000×10 | 178714 야히의 투구, 178734 야히의 갑옷, 178744 야히의 망토, 178754 야히의 장갑 |
| MaxEquipCount | 6361 | - | Character | Value (Unit 1), UIUnit Denominator 0 | 2 | 1×2 | 178784 야히의 반지, 178864 야히의 반지 (각인) |
| RangeDamageReduction | 2192 | 원거리 대미지 리덕션 | Character | Value (Unit 1), UIUnit Denominator 0 | 2 | 5×2 | 185343 신념의 가더, 185363 신념의 가더 (각인) |
| EquipSpellClassID | 4034 | 착용 스킬: | SpellClass 44633 | TrueFalse (Unit 20), UIUnit Denominator 0 | 2 | 1×2 | 185732 발센의 문장 (각인), 185742 발센의 고급 문장 (각인) |
| EquipSpellClassID | 4034 | 착용 스킬: | SpellClass 62142 | TrueFalse (Unit 20), UIUnit Denominator 0 | 2 | 1×2 | 186842 에오딘의 스톤(각인), 186852 에오딘의 고급 스톤(각인) |
| EquipSpellClassID | 4034 | 착용 스킬: | SpellClass 62152 | TrueFalse (Unit 20), UIUnit Denominator 0 | 2 | 1×2 | 186842 에오딘의 스톤(각인), 186852 에오딘의 고급 스톤(각인) |
| EquipSpellClassID | 4034 | 착용 스킬: | SpellClass 65782 | TrueFalse (Unit 20), UIUnit Denominator 0 | 2 | 1×2 | 199822 질리언의 스톤(각인), 199882 질리언의 고급 스톤(각인) |
| EquipSpellClassID | 4034 | 착용 스킬: | SpellClass 65792 | TrueFalse (Unit 20), UIUnit Denominator 0 | 2 | 1×2 | 199822 질리언의 스톤(각인), 199882 질리언의 고급 스톤(각인) |
| EquipSpellClassID | 4034 | 착용 스킬: | SpellClass 87828 | TrueFalse (Unit 20), UIUnit Denominator 0 | 2 | 1×2 | 263808 패왕의 위엄, 263818 패왕의 위엄 (각인) |
| PierceMagicResist | 6594 | MR 무시 | Character | Value (Unit 1), UIUnit Denominator 0 | 1 | 30×1 | 186824 mr 유물 |
| IgnorePercentOfMoveSpeedDecrease | 7441 | - | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 16 | 1000000×16 | 221301 린드비오르의 완력, 221311 린드비오르의 마력, 221321 린드비오르의 인내력, 221331 린드비오르의 예지력 |
| FixedDesc | 6582 | - | DescID 1375011 | DescID (Unit 41), UIUnit Denominator 0 | 16 | 1375021×16 | 221301 린드비오르의 완력, 221311 린드비오르의 마력, 221321 린드비오르의 인내력, 221331 린드비오르의 예지력 |
| FixedDesc | 6582 | - | DescID 1730058 | DescID (Unit 41), UIUnit Denominator 0 | 8 | 1375021×8 | 271258 실렌의 완력, 271268 실렌의 완력 (각인), 271278 실렌의 마력, 271288 실렌의 마력 (각인) |
| FixedDesc | 6582 | - | DescID 1823091 | DescID (Unit 41), UIUnit Denominator 0 | 2 | 1791943×2 | 286641 발록의 핏빛 망토, 286651 발록의 핏빛 망토 (각인) |
| FixedDesc | 6582 | - | DescID 1823081 | DescID (Unit 41), UIUnit Denominator 0 | 2 | 1791943×2 | 286661 발록의 핏빛 투구, 286671 발록의 핏빛 투구 (각인) |
| FixedDesc | 6582 | - | DescID 2222554 | DescID (Unit 41), UIUnit Denominator 0 | 1 | 2222894×1 | 328364 글루딘의 환희 (각인) |
| FixedDesc | 6582 | - | DescID 2445181 | DescID (Unit 41), UIUnit Denominator 0 | 24 | 2445221×24 | 357541 기르타스의 이도류 (각인), 357571 기르타스의 체인소드 (각인), 357591 기르타스의 단검 (각인), 357601 기르타스의 양손검 (각인) |
| FinalBlowProbability | 6121 | 결정타 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 1 | 30000×1 | 226328 분노의 룬 (각인) |
| FinalBlowAdditionalScale | 6111 | 결정타 증폭 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 1 | 100000×1 | 226328 분노의 룬 (각인) |
| ElementalCriticalProbability | 8242 | 속성 치명타 | ElementalResistanceType 2 Water | Percentage (Unit 3), UIUnit Denominator 10000 | 4 | 20000×2, 50000×2 | 226892 수령의 귀걸이, 226902 수령의 귀걸이 (각인), 366438 에바의 귀걸이, 366448 에바의 귀걸이 (각인) |
| ElementalCriticalProbability | 8242 | 속성 치명타 | ElementalResistanceType 3 Air | Percentage (Unit 3), UIUnit Denominator 10000 | 4 | 20000×2, 50000×2 | 226912 풍령의 귀걸이, 226922 풍령의 귀걸이 (각인), 366458 사이하의 귀걸이, 366468 사이하의 귀걸이 (각인) |
| ElementalCriticalProbability | 8242 | 속성 치명타 | ElementalResistanceType 4 Earth | Percentage (Unit 3), UIUnit Denominator 10000 | 4 | 20000×2, 50000×2 | 226932 지령의 귀걸이, 226942 지령의 귀걸이 (각인), 366478 마프르의 귀걸이, 366488 마프르의 귀걸이 (각인) |
| ElementalCriticalProbability | 8242 | 속성 치명타 | ElementalResistanceType 1 Fire | Percentage (Unit 3), UIUnit Denominator 10000 | 4 | 20000×2, 50000×2 | 226952 화령의 귀걸이, 226962 화령의 귀걸이 (각인), 366498 파아그리오의 귀걸이, 366508 파아그리오의 귀걸이 (각인) |
| IgnoreMeleeDamageReductionPercent | 5681 | 근거리 대미지 감소 무시 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 8 | 20000×4, 50000×4 | 228533 발라카스의 완력, 228543 발라카스의 완력 (각인), 228573 발라카스의 예지력, 228583 발라카스의 예지력 (각인) |
| IgnoreRangeDamageReductionPercent | 5691 | 원거리 대미지 감소 무시 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 4 | 20000×2, 50000×2 | 228553 발라카스의 인내력, 228563 발라카스의 인내력 (각인), 271298 실렌의 인내력, 271308 실렌의 인내력 (각인) |
| IgnoreMagicDamageReductionPercent | 5701 | 마법 대미지 감소 무시 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 4 | 20000×2, 50000×2 | 228593 발라카스의 마력, 228603 발라카스의 마력 (각인), 271278 실렌의 마력, 271288 실렌의 마력 (각인) |
| HPPlusPercent | 6292 | 최대 HP | Character | ValuePercent (Unit 211), UIUnit Denominator 1 | 1 | 5×1 | 245728 아덴의 명예 (각인) |
| PVPDamageReductionPercent | 7818 | PVP 대미지 감소 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 8 | 50000×8 | 253282 에이르의 구원, 253292 에이르의 구원 (각인), 322062 스모커의 전투 스톤, 333184 군터의 전투 스톤 |
| IgnorePVPDamageReductionPercent | 7828 | PVP 대미지 감소 무시 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 16 | 50000×16 | 263168 에이르의 결의, 263178 에이르의 결의 (각인), 271258 실렌의 완력, 271268 실렌의 완력 (각인) |
| ChangeGradeID | 9542 | - | Character | GradeID (Unit 271), UIUnit Denominator - | 2 | 3×2 | 268322 암흑기사단의 방패 (기간제), 341304 공허의 방패 (기간제) |
| DecreaseCasterSpellProb | 8972 | - | SpellClass 47422 | Percentage (Unit 3), UIUnit Denominator 10000 | 8 | 10000000×8 | 271258 실렌의 완력, 271268 실렌의 완력 (각인), 271278 실렌의 마력, 271288 실렌의 마력 (각인) |
| DecreaseCasterSpellProb | 8972 | - | SpellClass 104632 | Percentage (Unit 3), UIUnit Denominator 10000 | 8 | 10000000×8 | 271258 실렌의 완력, 271268 실렌의 완력 (각인), 271278 실렌의 마력, 271288 실렌의 마력 (각인) |
| DecreaseCasterSpellProb | 8972 | - | SpellClass 58892 | Percentage (Unit 3), UIUnit Denominator 10000 | 8 | 10000000×8 | 271258 실렌의 완력, 271268 실렌의 완력 (각인), 271278 실렌의 마력, 271288 실렌의 마력 (각인) |
| ItemEquipEffectSpriteID | 10112 | - | Character | SpriteID (Unit 21), UIUnit Denominator 0 | 2 | 6082×2 | 286632 샤르나의 영웅 변신 반지 (각인), 320404 거짓말 같은 샤르나의 변신 반지 (각인) |
| KarmaLife | 3093 | 생명 | Character | Value (Unit 1), UIUnit Denominator 0 | 57 | 1×4, 14×2, 2×6, 3×30 | 289002 아덴 기사단의 룬소드 (기간제), 289012 아덴 기사단의 룬소드 (기간제), 290812 기사단의 룬소드 (각인), 291602 페트라의 영광 |
| FishingPower | 10841 | 제압력 | Character | Value (Unit 1), UIUnit Denominator 0 | 6 | 15×1, 20×2, 25×1, 30×1 | 303021 평범한 낚싯대, 303051 튼튼한 낚싯대, 303591 훌륭한 낚싯대, 303601 마르코의 특제 낚싯대 |
| FishingLengthManualBenefit | 10951 | 미니게임 길이 보너스 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 6 | 15000×1, 30000×2, 35000×1, 40000×1 | 303021 평범한 낚싯대, 303051 튼튼한 낚싯대, 303591 훌륭한 낚싯대, 303601 마르코의 특제 낚싯대 |
| FishingWaitTimeDecPercent | 10851 | 미끼 활성도 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 6 | 100000×1, 300000×2, 450000×1, 600000×1 | 303021 평범한 낚싯대, 303051 튼튼한 낚싯대, 303591 훌륭한 낚싯대, 303601 마르코의 특제 낚싯대 |
| FishingExpAmplifier | 10881 | 낚시 경험치 획득량 증가 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 6 | 1000000×1, 200000×1, 2000000×1, 500000×2 | 303021 평범한 낚싯대, 303051 튼튼한 낚싯대, 303591 훌륭한 낚싯대, 303601 마르코의 특제 낚싯대 |
| FishingCoefficientWeighting | 10861 | 월척 탐지 | Character | Value (Unit 1), UIUnit Denominator 0 | 5 | 20×2, 25×1, 30×1, 50×1 | 303051 튼튼한 낚싯대, 303591 훌륭한 낚싯대, 303601 마르코의 특제 낚싯대, 314354 암흑룡의 낚싯대 |
| FishingDifficultyReduce | 10981 | 낚시 미니게임 난이도 감소 | Character | Value (Unit 1), UIUnit Denominator 0 | 1 | 1×1 | 303601 마르코의 특제 낚싯대 |
| TeleportControl | 154 | 순간이동 조종 가능 | Character | TrueFalse (Unit 20), UIUnit Denominator 0 | 1 | 1×1 | 314541 순간이동 조종 반지 (각인) |
| DecreaseTeleportMPPercent | 11231 | 텔레포트 MP 소모 감소 | Character | ValuePercent (Unit 211), UIUnit Denominator 1 | 1 | 100×1 | 314541 순간이동 조종 반지 (각인) |
| DiscountTeleportCurrency | 11191 | 보너스 적용 시 아데나/다이아 비용 할인 | Character | CurrencyDiscountID (Unit 11331), UIUnit Denominator - | 1 | 11×1 | 314541 순간이동 조종 반지 (각인) |
| AdditionalUIFeatureForTeleportControl | 11241 | - | Character | Value (Unit 1), UIUnit Denominator 0 | 1 | 1×1 | 314541 순간이동 조종 반지 (각인) |
| HitSpecialResistanceScale | 12054 | 상태 이상 적중 증폭 | SpecialResistanceTypeGroup 24 | Percentage (Unit 3), UIUnit Denominator 10000 | 1 | 500000×1 | 328244 [테스트] 동종봉 반지 (각인) |
| HitSpecialResistanceScale | 12054 | 상태 이상 적중 증폭 | SpecialResistanceTypeGroup 14 | Percentage (Unit 3), UIUnit Denominator 10000 | 1 | 50000×1 | 328364 글루딘의 환희 (각인) |
| IncreaseNpcItemDropAmount | 6322 | 아데나 드롭량 | Character | ValuePercent (Unit 211), UIUnit Denominator 1 | 3 | 20×3 | 333164 군터의 성장 스톤, 349801 케레니스의 성장 스톤, 365553 할파스의 성장 스톤 |
| IncreaseNpcItemDropAmount | 6322 | 아데나 드롭량 | ItemClass 26 | ValuePercent (Unit 211), UIUnit Denominator 1 | 1 | 10×1 | 369102 찬란한 고대 목걸이 (기간제) |
| EinasadBlessAbsolutePercent | 4972 | 아인하사드의 축복 충전 보너스 | Character | ValuePercent (Unit 211), UIUnit Denominator 1 | 3 | 50×3 | 333164 군터의 성장 스톤, 349801 케레니스의 성장 스톤, 365553 할파스의 성장 스톤 |
| ConstitutionScale | 10242 | CON | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 50000×2 | 335782 로웬델의 망토, 335792 로웬델의 망토 (각인) |
| WisdomScale | 10262 | WIS | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 50000×2 | 335782 로웬델의 망토, 335792 로웬델의 망토 (각인) |
| CharismaScale | 10272 | CHA | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 2 | 50000×2 | 335782 로웬델의 망토, 335792 로웬델의 망토 (각인) |
| CannotEquipItemIdentityGroup | 3861 | 아이템군(각인, 비각인)에 대한 착용 시간 제한 디버프에 사용 | ItemIdentityGroup 13 | TrueFalse (Unit 20), UIUnit Denominator 0 | 2 | 1×2 | 345273 룸티스의 적마 귀걸이, 346913 룸티스의 성장 귀걸이 |
| CannotEquipItemIdentityGroup | 3861 | 아이템군(각인, 비각인)에 대한 착용 시간 제한 디버프에 사용 | ItemIdentityGroup 24 | TrueFalse (Unit 20), UIUnit Denominator 0 | 1 | 1×1 | 351994 세마의 반지 (기간제) |
| AmmoEffectSpriteIDByWeapon | 13404 | - | Character | SpriteID (Unit 21), UIUnit Denominator 0 | 2 | 29554×2 | 357611 기르타스의 활 (각인), 362411 기르타스의 활 |
| IgnoreResistIgnoreDamageReductionPercent | 13642 | 대미지 감소 효율 무시 | Character | Percentage (Unit 3), UIUnit Denominator 10000 | 8 | 20000×8 | 366438 에바의 귀걸이, 366448 에바의 귀걸이 (각인), 366458 사이하의 귀걸이, 366468 사이하의 귀걸이 (각인) |

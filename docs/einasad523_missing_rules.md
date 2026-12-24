# 아인하사드의 축복 (523) — 표에 없는 세부 규칙

원본 523 정의 표(EinasadLevel, EinasadBenefit, EinasadBenefitType,
EinasadVariable, LevelEinasadBlessRecharge, ItemConsumeRate, Bonus/BonusType,
BuffClass, DescData_Korean)로 **확정되는 것만** 구현했다
(`scripts/einasad/einasad523_rules.gd`, `scripts/ainhasad_service.gd`,
`scripts/loot/source523_item_effects.gd`). 아래는 표에 없어 지어내지 않고
거부·보존하거나 기존 TWILIGHT 값을 유지한 항목이다.

## 구현된 것 (표로 확정)

| 규칙 | 근거 행 | 동작 |
|---|---|---|
| 축복 단위 | EinasadVariable #42 = 6000 | 원본 값 ÷ 6000 = 화면 포인트 |
| 단계 구간 | EinasadLevel Level0/1/2 CumulativeValue 0 / 1,200,000 / 599,994,000 | 0 → 0단계, 1~200 → 1단계, 201~99999 → 2단계 (설명문 "1~200구간", "201~9999구간"과 일치) |
| 단계별 경험치·아데나 | EinasadBenefit (Unit Percentage, 100 기준) | 0단계 ×1/×1, 1단계 ×4/×1.5, 2단계 ×7/×2. 100 기준인 근거: 특별한 축복 버프(BuffClass 59142) 설명 "경험치 획득률 1000% / 아데나 획득률 200%" = 3단계 +900/+100 |
| 단계별 획득 제한 | EinasadBenefit GetItem DescID 155361 / 155371 | 0단계는 ItemClass.EinasadLevel이 0인 아이템만, 1단계 이상 "모든 장비 및 아이템 획득 가능". 퀘스트에 필요한 아이템은 0단계에서도 드롭 (`scripts/loot/zero_blessing_drop523.gd` QUEST_ITEMS, 아이템마다 이유) |
| 드래곤의 보호 | BuffClass 54252 EinasadFixedLevel 1 | 축복 0이어도 1단계 혜택 (기존 타이머 유지) |
| 충전 상한 | EinasadLevel2 / 6000 = 99999, 아이템 EinasadBlessMaxNeturalRechargeValue 599,994,000 | 충전은 99999에서 멈춤 (저장된 더 큰 값은 지우지 않고 추가 충전만 막음) |
| 아이템 고정 충전 | EinasadBlessAbsolute ÷ 6000 (설명 "(충전량 : N)" 대조) | #549 드래곤의 다이아몬드 +100 등 (PR #392) |
| 드래곤의 비약 레벨 충전 | Bonus LevelEinasadBlessRecharge(Unit ItemConsumeRateGourpID) → ItemConsumeRate 그룹 31/43 | 캐릭터 레벨의 Value 포인트 충전 (예: 60레벨 725, 84레벨 1950). 설명 "({0} 레벨 충전량 : {1})" |
| 소모 감소 | EinasadSavingPercent (카드 덱·인챈트·각성 등) | 기존 `_blessing_consumption_reduction_percent()`로 처치당 소모량에 적용 (카드 덱 #397 포함 확인) |

## 표에 없는 규칙 (거부·보존 또는 기존값 유지)

1. **ItemConsumeRate 그룹 12의 의미** (85:100, 86:100, 87:200, 88:300, 89~99:400).
   아이템 설명은 "캐릭터 일정 레벨에서 충전량 보너스 제공"뿐이고, Value가
   더해지는 %인지, 배율 %인지, 1/10000 비율인지 표가 말하지 않는다.
   **사용자 결정 (2026-11-12): 더해지는 %로 해석** — 충전량 × (1 + Value/100),
   85·86레벨 ×2, 87 ×3, 88 ×4, 89레벨 이상 ×5. 그룹에 행이 없는 100레벨
   이상은 **그룹의 마지막(최고 레벨, 99) 행 값(400 → ×5)** 을 쓴다. 이 두 가지는
   표가 아니라 사용자 결정에 따른 해석이다. 85 미만은 행이 없어 보너스 없음.
   원본 경로(`source523_item_effects.gd`)와 이름 기반 옛 경로
   (`TwilightAinhasadService.charge_amount`)가 같은 결과를 낸다.
2. **드래곤의 비약 + 그룹 12 조합**: 위 사용자 결정을 같은 아이템 보너스 행이므로
   레벨 충전량에도 적용한다(예: 89레벨 2450 × 5 = 12250, 상한 99999).
   고정 충전량(EinasadBlessAbsolute>0)과 레벨 충전량이 함께 있는 경우(테스트
   아이템 #308343)의 합산 규칙은 여전히 불명 → 보존.
3. **LevelEinasadBlessRecharge 표의 ExtraRecharge** (80~84: 300,000,
   85~89: 600,000, 90: 1,200,000 … 110: 13,200,000 = 50~2200포인트):
   언제(접속·매일·시간·레벨업) 누구에게 주는지 표·설명문에 없다. 연결되는
   BonusType(10971)의 값은 이 표가 아니라 ItemConsumeRate 그룹 번호다.
   → **TWILIGHT 근사(근거 약함), 2026-11-17**: 게임 하루(05:00 기준)에 한 번, 그날 처음 캐릭터를 볼 때
   ExtraRecharge ÷ 6,000(EinasadVariable 단위)을 충전(80레벨 50 … 110레벨 2,200포인트, 기존 충전 상한까지).
   `TwilightAinhasadService.daily_extra` (끄기: `APPROX_DAILY_EXTRA`), 저장 키 `ainhasad_state.last_extra_day`.
4. **자연(시간) 충전**: EinasadVariable의 #1 600000, #4 120, #22 1200000,
   #54 4272000, #72 59142, #82 1, #92 5, #102 3, #112 4, #123 200,
   #133 10000, #143 50 은 종류 이름(EinasadVariableType) 표가 없어 의미를
   확정할 수 없다. → 기존 TWILIGHT 자연 충전(120초당 1, 200까지)을 유지.
   접속 보상형 충전도 표에 없다.
5. **처치당 소모량 공식**: 몬스터 경험치 대비 소모량 표가 없다. → 기존
   TWILIGHT 상수(`EXP_PER_BLESSING_POINT` 42000 경험치당 1)를 유지.
   웹 재확인(2026-11-20): 공식 규칙·나무위키·인벤 가이드에도 공식은 없고, 찾은 근거는
   리니지M 공식 커뮤니티 노하우 게시판의 사용자 측정 "레벨업당 아인하사드 소모량 팩트체크"
   (52→53레벨 구간, "경험치 약 4만당 1 소모")뿐이다. 현재 상수 42000과 같은 크기라
   **TWILIGHT 근사(사용자 측정 근거)** 로 유지한다. 소모는 축복 배율 적용 전 몬스터 기본
   경험치 기준(처치 1회 = 기본 경험치 ÷ 42000, 소수점 이하는 다음 처치로 이월).
   ConstantData `EinasadConsumLimit`=201 의 사용처(2단계 하한과 같은 값)도 불명.
6. **Experience 표의 Einasad 열**: `EinasadReduction`(60레벨 20 … 160레벨 40),
   `EinasadSpecialBlessValue`(80레벨 10000, 91레벨 200000 …),
   `EinasadAdditionValue/Percent`(전부 0)의 단위·적용 대상이 없다.
   → **TWILIGHT 근사(근거 약함), 2026-11-17**: `EinasadReduction`(60레벨 20 … 160레벨 40)을 축복 소모 감소 %로 읽어
   기존 장비·카드 감소에 더한다(`TwilightAinhasadService.level_reduction_percent`, 끄기: `APPROX_LEVEL_REDUCTION`).
   `EinasadSpecialBlessValue`는 꺼진 콘텐츠(7. 특별한 축복)라 미적용, `EinasadAdditionValue/Percent`는 전부 0.
7. **특별한 축복(Level_SpecialBless, 3단계)**: ContentsControl
   `EinasadSpecialBless` Enable=false (523에서 꺼진 콘텐츠). 버프 59142의
   "축복 소모 없음"도 꺼진 콘텐츠라 연결하지 않음.
8. **드래곤의 수정(Level_DragonCristal, 4단계)**: 버프 59352는 "[테스트]"
   항목이고 효과 설명이 비어 있다. → 미적용.
9. **0단계 GetItem의 비장비 아이템**: 해결(2026-12-24). ItemClass.EinasadLevel이
   아이템마다 정한다 (0 = 항상, 1 = 1단계부터). 예전의 "거래 불가 장비만" 규칙은
   쓰지 않는다. 퀘스트에 필요한 아이템만 예외로 둔다.
10. **EinasadBlessIncreasePercent / EinasadBlessPercent / EinasadExperienceBenefit /
    NoEinasadAddtionalDamage** BonusType: 일부 버프에 값이 있으나 단위·계산식
    설명이 없어 연결하지 않음 (충전 보너스 %는 기존 `blessing_charge:percent`
    소비자만 유지).

시험: `tests/clan523_approx_test.gd` (일일 추가 충전 1회·저장 유지, 60레벨 감소 +20%).

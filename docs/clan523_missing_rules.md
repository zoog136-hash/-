# 523 혈맹 — 로컬 1인 혈맹으로 연결한 것과 표에 없는 규칙

사용자 결정(2026-11-11): 원본 표 자료가 충분한 것만 구현하고, 표에 없는 세부 규칙은 지어내지 않고 여기에 남긴다.
이 문서 앞부분은 최초 조사 기록이다. 현재 TWILIGHT는 AI 유저로 혈맹원·가입·외교·레이드를 지원하며 이후 사용자 결정은 6~7장을 따른다.
기준: 원본 정의 ZIP `tables/source.zip`(기존 로더 `current523_definition_rows`), 실제 팩 `smoke523/root_ui`로 확인.

## 1. 연결한 것 (`scripts/clan523/clan523.gd`, 저장 키 `clan523`)

| 원본 표 | 쓰는 값 | 게임 |
| --- | --- | --- |
| ClanCreateGameClass (1행) | GameClassID 8 = 군주 | 원본은 군주만 창설. 사용자 결정(2026-11-21)으로 TWILIGHT는 모든 직업이 창설 가능 |
| ClanPolicies CreateLevelCondition / CreateCommission | 30레벨 / 아데나 100,000 (Unit 4, ItemClassID 26) | 창설 조건·수수료 |
| ClanMemberRankType Owner | DescID → "군주" | 창설자 직위 |
| ClanExperience (20행) | 레벨 L의 CumulativeExperience = L을 마치는 누적 경험치 (20레벨 999,999,999,999,999 = 상한) | 혈맹 레벨 1~20, 새 혈맹은 1레벨 |
| ClanDonate (3행) + CurrencyUnitClass | 일반 아데나 200,000 / 고급 Gem 100 / 최고급 Gem 300 (Gem = Intangible 2 = 다이아) | 혈맹 기부 3종 |
| ClanDonateReward (17행) | ClanExperience 90/150/500 · 명예 코인 600/4,000/12,000 · 기사단의 기부 증서 3/2/6 · ClanDonatePoint 90/150/500 | 기부 보상 (지급 가능한 것만, 아래 3) |
| ClanPolicies DonateExpRatio / MaxDonateCount / WeeklyMaxDonatePoint | 1배 / 5회 / 52,500 | 경험치 배율, 하루 기부 횟수, 주간 포인트 상한 |
| ClanDonatePolicy (3행) | DailyMaxDonatePoint 7,500 / 52,500 / 52,500 | 종류별 하루 기부 포인트 한도 |
| ClanDonateWeeklyReward (6행) | 3,000~52,500 포인트 → Reward | 주간 보상 수령 버튼 (지급 소유자가 있는 품목만, 아래 3) |
| ClanReward (20행) → Reward(Buff) → BuffClass "[혈맹] 버프 N단계" → BuffBonus → Bonus | 레벨별 효과 190행 중 **181행 적용** | 혈맹이 있는 동안 상시 버프 (기존 아이템 버프 소비처 `_active_item_buff_total`, 마법 대미지는 `_catalog_damage_bonus`) |
| UIClanBenefit (20행) | ContentsDescID 문구, BuffIconAssetID | 혈맹 창의 레벨 혜택 목록·원본 아이콘(이미지 팩이 풀어 줄 때만) |
| Emblem.OpenGrade (#408) | 혈맹 레벨 | 혈맹이 있으면 그 레벨까지 Predefined 문장 선택 (혈맹 없음 = 기존처럼 1레벨, 42개) |
| MerchantGoods ClanLevelMin · LimitMinClanLevel | 두 값 중 큰 값 이상의 혈맹 레벨 | 혈맹 상인 판매행 조건 (아래 2) |

버프 적용 예: 1레벨 경험치 +1%(ExperienceAdditionPercent 10000 ÷ UIUnit 분모 10000), 13레벨 HP+48·MP+48·AC 2·리덕션 2·근/원/마법 대미지·명중 +2·경험치 +2%,
20레벨 HP+70·AC 3·리덕션 3·대미지·명중 +2·경험치 +2%.
레벨 판정: 누적 경험치 ≥ 레벨 L의 CumulativeExperience 이면 L+1 (예: 3,999 = 1레벨, 4,000 = 2레벨).
하루·주간 경계는 사용자 결정(2026-11-09)의 게임 달력: 매일 KST 05:00, 주간은 기존 `domination_stone_runtime.week_key`.

## 2. 혈맹 상인 (MerchantGoods 91 / 833 / 1164 / 1371)

- 서버 선택 규칙은 표에 있다: 판매 NPC의 EarthObjectSpawn.ServerLimitSetID → ServerLimit(ServiceRegionCode, WorldNo).
  게임의 서버 프로필(`current523_server_profile`, 오프라인 KR 1서버)에 맞는 세트는 **762 하나**이고 그 NPC가 상인 91
  "[기란][라이브] 혈맹 상인"(EarthObject 621, 스폰 811 "[기란] 혈맹상인^린", 재화 ClanCoin = 명예 코인)이다.
  → `data/shop/source523_npc_local_rules.json`에 91만 추가. NPC 서버 스폰 조건은 이제 서버 프로필로 판정한다.
- 833(세트 782, WorldNo 221~ 리부트)·1164(세트 828, 191~ 신서버)는 서버 프로필과 맞지 않아 닫힘(172+181행).
  1371(138행)은 EarthObjectUnit에 상인 연결 NPC가 없어 닫힘.
- 91의 183행 판정: 혈맹 레벨 조건 → 로컬 혈맹 레벨. LimitRepeatedBuyCardID(168행) → 그 카드가 그 원본 스킬서 자신의
  BuffCard인지 확인하고, 이미 배운 주문이면 재구매 차단(기존 마법상인 "습득 후 재구매 차단"과 같은 해석),
  원본 학습 조건(직업·레벨)이 안 맞으면 차단.
- 가격: 기존 TWILIGHT NPC 가격 정책(원본 ItemClass.Cost × Percentage, 재화는 NPC의 원본 재화 = 명예 코인)을 그대로 쓴다.
  (2026-11-12 결정 전) 혈맹 순간이동 주문서 10,000 · 카운터 매직 500,000. 결정 후에는 환율 100으로 나눈다(아래 결정 (2)).

### 실제 팩 측정 (smoke523/root_ui, 실제 Main)

| 상태 | 상인 91 구매 가능 행 |
| --- | ---: |
| 이번 변경 전 (혈맹 조건이 있으면 전부 거부, 서버 세트 762 스폰도 거부) | 0 / 183 |
| 혈맹 없음 | 0 / 183 (모두 "혈맹 레벨 N 필요") |
| 혈맹 1레벨 | 0 / 183 (최저 조건이 2레벨) |
| 혈맹 20레벨 · 85레벨 · 명예 코인 충분, 직업별 | 군주 5 · 기사 6 · 요정 9 · 마법사 12 · 다크엘프 7 · 광전사 2 · 총사 3 · 투사 4 · 암흑기사 5 · 신성검사 5 · 사신 5 · 뇌신 8 · 마검사 7 |
| 위 합집합(어느 직업이든) | **49 / 183** |

군주로 구매 → 보관함 수령 → 사용(습득) → 같은 행 재조회 "이미 습득함" 까지 실제 Main에서 확인
(마법서 (브레이브 멘탈)(혈맹상점), 결정 전 명예 코인 16,000,000 → 결정 후 160,000).
군주 기준 남은 막힘: 다른 직업 스킬서 126, 스펠 그룹 마스터리 조건 10, 원본 물리 공급 없음(축복 순간이동 주문서 등) 10,
LimitBuffCardID 23, 기존 스킬 연결 없음 4, 스킬 실행 보류 3, 직위 조건 1, 원본 더미 1.

## 사용자 결정 2026-11-12

표에 없던 두 가지(아래 3장 1·3번)를 사용자가 정했다. 원본 값이 아니라 **TWILIGHT 해석**이다.

### (1) 사냥 경험치의 일부를 혈맹 경험치로

- 규칙: 몬스터 처치 1회에 캐릭터가 실제로 얻은 경험치(축복·장비·지역 배율 적용 후 `gained_experience`) ×
  **9%(TWILIGHT 값)** × 원본 ClanPolicies `HuntingExpRatio`(1) = 혈맹 경험치. 1 미만의 나머지(1/100 단위)는
  저장 값 `hunt_carry`(0~99)로 다음 처치에 넘긴다. 혈맹이 없으면 아무것도 쌓이지 않는다.
- 표 제한 우선: 혈맹 경험치는 ClanExperience 마지막 레벨의 누적 값(999,999,999,999,999)에서 멈춘다. 주간 상한
  (WeeklyMaxDonatePoint)과 하루 한도(MaxDonateCount·DailyMaxDonatePoint)는 **기부 포인트·기부 횟수** 제한이라 사냥
  경험치에는 걸리지 않는다(표가 사냥에 거는 제한은 없다). ClanExperienceAbsoluteValue(20,000)·MissionExpRatio는
  여전히 뜻이 표에 없어 쓰지 않는다.
- 9%의 근거(계산): TWILIGHT 경험치 곡선(`data/experience_progression_v1.json` calibration)의 기준 사냥은
  65레벨, 기준 몬스터 경험치 1,200 × 아인하사드 축복 4배 = 처치당 4,800, 리니지M 실측 1시간 581마리.
  → 시간당 캐릭터 경험치 581 × 4,800 = 2,788,800.
  - 9% → 시간당 혈맹 경험치 250,992.
  - 혈맹 13레벨(누적 10,010,000) ÷ 250,992 ≈ **39.9시간**, 10레벨(3,850,000) ≈ 15.3시간, 15레벨(30,000,000) ≈ 119.5시간.
  - 축복 없이(처치당 1,200) 사냥하면 4배 느리다(13레벨 약 160시간). 기부(하루 최대 약 2,500)는 따로 더해진다.
  - 비교: 10%는 13레벨 35.9시간, 8%는 44.9시간. "13레벨까지 수십 시간"에 맞춰 9%로 정했다.
- 저장: 경험치는 처치 때 메모리에 쌓이고 기존 자동 저장(1분)·종료 저장으로 저장된다. 혈맹 레벨이 오르면 바로
  지연 저장을 요청한다. #435 저장(`hunt_carry` 없음)도 그대로 불러온다.

### (2) 혈맹 상인 가격 = 기존 가격 ÷ 명예 코인 환율 100 (올림)

- 원본 Currency.ExchangeRate(ClanCoin 100)를 NPC 원본 재화 가격의 나눗수로 쓴다. 나누어떨어지지 않으면 올림, 최소 1.
  예: 마법서 (브레이브 멘탈) 16,000,000 → **160,000**, 혈맹 순간이동 주문서 10,000 → 100, 카운터 매직 500,000 → 5,000.
- 아데나(환율 1)로 파는 기존 상인(13·40·514 등)은 바뀌지 않는다. 이미 결제된 보관함 주문은 결제 당시 금액 그대로다.

## 3. 표에 없는 규칙 (지어내지 않음)

1. ~~사냥 혈맹 경험치~~ → 사용자 결정 2026-11-12 (1)로 해결(TWILIGHT 9% × HuntingExpRatio).
   남은 것: MissionExpRatio 1, ClanExperienceAbsoluteValue 20,000 은 무엇에 쓰는지 표에 없어 쓰지 않는다(혈맹 미션 없음).
2. **MaxDonateCount 5의 기간.** UnitId 1(Value)만 있고 기간이 없다. DailyMaxDonatePoint와 같은 하루(05:00)로 적용.
3. ~~Currency.ExchangeRate~~ → 사용자 결정 2026-11-12 (2)로 해결(가격 ÷ 환율, 올림). Gem 825 등 다른 재화의 환율은
   다이아로 파는 NPC가 열려 있지 않아 적용 대상이 없다.
4. ~~아인하사드 기부 보상~~ → **TWILIGHT 근사(근거 약함), 2026-11-17**: Unit Einasad(242) 2,500 / 7,500 = 표시 축복 포인트.
   근거: 같은 단위를 쓰는 MarketProduct 상품(83593~83623)의 수량이 100·200·300·1000으로 표시 포인트 크기이고,
   원본 축복 단위(EinasadVariable 6,000 = 1포인트)라면 2,500은 1포인트도 안 된다. 기존 충전 상한(`charge_cap`)까지 충전·저장.
5. **지급 소유자가 없는 보상**: 기사단의 증표(215394, 화폐지만 게임 지갑 없음) 60/200/600 → 미지급.
   주간 보상 결속의 주화(353752, 화폐·지갑 없음) 5종, 특별한 뿔피리 선택 상자(353592, Life 미지원) → 수령 거부(수령 기록도 안 남김).
6. **혈맹 이름 규칙.** 길이·금지어 표가 없다(금지어는 사용자 범위 밖). TWILIGHT 기술 제한 1~16자.
7. **ClanContentLevelRestriction (12행).** ClanContentTypeID(1~111)의 이름 표가 없어 어떤 기능인지 알 수 없다. 화면에는
   UIClanBenefit 문구만 보인다.
8. ~~혈맹 버프 효과 중 소비처 없는 것 9행~~ → **TWILIGHT 근사, 2026-11-17**: RangeEvasion 5행(16~20레벨) → 기존 원거리 회피 ER
   (`world._effective_er`), PierceMeleeEvasion·PierceRangeEvasion 각 2행(19·20레벨) → 기존 근거리·원거리 명중의 "회피 무시" 항목
   (장비 `melee/ranged_evasion_ignore`와 같은 자리). 20레벨: ER +5, 근거리·원거리 명중 +2.
9. **MerchantGoods 91 남은 막힘**: LimitBuffCardID 23행(신화 변신 카드 보유 조건 — 카드 보유 판정 규칙 없음 →
   **TWILIGHT 근사 2026-11-16**: 그 원본 카드를 보유하면 구매 가능, `scripts/cards/card_requirement523.gd`),
   혈맹 레벨 15·16·17·19 행은 레벨 도달 필요.
   **TWILIGHT 근사(근거 약함), 2026-11-17**: LimitClanMemberRank(bool) = 직위 보유 → 로컬 창설자(군주)는 항상 충족.
   DaysAfterClanJoin·LimitDaysAfterClanJoin(상인 123 9행, 모두 7) = 혈맹 창설 후 지난 일수(1인 혈맹이라 가입일 = 창설일) ≥ 7.
   (상인 91·123·1371 행은 공성 시간 조건 `AvailableSiegeTime`으로 여전히 막힌다 — 공성은 범위 밖.)
10. **혈맹 전용 아이템 (현재 집계 33종 사용 거부·지급 불가, 이름 "[혈맹]" 105종 중)**: 특수-신화 스킬서 22종
    (학습 조건에 신화 변신 카드 필요 — `source_skill_limit_card_requirement_unresolved` → **TWILIGHT 근사 2026-11-16**: 카드를 보유하면 학습), 속성 강화·변환 주문서 5종,
    마법서·정령 수정 등 효과 소유자 없음 6종. 혈맹 규칙이 아니라 스킬·강화 쪽 미연결이라 이번에 연결하지 않음.
    이전 감사(사용 101 · 지급 178)는 그 뒤 PR들(#423 선택 상자 등)로 대부분 연결됨.
11. ~~성장의 뿔피리·전투의 뿔피리(350562·350572, ClanRewardOnItemUse)~~ → **TWILIGHT 근사, 2026-11-17**
    (`current523_native_item_projection.source_clan_horn`): "혈맹원 전원" = 1인 혈맹의 본인. ClanRewardOnItemUse → Reward(Buff, Amount 초)
    → BuffClass. 성장 = 경험치 +20% 1,800초, 전투 = PVPDamageReductionPercent 3% → 몬스터 대상 대미지 감소 3% 600초
    (사용자 결정 2026-11-16 13:46: PvP 수치는 몬스터 대상 수치 — player_skills523 PVP_TARGET_TO_NPC). PVPPierceDamageReductionPercent 3%(상대 리덕션 무시)는 몬스터 쪽 대응 항목이
    없어 목록에만 남김. Life(259200초)는 기존 아이템 수명 규칙(#587). 시험: `tests/clan523_approx_test.gd`.
12. **Reward.RewardGetTimeTypeID / ClanOnly / UseImmediately**: 혈맹 보상 행에서 의미 표가 없어 읽지 않음.

## 4. 온라인 전용 (범위 밖)

(가입·혈맹원·직위, 적대·동맹, 혈맹 레이드는 사용자 지시 2026-12-08로 AI 유저 혈맹원과 함께 연결됨 → 6장.)
연합(Coalition), 혈맹 채팅·음성·푸시, 혈맹 순위·기부 순위(ClanExpLeaderBoardReward, RankCount),
레이드 혈맹원 분배(MemberShareList, MemberShareTaxPercent), 혈맹 퀘스트(ClanQuest 5행 전부 IsTest=1), 경매·분배(Auction*, ClanItemDistribute*), 혈맹 아지트, 공성 상인(123),
서버 이전, 혈맹 컬렉션(ClanCollectionMaterial 5행, 컬렉션 본체 표 없음).

## 5. 초기 원본 UI 팩 조사 (현재 연결은 7장)

원본 클라이언트에는 `UI/Clan/` CSB가 많지만(Clan_All, Clan_Popup_Benefit, Clan_List_Join_Donate_A/B/C …), 523 UI 추가 팩
(`main_pack5`, manifest e25584b0…)에는 문장 팝업 5개(Clan_Popup_Symbol, Clan_Tab_Mark, Clan_Tab_Mark_Request,
Clan_Mark_FlagSlot, Clan_Mark_FlagSlot_Set)만 들어 있다. 그래서 혈맹 창은 기존 일반 창(텍스트·버튼)으로 만들고, 그림은
그리지 않았다(레벨 아이콘만 원본 AssetView로 연결). 원본 창으로 바꾸려면 추가 팩에 위 CSB와 그 텍스처를 넣어야 한다.

## 6. 혈맹원 · 가입 · 직위 · 적대 · 동맹 · 혈맹 레이드 (사용자 지시 2026-12-08)

"혈맹 시스템도 원본처럼 제작해" — 선택 범위: 가입·혈맹원·직위, 적대·동맹, 혈맹 레이드. 다른 혈맹원은 TWILIGHT AI 유저
(`scripts/ai_users`)다. 전체 메뉴 → **혈맹 관리** 창(`scripts/clan523/clan523_manage_panel.gd`). 규칙 `clan523_society.gd`,
레이드 `clan523_raid.gd`, 시험 `tests/clan523_society_test.gd`.

원본 표 값 그대로:
- ClanPolicies: JoinLevelCondition 30, MaxMemberCount 50(군주 포함), MaxEnterMemberCount 50(대기 신청), MaxTodayJoinMemberCount 50,
  RejoinDuration 1440, MaxEnemyClanCount 120, MaxAllyClanCount 30, EnemyDiplomacyDeleteTimeLimit 86400,
  ClanRaidRankMax 3, ClanPartyMaxSize 15.
- 직위: ClanMemberRank 중 Priority > 0 인 군주(1명)·수호(MemberCount 5)·일반(0 = 제한 없음). 정예(Priority -1)·수련(ClanMemberRank 행 없음)은 쓰지 않는다.
  새 혈맹원은 마지막 직위(일반).
- 레이드: ClanRaidClass(IsEnabled, Cost × CostItemClassID 8102 차원의 열쇠, MinClanLevel) + 같은 ID의 ClanBossRaidView(TimeLimit 3600, DescId)
  + 그 DescId를 가진 NpcClass "[혈맹레이드]BOSS_…" 행(HP·MP·AC·MR·Sprite, NpcAttack 첫 비주문 공격) + ClanRaidRankReward(Rank 1~3 → [엠블럼]).
  ServerLimitsetID가 있는 할파스 2행은 서버 이벤트라 닫아 둔다 → 7개 레이드.
- 차원의 열쇠 획득: 원본 ItemCraft 2362(재료 4종 + 아데나 500,000) 제작 결과 — 기존 제작 경로가 연결되어 있는 만큼만 얻을 수 있다.

TWILIGHT 해석·근사:
1. RejoinDuration·EnemyDiplomacyDeleteTimeLimit 은 단위가 없다(UnitId 0). 1440 = 하루의 분, 86400 = 하루의 초로 읽는다.
   EnemyDiplomacyDeleteTimeLimit = 적대 선포 후 하루가 지나야 해제 가능. (혈맹이 없을 때의 AI 유저 창 적대 선포는 예전처럼 바로 해제.)
2. AI 유저가 가입을 신청하는 때(실시간 420초마다 1명, 처음 90초)와 AI 혈맹의 동맹 수락(적대 혈맹·PK 혈맹은 거절)은 AI 행동값이다
   (`data/ai_users/ai_user_rules.json` "clan_society").
3. 동맹 혈맹원은 플레이어·우리 혈맹원과 서로 우호. 우리 혈맹원은 우리가 적대 선포한 혈맹원과 싸운다.
4. 레이드 맵·포탈(PortalEarthObjectClassID)은 불러오지 않는다: 보스는 지금 있는 사냥터에서 플레이어 옆에 나타나고, 혈맹원 AI가
   ClanPartyMaxSize-1(14)명까지 합류한다. 보스 HP는 혈맹 50명 기준이라 AI 혈맹원 1타 = 최대 HP / 900 (TWILIGHT 값).
5. 순위는 서버의 혈맹끼리 매기는 것인데 로컬 혈맹은 하나뿐이라, 제한 시간 안에 처치하면 1위 보상을 받는다. 실패·포기 시 열쇠는 돌아오지 않는다.
   보스는 저장하지 않는다: 지도 이동·재시작 뒤에는 남은 시간 동안 HP가 가득 찬 채 다시 나타난다.

## 7. 혈맹 정보에서 관리·혜택으로 이동, 보상 복구 (2026-12-12)

- 혈맹 정보는 창설자와 실제 가입한 혈맹원을 합산한다. 대기 신청자는 제외한다. 설치된 Clan_All_Tap_Btn의 Panel_Party와 Panel_Request_Join에서 버튼 쌍을 확인한 경우 혈맹원과 신청 목록으로 연결한다. 전체 메뉴의 혈맹 관리 경로도 쓸 수 있다. (2026-12-24: 이름과 다른 화면을 열던 가입 설정·연합 버튼은 뺐다. 적대·동맹은 혈맹 정보 오른쪽의 원본 Clan_Tab_Join_Info_Enemy / _Alliance / _Request로 보이고, 등록·요청이 외교 목록을 연다.)
- 관리는 TWILIGHT 화면이다. 혈맹원·가입 신청·외교·레이드·혜택을 따로 볼 수 있다. 혜택은 UIClanBenefit과 적용 중인 ClanReward 효과를 레벨별로 표시한다. 원본 온라인 서버, 채팅, 경매, 랭킹이나 새 CSB를 추가하지 않는다.
- 기부 결과는 ClanExperience 마지막 누적치와 WeeklyMaxDonatePoint까지 실제로 더한 양을 표시한다. 기존 일일 한도·사냥 배율·직업 창설 예외·혈맹 상인 제한 면제는 유지한다.
- 새 레이드 성공 시 ClanRaidRankReward의 정확한 1위 아이템을 기존 공급자가 받지 못하면 혈맹 저장의 raid.pending_rewards에 대기 횟수를 기록한다. 키는 레이드/Reward/아이템/수량/축복 순이다. 원본 행과 다시 일치할 때 한 건씩 재시도하며 수령과 차감을 함께 저장한다. 이전 성공 이력으로 미지급을 추측해 소급 지급하지 않는다.
- 등급 보상(2026-12-24 승인): ClanRaidRankGrade(MinPercent 0 = 등급 S) → ClanRaidRankGradeReward의 아이템 행인 "토벌 상자 (S)" 1개를 1위 [엠블럼]과 같은 성공 저장에서 지급한다. 못 받으면 같은 pending_rewards에 따로 기록하고 "받기"로 한 건씩 받는다. 혈맹이 하나뿐이라 기존 1위 규칙대로 S등급이다.
  - 상자는 레이드마다 일주일에 한 번이다. 원본은 레이드별 등급·주간 순위 보상을 매주 월요일 05:05부터 우편으로 주고 05:10에 레이드를 초기화한다(UIStaticTextData_Korean `CLANRAID_ALL\LABEL_EVENT`, `HELPPOPUP_CLANRAID\ND\ND_REWARD\LABEL_1`; ClanRaidPolicy 418 = 600초). 마지막으로 받은 주(월요일 05:10 KST 시작)를 혈맹 저장의 raid.box_weeks에 레이드별로 적는다. 수령 대기 중인 상자도 받은 것으로 치며, 시계를 되돌려도 다시 받지 않는다. 필드가 없는 이전 저장은 그대로 열리고 다음 성공에서 상자를 받는다.
  - TWILIGHT 값: 상자는 우편 대신 성공 즉시 주고, 1위 [엠블럼]은 기존대로 성공 1회마다 1개다(원본은 엠블럼도 주간 우편 보상). 레이드 자체의 주 1회는 아래 "주 1회 클리어"를 따른다.
  - 같은 등급의 두 번째 행(RewardType 198 ClanCollectionItem: 결속의 인장·용의 뿔)은 혈맹 컬렉션이 없어 지급하지 않는다.
- 주 1회 클리어(2026-12-25 사용자 결정 "추천대로 해": 원본대로): 레이드마다 계정당 일주일에 한 번만 클리어한다. 성공한 레이드는 다음 월요일 05:10(KST)까지 시작할 수 없고, 실패하거나 포기한 레이드는 열쇠를 다시 내고 도전할 수 있다. 거절될 때 열쇠는 쓰이지 않는다.
  - 원본 근거: UIStaticTextData_Korean `HELPPOPUP_CLANRAID\ND\ND_PLAY\LABEL_1` "레이드별 계정당 1회 클리어할 수 있습니다.", `CLANRAID_ALL\LABEL_EVENT` "05:10에 레이드 및 랭킹이 초기화됩니다.", UIErrorTextData_Korean 15693(이미 클리어, 다음 주), 30898(계정 내 클리어 기록), 30908(계정 내 도전 중인 캐릭터). 실패는 클리어가 아니므로 막는 문구가 없다.
  - 기록은 계정 공유 저장 `clan_raid_account523`(`clan523_raid_account.gd`)의 레이드별 주와 진행 중인 레이드다. 다른 캐릭터가 레이드 중이면 그 제한 시간이 끝날 때까지 시작할 수 없다. 1위 [엠블럼]과 S등급 상자도 이 한 번의 성공에서만 나온다. 필드가 없는 예전 저장은 이번 주 클리어 기록이 없는 것으로 시작하며, 그 주 상자를 이미 받았으면 상자는 다시 주지 않는다.
  - 넣지 않은 것: 원본은 매주 월요일 04:00~05:10에 포탈 생성을 막는다(ClanRaidPolicy 408·418, 랭킹 집계 시간). 서버 집계가 없어 막지 않는다. 다음 주로 넘어가며 끝난 레이드는 처치한 시각의 주로 센다.
- 레이드 결과 저장에 실패하면 동일 플레이 중 같은 레이드에 한해 기존 종료 시각으로 재시도한다. 저장 전 앱이 종료되면 기존 저장분만 남는다. 보스·도우미·레이드 위치·열쇠와 시간 제한·기존 오프라인 순위 규칙은 6장과 같다.
- (2026-12-24) 레이드 시작은 원본 창 Clan_Popup_Raid / Clan_List_Raid(`source_main_clan_raid_window.gd`: ClanBossRaidView.MiniAssetID 그림, 열쇠 수, 혈맹레벨 잠금, 남은 시간)에서 한다. 원본 행 기록이 없으면 예전 목록으로 시작한다. 포기·대기 보상·기록은 혈맹 관리에 남는다. 이 서버군이 아닌 레이드(ServerLimitsetID)는 목록에 내지 않는다. 적대 선포와 추방은 원본 상자로 먼저 묻는다(선포 전 원본 문구는 미확인).

## 8. 혈맹 출석 (2026-12-24)

- 원본 AttendanceVersion 58(AttendanceType ClanMember_Daily): 하루 한 번 명예 코인 100, 기사단의 증표 20. 서버 세트 512는 KR 1서버를 포함한다. 저장 값 `attended_day`(게임 달력, 매일 KST 05:00)와 `attended_yesterday`(그날 보상을 정한 어제 인원)이며 예전 저장에는 없다.
- 원본 혈맹 창에는 출석 버튼이 없고 "혈맹 출석을 완료했습니다." 알림만 있다. 혈맹 창을 열 때 그날 출석이 되고 출석 현황에 "오늘 N명 / 어제 N명"을 표시한다.
- 출석 인원 보상(2026-12-25 사용자 결정): AttendanceVersion 28(AttendanceType Clan)의 5/10/20/30/40/50명 → 명예 코인 5/10/20/30/40/50. 그날 출석과 같은 저장에서 한 번 준다. AI 혈맹원은 가입한 날부터 매일 출석한 것으로 세고, 군주(플레이어)는 실제로 출석한 날만 센다. 실제 혈맹 인원보다 많이 세지 않는다.
  - TWILIGHT 해석(원본 행이 정하지 않음): 인원은 **어제** 출석 인원으로 센다. 단계는 합치지 않고 도달한 **가장 높은 단계 하나**만 준다. 바꿀 곳은 `clan523.gd`의 `attend()`와 `attendance_step()`이다.
  - 523의 출석 팝업 화면에는 58번의 두 아이템만 있고 단계 목록이 없다. 28번 행이 그 패치에서 실제로 지급됐는지는 확인하지 못했다.

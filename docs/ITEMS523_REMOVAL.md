# 523 아이템 삭제 (사용자 결정 2026-12-08)

사용자 결정: "삭제된 이벤트 아이템 다 삭제해", "미션아이템 퀘스트아이템 삭제", "옵션각성확정권 삭제".
원본 표·리소스는 그대로 두고 게임 연결만 끊는다.

- 목록: `scripts/loot/removed_items523.gd` (생성기 `tools/build_removed_items523.py`, ID별 비트만 담음)
- 판정: `scripts/loot/retired_runtime_items523.gd` = 기존 사용 불가 목록(`retired_enhancement_items523.gd`) + 이번 삭제분
- 테스트: `tests/items523_removal_test.gd` (ci_core 등록)

## 대상 (이미 사용 불가였던 ID 제외)

| 묶음 | 기준 | 수 |
| --- | --- | ---: |
| 삭제된 이벤트 아이템 | ItemClass 이름/표시 이름에 날짜가 붙은 삭제 표기("-12/30 삭제", "(삭제-2/21)", "기간삭제", "[삭제예정]", "(삭제)", "_삭제 필요"). "삭제 일자 없음", "획득 N시간 후 삭제"(사용 기한), "[삭제일자]" 태그만 있는 것, 캐릭터 삭제 티켓은 제외 | 7,502 |
| 미션 아이템 | 루틴 ItemPay 미션 3198(다크엘프 장군의 배지 #118702 ×100)·3248(약탈한 은화 #162523 ×30)의 제출 아이템. 두 미션도 목록에서 뺀다(`routine523_source.REMOVED_MISSIONS`) | 2 |
| 퀘스트 아이템(ScrollQuest) | 233개 전부 이미 퀘스트 전용 사용 불가 목록에 있음 | 0 (추가 없음) |
| 옵션 각성 확정권 | ItemCategory ScrollBuffCardAwakenRetry 중 PlayerValueReturn이 없는 것(전설 카드 각성 티켓 3, 영웅 옵션 각성 티켓 9). 같은 분류의 TJ 쿠폰은 아래 TJ 쿠폰 묶음 | 12 |
| TJ 쿠폰 | PlayerValueReturn 보너스가 붙은 모든 아이템(삭제된 TJ 서비스가 소비하던 것: 카드 합성 재도전 117, 아이템 복구 57, 각성 재도전 22) + TJ 쿠폰 보기(TJCouponViewer) 1. `docs/TJ_COUPON_REMOVAL.md` | 197 (삭제 이벤트와 4개 겹침, 합계 7,703) |

## 처리

기존 "사용할 수 없는 물품입니다." 경로와 같다: 신규 지급(드랍·상점·보상·제작·상자 모두 같은 지급 단계)과 사용을 거부하고,
상점·도감·보상 목록에서 숨긴다. **이미 가진 아이템은 지우지 않는다**(세이브 보존, 버리기는 가능).
예외: TJ 쿠폰은 사용자 결정("쿠폰 자체를 삭제해")대로 가방에 있던 것도 로드 때 한 번 지운다
(`scripts/loot/tj_coupon_items523.gd`, 세이브를 `.pre-tj-coupon-items-<sha>`로 먼저 백업, 가방 휴지통과 같은 저장 경로).

시작 베이크 데이터(아이템 템플릿·제작·도감 투영)가 읽는 기존 목록 파일은 바꾸지 않는다(OTA 시작 데이터 그대로).
그래서 투영 단계가 만든 제작법·도감 원본 행은 남아 있고, 런타임 화면·지급 단계에서 거른다.

## 카탈로그 등록 단계 제거 (시드 아카이브 재빌드 묶음)

새 시작 데이터 묶음부터 삭제분을 기본 사용 불가 목록(`retired_enhancement_items523.item`)에 합친다.
카탈로그 등록과 모든 베이크 투영(장비 규칙·카탈로그 레코드·초기 무게 등)이 처음부터 이 아이템을 만들지 않는다.
- 예외: 기간제 별칭(`item_period_aliases523`)이 아직 유효한 영구 아이템으로 합치는 기간제 사본 101종은 넣지 않는다
  (보유자는 영구 아이템을 그대로 받는다). 이들은 이전처럼 런타임 판정만 받는다.
- 보유분: 지우지 않는다. 카탈로그 레코드가 없어도 가방 이름(` · 원본#<id>`)으로 저장·불러오기 그대로 보존되고 휴지통으로 버릴 수 있다.
- 바뀌는 시작 모델: `equipment_rules`(11.96→10.40MB), `equipment_rules_catalog_records`(23.72→14.45MB),
  `equipment_rules_runtime`, `equipment_rules_cold`, `world_initial_item_weights`(1.46→0.92MB), `quest523_records`.

## 시작 모델 보존 (봉인 검증, 이전 묶음)

world.gd·장비 서비스·제작 가챠·축복 정제·카드 각성 공급·상점 카탈로그 등은 시작 모델(장비 규칙 3종·초기 아이템 무게)을
만드는 경로에 있어 기존 목록을 그대로 읽는다(새 목록으로 바꾸면 게시본과 모델이 달라져 OTA 봉인이 거부됨을 확인).
새 판정은 지급·사용·드랍·줍기·상점 구매/목록·보상/상자 창·도감 런타임에만 쓴다.

## 원본 상점 예외 (2026-12-10, `scripts/shop/market_removal_policy523.gd`)

사용자 결정 "패키지는 다 판매해."(`PACKAGE_SELL_ALL_USER_DECISION_20261210`): 원본 Package 탭 106개 행은 모두 목록·구매 가능하고,
그 상품이 이름으로 지정한 아이템(상품·보너스·추가·결제·화폐 원천)은 2026-12-08 삭제분이 아니다.
**상자 구성품도 같다**: 원본 팩 실행에서 보인 Package 상품 21개 중 13개 상자가 "사용할 수 없는 물품입니다. · 상자 보존"으로 열리지 않았다
(상자 행 자체가 날짜 표기 [BM] 아이템, 예: 361032가 상자 6개에 있음). 그래서 Package 상품의 상자가 주는 아이템을
상자를 여는 것과 같은 원본 정의 행(ItemBonus→Bonus→BonusType `LuckyBagClassID`/`SelectRewardClassID`/`MarketPurchaseID`,
LuckyBagEntityView, Reward/SelectReward/SelectRewardEntity, MarketPurchaseProduct/MarketProduct)으로 중첩 상자까지(깊이 8) 따라가
예외에 넣고, 런타임에도 항상 유지한다(`package_item`). 날짜와 무관(베이크 입력, 시계를 읽지 않음).
- 카드 뽑기 상자(MarketPurchaseID)는 ItemClass가 아니라 BuffCard를 준다. 뽑힌 스킬 카드가 가리키는 마법서는 TWILIGHT 순위 규칙(`skill_book_for`)이라 이 예외에 넣지 않는다.
- 2026-12-08 상자 행 제거(`cash_box_removed523.gd`, 공급 경로 없는 행과 그 때문에 빈 상자)는 그대로다. 그 행은 구성품 예외에 넣지 않고 따라가지도 않는다.
  삭제분과 겹치는 둘(374678 할로윈 영웅 카드 선택 상자, 365071 기사단의 증표 행운 상자)은 계속 제거된다.
- 다른 탭(OnSale)은 상품이 이름으로 지정한 아이템만 예외이고, 그 상자 구성품은 기존 날짜 규칙을 따른다.
- 열리지 않는 상자는 항상 이유를 보인다: 원본 카드 뽑기 창이 열려 있으면 `show_message`가 줄을 버리므로, 상자 거절은 시스템 메시지(우선순위 2)와 로그로 낸다(`source523_cash_packages.refuse`).

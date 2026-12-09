# 원본 상점·드롭 근거 (2026-12-09)

원본 523 테이블(`pack523/tables/source.zip`, d5192c3c)에서 최적화 세션이 조사한 결과와 사용자 결정을 기록합니다.

## 몬스터 드롭 — 확률·수량은 원본 근거 없음
- 원본 `NpcItemDropView`(46,854행)의 열은 ID, NpcClassID, ItemClassID, Bless, RequiredQuestID뿐입니다. 몬스터 → 아이템 **구성원(목록)**만 있고 확률·수량 열은 없습니다.
- `NpcClass`에도 드롭·확률 열은 없습니다(Exp만 있음).
- 던전·특수 전용 `CompetitionDungeonItemDropView`(4,727)와 `ItemDropBySpecialDungeonView`(543)에도 확률이 없습니다.
- `Reward`(36,038)와 `RewardGroup`(55)은 퀘스트·던전·랭킹 보상이고, 몬스터 처치 드롭과 이어지는 열이 없습니다.
- 게임은 구성원을 원본에서 가져옵니다(`scripts/loot/patch523_monster_drops.gd`, `native_quantity_or_rate_inferred:false`).
- **사용자 결정:** 확률·수량은 기존 `scripts/loot_drop.gd` 규칙을 유지합니다. 대체할 원본 값이 없다는 사실을 이 문서에 남깁니다.

## NPC 상점 — 가격 공식과 NPC 연결
- 원본 `MerchantGoods`(4,328행)에는 판매 품목·수량·Percentage·구매 한도는 있지만 **가격 열이 없습니다**.
- **사용자 결정(가격):** `ceil(ItemClass.Cost × Percentage × Amount / 100)`(`scripts/shop/source523_shop_economy.gd`)로 계산합니다.
  - 비아데나 NPC 재화는 원본 `Currency.ExchangeRate`로 나눕니다(사용자 결정 2026-11-12, 변경 없음).
  - 원본 Cost가 없는 아이템은 판매하지 않습니다. 이전의 TWILIGHT 기본 가격 500은 제거했습니다.
  - 정책 파일의 명시 가격(`merchant_prices.amount`)은 더 이상 원본 공식을 대신하지 않습니다.
- NPC 연결은 원본 `EarthObjectUnit`(UnitID 25 = MerchantsID)로 정해집니다. 상점은 124곳입니다.
- **사용자 결정(NPC 없는 상점):** `MerchantGoods`의 상점 192곳 중 71곳은 원본에 NPC 연결이 없습니다. 이 상점들은 열지 않습니다. 목록에 보이지 않고, 구매도 거절합니다(`source523_shop_runtime.merchant_has_npc`).
- 예전 자체 상점(`scripts/shop/consumable_stock.gd`: catalog_v19 아이템에 자체 가격 `KIND_PRICES`를 붙인 목록)은 이미 판매 목록이 비어 있었습니다. 이번에 지웠습니다.

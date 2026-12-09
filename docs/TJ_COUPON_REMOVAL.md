# TJ 쿠폰·시도 기록 삭제 (사용자 결정 2026-12-08)

사용자 지시: "각성시도 기록 등 불필요 항목들 다 삭제해 — 뽑기·각성·강화 등 전부 다", "쿠폰 자체를 삭제해",
"메뉴와 관련 코드들도 전부". TJ의 쿠폰은 원본 523 기능(TJCouponHistory 10행, TJCouponHistoryMapping 39행,
TJCouponSeason 81행, ItemClass "TJ의 쿠폰" 225행)이라 손실(가방 쿠폰 무용화, 미사용 실패 재도전 불가)을
보고한 뒤 사용자가 "전부 삭제"(B안)를 확인했다.

## 1단계 (이 변경, 봉인 생산자 입력 미변경)

- 삭제: `scripts/tj/`(coupon_service·runtime·skill_retry523·source523·view), 원본 UI 창
  `source_main_tj_retry_window.gd`·`source_main_fail_history_window.gd`, `scripts/enhancement_fail_log523.gd`.
- 메뉴: 전체 메뉴·측면 메뉴의 "TJ 쿠폰", HUD `open_tj_coupons*`, 원본 UI 기능 창 키 `tj_coupons`·`fail_history`.
- 원본 창의 실패 이력 버튼(스킬 카드·카드 합성·옵션 각성 `Nd_Fail_History`, 강화 `Btn_FailHistory`)과
  스킬 합성의 TJ 기반 `Nd_Reward`(실패 횟수/보상 받기)는 표시하지 않는다.
- 기록 쓰기: 카드 합성·옵션 각성·스킬 카드 합성 실패의 TJ 이력 기록, 강화 실패 이력 기록 제거
  (강화 실패 직후 저장 요청은 유지 — 실패가 장비를 바꾸므로).
- 저장: `tj_coupons523`, `enhancement_fail_log523`를 쓰지 않고 저장 검사 `save.check_tj_coupons` 제거.
  기존 세이브(평면·계정 공유·각 캐릭터 상태)에 있으면 로드 때 1회 `<세이브>.pre-tj-coupon-removal-<sha>`로
  백업한 뒤 키를 지운다(다음 저장부터 없음 → 다시 실행되지 않음). 백업 실패 시 기존 저장을 보존하고 막는다.

## 2단계 (봉인 후 묶음)

- `scripts/card_draw_fusion.gd`(봉인 생산자 입력)의 실패 이벤트 생성(`tj_event`, `_tj_candidate_ids`) 제거 — #1437.
- TJ 쿠폰 아이템: 처음 보고한 225는 이름에 "TJ의 쿠폰"이 들어간 행의 대략 수였다. 실제 대상은 삭제된 TJ 서비스가
  소비하던 기준 그대로 PlayerValueReturn 보너스가 붙은 196종 + TJ 쿠폰 보기 1종 = 197종(`removed_items523.gd`
  tj_coupon 묶음, 생성기 `tools/build_removed_items523.py`). 이름만 TJ인 이벤트 상자·증서·기념품은 쿠폰이 아니라 대상에서 뺐다.
  - 신규 획득(드랍·보상·상점·제작·상자)과 사용은 다른 삭제 아이템과 같은 경로로 거부.
  - 가방에 있던 쿠폰은 로드 때 한 번 삭제(`tj_coupon_items523.gd`): 세이브 백업 `.pre-tj-coupon-items-<sha>` 후 가방 휴지통
    (`inventory_item_delete.gd`)과 같은 저장으로 장부·영수증·단축키·잠금 참조까지 정리. 지금 지울 수 없는 상태(사망 등)면 다음 로드에 다시.
  - 테스트: `tests/tj_coupon_items523_test.gd`, `tests/items523_removal_test.gd`.
- #1321 `docs/ITEMS523_REMOVAL.md`의 "TJ 쿠폰 23개 유지" 문구 갱신 — 완료.

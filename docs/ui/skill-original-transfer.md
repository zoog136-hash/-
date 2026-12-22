# 스킬 자체 창 제거 준비 (2026-12-22, 기준 main 00ed63c8)

상태: **준비 문서**. 원본 팩 없이 코드만 보고 썼다. 원본 노드·문구·동작은 확인하지 않았고, 화면은 아직 바뀌지 않았다.
"미확인"은 ui52와 523 정의 표를 받은 뒤 채운다.

## 1. 자체 창과 호출처

자체 창: `scripts/ui/renewal_skills.gd` + `scripts/ui/selection_detail_sheet.gd`의 `bind_skill`/`show_skill`(상점도 이 파일을 쓰므로 파일은 남긴다).

| 호출처 | 내용 |
| --- | --- |
| `original_ui/source_main_skill_window.gd` `_open_existing_skill_actions` | 상세 보기, 길게 눌러 원본 상세를 열지 못했을 때 |
| `renewal_hud.gd` `open_skills` | 원본 스킬 창을 열지 못했을 때 |
| `renewal_hud.gd` 1210·1374행 부근 | 자체 창의 뒤로 가기 |
| `pointer_transfer.gd` `hit`·스크롤·`_tap` | 자체 목록의 끌기·탭 (퀵슬롯 멈춤 탭 수정 병합 뒤에 고친다) |

퀵슬롯 등록 창 `_open_quickslot_picker`는 스킬 외에 아이템·가방·`hud.gd`·`hud_v20.gd`도 부른다. 스킬 쪽 호출만 옮긴다.

## 2. 기능별 이전

| 자체 창 기능 | 다른 입구 | 이전할 곳 | 막힌 점 |
| --- | --- | --- | --- |
| 정보 보기 | 원본 상세 있음 | `ToolTip_HudType_Skill` | 없음 |
| 퀵슬롯 등록 | 원본 스킬 창에서 끌기 | 끌기 등록 | 없음 |
| **수호성 스킬 퀵슬롯 등록** | 없음 (`guardian:` 등록은 이 창에서만) | 미정 | 원본 수호성 창에 등록 코드 없음 |
| 수호성 스킬 사용 | 원본 수호성 창 | 원본 수호성 창 | 없음 |
| **스킬 교본 구입·습득** | 없음 (`buy_book` 호출은 이 창에서만) | 미정 | 아래 3절 |
| 소환수 명령 | 없음 | 원본 HUD/창이 있으면 원본, 없으면 작은 별도 창 | 원본 존재 미확인 |
| 스킬 사용, ON/OFF | 퀵슬롯 | 퀵슬롯 | 없음 |
| 검색·종류·직업·등급 필터 | 원본 탭(일부) | 원본에 있으면 원본 | 원본 검색 미확인 |
| 이펙트 미리보기 | 없음 | 미정 | 원본 존재 미확인 |
| 재료 구입 | — | 제거 | `buy_reagents`가 항상 false |

## 3. 먼저 정해야 하는 것: 스킬 교본

원본 책이 없는 공개 프로필 스킬은 `reference_profiles523.gd`가 "스킬 교본"(1000 + 450 × 레벨 아데나)을 붙인다.
근거는 사용자 결정 2026-12-06 "스킬은 100%구현해", 2026-12-08 (B)이다.
`catalog.buy_book`을 부르는 곳이 자체 창뿐이라, 창만 지우면 이 스킬들을 새로 배울 수 없다.
구입 입구를 옮기기 전에는 자체 창을 지우지 않는다. 가격·습득 규칙은 바꾸지 않는다.

## 4. 순서

1. 상세 보기를 원본 상세로 연결. 교본 습득·수호성 등록·소환수 명령의 새 입구를 같은 PR에 넣거나, 없으면 연결하지 않는다.
2. 원본 렌더와 GL 캡처 비교, 터치·저장·재로드 확인.
3. 자체 창과 `pointer_transfer.gd`의 자체 목록 분기 제거.

## 5. 테스트

`tests/skill_detail_original_route_test.gd`: 1단계용 초안. 현재 main에서는 5개 중 3개가 실패한다. 통과시키는 변경과 함께 `ci_core.py`에 등록한다.
연결만 보는 테스트이고 원본 모양의 근거가 아니다.

자체 창을 쓰는 `ci_core.py` 등록 테스트(새 입구로 바꾸며 검사 항목은 줄이지 않는다):

- 습득·구입 버튼: `quickslot_picker_reach_main_test`, `skill_material_engraved_main_test`, `skill_usage_sweep_main_test`, `use_refusal_text_main_test`, `skill_window_player_view_test`
- 퀵슬롯·사용 버튼: `skill_card_deck_main_test`, `skill_card_extra_pools_main_test`, `reference_skills523_main_test`
- 창 열기·포커스: `skill_navigation_focus_main_test`, `clan_merchant_aura_main_test`, `release_screens_developer_text_main_test`
- 경로 확인: `original_ui_skill_window_test`, `original_ui_basic_connections_test`(팩이 있을 때 "상세 보기 → 자체 창"을 요구하므로 1단계에서 기대값이 바뀐다), `original_ui_skill_window_tabs_test`, `retired_menu_sections_test`, `source_skill_scroll_drag_main_test`

등록되지 않은 테스트 중 자체 창을 쓰는 것: `original_skill_summon_test`(소환수 명령), `ui_selection_detail_sheet_test`, `ui_navigation_preservation_test`, `ui_pointer_transfer_test`, `ui_remaining_states_test` 등.

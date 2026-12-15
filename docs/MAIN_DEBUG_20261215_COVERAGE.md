# 2026-12-15 main 기준 디버깅: 80806e0 원본팩 검사 범위

## 고정 실행과 집계 범위

이 문서는 PR #1819의 `80806e052549e5017e4ff9c4a0e16f1ee9e9be4f`에서 완료된 [원본팩 실행 49502183728](https://github.com/zoog136-hash/-/actions/runs/49502183728)과 [최종 집계 job 152490411680](https://github.com/zoog136-hash/-/actions/runs/49502183728/job/152490411680)의 관측 기록이다. 이후 수정의 재검증 결과를 이 실행의 결과에 합산하지 않는다. 원본팩 검사는 9개 shard가 모두 완료됐고, 최종 상태는 failure다. 읽기 감사의 관측 시각은 2026-12-15 20:38:56 KST다.

| 집계 | 검사 수 | 의미 |
|---|---:|---|
| 계획된 검사 | 847 | 이 실행의 전체 검사 목록 |
| 통과 | 766 | 부분·조건부 미실행을 제외한 집계 |
| 실제 실패 | 39 | 39개 모두 개별 RESULT가 존재하는 실패 |
| 부분·조건부 미실행 | 42 | 통과로 합산하지 않음 |
| 그중 허용 목록 밖 미실행 | 36 | 아래에서 전수 분류한 대상; 실패 39개와 별개 |
| 그중 허용 목록에 있는 미실행 | 6 | 이 실행에서 실제 관측된 수 |
| 시간 초과 / 중복 | 0 / 0 | 최종 집계와 개별 결과 기준 |

`766 + 39 + 42 = 847`이다. 집계의 `completed:808`은 `766 + 42`이며, `missing:39`는 같은 실패 39개의 성공 완료 기록이 없다는 뜻이다. 추가로 실행 자체가 빠진 39개가 있다는 뜻이 아니다.

이 문서의 대상인 36개는 모두 실제 로그에서 `skipped:true`, `failures:[]`, 엔진 오류 0이었다. 별도 실행 인수 27개, 현재 팩의 별도 선택 경로 6개, GL 렌더러 조건 2개, 과거 UI44 입력 1개로 나뉜다. **현재 생략을 원본 자료 부재로 일괄 분류하지 않는다.** 기능 폐쇄로 생략된 검사는 0개이며, 실패를 생략으로 잘못 센 검사는 0개다.

| 아래 표의 그룹 | 개수 |
|---|---:|
| A: `--runtime` 인수 | 19 |
| B: 후보 ID 파일·표본 인수 | 6 |
| C: 다른 런타임 인수 | 2 |
| D: 현재 팩의 별도 선택 변수 | 6 |
| E: GL 픽셀 비교 | 2 |
| F: 과거 UI44 입력 | 1 |
| 합계 | 36 |

## 공통 근거

- [CHECKS 등록](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tools/ci_core.py#L26) CHECKS에서 이 36개 인수는 모두 빈 목록이다. [원본팩 전용 실행 설정](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tools/ci_source523_pack_checks.json#L3)은 quickslot_ui_paths와 original_ui_trade만 추가 지정한다.
- [원본팩 workflow 실행 단계](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/.github/workflows/core-source523-pack.yml#L193)은 `--source523-pack`만 공통 전달한다. [UI 경로 인수 연결](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tools/ci_core.py#L1694)는 UI receipt가 있을 때 `--pack=<root>/ui`를 추가하지만 위 검사들이 요구하는 개별 flag/env를 추가하지 않는다.
- [실패 우선 판정과 생략 판정](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tools/ci_core.py#L1211)은 프로세스 종료코드·엔진 오류·실패 RESULT를 먼저 실패 처리하고, 그 뒤 skip_reason을 읽는다. [부분 실행 marker](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/pack_presence.gd#L37)은 failures 배열을 바꾸지 않는다.
- 실제 `SOURCE523_PACK_READY`는 8개 기본 조각, 3개 add-on, 242,995개 멤버/14,512,757,120 B를 확인했다. 정의 d5192c3c…, 이미지 db51444b…, UI52 5cfa18bb…가 제공됐다. 이 섹션 수준 근거를 실행되지 않은 개별 PNG/CSB 검사의 통과로 확대하지 않았다.
- [팩의 표준 선택 변수](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/scripts/boot/source523_pack.gd#L233)은 표준 정의/이미지/UI 선택 변수를 제공한다. 6개 검사는 그 표준 변수 외 별도 이름만 읽어 미실행이다.

## 36개 경로와 실제 차단 요인

아래 경로 링크는 모두 고정된 80806e0 소스다. `checks`는 각 부분 실행에서 수행한 단언 수이며, 원본 전체 검사의 통과 수가 아니다.

| 그룹 | 검사 경로 및 생략 판정 행 | 실행된 단언 수 (`checks`) | 누락한 실행 입력/환경 |
|---|---|---:|---|
| A: runtime 인수 | [tests/acceleration523_potion_test.gd:173](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/acceleration523_potion_test.gd#L173) | 22 | `--runtime` |
| A: runtime 인수 | [tests/audited_held_item_uses_main_test.gd:41](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/audited_held_item_uses_main_test.gd#L41) | 3 | `--runtime` |
| A: runtime 인수 | [tests/audited_remaining_items_main_test.gd:45](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/audited_remaining_items_main_test.gd#L45) | 2 | `--runtime` |
| A: runtime 인수 | [tests/counter_magic_scroll523_main_test.gd:30](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/counter_magic_scroll523_main_test.gd#L30) | 1 | `--runtime` |
| A: runtime 인수 | [tests/grant_path_item_use_matrix_test.gd:237](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/grant_path_item_use_matrix_test.gd#L237) | 13 | `--runtime` |
| A: runtime 인수 | [tests/item_use523_box_remainders_test.gd:183](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/item_use523_box_remainders_test.gd#L183) | 7 | `--runtime` |
| A: runtime 인수 | [tests/item_use523_boxes_test.gd:182](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/item_use523_boxes_test.gd#L182) | 10 | `--runtime` |
| A: runtime 인수 | [tests/item_use523_buffs_test.gd:180](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/item_use523_buffs_test.gd#L180) | 12 | `--runtime` |
| A: runtime 인수 | [tests/item_use523_card_scrolls_test.gd:107](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/item_use523_card_scrolls_test.gd#L107) | 2 | `--runtime` |
| A: runtime 인수 | [tests/item_use523_hp_class_interval_test.gd:58](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/item_use523_hp_class_interval_test.gd#L58) | 3 | `--runtime` |
| A: runtime 인수 | [tests/item_use523_infinite_buffs_test.gd:64](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/item_use523_infinite_buffs_test.gd#L64) | 3 | `--runtime` |
| A: runtime 인수 | [tests/item_use523_scrolls_test.gd:174](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/item_use523_scrolls_test.gd#L174) | 5 | `--runtime` |
| A: runtime 인수 | [tests/item_use523_stored_experience_test.gd:82](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/item_use523_stored_experience_test.gd#L82) | 3 | `--runtime` |
| A: runtime 인수 | [tests/native_complex_card_boxes_main_test.gd:23](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/native_complex_card_boxes_main_test.gd#L23) | 5 | `--runtime` |
| A: runtime 인수 | [tests/native_secondary_summon_scroll_main_test.gd:32](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/native_secondary_summon_scroll_main_test.gd#L32) | 4 | `--runtime` |
| A: runtime 인수 | [tests/quest_reward_cards523_test.gd:456](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/quest_reward_cards523_test.gd#L456) | 13 | `--runtime` |
| A: runtime 인수 | [tests/retired_item_consumers523_test.gd:72](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/retired_item_consumers523_test.gd#L72) | 11 | `--runtime` |
| A: runtime 인수 | [tests/selected_solvent523_main_test.gd:38](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/selected_solvent523_main_test.gd#L38) | 2 | `--runtime` |
| A: runtime 인수 | [tests/weapon_enchant_scroll523_main_test.gd:27](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/weapon_enchant_scroll523_main_test.gd#L27) | 3 | `--runtime` |
| B: 표본/ID 파일 | [tests/current523_bless_rate_test.gd:134](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/current523_bless_rate_test.gd#L134) | 26 | `--runtime-weapons=<file>` |
| B: 표본/ID 파일 | [tests/current523_buff_effect_test.gd:100](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/current523_buff_effect_test.gd#L100) | 2 | `--buff-ids=<file> --runtime` |
| B: 표본/ID 파일 | [tests/current523_card_item_test.gd:118](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/current523_card_item_test.gd#L118) | 10 | `--runtime-sample=N --runtime-ids=<file>` |
| B: 표본/ID 파일 | [tests/current523_draw_ticket_test.gd:90](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/current523_draw_ticket_test.gd#L90) | 5 | `--runtime-sample=N --runtime-ids=<file>` |
| B: 표본/ID 파일 | [tests/current523_item_use_numeric_test.gd:115](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/current523_item_use_numeric_test.gd#L115) | 12 | `--runtime-sample=N --runtime-ids=<file>` |
| B: 표본/ID 파일 | [tests/current523_mastery_points_test.gd:94](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/current523_mastery_points_test.gd#L94) | 7 | `--mastery-ids=<file> --runtime` |
| C: 다른 인수 | [tests/native_primary_card_scroll_main_test.gd:44](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/native_primary_card_scroll_main_test.gd#L44) | 3 | `--owned-conditions --runtime` |
| C: 다른 인수 | [tests/source_spell_ammo_main_test.gd:32](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/source_spell_ammo_main_test.gd#L32) | 6 | `--actual-source` |
| D: 기존 팩 선택 | [tests/enchant_awakening_tap_reveal_test.gd:119](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/enchant_awakening_tap_reveal_test.gd#L119) | 47 | `TWILIGHT_TAP_REVEAL_UI=<pack-root>/ui` |
| D: 기존 팩 선택 | [tests/escaros_original_card_main_test.gd:92](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/escaros_original_card_main_test.gd#L92) | 6 | `TWILIGHT_ESCAROS_DEFINITIONS=<tables ZIP>; TWILIGHT_ESCAROS_IMAGES=<images root>` |
| D: 기존 팩 선택 | [tests/native_exact_card_choice_main_test.gd:32](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/native_exact_card_choice_main_test.gd#L32) | 2 | `TWILIGHT_EXACT_CHOICE_DEFINITIONS=<tables ZIP>` |
| D: 기존 팩 선택 | [tests/original_ui_boss_overhead_test.gd:48](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/original_ui_boss_overhead_test.gd#L48) | 5 | `TWILIGHT_SOURCE_UI_PACK=<pack root>` |
| D: 기존 팩 선택 | [tests/original_ui_level_up_test.gd:44](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/original_ui_level_up_test.gd#L44) | 6 | `TWILIGHT_SOURCE_UI_PACK=<pack root>` |
| D: 기존 팩 선택 | [tests/source523_exact_item_icon_diagnostic_test.gd:80](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/source523_exact_item_icon_diagnostic_test.gd#L80) | 10 | `TWILIGHT_EXACT_ICON_SAMPLE_PACK=<images root>` |
| E: GL | [tests/craft_progress_presentation_main_test.gd:64](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/craft_progress_presentation_main_test.gd#L64) | 24 | `실제 OpenGL display에서 실행` |
| E: GL | [tests/craft_result_stamp_position_main_test.gd:156](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/craft_result_stamp_position_main_test.gd#L156) | 12 | `실제 OpenGL display에서 실행` |
| F: UI44 | [tests/original_ui_card_effect_extent_test.gd:50](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/original_ui_card_effect_extent_test.gd#L50) | 4 | `TWILIGHT_REEL_BENCH_UI44=<UI44 root>; TWILIGHT_REEL_BENCH_IMAGES=<images root>는 선택` |

## 그룹별 해석과 별도 차단 요인

### A/C — 런타임 분기 21개

19개는 `--runtime`, primary card는 `--owned-conditions --runtime`, spell ammo는 `--actual-source`가 빠졌다. 원본팩을 제공했다는 사실만으로 이 명시적 분기를 실행하지 않는다. 원본 기능 실패나 원본 파일 부재가 현재 생략 이유는 아니다. 활성화 이후의 게임 결과는 아직 실행되지 않아 단정할 수 없다.

[source_spell_ammo_main_test의 새 프로필 조건](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/source_spell_ammo_main_test.gd#L36)은 기존 `user://twilight_v20_save.json`이 없는 새 프로필을 요구하지만 현재 ISOLATED_CHECKS에는 없다. 활성화 시 공유 프로필 상태까지 고려해야 한다. 그 밖의 기존 fresh-profile guard 검사들(audited held/remaining, counter magic, native complex/exact/primary/secondary, selected solvent, weapon enchant)은 이미 격리 목록에 있다.

`retired_item_consumers523_test`는 사용자 폐쇄 정책에 따라 폐기 아이템의 거부를 검사한다. 기능 폐쇄를 생략 허용의 이유로 바꿀 근거가 없다.

### B — 후보 ID 파일 6개

세 sample 검사(card item, draw ticket, item use numeric)는 표시된 skip_reason의 `--runtime-sample=N` 외 `--runtime-ids=<파일>`도 실제로 읽는다. N만 주면 충분하지 않다. bless의 `--runtime-weapons`, buff의 `--buff-ids`, mastery의 `--mastery-ids` 역시 쉼표 목록이 아니라 한 줄에 ItemClass ID 하나인 파일 경로다. CI는 이 파일이나 표본 범위를 준비하지 않는다. 검토된 원본 ID 후보 집합과 비어 있지 않은 실행 범위를 정해야 하며, 이 감사는 임의 표본을 만들지 않았다.

### D — 현재 팩 선택 변수 6개

- `tests/enchant_awakening_tap_reveal_test.gd`: 현재 내려받은 UI52 디렉터리를 별도 변수로 전달하지 않았다. Enchant_Result 멤버 확인은 미실행이다.
- `tests/escaros_original_card_main_test.gd`: 정의와 이미지 섹션이 현재 팩에 있다. 테스트의 이미지 manifest pin db51444b…가 현재 팩과 일치한다. Escaros PNG 자체의 지정 SHA 대조 분기는 미실행이다.
- `tests/native_exact_card_choice_main_test.gd`: 이미 제공된 고정 정의 ZIP의 별도 선택 변수가 비었다. 현재 격리 목록에 포함돼 있다.
- `tests/original_ui_boss_overhead_test.gd`: 실제 RESULT에서 definitions=true, real_pack=false. root/source523_addons.json과 root/ui를 열지만 별도 root 변수가 비었다.
- `tests/original_ui_level_up_test.gd`: 실제 RESULT에서 definitions=true, real_pack=false. 정의 테이블 검사는 실행됐고 UI 분기만 별도 root 변수로 막혔다.
- `tests/source523_exact_item_icon_diagnostic_test.gd`: 테스트 이미지 manifest pin db51444b…가 실제 팩과 일치하나 별도 sample 경로를 주지 않았다. 각성서 조각 PNG 실제 텍스처 분기는 미실행이다.

### E — GL 픽셀 비교 2개

제작 진행 표시와 결과 도장 위치 검사는 원본 창을 실제 mount했고 각각 24/12개 단언을 실행했다. 생략된 것은 픽셀 비교다. 현재 [runner는 `--headless`를 강제한다](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tools/ci_core.py#L1822). GL/Xvfb 표시 장치와 headless가 아닌 Godot 실행 경로가 필요하며, 파일 부재나 폐쇄 기능 문제가 아니다.

### F — 과거 UI44 입력 1개

[UI44 입력 계약](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tests/original_ui_card_effect_extent_test.gd#L62)은 manifest SHA5263d925…를 정확히 요구한다. [CI 설치 목록](https://github.com/zoog136-hash/-/blob/80806e052549e5017e4ff9c4a0e16f1ee9e9be4f/tools/ci_source523_addons.json#L3)은 UI52(5cfa18bb…)만 선택하므로 경로를 UI52로 바꾸면 일치하지 않는다. Twm 현재 릴리스에 UI44-PR903 ZIP(asset793597116)이 uploaded 상태로 존재하지만 이 감사에서는 ZIP/내부 manifest를 다운로드 검증하지 않았다. 이미지 입력은 코드상 선택 사항이며, 미전달 시 portrait fallback을 쓰므로 UI44 alone 성공을 원본 초상까지 검증했다고 부르면 안 된다.

[Twm 비공개 릴리스](https://github.com/zoog136-hash/Twm/releases/tag/pack-63fb1355)에서 메타데이터를 확인했다. 자산 `twilight523-addon-ui44-PR903.zip`, ID `793597116`, `162940012` B, 업로드 digest `sha256:3874dc1259fb22b9af7132d4fef1e2ece8085a3d3a5d7ca32b2714fe17a6e85f`. CI의 download 이름 필터와 add-on 선택 목록은 이 보관 자산을 설치하지 않는다. 메타데이터 접근은 확인됐고 원본이 없다는 주장은 하지 않는다. 다른 릴리스 전체를 뒤지거나 원본 ZIP을 추가로 내려받지는 않았다.

## 세션의 보조 조사 자료

다음 파일명은 이 작업 세션의 임시 scratch 조사 자료를 식별하기 위한 것이다. **이 저장소에 포함되거나 공개 배포된 파일이 아니며**, 저장소 파일 링크로 제공하지 않는다. 공개 소스 근거는 위 고정 SHA 링크와 Actions 실행 링크를 사용한다.

- `ci-audit-808-unexpected-skips-audit.json`: 36개별 분류, 원문 사유, 정확한 SHA 소스 링크, 실행 검사 수, 격리 여부, 로그 경로.
- `ci-audit-808-skip-results.json`: 36개 실제 JSON 완료 marker와 엔진 오류 배열.
- `ci-audit-808-skip-source-index.json`: 고정 HEAD에서 읽은 flag/env/partial 판정 행.
- 개별 로그 식별명: `ci-audit-808-skip-<검사명>.txt`.

후속 조치에는 별도 검토와 실행 증거가 필요하다. allowed_skips 확대, 미실행을 통과로 바꾸는 marker 변경, 원본 선택 위장은 수행하지 않았다.


# 523 화면 조작 범위

기준 커밋은 `a0e0d0a6`이다. [조작 목록](523-feature-controls.tsv)은 담당 원본 창과 자체 화면 구현 56개에서 조작 후보 577개를 식별한다. `.000`은 조작이 없는 표시 전용 모듈이다. 같은 창에서 같은 동작과 같은 경로를 재사용하는 행은 출처를 한 줄에 묶었다. 반복 상품과 직업별 같은 버튼은 한 번만 센다. 동적으로 만들어지는 선택지, 목록, 확인창에는 같은 ID가 여러 번 쓰일 수 있다. 위치를 알 수 없는 인라인 콜백은 함수와 줄번호로 식별한다. 이 목록은 동작 성공이나 결함 수를 나타내지 않는다.

## 실행 분모

테스트 `res://tests/feature_menu_touch523_test.gd`는 Main 기사 진입 후 대상 메뉴 27개를 두 차례 연다. 메뉴의 실제 버튼과 닫기에 화면 터치를 보내고 재진입 결과, 인벤토리·아데나·퀵 슬롯 상태 및 저장 파일 해시를 점검한다. 일치하는 `closed/화면ID`만 두 번 열고 닫은 기록이다. 팩 없는 실행에서는 대장간과 질서의 연금이 공유 화면 `bless_refine523`으로 열리는지 검사한다. 무기 숙련은 해당 패널의 닫기를 누른다. 열기·닫기 또는 재진입 결과가 다르면 실패한다. `separate`는 별도 화면으로 전환돼 닫기를 확인할 수 없는 경로다. `absent`, `not_open`, `outside`, `no_close`, `remains`와 두 시도 불일치는 성공 집계에서 제외한다. 원본 팩이 없을 때의 검사와 실제 팩에서 확인한 조작을 구분한다. 구매·지급·선택·저장은 이 탐색에서 실행하지 않고 각 기능의 격리 테스트를 사용한다.

| 모듈 | 화면군 | 구현 파일 | 조작 후보 |
| --- | --- | --- | ---: |
| W01 | NPC 상점·매입 | [source_main_store_window.gd](../../scripts/ui/original_ui/source_main_store_window.gd) | 11 |
| W02 | NPC 상점·매입 | [source_main_calculator.gd](../../scripts/ui/original_ui/source_main_calculator.gd) | 7 |
| W03 | NPC 상점·매입 | [renewal_shop.gd](../../scripts/ui/renewal_shop.gd) | 9 |
| W04 | NPC 상점·매입 | [renewal_sell.gd](../../scripts/ui/renewal_sell.gd) | 6 |
| W05 | 상점 | [source_main_shop_window.gd](../../scripts/ui/original_ui/source_main_shop_window.gd) | 11 |
| W06 | 상점 | [source523_shop_panel.gd](../../scripts/ui/source523_shop_panel.gd) | 10 |
| W07 | 상점 | [source_main_currency_window.gd](../../scripts/ui/original_ui/source_main_currency_window.gd) | 2 |
| W08 | 거래소 | [source_main_trade_window.gd](../../scripts/ui/original_ui/source_main_trade_window.gd) | 48 |
| W09 | 창고 | [source_main_storage_window.gd](../../scripts/ui/original_ui/source_main_storage_window.gd) | 7 |
| W10 | 창고 | [source_main_drop_popup.gd](../../scripts/ui/original_ui/source_main_drop_popup.gd) | 8 |
| W11 | 창고 | [renewal_warehouse.gd](../../scripts/ui/renewal_warehouse.gd) | 4 |
| W12 | 제작·조합 | [source_main_production_window.gd](../../scripts/ui/original_ui/source_main_production_window.gd) | 39 |
| W13 | 제작·조합 | [renewal_crafting.gd](../../scripts/ui/renewal_crafting.gd) | 12 |
| W14 | 제작·조합 | [source_main_craft_result_window.gd](../../scripts/ui/original_ui/source_main_craft_result_window.gd) | 2 |
| W15 | 제작·조합 | [view.gd](../../scripts/combinations/view.gd) | 2 |
| W16 | 제작·조합 | [source_main_forge_window.gd](../../scripts/ui/original_ui/source_main_forge_window.gd) | 11 |
| W17 | 제작·조합 | [renewal_forge.gd](../../scripts/ui/renewal_forge.gd) | 6 |
| W18 | 강화·제련 | [source_main_enchant_window.gd](../../scripts/ui/original_ui/source_main_enchant_window.gd) | 41 |
| W19 | 강화·제련 | [source_main_refine_window.gd](../../scripts/ui/original_ui/source_main_refine_window.gd) | 19 |
| W20 | 강화·제련 | [source_main_enchant_result_window.gd](../../scripts/ui/original_ui/source_main_enchant_result_window.gd) | 1 |
| W21 | 강화·제련 | [source_main_enhance_action.gd](../../scripts/ui/original_ui/source_main_enhance_action.gd) | 1 |
| W22 | 강화·제련 | [source_main_dissolve_popup.gd](../../scripts/ui/original_ui/source_main_dissolve_popup.gd) | 2 |
| W23 | 강화·제련 | [source_main_domination_stone_window.gd](../../scripts/ui/original_ui/source_main_domination_stone_window.gd) | 29 |
| W24 | 강화·제련 | [source_main_totem_window.gd](../../scripts/ui/original_ui/source_main_totem_window.gd) | 5 |
| W25 | 문양·수호성 | [source_main_symbol_window.gd](../../scripts/ui/original_ui/source_main_symbol_window.gd) | 10 |
| W26 | 문양·수호성 | [source_main_guardian_window.gd](../../scripts/ui/original_ui/source_main_guardian_window.gd) | 17 |
| W27 | 문양·수호성 | [source_main_guardian_find_window.gd](../../scripts/ui/original_ui/source_main_guardian_find_window.gd) | 4 |
| W28 | 문양·수호성 | [source_main_guardian_enchant_window.gd](../../scripts/ui/original_ui/source_main_guardian_enchant_window.gd) | 5 |
| W29 | 숙련·작위 | [source_main_mastery_window.gd](../../scripts/ui/original_ui/source_main_mastery_window.gd) | 8 |
| W30 | 숙련·작위 | [source_main_title_window.gd](../../scripts/ui/original_ui/source_main_title_window.gd) | 9 |
| W31 | 숙련·작위 | [mastery_view.gd](../../scripts/mastery/mastery_view.gd) | 5 |
| W32 | 스케줄 | [source_main_schedule_window.gd](../../scripts/ui/original_ui/source_main_schedule_window.gd) | 9 |
| W33 | 설정 | [source_main_option_window.gd](../../scripts/ui/original_ui/source_main_option_window.gd) | 23 |
| W34 | 설정 | [renewal_settings.gd](../../scripts/ui/renewal_settings.gd) | 23 |
| W35 | 캐릭터 시작·캐릭터 | [character_lobby.gd](../../scripts/characters/character_lobby.gd) | 16 |
| W36 | 캐릭터 시작·캐릭터 | [lobby_source_presentation.gd](../../scripts/characters/lobby_source_presentation.gd) | 0 |
| W37 | 캐릭터 시작·캐릭터 | [renewal_class_select.gd](../../scripts/ui/renewal_class_select.gd) | 3 |
| W38 | 캐릭터 시작·캐릭터 | [source_main_character_view.gd](../../scripts/ui/original_ui/source_main_character_view.gd) | 16 |
| W39 | 캐릭터 시작·캐릭터 | [source_main_stat_detail_window.gd](../../scripts/ui/original_ui/source_main_stat_detail_window.gd) | 11 |
| W40 | 캐릭터 시작·캐릭터 | [source_main_stat_window.gd](../../scripts/ui/original_ui/source_main_stat_window.gd) | 9 |
| W41 | 캐릭터 시작·캐릭터 | [lobby_pack_install_dialog.gd](../../scripts/characters/lobby_pack_install_dialog.gd) | 2 |
| W42 | 우편·보상 | [source_main_post_window.gd](../../scripts/ui/original_ui/source_main_post_window.gd) | 4 |
| W43 | 우편·보상 | [source_main_attendance_window.gd](../../scripts/ui/original_ui/source_main_attendance_window.gd) | 3 |
| W44 | 우편·보상 | [source_main_pass_window.gd](../../scripts/ui/original_ui/source_main_pass_window.gd) | 13 |
| W45 | 우편·보상 | [source_main_reward_select_window.gd](../../scripts/ui/original_ui/source_main_reward_select_window.gd) | 4 |
| W46 | 우편·보상 | [source_main_half_elixir_window.gd](../../scripts/ui/original_ui/source_main_half_elixir_window.gd) | 9 |
| W47 | 우편·보상 | [half_elixir_view.gd](../../scripts/growth/half_elixir_view.gd) | 9 |
| W48 | 우편·보상 | [source_main_death_window.gd](../../scripts/ui/original_ui/source_main_death_window.gd) | 16 |
| W49 | 우편·보상 | [recovery_ui.gd](../../scripts/death/recovery_ui.gd) | 4 |
| W50 | 혈맹·기타 | [source_main_clan_window.gd](../../scripts/ui/original_ui/source_main_clan_window.gd) | 14 |
| W51 | 혈맹·기타 | [clan523_manage_panel.gd](../../scripts/clan523/clan523_manage_panel.gd) | 14 |
| W52 | 혈맹·기타 | [clan523_panel.gd](../../scripts/clan523/clan523_panel.gd) | 6 |
| W53 | 혈맹·기타 | [ai_user_panel.gd](../../scripts/ai_users/ai_user_panel.gd) | 3 |
| W54 | 혈맹·기타 | [content523_panel.gd](../../scripts/content523/content523_panel.gd) | 9 |
| W55 | 공용 확인 | [source_main_awakening_review.gd](../../scripts/ui/original_ui/source_main_awakening_review.gd) | 4 |
| W56 | 공용 확인 | [renewal_confirmation.gd](../../scripts/ui/renewal_confirmation.gd) | 2 |

## 적용 범위

- 시련 던전, 수리, 거래소 신규 판매 등록, 독립 혈맹 문장 메뉴 등 명시 제외 경로를 활성화하지 않는다. 공용 창을 쓰더라도 해당 메뉴의 기능이 추가되지는 않는다.
- 저장·내보내기·캐릭터 전환에는 일반 메뉴 순회로 접근하지 않는다. 로비와 캐릭터 생성은 별도 계정 테스트에서 확인한다.
- 가방·스킬·지도·던전·카드·컬렉션·메인 HUD는 별도 담당 범위다. 공통 확인창과 제작 결과 화면, 구매 열기는 이 목록에 포함한다.
- 전용 화면에서 확인한 아이콘·노드와 공용 원본 창틀 안에 추가된 로컬 컨트롤은 구분한다. 누락된 이미지, 디바이스 캡처, 개인 저장, 비공개 팩은 첨부하지 않는다.

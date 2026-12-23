# 부팅·로딩·지도 이동의 전체 훑기 목록

- 기준: origin/main `13725bfb1` (2026-12-22). 플레이 중(타격·피격·HUD·저장) 것은 `SCANS_PLAY.md`에 따로 있음.
- 폰 시간: 기기 리포트. 1901 = 523.1901(12-22, 1개), 1884 = 12-21(2개), 1870/1869 = 12-21. 시작 단계의 큰 24개만 남으므로 없는 단계는 "모름".
- **한 단계 안에 훑기와 일반 작업이 섞여 있음.** "단계 전체"라고 적은 값은 훑기만의 시간이 아니고, 훑기를 없앴을 때의 절약분도 아님. 표의 값끼리 겹치므로 더하면 안 됨.
- PC 시간: 커밋 글에 적힌 값. 없으면 "모름".
- 판정: KEEP(유지) / SKIP(안 바뀌면 건너뜀) / REMOVE(제거) / INDEX(증분·색인).

## 표 (폰 비용 순)

| 번호 | 위치 | 무엇을 훑는지 (개수·크기) | 언제 도는지 | 횟수 | PC 시간 | 폰 시간 (리포트) | 판정 | 없애면 놓치는 것 | 시드 생산자 영향 | 확신도 |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | **완료 (#2056)** boot/loading_screen.gd:572 `_tables_to_prepare` | 쓴 적 있는 원본 표 약 287개의 저장본 확인 + 정의 ZIP SHA | 매 실행, 첫 로딩과 캐릭터 선택 뒤 로딩 | 2 | 모름 | 1901: 16.9초+15.6초. 1884: 9.7+8.9초, 다른 실행 43.6+9.0초 | SKIP (다른 작업에서 수정 중) | 오래된 표를 로딩에서 못 바꾸고 플레이 중에 변환 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 2 | loot/current523_native_item_projection.gd:957 `register` | 원본 아이템 34,743행 전부, 결과 약 1만 9천 레코드 읽기 | 매 실행 (월드 로딩) | 1. 같은 입력의 두 번째 호출도 등록 레코드를 전부 세어 봄 | 0.79초 | `item_register` 1901: 2.9초, 1884: 2.3~2.4초. 미스 때 1869: 43초 | INDEX: 등록 결과(가벼운 레코드 목록+순서)를 통째로 구움. 키 = 원본 SHA+템플릿 내용 키+이 단계 전의 카탈로그 해시 | 등록에서 빠지는 아이템 → 소유 아이템 해석 실패. 결과 동일성 비교 필수 | 생산자: monsterbook523, native_item_templates, player_original_profiles523, shop_skill_book_contracts523. 코드 키: 위 4개 + quest_startup_rewards523, skill_source_direct523, skill_card523 색인, trade523_market 색인, bag_substitute_index | 중간 |
| 3 | shop/source523_cash_packages.gd:847 `install` | 판매 상자 전부와 그 내용물을 재귀로 따라감, `MarketDisplay` 전체 | 매 실행 | 1 | 모름 | `shop_cash_bind` 1901: 2.3초, 1884: 1.8~1.9초 (단계 전체) | INDEX: 결과 목록을 구움. 키 = 원본 SHA+상점 규칙 파일+카탈로그 내용 키 | 상자 내용·판매 가능 여부가 옛것. 확률은 여는 순간 따로 읽는지 확인 필요 | 생산자: world_initial_item_weights (레코드 입력). 코드 키: skill_card523 색인 (skill_card523.gd:310) | 중간 |
| 4 | cards/native_option_awakening.gd:8 `adapt`, cards/current523_skill_awakening_input.gd:16 외 (`world_awakening`) | 변신·인형·성물 카드 전부 × 각성 칸, 서버 제한 행. 결과를 굽지 않음 | 매 실행 | `adapt` 1. 스킬 각성 `build`는 월드 객체가 만들어질 때 (이 단계 밖) | 모름 | `world_awakening` 1901: 2.9초, 1884: 2.2~2.5초 (단계 전체) | INDEX: 새 굽기. 키 = 원본 SHA+카드 카탈로그 해시+정책 파일+코드 키 | 각성 확률·비용이 옛것 → 게임 규칙. 키에 모든 입력이 들어가야 함 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 중간 |
| 5 | cards/collection_runtime.gd:77 `configure`, card_draw_fusion.gd:62 (`world_cards`) | 컬렉션 정의 1,793개를 읽고 중복 공유, 카드 전부 등록 | 매 실행 | 1 | 1.4초 (굽기 없는 첫 실행) | `world_cards` 1901: 2.7초, 1884: 2.1~2.2초 (단계 전체) | INDEX: 공유까지 끝난 형태로 구움 | 컬렉션 완성 판정 오류 | card_draw_fusion.gd → 생산자: monsterbook523, native_item_templates, player_original_profiles523, shop_skill_book_contracts523; 코드 키: 위 4개 + quest_startup_rewards523, skill_source_direct523. collection_runtime.gd는 없음 | 중간 |
| 6 | cards/current523_collection_projection.gd:287 | 컬렉션 관련 원본 표 전체로 컬렉션 정의를 다시 만듦 | 시드가 안 맞는 업데이트 뒤 **매 실행** | 1 | 모름 | 1870: 0.56초 (5번 안에 포함). 1869·1870에서 미스 | REMOVE 반복분: 만든 결과를 폰에도 저장. 지금은 시드 제작 때만 저장함(환경 변수 조건) | 저장 키가 이미 원본+카탈로그+코드라 놓치는 것 없음 | 코드 키: card_collection523_projection (자기 자신). 생산자 목록 영향 없음 | 높음 |
| 7 | skills/skill_catalog.gd:75, spell_group_conversion.gd:35 (`world_original_skills`) | 기술 기록 전부(master.json 1.2MB, 명단 1.0MB 등 JSON 해석), 정의 ZIP SHA 1회 | 매 실행 | 1 | 모름 | 1901: 2.1초, 1884: 1.6초 (단계 전체) | SKIP: res:// 파일 해석 결과를 구움. 키 = 파일 해시+코드 키 | 기술 수치가 옛것 | skill_catalog.gd → 코드 키: skill_source_direct523. spell_group_conversion.gd는 없음 | 중간 |
| 8 | maps/field_population.gd:177 → `_roster_for` | 아덴 출현 구역 1,366개의 몬스터 정의를 하나씩 해석 | 실행마다 첫 진입. 다른 지역은 최근 3곳만 보관하고 밀리면 다시 | 1,366 (다른 지역 68) | 0.17초 (1,354회) | `pop.roster` 1901: 1.03초, 1884: 0.75~0.82초. 다른 지역 0.14초 | INDEX: 활성 구역만 먼저, 나머지는 가까워질 때. 또는 지역별로 구움. 키 = 지역 팩 SHA+정의 세대 | 출현 몬스터·보스 누락 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 9 | **완료 (#2105, 정의 리더 5곳 중 source_bank·titles·growth96·death; combinations은 #2075)** warehouse·death·titles·growth96·unconfirmed523·combinations·spell_group·relic·source_bank (아래 "ZIP 해시" 참고) | 같은 정의 ZIP 25MB를 읽는 곳마다 따로 전체 SHA | 매 실행 | 최대 9 (1번이 여는 공용 리더 포함, 설치 상태에 따라 줄어듦) | 모름 | 모름 (각 단계에 섞임) | SKIP: `verified_stamps.gd`에 이미 있는 방식(크기+수정 시각+기대 SHA)을 공용으로 | 같은 크기·시각으로 바꿔치기한 파일. 이미 원작 UI 182MB와 굽기 파일이 같은 수준을 받아들임 | relic_spell_levels.gd → 생산자: monsterbook523, native_item_templates, player_original_profiles523, shop_skill_book_contracts523 (+코드 키 quest_startup_rewards523, skill_source_direct523); unconfirmed523/source523.gd → 코드 키: unconfirmed523_item_contracts; 정의 리더(current523_definition_rows.gd) → 생산자·코드 키 다수. warehouse·death·titles·growth96·combinations·spell_group·source_bank은 없음 | 높음 |
| 10 | quests/quest_item_provider238.gd:109 (`world_quest_items`) | 검토된 퀘스트 아이템 전부, 끝에 카탈로그 전체 색인 다시 만들기 | 매 실행 | 1 | 모름 | 1901: 0.65초, 1884: 0.43~0.67초 | INDEX: 끝의 색인은 추가된 꼬리만 (11번) | 11번과 같음 | 생산자: world_initial_item_weights (레코드 입력). 코드 키: quest_startup_rewards523 | 중간 |
| 11 | world.gd:1645 `_index_catalog_item_sources` | 아이템 카탈로그 전체 약 2만~3만 행 + 무게 규칙 초기화 | 매 실행: 불러오기, 가호, 칭호, 초기화권, 퀘스트 장비, 퀘스트 아이템 | 약 6 (조건부 포함) | 모름 | 모름. 주석: 함께 돌던 거르기만 2만 1천 행에 1회 0.7초였고 그 부분은 이미 증분 | INDEX: 거르기처럼 추가된 꼬리만 처리하거나 마지막에 한 번 | 새 아이템이 ID로 안 찾아짐, 같은 이름 개수 오류 | world.gd → 생산자: world_initial_item_weights (레코드 입력). 코드 키 없음 | 높음 |
| 12 | shop/source523_shop_runtime.gd:214 `bind_source` 첫 반복 | 카탈로그 전체에서 `source == "inven"` 행 찾기 | 매 실행, 상점 모델 다시 묶을 때 | 1 이상 | 모름 | 모름 (`world_shop` 1901: 4.7초 안) | REMOVE: 인벤 카탈로그는 2026-12-09에 삭제됨. 커밋 `f5dafb3cd`도 "인벤 출처 기록은 없다"고 적었고, scripts/에 `source: "inven"`을 만드는 코드도 없음(검색) | 다른 곳이 "inven" 행을 추가하면 놓침 | 생산자: world_initial_item_weights (레코드 입력). 코드 키 없음 | 높음 |
| 13 | crafting/patch523_rules.gd:86 `_registered_catalog_key` | 등록 카탈로그 전부 직렬화해 SHA | 매 실행 (굽기가 맞아도 키를 만들려고) | 1 | 모름 | `world_patch523_equipment` 1901: 0.81초, 1884: 0.69~0.96초 (단계 전체) | SKIP: 2번을 구우면 그 결과의 해시를 그대로 씀 | 카탈로그가 바뀌었는데 옛 규칙 사용 → 제작·강화 규칙 오류. 반드시 내용 키로 | 생산자: equipment_rules. 코드 키: patch523_rules.gd:104 자신의 키 | 중간 |
| 14 | world.gd:2101 `_startup_weight_key` | 13번과 같은 카탈로그를 다시 전부 직렬화해 SHA | 매 실행 | 1 | 모름 | `world_weight_index` 1868: 0.39초(1회), 1884·1901에는 상위에 없음 | SKIP: 13번과 해시를 공유 | 무게가 옛것 | world.gd → 생산자: world_initial_item_weights (레코드 입력). 코드 키 없음 | 중간 |
| 15 | equipment523/pack_store.gd:50 `load_verified` | 장비 규칙 팩 전체 읽기+SHA+JSON 해석+검증 (최대 100MB 허용, 실제 크기 모름) | 매 실행 | 1 | 모름 | `world_equipment523` 1901: 1.1초, 1884: 1.0~1.1초 | SKIP: 해석·검증 결과를 구움. 키 = 매니페스트의 SHA+크기·시각 | 손상된 규칙 팩 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 16 | shop/source523_shop_runtime.gd:268~278 (`shop_ticket_bind`, `shop_npc_bind`) | 티켓 전부, 상인 상품 전부 (`MerchantGoods`) | 매 실행 | 각 1 | 모름 | 1901: 0.73+0.72초, 1884: 0.67+0.52~0.54초 (단계 전체) | INDEX: 3번과 함께 구움 | 상점 물건 누락 | 생산자: world_initial_item_weights (레코드 입력). 코드 키 없음 | 낮음 |
| 17 | maps/field_population.gd:729 `_boss_body_requests` | 지역 구역 전부에서 보스 찾기·정의 해석 | 지도 진입마다. 로딩에서 두 번 부름 (configure, 준비 확인) | 1~2 | 모름 | `boss.requests` 1901: 0.49초(1회), 1884: 0.41~0.42초(2회 합) | INDEX: 8번에서 만든 목록을 재사용하고, 두 번째 호출은 첫 결과 사용 | 보스 몸 준비가 플레이 중으로 밀림 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 18 | resources/reference_sp2_bank_index.gd:38 `_prepare` | 스프라이트 목록 파일 전체 SHA (크기 모름) | **매 실행** (굽기가 있어도 준비 단계에 들어감) | 1, 작업 스레드 | 모름 | `prebake_sp2_manifest` 1884: 0.39초, 다른 실행 1.67초 | SKIP: `verified_stamps.gd` 사용 | 같은 크기·시각으로 손상된 목록 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 19 | maps/current523_source_spawns.gd:234 `apply` | 그 지역의 출현 관계·영역 전부 | 지도 진입마다. 아덴은 한 실행 안에서 재사용 | 1 | 모름 | `land.source_spawns` 1901: 0.38초(아덴), 0.08초(다른 지역). 1884: 0.31초 | INDEX: 지역별로 구움. 키 = 매니페스트 SHA+지역 ID+서버 설정+코드 키 | 출현 위치·주간 일정 오류 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 20 | **완료 (#2091)** npc/source523_town_npc_inputs.gd:113 `project_regions` | 원본 `EarthObjectSpawn` 표 전체를 돌며 한 지역 것만 고름 | 시드가 안 맞으면 지도 진입마다 (아덴은 실행당 1회) | 지역 이동마다 1 | 모름 | `land.town_npcs` 1901: 0.15초, 0.18초. 1870·1901에서 시드 미스 | REMOVE 반복분: 만든 결과를 폰에 저장(`prepare()`를 로딩에서 1회). 지금은 시드 제작 도구만 저장 | 키가 원본+코드라 놓치는 것 없음 | 코드 키: source523_town_npc_regions (자기 자신). 생산자 목록 영향 없음 | 높음 |
| 21 | ui/original_ui/source_pack.gd:462 `_files_intact` | 원작 UI 원본 파일 2,026개(182MB)의 존재·크기·시각. SHA는 바뀐 것만 | 매 실행 (HUD 연결) | 1 | HUD 연결 전체 0.91초 | 모름 | SKIP: 폴더 표식 하나(설치 때 기록)로 | 파일 하나가 지워진 것을 창을 열 때에야 앎 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 22 | resources/current523_bake_cache.gd:90 `_file_digest` | 생산자 입력 파일 209개 약 29MB(저장소 크기) SHA | 매 실행 (파일당 1회로 묶여 있음) | 1 | 모름 | 모름 (첫 사용 단계에 섞임) | SKIP: OTA/APK 식별값(업데이트 SHA+버전)별로 결과 저장 | 게임 파일은 설치·업데이트 때만 바뀜. 개발용 덮어쓰기는 예외 | 생산자: equipment_rules. 코드 키: patch523_rules.gd:104, current523_definition_rows.gd:917 | 중간 |
| 23 | boot/startup_bake_pack.gd:237 `_selected_ota_matches` | 내려받은 업데이트 `.pck` 전체 SHA (크기 모름) | 봉인된 업데이트를 쓰는 매 실행 | 1 | 모름 | 모름 (마운트 직후, 이름 없는 구간) | SKIP: 업데이트가 내려받을 때 이미 SHA를 확인했으므로 크기+시각 기록 | 저장 뒤 손상된 업데이트. 엔진은 어차피 그대로 마운트함 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 24 | growth96_source.gd:64, unconfirmed523/source523.gd:52 `_validate_zip`, titles:74, death:47, combinations:46 | 9번의 SHA 뒤에 각자 작은 표들을 JSON으로 다시 해석. unconfirmed는 ZIP 목록 1,065개를 전부 돌며 이름 검사 | 매 실행 | 각 1 | 모름 | 모름 (`world_load_data`, `world_catalog_titles` 1870: 0.16초 안) | SKIP: 결과를 굽거나 공용 리더 사용 | 규칙이 옛것. 키는 원본 SHA+코드 | unconfirmed523/source523.gd → 코드 키: unconfirmed523_item_contracts. growth96·titles·death·combinations는 없음 | 중간 |
| 25 | boot/cooked_feedback_supplement.gd:51 `_files_match` | 전투 효과 파일 10개 (약 1.3MB) SHA | 매 실행 | 1 | 모름 | 모름 | SKIP: `verified_stamps.gd` | 손상된 치명타 효과 파일 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 26 | boot/user_data_gc.gd:39 `run` | 앱 폴더 목록과 굽기 폴더의 JSON 전부 읽기 | 매 실행, 설치 끝 | 1 | 모름 | 모름 (`user_data_gc` 표시는 리포트에 안 실림) | SKIP: 새 굽기를 썼거나 업데이트가 바뀐 뒤에만 | 오래된 파일이 저장 공간을 차지 (예전 22GB 사례) | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 중간 |
| 27 | maps/current523_source_pack.gd:405, current523_tile_pack.gd:466, ti2_decoder.gd | 읽는 지도 조각마다 원본·풀린 값·구역별 SHA. 타일도 원본·그림·픽셀 SHA | 지도 진입, 걸어서 새 조각이 나올 때 | 조각마다 2 이상 | 모름 | 모름 (`map.build_frame` 등이 상위에 없음) | SKIP: 원본 파일은 표식으로 1회, 풀린 뒤의 구역 SHA는 설치 검증 때만 | 저장 뒤 손상된 지도 → 보이지 않는 벽·잘못된 타일 | 코드 키: current523_source_pack.gd:255, current523_tile_pack.gd:219 (자기 키). 생산자 없음 | 중간 |
| 28 | ui/original_ui/source_page_cook.gd:170 `read` | 여는 창의 그림 쪽마다 변환 파일 SHA | 창을 열 때, 쪽마다 실행당 1회 | 쪽 수만큼 | 모름 | `ui.page_verified_decode` 1901: 41쪽 0.33초, 1884: 40쪽 0.46초 (압축 풀기 포함) | SKIP: `verified_stamps.gd`로 실행 사이에도 기억 | 손상된 변환 그림이 그대로 보임 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 중간 |
| 29 | resources/sp2_parse_cache.gd:289 `prune` | 해석 캐시 폴더의 파일 전부 (크기·시각) | 캐시에 일정 수를 새로 쓸 때마다, 플레이 중 가능 | 쓰기 N번마다 | 모름 | 모름 | INDEX: 합계 크기를 기억 | 캐시가 한도를 넘음 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 중간 |
| 30 | boot/boot_guard.gd, updater.gd:83, performance_report_session.gd:212, resources/current523_identity_pack.gd:67, current523_pack.gd:30·114, lineagem_pack_install.gd:77·209 | 작은 폴더 목록 (파일 몇 개~수십 개) | 매 실행 또는 팩 찾을 때 | 1 | 모름 | 모름, 작을 것으로 추정(측정 아님) | KEEP | 복구·정리·보고서 전송 실패 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 중간 |
| 31 | world.gd:10403 `_load_game`, characters/account_store.gd:412 `open` | 저장 파일 전체 읽기+SHA+해석+검증, 모든 캐릭터의 영수증 | 매 실행 (목록에서 1번, 월드에서 1번) | 2 | 모름 | `world_load_game` 1901: 3.3초(저장만), 1884: 4.1~4.4초(지도 포함) | KEEP | 저장 손상·복제 방지 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |
| 32 | boot/source523_pack.gd:759~1210, startup_bake_pack.gd:363, maps/current523_aden_install.gd:317~590, characters/lobby_pack_installer.gd, updater.gd:140 | 설치할 팩의 모든 파일 SHA | 설치·업데이트 때만 | 1회성 | 모름 | 모름 | KEEP | 깨진 설치 | 없음 (생산자·코드 키 모두, bake_producer_impact 2026-12-23) | 높음 |

### 9번: 정의 ZIP(25,031,173바이트)을 각자 SHA 계산하는 곳
`current523_definition_rows.gd:255`(공용 리더, 1번의 `open_ms`), `current523_source_bank.gd:106`, `spell_group_conversion.gd:42`, `titles/title_source523.gd:78`, `growth96_source.gd:81`, `unconfirmed523/source523.gd:59`, `death/source_rules.gd:48`, `combinations/source_catalog.gd:57`(개인 캐시가 없을 때만), `cards/relic_spell_levels.gd:51`(그 파일이 있을 때만). 설치기가 고정 경로들을 같은 파일로 연결해 두므로 대부분 같은 25MB를 다시 읽는 것. 굽기가 없을 때만 도는 곳(protection, inventory_source523)은 뺌.

## 꼭 필요한 것
- **32번**: 설치·업데이트 직후의 전체 SHA. 여기서 한 번 확인하기 때문에 9·18·21·23·25번을 표식으로 바꿀 수 있음.
- **31번**: 저장 파일 확인. 소유·복제 규칙이라 느려도 유지.
- **30번**: 값이 작고 복구에 필요.
- 1·6·20번의 "굽기가 없을 때 만들기" 자체는 필요함. 없앨 것은 **매번 반복**되는 부분.
- 2·3·4·5·13번은 게임 규칙을 만드는 계산. 결과를 구워 재사용하는 것만 가능하고, 계산을 빼면 안 됨.

## 먼저 없앨 후보 5개 (1번은 이미 수정 중이라 제외)
1. **6번 + 20번, 폰에 저장하지 않는 두 굽기**: 시드가 안 맞으면 만든 결과를 버리고 다음에도 다시 만듦. 1870에서 0.56초, 1901에서 지역 이동마다 0.15~0.18초. 키가 이미 정확해서 위험이 가장 작음. 두 파일 모두 자기 생산자의 입력이라, 고친 뒤 그 시드 하나씩은 다시 만들어야 함.
2. **9번, 같은 ZIP을 최대 9번 해시**: 이미 있는 `verified_stamps.gd`만 쓰면 됨. 생산자 입력이 아닌 5곳(source_bank, spell_group, titles, growth96, death)부터 하면 시드 영향이 없음. 절약 시간은 미측정.
3. **8번 + 17번, 지도 진입 때 1,366구역 전부 해석 후 보스를 또 찾음**: 1901에서 1.03초+0.49초. 생산자 영향 없음.
4. **11번 + 12번, 카탈로그 2만~3만 행을 약 6번 다시 색인하고 사라진 인벤 행을 찾음**: 같은 파일의 거르기 함수가 이미 꼬리만 처리하므로 같은 방식을 쓸 수 있음. 폰 시간은 미측정이라 먼저 단계 이름을 붙일 것.
5. **4번, 각성 정의를 매번 새로 만들고 굽지 않음**: 1901에서 단계 전체 2.9초로 굽기 없는 단계 중 가장 큼. 그중 훑기 비중은 먼저 재야 함.

그다음: 2번(2.9초)과 3번(2.3초)은 값은 크지만 소유·상점 규칙이라 결과 비교 검사가 먼저 필요하고 시드 영향도 큼.

## 업데이트 직후의 특별한 경우
시드 키가 여러 개 바뀐 523.1869는 월드 준비가 148초였음(아이템 등록 43초, 장비 규칙 38초). 2·3·13번의 입력 파일을 고치면 시드를 다시 만들 때까지 이 상황이 생김. 표에서 "있음"인 파일은 시드 갱신과 묶어서 배포해야 함.

## 확인하지 못한 것
- 단계 안에서 훑기가 차지하는 비율: 2~7, 10, 13, 15, 16번. 단계를 더 나눈 폰 기록이 필요함.
- 25MB ZIP, 29MB 생산자 입력, 업데이트 `.pck`, 스프라이트 목록의 SHA에 폰에서 걸리는 시간. PR #2019가 1번에 `open_ms`를 추가했으므로 다음 리포트에서 ZIP 1회 값을 알 수 있음.
- 유저 폰에서 9번 중 실제로 도는 개수(선택 파일이 설치돼 있는지에 따라 다름)와, 23번 조건(봉인된 업데이트)인지.
- 11번의 실제 호출 횟수, 12번의 행이 실행 중 정말 0개인지. 코드와 커밋 글로만 판단했고 게임을 돌려 확인하지 않음.
- `main_scene_prepare`(1901: 11.9초)와 `main_scene_change`(7.4초)는 전체 훑기가 아니라 장면·스크립트 불러오기로 보여 뺐음. 안에 4번의 스킬 각성 `build`처럼 객체 생성 때 도는 계산이 섞여 있을 수 있음.
- 창별 순회(거래소 색인, 제작 목록 등)는 28번 말고는 하나하나 추적하지 않음.

## 시도했다가 버린 것 (2026-12-22~23, 숫자는 모두 실제 실행 안에서 잰 값)
판단 규칙: **실제 실행 안의 숫자로만, 가능하면 릴리스 템플릿으로 판단한다.** 에디터 바이너리는 스크립트 컴파일을 약 2배로 부풀린다(main 장면 로드: 에디터 약 13초, 4.7.2 릴리스 템플릿 약 7초). 따로 떼어 잰 시간(isolated)은 첫 호출이 차가운 표 읽기를 포함해 크게 틀릴 수 있다.
- **[producer] 묶음** (group_for ServerLimit 기억, 바인딩 digest 색인, 9번의 시드 영향 부분): 3회 교대 실행 중앙값으로 단계마다 20~60 ms만 줄어듦 (world_cards 1,222 → 1,201 ms, world_awakening 1,252 → 1,195 ms). 따로 잰 2,604 → 298 ms는 차가운 첫 읽기 때문. 시드 재생성 비용(새 시드 없이 업데이트 첫 실행 +33.5 초, 데스크톱)을 정당화하지 못함. 보류.
- **컬렉션 결과 저장** (6번): 저장본을 읽으면 유지 메모리 59.4 MB, 새로 만들면 28.8 MB. 메모리 2배라 버림.
- **상점 bonus_values 기억**: 읽기 2,790 → 1,644회, bonus_values 안의 시간 186 → 113~143 ms. 이득이 작아 버림.
- **할파스 ServerLimit 열 색인**: 정의 생성 35 → 29 ms (모델 SHA 동일). 거의 이득 없어 버림.
- **main 클로저 작업 스레드 로드** (load_threaded_request): 따뜻한 실행 기준 속도 이득 없음(동기 10.5~11.2초, 스레드 10.8~11.8초). 겹치는 요청 두 개로는 20회 중 20회 종료 시 멈춤·중단. 버림.
- **잎부터 로드** (로비 동안 SCC 순서로 한 단계씩): 가장 큰 단계 3.3~4.1초(전체의 약 30%), 합계 21.8~26.0초 대 한 번에 12.7~15.4초(+70%). 버림.
- **압축 안 한 스크립트 토큰**: 릴리스 템플릿 main_scene_load 중앙값 7.0 → 6.7초(잡음 범위), RSS +20 MB, pck +29 MB. 버림.
- **창 단위 지연 로드**: world.gd 클로저는 한 덩어리(가장 큰 SCC 52개 파일, 2.47 MB = 21%), 루트 하나만 늦출 때 사라지는 몫은 최대 3.3%(skill_service, 다른 세션 소유). 버림.

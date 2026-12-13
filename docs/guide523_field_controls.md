# 모바일 가이드와 523 필드 조작 대조

기준은 523.1754 `5451ece5`와 [필드 UI52 조사](ui/field-ui52.md)의 원본 정의 및 UI 해시다. [NC 가이드북](https://lineagem.plaync.com/guidebook/index)에서 기본·클래스·전투·마을·던전·시스템·카드 7개 분류의 62개 제목을 확인하고, 아래 45개 글의 본문을 확인했다. 글 번호와 그림 순번은 이 대조 시점의 것이다. 가이드는 개정되므로 523에 대응하는 장면이나 동작 근거가 있어야 적용한다. 실행 표본, 정적 대조, 제외를 구분한다.

## 재현한 두 조작

- 모바일 조작 4471 그림 15~16과 `oc_m12x_short_selector.gd`의 01C07070 순환을 대조했다. UI52 `Set_L_Bot_ControlNewLayout.csb` 패드에서 세 대상을 그어 선택하고 중심을 세 번 탭했다. 수정 전 1→1→1, 수정 후 2→3→1로 우선 대상과 번호가 바뀌었다. 둘째와 첫째만 맞바꾸면 세 번째 대상에 닿지 않는다. 수동과 AUTO가 같은 우선 대상을 가리키며 기존 단발 추격은 취소된다. 공격 버튼에서 새 대상의 요청까지 확인했다. 멀리 배치한 테스트 대상은 다음 프레임에 경로 없음으로 거절돼 실제 타격으로 세지 않았다.
- `Option_Tab_Game.csb`의 `Nd_Select/Btn_CheckBox`가 꺼져 있으면 유지한다. 획득 설정의 `Panel_Selecter`와 구분했다. 0.3초와 중앙 크기는 기존 입력의 짧은 누름 기준과 이동 중립 영역을 사용한다. 길게 누르기, 끌었다 돌아오기, 포커스 이탈, 취소, 대상 소멸은 우선순위를 넘기지 않는다.
- 메뉴 및 UI 소개 4383과 `Hud_QuickSlot_All.csb`의 PageView_A/B, `Hud_QuickSlotSet.csb`의 Slot_1~5를 대조했다. 중앙과 오른쪽은 각각 5칸씩 5페이지다. 이미 채운 칸에서 같은 줄의 1→5칸을 빠르게 밀면 이전에는 제자리였다. 수정 후 중앙은 [4,0], 오른쪽은 [0,4]가 되고 반대 방향으로 원상 복귀했다. 50개 인덱스와 두 줄의 독립 순환을 확인했다. 옆 칸으로 짧게 미는 동작은 무시하고 아이템 이동에는 기존 2초 잡기를 유지한다.
- 가방에서 각인 회복제 #233을 오른쪽에 등록하고 아래·위·아래로 AUTO를 켜고 끈 뒤 HP 조건에서 100→99개를 확인했다. 등록 대상, 재사용 시간, 소비 조건, 저장 형식은 유지한다. 변경은 입력 이벤트에서 처리한다. 새 프레임별 탐색이나 전수 조회는 없다.

## 화면별 근거와 경계

| 기능과 가이드 번호 | 523 및 게임 경로 | 확인 범위 |
| --- | --- | --- |
| HUD·메뉴·가방 4383, 4471 | Hud_TopMenu의 버튼 31392, 게이지 33104·32780, 비율 32360. Inventory_All의 Text_Number 12476 | 별도 #1755에서 비교했다. 4383 그림 1과 4471 그림 16의 버튼 7%·48%와 원본 게이지 아트를 확인했다. 열린 가방 그림 28 하단은 흐려 숫자 형식은 CSB의 120/120을 따랐다. 버튼은 무게율, 가방 아래는 칸 수다. 원본 스프라이트의 불투명 구간과 가이드 화면으로 채우는 방향을 대조했다. 원작 실행 파일의 소수점 반올림과 각도까지 일치한다고 볼 근거는 없다. |
| 이동·공격·획득·AUTO 4471 | world_interactions, virtual_joystick, source_main_option_window | 화면 긋기·중립 탭·패드 이동·AUTO·회복제 조건을 실행했다. 땅 클릭, 선택 드롭 줍기, 탐색 범위와 MP 설정의 기존 처리를 보존했다. 패드 재배치와 스케줄 리포트는 이번 실행에서 검증하지 않았다. |
| 사냥터·마을·지도 4475, 4466, 4471 | Land 1,065행, source_main_map_bindings → Btn_Point 13404 → source_main_memory_window. symbol_travel이 저장·이름 변경·삭제·이동 견적을 담당한다. | Main에서 미니맵 기억 버튼을 두 해상도로 열고 선택·닫기 후 저장 바이트와 위치 목록 불변을 확인했다. 전 지역 이동, 기억 순서 편집과 혈맹 공유는 검증 범위 밖이다. |
| 캐릭터·전투 4387~4397, 4578, 5696, 4398 | Class 17행에는 직업 선택 외 행도 있다. 13개 직업 안내와 구분한다. NpcAttack 23,501행과 SpellClass 11,144행은 후보 분모다. | 선택한 기사 한 명의 입력과 대상만 실행했다. 다른 직업의 밸런스, PvP와 성향치 서버 제재는 적용하지 않았다. |
| 축복·숙련도·지배석 4401, 4407, 4414, 6180 | einasad523_rules와 기존 성장 기능. 6,000 저장 단위와 경험치 지급식을 구분한다. | 가이드로 서버 소모식이나 확률을 추정하지 않았다. 지배석 분해는 별도 #1753이다. |
| 던전·보스 14개 글 | UIDungeonCategory 8행, SpecialDungeon 22행, TrialTowerBuff 6행, NpcSpawnPackSchedulePeriod 1,380행. source_main_dungeon_window 입장 검증과 boss_director의 로컬 재출현을 대조했다. | 자료 대조만 했다. 일반 시련 던전 제외와 오림 로컬 규칙은 유지한다. 월드 보스·인원 매칭·월드 간 경쟁·최신 운영 시간표를 로컬 스폰에 덮어쓰지 않는다. |
| 카드 사용 4417, 4419, 5105 | BuffCard 1,271행 중 덱 1·2·98이 각각 402·171·147행이다. 나머지 덱을 세 덱에 합치지 않는다. native_primary_card_scroll과 source_main_change_window의 주문서 #421·844·245768을 대조했다. | 아래 실행 결과를 참조한다. |
| 컬렉션·합성 4418, 4420, 5106, 4415 | source_main_card_collection_window, cards/collection_runtime과 source_fusion_points523 | 소유 판정과 합성 포인트 처리는 정적 대조했다. 최신 가이드의 추가 카드·보너스나 확률을 523 데이터에 추가하지 않았다. |

## 실행과 재검 방법

Godot 4.7.2, Linux X11과 OpenGL 소프트웨어 렌더링, 2048×919와 격리된 기사 테스트 캐릭터를 사용했다. 원본 정의와 UI52를 장착했고 지형은 아덴 일부만 이용했다. 휴대폰 FPS나 Android 터치 정확도는 측정하지 않았다.

- `tests/drag_select_click_hold_test.gd` 48건, `auto_selection_order_test.gd` 121건, `quickslot_slight_pull_test.gd` 23건을 실행했다. `quickslot_register523_main_test.gd`의 팩 없는 실행은 223건이며 원본 화면 검사를 포함하지 않는다. UI52를 장착한 별도 실행에서는 246건을 통과했다. 마을의 지역 제한 안내와 야외의 대상 없음 안내를 구분하고 두 경우에 MP 소모와 공격 예약이 없음을 확인했다. 탭한 스킬과 길게 눌러 옮긴 스킬의 ID도 대조했다.
- `input_routing_test.gd`는 삭제된 옛 지형 로더 대신 일반 QA 입장을 사용한다. 원본 UI52에서 보이는 공격 버튼을 두 번째 손가락으로 누르면서 이동하는 경우와 여덟 방향·마우스·중단을 포함해 402건을 확인했다. 원본 필드에서는 기존 지형과 통행 판정을 사용한다. 필드 자체가 없는 팩 미장착 실행에서만 테스트용 이동 구간을 사용했고 그 실행도 402건을 통과했다.
- UI52 별도 Main 실행에서는 실제 뷰포트 터치로 세 몬스터 긋기, 중심 탭, 설정 비활성, 수동 공격 요청, AUTO 선택, 두 줄 전 페이지, 가방→슬롯 등록과 회복제 사용 등 85건을 확인했다. `original_ui_minimap_memory_main_test.gd`는 2048×919와 960×540에서 47건을 확인했다.
- `native_primary_card_scroll_main_test.gd -- --runtime`은 원본 상점 상품 1946·1950·38428을 계산기로 2개씩 구매하고 가방과 퀵슬롯에서 사용한다. 지급 결과는 세 종류 모두 실물 2개, 이름만 있는 잔액 0개였다. 기존 검사의 이름만 있는 잔액 가정을 고쳤다. 퀵슬롯은 이름과 인스턴스 ID를 나눠 저장하므로 둘 다 비교한다. 닫기·잠금·쓰기 거부·재시도·확정·중복 방지·재접속·만료를 포함한 105건을 확인했다. 각 수량은 2→1, 지속 시간은 1,800초였다. 이전 이름 전용 저장은 `--pre-upgrade` 조건으로 분리했고 이번에 실행하지 않았다.
- `native_primary_card_scroll_main_test.gd -- --owned-conditions` 48건을 확인했다. 재료 제한과 소유권 판정을 분리하고, 변신·인형 일반 목록은 보유 카드의 등급을 선택한 뒤 원본 적용 버튼을 눌렀다. 장착·저장 재로드와 보조 인형 중복·레벨 조건도 확인했다.
- 주문서 검사와 일반 보유 조건 검사는 각각 **새 격리 프로필**에 원본 경로를 지정해 실행한다. 두 모드를 따로 실행하면 각 결과에 다른 모드를 생략했다는 부분 실행 표기가 남는다. 소유권·기간·지급·저장 로직은 바꾸지 않았다.

## 시간 제한 및 제외

일반 목록은 미보유 카드도 등급별로 표시한다. 주문서 목록은 보유 카드로 좁힌다. 등급 필터와 실제 Apply 버튼 검사는 구분한다. 처음 등장한 재료 제한 행 24211은 GradeID 71(Event), ServerLimitSetID 274, 시작 165921·종료 165931이다. 세 덱의 등급 71은 총 9행(변신 4, 인형 4, 성물 1)이고 모두 시작과 종료 참조가 있다. UI52의 일반 등급 프리팹 7종 중 대응 항목이 없다. 이름에 붙은 글자로 등급을 바꾸거나 지금도 이벤트가 열렸다고 가정하지 않았다. 성물 덱의 등급 0 두 행도 별도다. 이 11개는 일반 카드 사용 확인에 넣지 않는다.

## 대조한 공식 글

목록만 확인한 나머지 17개는 채팅·로그인·창고, 공성 5개, 거래소·출석·랭킹·문양·연금·수호성·개인 거래·토템·낚시다. 서버 기능과 다른 작업 범위로 분리했다.

### HUD·모바일·지역

- [4383 메뉴 및 UI 소개](https://lineagem.plaync.com/guidebook/view?title=%EB%A9%94%EB%89%B4%20%EB%B0%8F%20UI%20%EC%86%8C%EA%B0%9C) · 2022-02-03
- [4471 모바일 조작](https://lineagem.plaync.com/guidebook/view?title=%EB%AA%A8%EB%B0%94%EC%9D%BC%20%EC%A1%B0%EC%9E%91) · 2022-02-03
- [4475 사냥터 정보](https://lineagem.plaync.com/guidebook/view?title=%EC%82%AC%EB%83%A5%ED%84%B0%20%EC%A0%95%EB%B3%B4) · 2022-02-03
- [4466 마을 정보](https://lineagem.plaync.com/guidebook/view?title=%EB%A7%88%EC%9D%84%20%EC%A0%95%EB%B3%B4) · 2024-10-02

### 직업

- [4387 군주](https://lineagem.plaync.com/guidebook/view?title=%EA%B5%B0%EC%A3%BC) · 2022-08-24
- [4388 기사](https://lineagem.plaync.com/guidebook/view?title=%EA%B8%B0%EC%82%AC) · 2022-08-24
- [4389 마법사](https://lineagem.plaync.com/guidebook/view?title=%EB%A7%88%EB%B2%95%EC%82%AC) · 2022-08-24
- [4390 요정](https://lineagem.plaync.com/guidebook/view?title=%EC%9A%94%EC%A0%95) · 2022-08-24
- [4391 다크엘프](https://lineagem.plaync.com/guidebook/view?title=%EB%8B%A4%ED%81%AC%EC%97%98%ED%94%84) · 2022-08-24
- [4392 총사](https://lineagem.plaync.com/guidebook/view?title=%EC%B4%9D%EC%82%AC) · 2022-08-24
- [4393 투사](https://lineagem.plaync.com/guidebook/view?title=%ED%88%AC%EC%82%AC) · 2022-08-24
- [4394 암흑기사](https://lineagem.plaync.com/guidebook/view?title=%EC%95%94%ED%9D%91%EA%B8%B0%EC%82%AC) · 2022-08-24
- [4395 신성검사](https://lineagem.plaync.com/guidebook/view?title=%EC%8B%A0%EC%84%B1%EA%B2%80%EC%82%AC) · 2022-08-24
- [4396 광전사](https://lineagem.plaync.com/guidebook/view?title=%EA%B4%91%EC%A0%84%EC%82%AC) · 2022-08-24
- [4397 사신](https://lineagem.plaync.com/guidebook/view?title=%EC%82%AC%EC%8B%A0) · 2022-08-24
- [4578 뇌신](https://lineagem.plaync.com/guidebook/view?title=%EB%87%8C%EC%8B%A0) · 2022-08-24
- [5696 마검사](https://lineagem.plaync.com/guidebook/view?title=%EB%A7%88%EA%B2%80%EC%82%AC) · 2024-06-19

### 전투·성장

- [4476 PVP 시스템 소개](https://lineagem.plaync.com/guidebook/view?title=PVP%20%EC%8B%9C%EC%8A%A4%ED%85%9C%20%EC%86%8C%EA%B0%9C) · 2022-01-17
- [4477 성향치 시스템](https://lineagem.plaync.com/guidebook/view?title=%EC%84%B1%ED%96%A5%EC%B9%98%20%EC%8B%9C%EC%8A%A4%ED%85%9C) · 2022-01-17
- [4398 스탯 시스템](https://lineagem.plaync.com/guidebook/view?title=%EC%8A%A4%ED%83%AF%20%EC%8B%9C%EC%8A%A4%ED%85%9C) · 2024-07-02
- [4401 아인하사드의 축복](https://lineagem.plaync.com/guidebook/view?title=%EC%95%84%EC%9D%B8%ED%95%98%EC%82%AC%EB%93%9C%EC%9D%98%20%EC%B6%95%EB%B3%B5) · 2022-02-04
- [4407 축복 시스템](https://lineagem.plaync.com/guidebook/view?title=%EC%B6%95%EB%B3%B5%20%EC%8B%9C%EC%8A%A4%ED%85%9C) · 2022-02-04
- [4414 숙련도 시스템](https://lineagem.plaync.com/guidebook/view?title=%EC%88%99%EB%A0%A8%EB%8F%84%20%EC%8B%9C%EC%8A%A4%ED%85%9C) · 2025-01-02
- [6180 지배석 시스템](https://lineagem.plaync.com/guidebook/view?title=%EC%A7%80%EB%B0%B0%EC%84%9D%20%EC%8B%9C%EC%8A%A4%ED%85%9C) · 2025-09-25

### 던전·보스

- [4456 시련 던전](https://lineagem.plaync.com/guidebook/view?title=%EC%8B%9C%EB%A0%A8%20%EB%8D%98%EC%A0%84) · 2026-08-24
- [4458 해적선에 남긴 흔적](https://lineagem.plaync.com/guidebook/view?title=%ED%95%B4%EC%A0%81%EC%84%A0%EC%97%90%20%EB%82%A8%EA%B8%B4%20%ED%9D%94%EC%A0%81) · 2026-10-15
- [4385 아틀란티스](https://lineagem.plaync.com/guidebook/view?title=%EC%95%84%ED%8B%80%EB%9E%80%ED%8B%B0%EC%8A%A4) · 2024-11-19
- [4400 월드 보스](https://lineagem.plaync.com/guidebook/view?title=%EC%9B%94%EB%93%9C%20%EB%B3%B4%EC%8A%A4) · 2026-08-21
- [4460 티칼 사원](https://lineagem.plaync.com/guidebook/view?title=%ED%8B%B0%EC%B9%BC%20%EC%82%AC%EC%9B%90) · 2024-11-19
- [4462 잊혀진 섬](https://lineagem.plaync.com/guidebook/view?title=%EC%9E%8A%ED%98%80%EC%A7%84%20%EC%84%AC) · 2024-10-02
- [5876 혼돈의 개미굴](https://lineagem.plaync.com/guidebook/view?title=%ED%98%BC%EB%8F%88%EC%9D%98%20%EA%B0%9C%EB%AF%B8%EA%B5%B4) · 2024-11-19
- [5932 테베라스 사막](https://lineagem.plaync.com/guidebook/view?title=%ED%85%8C%EB%B2%A0%EB%9D%BC%EC%8A%A4%20%EC%82%AC%EB%A7%89) · 2024-11-19
- [6481 기억의 섬](https://lineagem.plaync.com/guidebook/view?title=%EA%B8%B0%EC%96%B5%EC%9D%98%20%EC%84%AC) · 2026-01-09
- [4457 오만과 신념의 탑](https://lineagem.plaync.com/guidebook/view?title=%EC%98%A4%EB%A7%8C%EA%B3%BC%20%EC%8B%A0%EB%85%90%EC%9D%98%20%ED%83%91) · 2022-02-04
- [4459 라스타바드](https://lineagem.plaync.com/guidebook/view?title=%EB%9D%BC%EC%8A%A4%ED%83%80%EB%B0%94%EB%93%9C) · 2022-02-03
- [4461 무너지는 섬](https://lineagem.plaync.com/guidebook/view?title=%EB%AC%B4%EB%84%88%EC%A7%80%EB%8A%94%20%EC%84%AC) · 2022-02-03
- [4485 마스터 던전](https://lineagem.plaync.com/guidebook/view?title=%EB%A7%88%EC%8A%A4%ED%84%B0%20%EB%8D%98%EC%A0%84) · 2025-09-30
- [4386 던전 보스 스케줄](https://lineagem.plaync.com/guidebook/view?title=%EB%8D%98%EC%A0%84%20%EB%B3%B4%EC%8A%A4%20%EC%8A%A4%EC%BC%80%EC%A4%84) · 2024-04-17

### 카드

- [4417 변신 시스템](https://lineagem.plaync.com/guidebook/view?title=%EB%B3%80%EC%8B%A0%20%EC%8B%9C%EC%8A%A4%ED%85%9C) · 2026-10-21
- [4418 변신 컬렉션](https://lineagem.plaync.com/guidebook/view?title=%EB%B3%80%EC%8B%A0%20%EC%BB%AC%EB%A0%89%EC%85%98) · 2026-10-21
- [4419 마법인형 시스템](https://lineagem.plaync.com/guidebook/view?title=%EB%A7%88%EB%B2%95%EC%9D%B8%ED%98%95%20%EC%8B%9C%EC%8A%A4%ED%85%9C) · 2026-12-04
- [4420 마법인형 컬렉션](https://lineagem.plaync.com/guidebook/view?title=%EB%A7%88%EB%B2%95%EC%9D%B8%ED%98%95%20%EC%BB%AC%EB%A0%89%EC%85%98) · 2026-12-08
- [5105 성물 시스템](https://lineagem.plaync.com/guidebook/view?title=%EC%84%B1%EB%AC%BC%20%EC%8B%9C%EC%8A%A4%ED%85%9C) · 2026-12-04
- [5106 성물 컬렉션](https://lineagem.plaync.com/guidebook/view?title=%EC%84%B1%EB%AC%BC%20%EC%BB%AC%EB%A0%89%EC%85%98) · 2026-12-08
- [4415 카드 합성 포인트 시스템](https://lineagem.plaync.com/guidebook/view?title=%EC%B9%B4%EB%93%9C%20%ED%95%A9%EC%84%B1%20%ED%8F%AC%EC%9D%B8%ED%8A%B8%20%EC%8B%9C%EC%8A%A4%ED%85%9C) · 2022-01-12

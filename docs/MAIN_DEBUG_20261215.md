# main 디버깅 — 2026-12-15

기준: `zoog136-hash/-`의 `main` 커밋 `3364e9225b72a66b81b81fe4dd62038fb5a3927e`.
수정 브랜치: `validation/main-debug-20261215`.
로컬 엔진: `4.7.2.stable.official.ed1daf0bf`.

이 기록은 현재 main에서 실제 재현한 오류와 수정 검증이다. 원본 523 팩을
설치한 전체 플레이 또는 Android 실기기 검증의 완료 기록은 아니다.

## 재현하고 수정한 게임 오류

### 1. 선택 보상 창 교체 시 새 창까지 종료

`CashPackages._choose()`는 이전 소유 노드를 종료 예약한 뒤 새 선택창을
연다. 같은 창 객체를 재사용하는 `source_main_reward_select_window.open()`이
이전 노드의 `tree_exiting` 연결을 남겨, 프레임 끝에 이전 노드가 종료될 때
새 선택창과 새 소유 노드까지 닫았다.

새 입력을 검증한 후 이전 소유 노드를 분리·정리하고 새 노드를 연결한다.
동일한 노드로 창을 다시 열 때는 그 노드를 종료하지 않는다.

실제 `CashPackages._choose → source_main_hud → reward_select_window` 경로의
회귀를 기존 `reward_select_outside_close_main_test`에 추가했다. 레이아웃
생성 부분만 fixture이며, 교체·지연 종료·취소·상자 보존을 실행한다.

- 수정 전: 16개 검사 중 1개 실패, 종료 코드 1.
- 수정 후: 16개 검사, 실패 0, 종료 코드 0.
- `cash_replacement_survives_old_exit`: `false → true`.
- 관련 기존 검사: `original_ui_reward_select_window_test` 7개,
  `source523_cash_box_open_test` 27개, 모두 실패 0.

### 2. 상점 구매·보관함 수령의 가방 칸 제한 누락

`source_main_shop_window`의 `buy(..., BAG_OR_BOX)`와 보관함 `claim()`이 공유하는
`source523_shop_runtime._grant()`는 무게만 검사했다. 가방이 만석이어도 새
아이템을 넣고 주문을 수령 완료로 처리했다. NPC 상점과 거래소는 이미
가방 칸을 검사하고 있었다.

지급 예정 인벤토리·물리 개체를 실제 가방의 `purchase_fits_slots()`로
검사한다. 공간이 부족한 구매는 결제한 주문을 보관함에 남기고, 수령은
주문·아이템·재화·저장 파일을 그대로 유지하며 거절한다. 공간 확보 후 한
번만 수령하며, 기존 스택 추가와 장비 개체별 칸 계산을 보존한다.
사냥으로 이미 칸을 초과한 가방에서는 지급 전후의 실제 행 수를 비교해,
행 수를 늘리지 않는 스택·아데나·지갑 지급과 행 수가 줄어드는 거래를 허용한다.
일반 몬스터 줍기와 상자 개봉 정책에는 적용 범위를 넓히지 않았다.

기존 `shop_purchase523_test`에 실제 거래 메서드, 가방 행 계산, `SaveWriter`를
사용하는 27개 경계 검사를 추가했다. 상품 견적과 가방 용량은 fixture다.

- 수정 전: 56개 검사 중 슬롯 관련 10개 실패, 종료 코드 1.
- 처음 슬롯 검사만 추가했을 때의 검토에서, 이미 초과된 가방에 대한
  지급 회귀도 69개 검사 중 7개 실패로 재현해 보강했다.
- 최종 수정 후: 69개 검사, 실패 0, 종료 코드 0.
- 결제 1회, 만석 수령 거절 시 저장 해시 보존, 재로드 후 재수령 거절,
  기존 스택, 장비 2개의 칸 계산, 기존 강화값과 개체 ID 보존을 검사했다.
- 원본 팩의 실제 Main 터치 분기는 실행하지 않았으며 `skipped` 표시를 유지한다.

### 3. 수호성 창 종료 중 비동기 작업의 객체 수명 오류

`source_main_guardian_window._schedule_prebuild()`가 예약한 `_prebuild()`는
프레임을 기다리는 동안 자신의 `RefCounted` 소유자를 유지하지 않았다.
창을 닫고 마지막 외부 참조를 해제하면 다음 프레임에 다음 오류가 발생했다.

```text
Resumed function '_prebuild()' after await, but class instance is gone.
```

첫 대기, 그래프 작성 중 대기, 캐시 등록 후 대기에서 각각 재현했다.
작성 중이던 그래프도 정리되지 않는 사례가 있었다. 코루틴의 지역 변수로
자신을 유지하여 취소된 작업이 다음 프레임에 정리되고 종료되도록 했다.
기존 취소 세대 번호와 메모리·캐시 정책을 유지했다.

- 수정 전: 엔진 수명 오류 3건 및 미완성 그래프 정리 실패.
- 수정 후: `original_ui_guardian_window_test` 24개 검사, 실패 0, 종료 코드 0.
- 미완성·완성 그래프 모두 `graph_cleared=true`, `owner_released=true`.
- 그래프 작성만 fixture이며 실제 예약·대기·닫기·정리 경로를 실행했다.

## 재현하고 수정한 검사 오류

### 4. 원본 팩 예약 검사의 대기 시간이 계속 연장됨

기존 20시간 제한은 workflow 전체의 `conclusion`만 판단했다. gate만
성공하고 실제 팩 검사를 모두 생략한 실행도 GitHub에서는 `success`다.
6시간 간격의 다음 예약이 이 실행을 실제 팩 검사로 세어 다시 생략했다.

실제 기록:

- [run 39](https://github.com/zoog136-hash/-/actions/runs/49232880329): gate만 성공.
- [run 40](https://github.com/zoog136-hash/-/actions/runs/49270589190): gate만 성공.
- [run 41](https://github.com/zoog136-hash/-/actions/runs/49418241840): 위 2회를 세어 다시 생략.

전용 helper는 완료된 실행의 실제 `Pack run plan` 또는 번호가 있는
`Pack shard` 작업이 진행된 경우만 대기 시간에 포함한다. 대기·진행 중인
실행의 예약, 성공·실패·시간초과 실행의 제한, 취소 제외, 수동·PR 실행
허용은 유지한다. API 실패는 검사 실행을 허용한 것으로 처리하지 않는다.

`tests/test_ci_source523_gate.py`의 회귀 8개가 통과했다. 실제 위 실행 형태,
성공·실패·시간초과, 진행 중, 만료·취소, 페이지네이션, API 실패를 검사한다.
원격의 실제 다음 예약 실행 결과는 이 로컬 회귀와 별개다.

### 5. 전투 검사의 진단 문자열 형식 오류

`original_combat_misc523_test`의 `"100% ... %s" % value`는 첫 `%` 때문에
Godot 형식 오류를 출력했다. 문자 그대로의 백분율을 `100%%`로 수정했다.
Godot 4.7.2에서 해당 표현식을 실행해 수정 전 오류와 수정 후 정상 치환을
확인했다. 전투 계산을 바꾼 것이 아니며 원본 팩 전투 전체 검사와 구분한다.

## 로컬 검증 범위

- 필수 리소스 사전 검사: `NO_LEGACY_RESOURCES ok tracked=6038 code=1149`.
- 수정 전 main의 전체 staged GDScript 로딩: 2,009개, 실패 0.
- 게임 오류 3건을 수정한 통합 스테이지의 전체 GDScript 로딩도 2,009개,
  실패 0. 이후 슬롯 초과 상태 보강은 같은 거래 검사에서 다시 검증한다.
- 기존 저장·창고·상점·퀵슬롯·뽑기 검사 8종: 실행된 검사 항목 458개, 실패 0.
  이 중 6종의 원본 팩 전용 분기는 미실행이다. 출력의 `skipped`를 전체
  원본 기능 성공으로 합산하지 않는다.
- 위 8종은 `core_runtime_save_test`(44), `warehouse_busy_retry_test`(72),
  `warehouse_item_forms_main_test`(30), `shop_purchase523_test`(수정 전 42),
  `quickslot_register523_main_test`(223), `quickslot_ui_paths523_main_test`(6),
  `card_gacha_pack_flip_test`(36), `gacha_restage_dealt_test`(5)이다.
- 저장 검사 첫 실행은 요구 환경 변수 누락, 뽑기 검사 첫 실행은 디스플레이
  준비 실패였다. 환경을 바로잡은 동일 main의 재실행 결과를 위에 기록했다.
  뽑기 검사는 실제 OpenGL/llvmpipe로 실행했지만 원본 팩 그림 검증은 아니다.
- 새 거래·창 수명 회귀는 각 항목에 수정 전후 결과를 기록했다.
- GDScript 최상위 중복 선언 검사와 CI workflow 정책 검사도 통과했다.
- 시작 캐시 키 영향 검사: 키 입력 230개 파일, 해석 불가 호출 0,
  변경된 캐시 키 입력 0. 별도의 파일 단위 생산자 검사는
  `source523_shop_runtime.gd → world_initial_item_weights (item records)`를
  경고한다. 이 파일에는 아이템 등록 코드도 있으나 실제 수정은 지급 경로다.
  원본 팩의 9개 시작 데이터 바이트 비교·재봉인은 수행하지 않았다.

## 기존 main CI의 정확한 의미

PR #1816 최종 head `177e98359170e323d77e482a3e777d4f9e01a7ba`와 기준 main의
Git tree는 `00cfe803aaa012f2c66f38b96eb8b4cf282090d3`로 동일하다.

[해당 필수 Core 결과](https://github.com/zoog136-hash/-/actions/runs/49420612340/job/152125459411):
계획·완료 847, 통과 516, 조건부 생략 331, 실패·누락·중복 0.
[리소스 검사](https://github.com/zoog136-hash/-/actions/runs/49420612320/job/152119736498)도
성공했다. 이는 변경 후 브랜치의 CI 결과나 331개 원본 팩 조건의 성공을
대신하지 않는다.

## 남은 확인 범위

- 원본 523 팩을 설치한 전체 맵·UI·전투 실행과 Android 실기기 터치·성능.
- [12월 11일 원본 팩 실행](https://github.com/zoog136-hash/-/actions/runs/48729555141)의
  당시 실패 26·시간초과 1은 과거 SHA의 결과다. 현재 main의 실패 건수로
  단정하지 않는다. 토템 원본 식별과 이미 닫힌 시련 탭을 기대하는 과거
  검사는 사용자 제거 결정과 대조가 필요하며 기능을 임의로 복원하지 않았다.
- 상자 수량·다음 카드팩 터치 수정은 main의 PR #1817에 이미 들어가 있어
  중복 변경하지 않았다.
- 원본 파일·이미지·팩 핀·저장 스키마·전역 클래스 목록은 추가하지 않았다.
  변경 브랜치의 CI, 병합, 재봉인 및 OTA 배포 상태는 PR에서 별도로 확인한다.

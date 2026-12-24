# TWILIGHT 소모품 기능 확장 (2026-10-08)

## 범위 / 아스트라 충돌 예방
- 분리 작업 브랜치: `feature/consumable-rules-isolated-20261008`.
- 기준: `main` SHA `da5141bb91c0d852a0d8d175d54bb8b369e76a5d`.
- 변경: 새 `scripts/consumable_rules.gd` 및 `scripts/consumable_service.gd`; 기존 `scripts/world.gd`에는 인벤토리 사용/저장/스탯 연결부만 변경. 새 독립 CI `.github/workflows/consumable-validate.yml` 및 기능 스모크 테스트.
- 맵 데이터, 맵 렌더러, 몬스터, 플레이어 물리, HUD, VFX, 애니메이션, 스킬 데이터, 드랍 규칙은 직접 수정하지 않음. `main` 자동 머지는 금지.
- 기존 진행 중인 개체별 장비 강화 PR의 데이터 모델이 합쳐지기 전까지 **속성 강화 상태는 무기 이름을 키로 저장**한다. 같은 이름 무기가 복수일 때 개체별 구분이 안 된다는 한계가 있으므로 해당 PR과 병합 후 인스턴스 ID로 전환해야 한다. 합쳐지기 전에 두 브랜치의 `world.gd` 통합 점검이 필요하다.

## 이번 반영
1. MP 물약: `마나 회복 물약`은 300초 지속 / 30초마다 MP +5(TWILIGHT 밸런스 수치). `마녀의 마력 회복제`는 MP 최대 1,000 즉시 / 재사용 30분 / MP가 가득 차면 비소모.
2. 요리/음식: 힘센 한우 스테이크(기사/군주, 근거리 +2/+1), 날쌘 연어 찜(요정, 원거리 +2/+1), 영리한 칠면조 구이(마법사, SP +2). 셋 모두 1800초 / MR +10 / 리덕션 +2. HP·MP 틱은 게임의 30초 틱에 따라 회복. 같은 요리 그룹은 교체, 중첩 불가. 전투 강화의 주문서 1800초 및 공격 능력치 상승도 추가.
3. 해제 물약: `상태이상 해제 물약`과 해독제 종류를 인벤토리 및 런타임 아이템 데이터에서 제거하고 구매/사용 차단. 기존 세이브 로드 시 정리. **기존 `clear_status_effects()` 등 상태이상 기술 자체는 삭제하지 않음**.
4. 귀환 주문서: 어디서 사용하든 아덴 월드의 안전 마을로 이동, 이동 불가 상태면 비소모. 순간이동 주문서: 현재 맵 변경 없이 통행 가능하고 스폰 지역과 연결된 랜덤 위치로 이동, 실패 시 비소모.
5. 속성 강화 주문서: fire/water/earth/wind 4속성, 일반 무기 1–3단계, +10 무기는 4단계, +11 무기 또는 마족/집행 무기는 5단계까지 적용. 1–3단계 성공 확률 `30%, 10%, 5%`는 2023년 커뮤니티 분석을 참조했고 4–5단계 `2%, 1%`는 TWILIGHT 임시값이다 (공식 확률로 확정되지 않음). 실패해도 무기는 보존, 주문서는 소모. 속성 변경/초기화는 별도 구현되지 않음. 일반 평타 피해에 무기 속성 및 강화 단계에 따른 추가 피해 반영.
6. 엘릭서: Lv.50 이상, STR/DEX/CON/INT/WIS/CHA 중 원하는 스탯 영구 +1, 합계 35회(원본 ConstantData 651, 엘릭서 씬의 확장으로 45회까지: ElixirExtendCost), 개별 스탯 50 초과 금지(282, 성장의 심장과 ElixirStatExtend의 확장 포함), 스탯별 20회(52661), 스탯 투자 포인트 비소모. 하프 엘릭서(근거리/원거리/마법)는 TWILIGHT 간이 영구 대미지 +1 / 별도 최대 10회. 사용 수치 및 강화 상태는 `consumable_state`로 저장.

## 기존 게임과의 통합 주의
- 2,129개 원본 카탈로그 데이터를 통째로 교체하지 않고, 런타임에 소모품 레코드만 병합.
- 신규 게임의 기본 인벤토리에 MP 회복 물약, 요리, 귀환/순간이동 및 속성 강화 주문서 샘플 지급. 이전 세이브에는 강제로 아이템을 지급하지 않는다.
- 요리의 HP/MP 회복은 원작의 HP/MP 회복(틱) 수치를 로컬 30초 회복 간격에 대응시켰다.
- 상태이상 해제 물약 삭제는 요청에 따른 게임 규칙 변경이며 원작 기능 재현이 아님.
- 속성 강화 4–5단계 확률과 공격 추가 피해량, 하프 엘릭서 영구 증가량은 게임 밸런스 조정용 임시값이므로 공식 Lineage M 수치라고 주장하지 않는다. 일반 무기 3단계/특정 고강화 무기 4–5단계 규칙도 커뮤니티 자료를 참고한 잠정 재현이다.
- `scripts/world.gd`는 다른 브랜치에서도 수정 중이므로 PR 병합 직전에 `main`으로 리베이스 후 충돌·회귀 테스트가 필요하다.

## 참고
- NC 공식 구 파워북, 일반 소모품/요리/이동 주문서(2017): https://rc-wstatic.plaync.co.kr/lineagem/guidebook/game_item_item_general.html
- NC 공식 구 파워북, 엘릭서 및 스탯 제한(2017): https://rc-wstatic.plaync.co.kr/lineagem/guidebook/stats.html
- NC 공식 확률 공시(현재 페이지에 별도 '속성 강화 확률' 항목 표시): https://probability.plaync.com/lineagem/view?probCategoryId=6a02882bbaf6a619213b5843
- 2023년 리니지M 인벤 일반 무기 1~3 속성 확률 분석: https://www.inven.co.kr/board/lineagem/5557/14080
- 무기 강화 단계에 따른 3~5단계 가능 조건 커뮤니티 참고: https://m.inven.co.kr/board/lineagem/5056/20998

## 검증
- 테스트 스크립트: `res://tests/consumable_smoke_test.gd`
- CI: `Twilight Consumable Integration` (pull_request → main)
- 수동 실행: `godot --headless --editor --path . --quit`; `godot --headless --path . --script res://tests/consumable_smoke_test.gd`
- 테스트 항목: MP 주기회복, 즉시회복과 재사용 대기, 직업별 요리, 소모품 삭제, 영구 스탯 및 저장 상태, 무기 속성 강화 비파괴, 현지맵 랜덤이동 및 아덴 귀환.

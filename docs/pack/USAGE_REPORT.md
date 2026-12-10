# 게임 전용 리소스 팩 ① — 사용 집합과 누락 방지 게이트 보고서

작성 2026-12-09 · 기준 `main` 1605bcc · 대상 원본 팩 `pack-63fb1355`(8조각) + 애드온 ui·world-links·equipment-smelt
(ui44-PR903 애드온은 ui 애드온과 경로가 겹치며 CI 정규식에서도 제외되어 대상 아님) · 쿡 `cooked-63fb1355-v2-r6`(main 고정).

모든 수치는 이 작업 환경에서 **실측**했습니다. 추정은 "추정"으로 표시합니다.
멤버 이름 목록은 공개 저장소에 두지 않습니다. 목록은 `tools/pack/usage_static.py`가 팩 디렉터리에서
결정적으로 다시 만들고, 이 보고서에는 집계와 목록 SHA-256만 적습니다.

참고: 정책 문서는 Twm을 '비공개'로 적고 있으나 실측(gh api)상 `zoog136-hash/-`와 `zoog136-hash/twm` 모두 공개입니다. 사용자 결정(현 상태 유지)에 따라 이 작업 범위가 아니며 기록만 합니다.

## 1. 입력 검증

- 팩 ZIP 8조각 + 애드온 3개를 `tools/ci_source523_pack.py`로 CRC·멤버 목록·팩 ID 재현 검사 후 해제:
  242,995 멤버 + 애드온, 14,495,612,251 B. 해제 후 전 파일 SHA-256 계산(246,094 파일).
- 쿡 r6 두 조각 SHA-256이 `scripts/boot/cooked_actor_pins.gd` 고정값과 일치.

## 2. 현재 팩 구성(실측)

| 섹션 | 파일 | 크기 |
|---|---:|---:|
| bank/raw (SP2) | 69,939 | 6.470 GB |
| bank/actors (동작 JSON) | 124,676 | 3.644 GB |
| ui_icons | 15,051 | 1.936 GB |
| maps | 7,519 | 0.918 GB |
| images | 17,289 | 0.809 GB |
| tiles | 8,512 | 0.317 GB |
| ui (애드온) | 2,028 | 0.256 GB |
| bank 메타 8개, tables, world_links, world_map, equipment_smelt, 기록 | — | 0.16 GB |

## 3. 정적 사용 집합 (`tools/pack/usage_static.py`)

### 3.1 규칙

| 섹션 | 유지 규칙 |
|---|---|
| 기록·tables | `source523_pack.json`, `source523_addons.json`, `tables/source.zip` 항상 |
| maps, tiles | 전부(2026-11-09 사용자 결정: 모든 523 Land 활성; 619 맵 자산 전부 Land에 속함) |
| ui, world_links, world_map, equipment_smelt | 전부(원본 UI 장면은 파일 집합 전체를 검증) |
| bank | `manifest.json`(고정 SHA) + 코드가 읽는 근거 파일(`action-outcomes.jsonl.gz`, `source-family-scan-failures.jsonl.gz`). 아래 단계의 스프라이트마다 **모든 동작 JSON + 레이어 SP2 + 정적 그림** |
| images | 아이템/버프/스킬 아이콘 역할, Icon 표 행, 코드가 읽는 `*AssetID/ImageID/PortraitID` 열, 저장소 코드·데이터 리터럴(경로·파일명·조합 접두사), 팩 문서 리터럴. 자산 등록표(AssetView·AssetType·Icon) 자체는 사용 근거로 치지 않음 |
| ui_icons | `icon-selection.json`, 선택된 아이콘 팩(`icon_pack/`), `complete_pack/original_ui.json`(색인이 길이를 고정), 저장소 장면 범위 색인(`data/ui/*_index.json`)이 나열한 complete_pack 파일 76개 |

bank 스프라이트 단계:

| 단계 | 근거 |
|---|---|
| A | 게임 자신의 선택 코드(`tools/cook/cook_actors.gd` `build_jobs` 재사용: 스폰 허용 NPC 1,496 · 마을 NPC 213 · 클래스×무기 197 · 변신 5,776 · 인형 167 · 성물 144 · 이펙트 1,726 작업, 4,010 스프라이트) + 모든 S32 꼬리 지도 오브젝트 868 스프라이트(`current523_static_spr.gd parse_tail` 이식) + SpriteRun 걷기→달리기 |
| B1 | 코드가 읽는 테이블 참조 열의 스프라이트 ID(ItemClass.SpriteID 지상 아이템, ClientMapObject, EarthObjectClass, SpellClass 이펙트 열, SpriteGroupData, SpecialSprite, PolymorphEntity, BuffCard.DisplaySpriteID 등). SpriteRun·SpriteSeparatedWalk·SpineAssetMap 같은 속성표는 참조가 아니라 제외. 테스트 행 제외 |
| B2 | 게임이 로드하는(`res://` 경로가 scripts/에 있는) 저장소 데이터의 스프라이트 ID(base508 cards.json, npc_classes.json, 컬렉션·성장 데이터 등) |
| C | 테스트 아닌 NpcClass 전부(도달 근거가 애매 → 규칙상 유지) |

### 3.2 결과(전체 팩 14.50 GB 대비)

| 단계 | 유지 멤버 | 유지 크기 | 제외 크기 | 목록 SHA-256 |
|---|---:|---:|---:|---|
| A | 174,947 | 9.337 GB | 5.158 GB | `13af5b2c…4bdf4ef` |
| A+B1 | 190,330 | 9.916 GB | 4.580 GB | `91568e75…3737325` |
| A+B | 210,489 | 11.440 GB | 3.055 GB | `471c2f85…6ae3e` |
| **A+B+C(기본값)** | **210,829** | **11.461 GB** | **3.035 GB** | `5dcf82a6…ce78d5c5` |

기본값(ABC) 섹션별:

| 섹션 | 유지 | 유지 크기 | 제외 | 제외 크기 | 제외 사유 |
|---|---:|---:|---:|---:|---|
| bank/actors | 114,697 | 3,368.1 MB | 9,979 | 276.1 MB | 어떤 단계에서도 도달하지 않는 스프라이트 |
| bank/raw | 61,225 | 5,643.7 MB | 8,714 | 826.1 MB | 같은 사유 |
| bank 메타 | 3 | 48.6 MB | 5 | 49.6 MB | 코드 참조 0: manifest.actions-only.json 42.8MB, summary.json, effective-requests/file-outcomes/source-family-root-evidence.gz |
| images | 15,219 | 614.5 MB | 2,070 | 194.5 MB | 아이콘·자산열·리터럴 어디에도 없음(BM·Mission·Emoticon 등 일부) |
| ui_icons/inputs | 0 | — | 8,305 | 1,163.5 MB | 빌드 입력 잔여물(코드·데이터 참조 0) |
| ui_icons/main_pack22 | 0 | — | 1,679 | 171.4 MB | 이전 빌드 잔여물(참조 0) |
| ui_icons/complete_pack | 77 | 217.6 MB | 4,496 | 353.1 MB | 장면 범위 색인에 없는 파일 |
| ui_icons 기타 | 477 | 29.5 MB | 17 | 0.4 MB | 로그·pr.json·pr_body.md·t_*.log·addon14·world_map 사본 |
| maps·tiles·ui·world_links·world_map·smelt·tables | 전부 | 1,538.8 MB | 0 | — | — |

### 3.3 동적 대조로 고친 정적 누락

처음 규칙(A+테이블 열)은 창 단계 추적과 대조해 102개, 첫 Land 추적과 대조해 438개를 놓쳤습니다.
원인을 찾아 규칙으로 고쳤습니다: S32 꼬리 지도 오브젝트(Land 누락 238 스프라이트 전부 설명), SpriteRun,
게임이 로드하는 저장소 데이터, 테이블 `AssetID`/`PortraitID` 열(예: `MasteryWeaponType.AssetID`,
`ClassAssets.MainHUDPortraitID`), 이미지 이름 접두사. 고친 뒤 아래 동적 추적의 접근 멤버는 AB/ABC에서 누락 0입니다.

## 4. 동적 사용 집합

방법: 빈 프로필 + 전체 팩(+쿡 r6)으로 **실제 Main**을 `tools/pack/usage_scenarios.gd`로 구동하고,
strace(경로 시스템 호출만, `--seccomp-bpf`)를 `trace_members.py`로 팩 멤버(`touched`)와 "요청했지만 없는 경로"(`absent`)로 축약.

| 실행(로컬) | 내용 | 접근 멤버 | ABC 대비 누락 |
|---|---|---:|---:|
| 창 | 원본 창 38개 열림 + HUD 경로 46개 + 월드맵 + Land 5 (xvfb 렌더) | 4,580 | 0 |
| 클래스 | 13개 클래스 진입 + 자동사냥 600프레임씩 | 3,380 | 0 |
| 아이템 | 도감 지급 21,201종 전부, 60개마다 가방 열기 | 5,909 | 0 |
| Land(1차) | 1,065곳 시도, 165곳 진입(드라이버 개선 전) | 15,356 | 0 |
| Land(2차) | 1,065곳 시도, **919곳 진입**(진입 재시도·Land 선언 면제·레벨 조정) | 25,113 | 0 |
| 합집합(5회) | | 28,372 | 0 |

- 결과 팝업 10종(카드 뽑기 결과 등)은 문맥이 필요해 시나리오에서 열지 못했습니다. 이들은 원본 팩 CI 764개 검사(아래 6장)에 포함된 Main 테스트가 엽니다.
- 단계별 대조(Land 2차): A 278개 누락(SP2 246·JSON 32), A+B1 73개 누락, A+B·ABC 0개 — B2(게임이 로드하는 저장소 데이터)가 실제로 필요함을 확인.
- 진입하지 못한 146곳: Territory 행 없음 64, 정책상 열지 않는 콘텐츠 43, 레벨 조건 33, 기타 6. 지도·타일 멤버는 정적으로 전부 유지합니다.
- 정적에 없는데 동적에서만 열린 멤버: 0개. **기본 목록 = 정적 ABC ∪ 동적 = 210,829 멤버 / 11.461 GB, 목록 SHA-256 `5dcf82a60e60076a9a3d3a094da566c67dde67fcd31f91ac31d65ab0ce78d5c5`** (CI 기준 실행 합집합으로 확정 예정).

## 5. 중복 사본과 빌드 잔여물

- 같은 바이트(SHA-256) 여분 사본(첫 사본 제외), 전체 팩: ui_icons/inputs 5,492개 398.5MB, bank/raw 6,794개 317.1MB, complete_pack 1,284개 183.5MB, main_pack22 1,677개 130.1MB, maps 923개 92.7MB, icon_pack 474개 22.4MB, images 358개 15.1MB, ui 45개 1.1MB.
- **유지 집합 안**의 여분 사본: 7,211개 387.7MB(bank/raw 5,932개 267.1MB, maps 923개 92.7MB, complete_pack 69개 24.0MB, images 239개 2.8MB, ui 45개 1.1MB). 게임이 경로로 읽으므로 삭제가 아니라 ②번의 "한 번 전송 + 설치 시 복제"로만 줄일 수 있습니다.
- 빌드 잔여물(제외): ui_icons의 inputs/, main_pack22/, addon14/, 로그·pr.json·pr_body.md·t_*.log·sel_test.log·import.log·code_members.txt·main_members.txt·icon-scenes.txt, full_pack/complete_pack .json/.err, bank의 미참조 메타 5개.

## 6. 누락 게이트

| 게이트 | 도구 | 판정 |
|---|---|---|
| (a) 없는 파일 요청·로그 신호 0 | `missing_gate.py` (`pack-usage-union.json`의 absent, `log_signals.py`) | 새 팩 실행의 absent 경로 ⊆ 원본 팩 실행의 absent, missing/placeholder/fallback/오류 정규화 줄의 새 패턴·증가 0 |
| (b) 정적 대조 누락 0 | `usage_static.py --check <새 팩> --list <목록>` | 목록 멤버가 전부 파일로 존재 |
| (c) 원본 팩 CI 새 실패 0 | `missing_gate.py` (`pack-run-summary.json`) | 실패·시간초과·건너뜀 (종류, 검사) 집합이 기준 실행에 없던 것 0, 완료 수 = 계획 수 |

**로컬 리허설(공통·PC 경로) — 통과**: 정적 목록(210,829 멤버)만 하드링크한 축소 팩으로 Land 1,065(919 진입)·13 클래스·아이템 21,201종을 같은 조건으로 실행.
팩 경로의 '요청했지만 없는 경로'는 원본 팩 실행과 같은 비멤버 탐색 4개뿐, 리소스 로그 신호 0 → `missing_gate.py` PASS, (b) 누락 0.
즉 매니페스트에 있지만 팩에 없는 멤버를 런타임이 열지 않습니다(이미지 팩은 레코드만 검증하고 파일은 요청 시 읽음, 뱅크는 지연 로드).

`tables` 점검(현재 main, 원본 tables만): `TABLE_COPIES` 4경로가 tables ZIP과 같은 바이트. 공통 아이템 정의 18,638 / 카탈로그 21,828(`full_item_catalog=false`).

CI: `.github/workflows/pack-usage-trace.yml`(선택). 원본 팩 CI의 764개 검사 전체 9샤드 + 시나리오 8잡을 strace로 실행하고
아티팩트에는 sha256(멤버 경로)와 개수만 남깁니다. 기준 실행 = 원본 팩, 게이트 실행 = 새 팩 릴리스(`release`) + `compare_to`(기준 실행 ID).
기본 실행의 원본 팩 absent 기준선(로컬): `bank/installed.json`, `bank/playback_settings.json`(선택 설정 탐색), `startup_bakes/…`(설치 기록) — 멤버가 아닌 선택 파일입니다.

## 7. raw 의존 조사(제안만, 코드 변경 없음)

- 쿡 항목 키는 `screen_copy`와 재생 `mode`를 포함합니다(`cooked_actor_store.gd selection_inputs/request_inputs`). r6은 폰 경로(`screen_copy=false`)로 쿡되었습니다.
- **PC 경로**(`screen_copy=true`): 10개 Land 표본에서 조회 hit 3,038 / entry_absent 3,088, 화면 액터 미리보기 중 쿡 사용 **0**. 가장 가까운 쿡 항목과 다른 필드는 `screen_copy` 하나(3/3). PC는 액터를 전부 raw로 그립니다.
- **폰 경로**(`--phone=1`): 같은 표본에서 hit 545 / entry_absent 22 / 묶음 없음 28, 미리보기 81개 쿡 · 6개 raw(묶음 없음).
- 쿡 r6에 없는 묶음: npc_*.twca 28~57개(마을 NPC 몸체 포함: r6의 kinds에 town 없음, r6-addon1은 town 4·npc 22), 실패 묶음 28(npc 19·effect 9, r7은 8). 지도 오브젝트(`current523_bank_objects.gd`)는 쿡 경로가 없습니다.
- 쿡 보유 스프라이트에서 raw를 읽은 경우(PC 경로 Land 1차 추적): 186 스프라이트, 동작 JSON 801개 19.1MB + SP2 614개 68.1MB(주로 동작 0·1·2·3·8 = 선택 시 역할 확인용 JSON과 raw 그리기).
- 절감 상한(매니페스트 폐포 실측): 쿡 보유 스프라이트에만 쓰이는 멤버 77,671개 **3.61 GB**(raw 2.09 + JSON 1.53). 쿡 안 된 스프라이트와 공유하는 1.12 GB는 남습니다.
- 제안: (a) 폰/PC 팩 분리 — 폰 팩은 쿡 보유 스프라이트 전용 raw 3.61 GB 제외(쿡 끄기 설정·불일치 시 raw 대체를 "추가 팩 필요" 안내로 바꾸는 코드 변경 선행). (b) 쿡 키의 `screen_copy` 정규화 또는 `screen_copy=true` 변형 쿡으로 PC도 쿡 사용. (c) town 종류·실패 묶음 재쿡, 지도 오브젝트 쿡 추가, 선택 단계의 동작 JSON 읽기를 쿡 항목의 `resolved_selection`으로 대체.

### 7.1 폰 전용 결정 이후(2026-12-09)

- 메인 결정: 기본 게임 팩은 폰 전용, 쿡이 덮는 raw는 제외, PC는 개발용으로 원본 팩 유지.
- 폰 기준 정적 집합(`usage_static.py --platform phone --cooked`): 쿡 r6 기준 **161,904 멤버 / 8.929 GB**, 쿡 덮힘 스프라이트 2,924개의 전용 멤버 48,925개(2.53 GB) 제외. 덮힘 = 그 스프라이트의 모든 사용처가 번들이 있는 소비자를 거칠 때만(지도 오브젝트·지상 아이템·달리기 몸체는 raw 유지).
- **2026-12-09 수정(항목 단위 덮힘)**: 덮힘 판정을 번들 파일 존재에서 **잡 종류별 쿡 항목 존재**로 바꿈(`usage_static_actors.gd --cooked`). 번들 `npc_17821.twca`에 마을 idle 항목만 있고 필드 몸체 항목이 없었는데 묶음 단위 판정은 덮힘으로 보고 raw를 뺐음. 쿡 r8 기준 실측: 잡 9,719 중 쿡 항목 일치 9,717(불일치 2 = r8 npc failed_entries 2), 정적 폰 집합 **159,491 멤버 / 8.228 GB**(list_sha256 16598d29…) — 묶음 단위(158,707) 대비 784 멤버를 더 유지. r9 쿡 후 다시 산출.
- **2026-12-10 r9 확정**: 쿡 r9(`cooked-63fb1355-v2-r9`, COOKED_ID ca986773…, code 1ea2286 = #1502: 걷기 없는 몸체 idle 쿡 + 오림 NPC/영웅/혈맹 레이드 보스 쿡). 항목 단위 대조 결과 잡 9,922 중 9,919 일치. 불일치 3(npc 148·3136, 오림 79492)은 원본 SP2 디코더가 레이아웃을 읽지 못하는 경우로, 런타임도 원본으로 그리지 못한다. 폰 static 집합은 **155,916 멤버 / 8.024 GB(list_sha256 4da8fc22…)**, static∪dynamic은 156,431 / 8.088 GB(4aa4f0cc…).
- **폰 게이트 r9 PASS**: #1482 b2c4248 + r9, 실제 Main `--phone=1`, 원본 팩과 두 후보를 4청크로 실행. required_miss 0(3팩×4청크, "cooked actor entry missing" 0줄), missing_gate PASS(두 후보), 정적 존재 검사 missing 0, tables 출력 동일, Land 진입 919/1,065 동일. r8에서는 17821 required_miss 20(원본 팩 포함)으로 FAIL이었다.
- 폰 경로 진단(PR #1482 코드, 13 클래스 + Land 200곳): required_miss 42건 = 고유 7스프라이트, **전부 마을 NPC 몸체**(필드 NPC와 같은 `npc_<id>.twca`를 쓰는데 r6가 town 종류를 쿡하지 않음; 항목 차이는 role_actions·loop_policy).
- 조치: 쿡 r8(kinds에 town 추가) 실행, 폰 쿡 필수 코드 PR #1482(r8과 함께 병합), r8 기준 폰 목록·폰 게이트 재산출.

## 8. 남은 일과 한계

- CI 기준 실행(764 검사 + 시나리오)의 해시 합집합 → 기본 목록 확정.
- 진입 불가 Land: Territory 행이 없는 Land(표본 120곳 중 12곳)와 정책상 열지 않는 콘텐츠. 지도 멤버는 정적 규칙으로 전부 유지되므로 누락 위험은 없습니다.
- 정적 규칙은 근거가 있는 참조만 따라갑니다. 근거가 약한 단계(B2·C)도 "애매하면 유지" 원칙으로 기본값에 넣었습니다.

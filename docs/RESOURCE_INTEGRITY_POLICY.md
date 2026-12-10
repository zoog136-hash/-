# TWILIGHT 리소스 누락 재발 방지 규칙 (2026-10-11)

> 2026-12-08: 아래 `tools/check_resource_integrity.py`(`--source-dir`/`--release-dir` 포함)는 저장소에 더 이상 없습니다. 현재 필수 검사는 `python3 tools/check_no_legacy_resources.py --root .`이며, 커밋된 그림, 폐기된 `res://assets/` 이름, 게이트 없는 데이터 경로 load, approx 아이콘 짝, 같은 분류 그림 차용을 거절합니다. 원본 팩 검증은 Twm 릴리스 팩과 실제 Main 실행으로 따로 증명합니다.

## 핵심 원칙

**소스 ZIP 업로드 ≠ Work 환경에 설치 ≠ Git 커밋 ≠ PR 병합 ≠ 사용자가 받을 수 있는 실행본 전달 ≠ Godot 실기동.** 자동 폴백은 화면 보호용이며 원본 아트 납품을 증명하지 않는다.

현재 공개 저장소는 생성된 723개 WebP 시트와 `data/visuals/runtime_manifest.json`의 ID·SHA-256을 갖고 있지만, **리니지 원본 이미지·맵 타일·SPX 전체를 모두 포함한 것이 아니다**. `data/resource_delivery_ledger.json`에서 원본 리소스가 **미전달**임을 별도로 기록한다. 원본 맵 지형 복원은 0/25다.

## 모든 신규 Work/PR 필수 절차

1. 최신 `main` SHA 및 `TWILIGHT_PROJECT_RULES.md`, 이 문서, 리소스 상태 장부 확인. 과거 Work의 임시 RAM/폴더를 영구 저장으로 간주하지 않는다.
2. 원본 ZIP이 필요한 작업은 **현재 환경에서** 파일 존재·바이트·SHA-256·ZIP CRC 검사. 동일 SHA로 이미 확인한 파일은 반복 재변환하지 않는다. `python3 tools/check_resource_integrity.py --root . --source-dir <원본ZIP폴더>`. 접근 불가 시 그 원본 작업을 중단하고 정확한 재개 지점 기록.
3. 새로 제작한 바이너리를 Godot의 실제 로딩 경로에 넣고 `git ls-files`, `git check-ignore -v`로 추적 여부 검사. `.gitignore` 누락 상태에서 '반영 완료'라고 보고하지 않는다. 그러나 권리 검토 없이 원본 제3자 이미지를 `git add -f`로 공개 업로드하지 않는다.
4. `python3 tools/check_resource_integrity.py --root .` 필수: 723개 실제 WebP, 총 41,442프레임, Git 추적, 바이트 SHA-256 매니페스트 일치, 소스 이미지 연결. 하나라도 빠지면 실패. 합성 CI fixture/폴백을 원본 통합으로 집계 금지.
5. **재배포 권리 확인된 경우에만** 외부 원본을 접근 제어된 장기 보관소에 저장한다. 임시 Work ZIP만 있으면 **미전달**. 별도 팩은 `TWILIGHT-original-resources.zip`으로 구성하고 적법한 원본 리소스 파일을 `assets/external_l1j/`, `assets/external_spx/`, `assets/l1j/verified/`, `data/l1j/maps/` 중 맞는 경로에 둔다.
6. 해당 팩이 실제로 존재하고 다운로드 가능한 보관 위치에 있을 때만 다음으로 영수증을 만들고 검증한다:

   ```bash
   python3 tools/make_resource_delivery_receipt.py --release-dir <배포폴더>
   python3 tools/check_resource_integrity.py --root . --release-dir <배포폴더>
   ```

7. 다른 **깨끗한 clone**에서 코드와 원본 팩을 복원해 Godot import, boot, 맵·몬스터·아이템 실제 렌더/ID 연동 확인. ZIP CRC 성공만으로 지도 시각 복원이나 Godot 실행을 완료했다고 보고하지 않는다.
8. 작업 보고서와 PR에 Git SHA, 변경 파일, 포함 리소스 개수·용량·SHA, 작업 결과를 다운로드할 수 있는 검증된 위치, 실제 실행 시험, 미완료 건수, 다음 재개 지점을 기록. 파일 전송이 실패하면 **미전달**로 보고한다.

## 강제 검사 범위

- `.github/workflows/resource-integrity.yml`: PR 및 main push마다 필수 **Git 포함 리소스** 전수 검사. 723개 시트가 로컬에서만 생성됐거나, `.gitignore`로 빠졌거나, 해시가 달라지면 실패.
- `--source-dir`: 사용자 업로드 원본 6개 ZIP에 대한 현재 환경 가용성/CRC/SHA 검사. 이것만으로 Git 또는 새 Work에 전달된 건 아님.
- `--release-dir`: 별도 원본 배포 팩이 **실제로 있는지** 영수증과 SHA/크기/ZIP CRC/원본 경로·파일 수로 비교. 영수증만 적고 파일 없으면 실패.
- 전체 복원 완료 주장: 게임 내 맵 25개, 아이템·몬스터의 원본 ID 매핑과 실제 렌더 증거까지 별도 확인되어야 한다.

**결론: CI 초록색은 공개 Git에 넣은 필수 시트 검증이며, 저작권/보관 문제가 남은 외부 원본 리소스가 자동 전달됐다는 뜻은 아니다.** '전체 원본 적용 완료'는 원본 배포 증거와 새 환경 실기동 검증 없이 사용 금지.

## 변환(쿡) 액터 팩 무결성 정책 (2026-11-16 사용자 승인: "변환 시 1회 검증 + 변환물 SHA 고정")

폰이 원본 523 팩(SP2 액터 뱅크·동작 JSON·효과 매니페스트)을 실행 중에 GDScript로 해석·검증·합성하던 구조를, 상용 게임처럼 **빌드 시 변환(cook)** 하는 구조로 바꾼다. 검증 위치가 다음처럼 옮겨진다.

1. **변환 시 1회 검증(CI)**: 비공개 저장소 `zoog136-hash/Twm`의 `.github/workflows/cook-actors.yml`이 원본 팩 릴리스를 내려받아, 게임 코드의 실제 런타임 렌더러(`original_source_preview.gd` + `reference_sp2_bank.gd`, Android 복사 없는 경로)로 `tools/cook/cook_actors.gd`를 실행한다. 이때 원본 팩 설명(`source523_pack.json`), 뱅크 매니페스트 SHA-256 고정값, 정의 테이블 SHA-256 고정값(`TABLES_SHA`), 그리고 사용되는 **모든 SP2 멤버의 SHA-256**을 런타임 뱅크와 같은 규칙으로 검사한다. 하나라도 다르면 그 액터는 변환되지 않는다(게임은 원본 실시간 경로를 쓴다).
2. **변환물 SHA 고정(설치 시 1회)**: 변환 결과는 ZIP 조각(`twilight523-cooked-<n>of<N>.zip`, 각 1.9 GB 이하)으로 Twm 비공개 릴리스 `cooked-<원본팩>-v1`에만 올린다. 게임 코드 `scripts/boot/cooked_actor_pins.gd`에 **조각마다 SHA-256**과 변환 팩 ID를 고정한다. 앱 설치 화면(`source523_pack.gd`)은 조각 전체 파일의 SHA-256을 계산해 고정값에 없으면 거부하고, 맞을 때만 `user://source523/cooked/`로 풀어 놓는다. 고정값 변경은 검토된 PR로만 한다.
3. **실행 중 검사 없음**: 설치된 변환 액터는 그리는 매 프레임·매 진행마다 원본 바이트를 다시 확인하지 않는다(이전의 per-draw/per-advance 원본 바이트 검사는 변환 팩이 있는 액터에서는 일어나지 않는다). 대신 파일 형식(`FORMAT` 상수), 변환 당시 선택 입력(뱅크 매니페스트 SHA, 역할/동작 ID, 반복 정책, 재생 모드, 복사 없는 경로)이 현재 선택과 정확히 같을 때만 사용하고, 아니면 그 액터는 기존 원본 실시간 경로(기존 검사 그대로)로 돌아간다.
4. 원본 바이트와 변환물(원본 파생 픽셀)은 공개 게임 저장소에 절대 커밋하지 않는다. 변환물은 Twm 비공개 릴리스와 폰의 `user://`에만 존재한다. 합성 테스트(`tests/cooked_actor_pack_test.gd`)는 손으로 만든 SP2 조각만 쓰며 원본 리소스 증거가 아니다.
5. 변환 팩이 없거나, 이 빌드에 고정된 팩이 아니거나, 설정에서 끈 경우(`user://twilight_cooked_actors.cfg`, `--twilight-cooked-actors-off`, `TWILIGHT_COOKED_ACTORS=0`)에는 모든 액터가 기존 경로를 쓴다. 변환 팩 설치 여부는 원본 팩 "전달"을 의미하지 않으며 위 원본 전달 상태 장부와 별개다.
6. **효과 동작 영역(2026-11-16 추가)**: 설치된 523 뱅크 매니페스트에는 효과 선택이 요구하는 `source_action_domains`가 없어 모든 스킬·타격 효과가 거부되고 있었다(효과 요청 2,165건 전부 `current523_effect_original_action_domain_required`). 쿡 실행이 같은 고정 팩의 근거 파일(`bank/action-outcomes.jsonl.gz` + `bank/source-family-scan-failures.jsonl.gz`, 실효 SPR 동작 126,555개/8,404 액터)로 동작 영역을 1회 만들어 변환 팩(`effects/effect_index.bin`, 조각 SHA 고정)에 넣는다. 팩 기록상 대상 주소가 없는 602개 동작은 영역에 없다(근사, `EFFECT_DOMAIN_BASIS`에 명시). 변환 팩이 설치된 경우에만 이 영역을 쓰고, 그 외에는 기존 규칙 그대로다.
7. **호환 기준**: 변환물은 원본 팩 ID가 아니라 원본 내용(뱅크 매니페스트 SHA-256, 선택 입력)과 `FORMAT`으로만 찾는다. 같은 내용의 `pack-b2162b06`(28조각)과 `pack-63fb1355`(8조각) 어느 쪽을 설치해도 쓰이며, 게임 코드 업데이트(OTA)는 `FORMAT`이 바뀌지 않는 한 변환 팩을 무효화하지 않는다(`tests/cooked_actor_pack_test.gd` content_key_checks).
8. **기기 변환 UI 페이지(2026-12-06 추가)**: 메뉴를 열 때 원본 UI 아틀라스 PNG를 메인 스레드에서 SHA-256 확인 + 디코드하던 비용(523.1238 `ui.page_verified_decode` 976 ms/27회)을 줄이려고, `source_pack.gd`가 고정 SHA-256으로 **검증한 바이트에서 디코드한 페이지만** 워커 스레드에서 `user://original_ui_pages/twup1/<원본SHA>.twup`(`scripts/ui/original_ui/source_page_cook.gd`)로 변환해 둔다. 파일에는 원본 SHA-256, 검증 당시 원본 파일의 크기·수정 시각, 그리고 **변환물 자체 페이로드의 SHA-256**이 기록된다. 사용 조건: 매니페스트가 같은 원본 SHA를 고정하고, 원본 파일의 크기·시각이 기록과 같고, 페이로드가 기록된 SHA-256과 일치(프로세스·파일·스탬프당 1회 확인). 하나라도 다르면 쓰지 않고(불일치는 삭제) 기존 검증 경로가 그대로 판단한다(변조된 원본은 기존처럼 거부). 변환물은 원본 파생 픽셀이므로 `user://`에만 있으며 저장소에 커밋하지 않는다. 끄기: `TWILIGHT_UI_PAGE_COOK=0` 또는 `--twilight-ui-page-cook-off`.
9. **폰 게임 팩(2026-12-09 결정)**: 폰은 쿡 액터와 쿡이 덮지 않는 원본 SP2만 담은 게임 팩으로 실행한다. 폰(`OS.has_feature("android")`, `cooked_actor_store.gd phone_required`)에서는 위 5번의 '쿡 끄기' 설정이 없고(설정 화면에서 숨김) 항상 켜진다. 쿡 묶음이 있는 스프라이트인데 요청 입력과 같은 항목이 없거나(`entry_absent`) 묶음이 읽히지 않으면(`broken`) 원본 경로로 조용히 대체하지 않고 `required_miss`로 집계·오류 기록하며 그리지 않는다(`current523_cooked_entry_required`). 쿡 묶음이 아예 없는 스프라이트만 원본 경로를 쓴다. 데스크톱·CI는 기존 동작 그대로다. 쿡이 덮는 원본을 팩에서 빼는 것은 `tools/pack` 누락 게이트(폰 경로)에서 `required_miss`·없는 파일 요청 0이 확인된 뒤에만 한다.

## 게임 팩 봉인 단위 변경 (2026-12-09 메인 세션 승인, 새 설치 전용)
게임 팩(`docs/GAME_PACK.md`, `tools/pack/build_game_pack.py`)은 원본 팩, 추가 리소스, 변환 액터, 전투 효과 파일, 시작 데이터를 조각 하나의 세트로 묶는다. 변환물 바이트는 바뀌지 않고 봉인 단위만 바뀐다.
1. **빌드 시 검사**: 빌더는 입력 ZIP을 게임 코드에 고정된 값으로 먼저 확인한다. 변환 액터 조각은 `PARTS`/`ADDON_PACKS`의 조각 SHA-256으로, 전투 효과 묶음은 `ARCHIVE_SHA`와 `FILES`로, 원본은 `TABLES_SHA`와 각 섹션 manifest SHA-256으로, 시작 데이터는 항목마다 기록된 SHA-256으로 확인한다. 하나라도 다르면 빌드가 실패한다.
2. **변환물 멤버 SHA 목록 고정(설치 시 1회)**: 게임 팩 조각의 파일 목록은 행마다 `[경로, 바이트, SHA-256]`을 가진다. 설치기는 풀어 놓는 모든 파일을 그 행과 대조한다. 변환 액터 행(경로순 `path\0bytes\0sha256\n`)의 SHA-256은 `cooked_actor_pins.gd`의 `MEMBERS_DIGEST`와 같아야 한다. 이 값은 고정된 조각에서 계산했다(r6 + addon1, 3,841개, 3,627,604,881 B). 같지 않으면 팩 설명이 활성화되지 않고 변환 팩도 설치된 것으로 기록되지 않는다. 전투 효과 파일은 `FILES`의 크기와 SHA-256으로 확인한다. 조각 ZIP 전체의 SHA-256 대신 멤버 SHA 목록과 그 목록의 SHA-256을 고정하는 것이며 무결성 수준은 같다. 고정값 변경은 검토된 PR로만 한다.
3. 게임 팩과 증분 추가 팩(`twilight-game-addon-v2`, 설치된 게임 팩 ID에 묶이고 모든 멤버의 SHA-256을 고정)은 Twm 비공개 릴리스에만 초안으로 올린다. 누락 게이트 통과 전에는 배포하지 않는다. 실행 중 자동 다운로드는 없다.
4. CI: `tests/game_pack_install_test.gd`(core 게이트)가 행 SHA 불일치 거부, 변환 액터 digest 불일치 거부, 전투 효과 파일 누락 거부를 검사한다. `tools/pack/test_build_game_pack.py`가 고정값이 없는 입력 거부와 결정적 출력을 검사한다.

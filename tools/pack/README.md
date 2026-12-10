# 게임 전용 리소스 팩 — 사용 집합 산출과 누락 방지 게이트 (①)

원본 523 팩(`pack-63fb1355` + 애드온)에서 **게임이 실제로 읽는 멤버만** 고르고,
새 팩이 아무것도 빠뜨리지 않았는지 재현 가능하게 검사하는 도구입니다.
팩 빌드·설치기·증분(②)은 이 결과(멤버 목록)를 입력으로 받습니다.

멤버 이름과 팩 바이트는 공개 저장소·로그·아티팩트에 남기지 않습니다
(`tools/ci_source523_pack.py`와 같은 규칙). 목록은 도구가 팩 디렉터리에서
결정적으로 다시 만들고, 저장소에는 도구·규칙·집계 수치·목록 SHA-256만 둡니다.

## 도구

| 파일 | 역할 |
|---|---|
| `usage_static_actors.gd` | 게임 자신의 선택 코드(`tools/cook/cook_actors.gd` `build_jobs`)로 도달 가능한 액터(스폰 허용 NPC, 마을 NPC, 클래스×무기, 변신, 인형, 성물, 이펙트 호출자 스프라이트)를 ID로만 출력. `--cooked=<쿡 루트>`면 잡마다 쿡 팩에 그 항목(같은 키·같은 inputs, 런타임 조회와 동일)이 있는지 `cooked`를 붙임 — 폰 기준(`usage_static.py --platform phone`)의 필수 입력 |
| `usage_static.py` | 정적 사용 집합: 섹션별 규칙으로 멤버마다 유지 사유/제외 사유. `--dynamic`으로 동적 집합과 합집합. `--check`는 게이트 (b) |
| `usage_scenarios.gd` | 실제 Main 대표 시나리오(원본 창·HUD 경로 전체, 월드맵, 클래스 전투, 아이템 도감 지급·가방, 모든 Land) |
| `strace_godot.sh` | Godot 래퍼: strace(파일 경로 시스템 호출만)로 실행 → 실행마다 팩 멤버 접근으로 축약 후 원시 추적 삭제 |
| `trace_members.py` | strace → 팩 루트별 `touched`(연 멤버) / `absent`(요청했지만 없는 경로) |
| `usage_dynamic.py` | 실행별 축약의 합집합. `--hash`는 경로를 sha256으로 바꿔 러너 밖으로 이름이 나가지 않게 함. `resolve`로 로컬 팩에서 되돌림 |
| `log_signals.py` | 실행 로그의 missing/placeholder/fallback/오류 줄을 정규화해 집계 |
| `missing_gate.py` | 게이트 (a) 새 absent 요청·로그 신호 0, (b) 정적 목록 전부 존재, (c) 새 실패/시간초과/건너뜀 0 |
| `ci_fetch_pack.sh`, `ci_fetch_cooked.sh`, `ci_run_scenario.sh` | CI 보조(팩 받기·검증·해제, 고정 SHA인 쿡 조각만 허용, 시나리오 한 부분 실행) |

워크플로 `.github/workflows/pack-usage-trace.yml`(선택, 필수 검사 아님):
원본 팩 CI의 764개 검사 전체 + 시나리오를 strace로 돌리고 해시된 사용 합집합을
남깁니다. 새 팩 릴리스를 `release`로, 기준(원본 팩) 실행 ID를 `compare_to`로 주면
게이트 모드입니다.

## 로컬 실행

```bash
# 정적
godot --headless --path . -s res://tools/pack/usage_static_actors.gd -- --pack=$PACK --out=$OUT/actors.json
python3 tools/pack/usage_static.py --pack $PACK --actors $OUT/actors.json --out $OUT/static.json
# 동적(예: 모든 Land)
PACK_TRACE_GODOT=godot PACK_TRACE_DIR=$OUT/trace PACK_TRACE_ROOTS="pack=$PACK" \
  tools/pack/strace_godot.sh --headless --path . -s res://tools/pack/usage_scenarios.gd -- \
  --source523-pack=$PACK --phases=lands
python3 tools/pack/usage_dynamic.py merge --in $OUT/trace --out $OUT/dynamic.json
# 기본 팩 목록 = 정적 ∪ 동적
python3 tools/pack/usage_static.py --pack $PACK --actors $OUT/actors.json --dynamic $OUT/dynamic.json --out $OUT/base.json
# 게이트 (b): 새 팩 디렉터리에 목록이 전부 있는지
python3 tools/pack/usage_static.py --check $NEW_PACK --list $OUT/base.json
```

## 정적 규칙(요약)

- **유지(항상)**: 설치 기록, `tables/source.zip`, `maps`(모든 Land 활성, 2026-11-09 사용자 결정), `tiles`, `ui`, `world_links`, `world_map`, `equipment_smelt`.
- **bank**: `manifest.json`(고정 SHA) + 코드가 읽는 근거 파일. 액터는 단계별
  A(게임 선택 코드) / B(코드가 읽는 테이블 참조 열) / C(테스트 아닌 NpcClass 전부, 기본값: 애매하면 유지).
  유지 스프라이트의 **모든 동작 JSON + 레이어 SP2 + 정적 그림**.
  쿡 OFF 설정·불일치 시 원본 경로로 돌아가므로 쿡이 덮는 액터의 raw도 현재 코드에서는 유지합니다.
- **images**: 아이템/버프/스킬 아이콘 역할, Icon 표 행, 저장소 코드·데이터 리터럴, 팩 문서(테이블·UI 장면·월드맵 계약) 리터럴.
- **ui_icons**: 선택 매니페스트, 그 아이콘 팩(`packs[].root`), 완전 UI 매니페스트와 이 저장소 장면 범위 색인(`data/ui/*_index.json`)이 나열한 파일만.

제외는 모두 사유와 함께 `excluded`에 기록됩니다. 수치는 보고서 `docs/pack/USAGE_REPORT.md`.

# W23.004 지배석 분해

메뉴 → 지배석 → 분해에서 돌을 두 번 누르거나 등급을 선택하고 일괄 등록한다. 등록한 돌을 다시 누르면 하나만 해제된다. 초기화하면 모두 해제된다. [NC 6월 18일 패치 노트의 지배석 4절](https://lounge.plaync.com/feed/35343?country=KR&locale=ko-KR)에 따라 한 번에 1~6개를 사용하며 희귀·영웅·전설 한 개당 각각 1·40·400개를 지급한다.

523의 `DominationStoneItemClass` 90행 중 일반 지배석은 등급별 15행이다. `[디펜스]` 변형 45행에는 대응하는 `DominationStoneMergeInput`이 없다. 분해는 일반 지배석과 해당 표의 양수 입력 행이 교차하는 경우만 허용한다. 수량은 위 공식 지침에서 정한다. 결과물은 `ItemClass 323853` 지배석 파편 (각인), 일반 축복 1, 강화 0이다.

저장 직전에도 선택한 실물 ID의 중복·소유·장착·잠금·등급과 이름별 총수량을 검사한다. 기존 원본 지급 절차로 파편 스택을 만들고 그 사본에서 선택한 실물과 해당 수량만 뺀다. 동기 저장이 성공해야 가방·획득 알림을 갱신한다. 실패한 경우 선택 상태를 유지하고 재시도한다.

## 비공개 UI 팩 증분

UI52의 `UI/DominationStone/DominationStone_All.csb`에서 프로젝트 15692를 포함한다. 확률 팝업 332는 계속 제외한다. 아래 두 원본을 같은 디렉터리에 포함하고 기존 인벤토리, 슬롯, 아틀라스와 523 아이템 그림을 사용한다.

| 원본 | 바이트 | SHA-256 |
| --- | ---: | --- |
| DominationStone_Tab_Dismantle.csb | 39,104 | `42f2c79f1e253c38b09dd4cf2eaac67b7fe2acea1c6b10067d50d247f0e8c778` |
| DominationStone_DismantleBox.csb | 405,908 | `de0b337b25dd951ff3d3b3071b362e1d411f83ade05ef271ad581274fb275caf` |

입력은 523의 UI148.dat (files_info 466)에서 추출해 해시를 확인한 두 원본과 기존 UI52의 의존성이다. 전체 소스 인덱스에서 1781 코드에 등장하는 모든 경로를 자동 수집하면 무관한 8개 장면도 추가된다. 분해 전용 검사는 빌더의 진입점 입력을 설치본으로 고정한다. 빈 디렉터리는 코드 자동 탐색 범위에만 쓰며 원본 검증과 하위 의존성 검사는 동일하다.

```sh
python3 - "$INDEX" "$UI52/original_ui.json" "$PRIVATE_OUTPUT" <<'PY'
import json, sys
from pathlib import Path
from tempfile import TemporaryDirectory
sys.path.insert(0, "tools/ui")
from build_client523_main_ui_pack import build
index, installed, output = map(Path, sys.argv[1:])
old = json.loads(installed.read_bytes())
with TemporaryDirectory() as entries_only:
    receipt = build(index, output, repo=Path(entries_only), extra_members=old["entries"])
assert receipt["blockers"] == 0
new = json.loads((output / "original_ui.json").read_bytes())
for key in ("files", "atlases"):
    assert all(new[key].get(k) == v for k, v in old[key].items())
extra = {"UI/DominationStone/DominationStone_" + k + ".csb"
         for k in ("Tab_Dismantle", "DismantleBox")}
for key in ("scenes", "files"):
    assert set(new[key]) == set(old[key]) | extra
PY
```

테스트한 입력에서 장면 843→845개, 파일 2,227→2,229개, 미해결 의존성 0개였다. 기존 파일과 아틀라스는 그대로다. 445,012바이트는 두 원본의 합계이며 매니페스트와 배포 압축 크기는 별도다. 새 팩을 정식 검증·지정하기 전에는 구형 팩에서 분해가 열리지 않는다. 기존 탭과 보유 재료는 유지된다. 이 변경에는 팩이나 배포 핀이 들어 있지 않다.

## 실행 검사

- `domination_stone_test.gd`, `domination_merge_probability_test.gd`로 실물 선택 조건과 기존 합성 확률을 확인한다.
- `original_ui_domination_inventory_test.gd -- --pack="$UI52"`로 이전 팩의 합성 및 분해 거절을 확인한다.
- 아래 검사는 비어 있는 일회용 프로필 한 개와 승인된 로컬 팩을 사용한다. 테스트가 생성한 캐릭터에만 재료를 넣는다. 입력을 반복하고 저장 거절 전후의 가방, 실물, 금액과 디스크 해시를 비교한다. 결과 연출과 획득 수량, 재로드 후 재지급 거절, 추가 여섯 개 처리까지 확인한다.

```sh
profile=$(mktemp -d)
HOME="$profile" XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" \
  XDG_CACHE_HOME="$profile/cache" TWILIGHT_DISPOSABLE_DOMINATION_TEST=1 \
  "$GODOT" --path . --rendering-method gl_compatibility --resolution 2048x919 \
  --fixed-fps 60 --script res://tests/domination_dismantle_main_test.gd -- \
  --source523-pack="$SOURCE523" --source523-images="$IMAGES" \
  --source523-images-sha256="$IMAGES_SHA" --twilight-cooked-actors="$ACTORS" \
  --from-map --source-ui="$PRIVATE_OUTPUT" --source-ui-sha256="$UI_SHA"
```

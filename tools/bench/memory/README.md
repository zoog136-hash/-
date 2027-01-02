# 메모리 측정 도구 (병합하지 않는 진단 브랜치)

`reentry_memory.gd`를 게임 사본의 `tests/_re.gd`로 복사해 실행합니다. 캐릭터 목록 → 월드 → 목록을 실제 로딩 경로로 오갑니다.

    XDG_DATA_HOME=<빈 폴더> XDG_CONFIG_HOME=.. XDG_CACHE_HOME=.. godot --headless --path <사본> -s res://tests/_re.gd -- \
      --turns=1 --play=40 --twilight-cooked-actors=<cooked> --source523-pack=<원본 팩>

시작 캐시가 만들어진 프로필을 다시 써야 폰과 같은 조건입니다. 첫 실행은 버립니다.

- `--turns=N --play=초`: 오가는 횟수와 사냥 시간. `RE lobby/ready/played` 줄이 정적 메모리와 RSS.
- `--ablate=lobby` 또는 `played`: 그 시점에 표를 하나씩 비우며 줄어든 양을 출력(`RE ABL MB x개수 이름`) 후 종료. 두 곳이 나눠 든 것은 나중에 비운 쪽에 잡힙니다.
- `--dump=lobby`: 비우지 않고 걸어서 추정. `--held=1`: 나간 월드의 표를 아직 잡고 있는 정적 변수. `--share=1`: 표마다 글자 합치기 효과.

`malloc_histogram.c`: `gcc -O2 -shared -fPIC -o mh.so malloc_histogram.c -ldl -lpthread`, `LD_PRELOAD=mh.so MHOUT=출력파일`로 1초마다 조각 수·크기 분포와 안드로이드 할당기 어림값을 씁니다. `MHGO=파일`이 생기면 중복 글자를 셉니다.

`rss_split.c`: 프로세스 메모리를 나눠 적습니다. `gcc -O2 -w -shared -fPIC -o mt.so rss_split.c -ldl -lpthread`, `LD_PRELOAD=mt.so MTOUT=<기록 파일>`로 실행합니다(프로세스 이름에 "odot"이 있어야 합니다).
- 10초마다 한 줄: RSS와 그 내역(힙, 스레드 아레나, 그 밖의 무명, 공유, 파일, 스택), `live`(게임이 실제로 쓰는 양), `free`(할당기가 쥔 빈 공간).
- `<기록 파일>.mark`에 글자를 쓰면 그 이름으로 한 줄을 바로 적습니다.
- `<기록 파일>.trim`을 만들면 malloc_trim 전후를 적습니다. live가 그대로인데 RSS가 크면 누수가 아니라 빈 공간입니다.
- scudo와 함께: `LD_PRELOAD="libclang_rt.scudo_standalone-x86_64.so mt.so"`.

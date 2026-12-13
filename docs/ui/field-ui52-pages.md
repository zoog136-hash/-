# UI52 필드 후속 검사

[#1764](https://github.com/zoog136-hash/-/pull/1764)의 조작 93개를 유지한다. 아래는 바뀐 행만 기록했다.

| 조작 | 변경 | 실제로 확인할 결과 |
| --- | --- | --- |
| F76 현황판 바로가기 | 미연결 → 부분 연결 | 추천 목록에서 일간·주간 미션만 원본 버튼으로 열리고, 각 탭의 진행 표시와 닫기가 동작한다. 나머지는 숨긴다. |
| F78 캐릭터 호칭 | 미연결 → 페이지 전환 확인 | 잠긴 B부터 빈 영역으로 A 복귀, 두 이름 중 두 번째 선택, 새로고침과 스탯 탭 왕복 후 B와 선택 유지 |

## 근거와 경계

- [콘텐츠 현황판 안내](https://lineagem.plaync.com/board/update/view?articleId=6a3adeb8f7d5e442c498b78d)는 좌우 일간·주간과 추천/직접 배치를 설명한다. 523의 StatusBoard_List_Contents Panel/Btn_Move(2916)와 ToDoList 163행을 대조했다. IsShortcut이 켜진 153행 중 141행은 ShortcutType이 0이다. 그 값만으로 목적지를 정하지 않는다. 22와 32에서만 미션 종류, 초기화 주기, 원문 제목과 연결된 MissionComplete 2958·3068, RoutineCompleteCount의 대상 4·5가 일치했다. 151개는 목적지 미확정이며 다른 10개는 원본 표시가 꺼져 있다. 이 연결은 해당 미션 목록을 열기만 한다.
- [개인 호칭 안내](https://lineagem.plaync.com/board/update/view?articleId=63f51bb8ef851a2b0a05ed42)는 남작Ⅰ 해금과 최대 5개 저장을 설명한다. UIStaticTextData_Korean의 CHARACTERINFO_NICKNAME_PAGE_A와 B 문구가 일반/개인 선택과 잠금을 구분한다. CharacterInfo_NickName의 PageView(16236), 원본 A/B 표시, 기존 Btn_Select와 메시지 노드를 쓴다. UI52에는 별도 A/B 자식 장면이 없다. 개인 호칭 편집기와 랭킹은 이번 범위 밖이다.

## 재현

Linux Godot 4.7.2, 2048×919 OpenGL, UI52와 523 정의가 설치된 환경에서 각 검사에 빈 XDG 프로필을 따로 지정한다. 카드나 다른 캐릭터 저장은 필요 없다.

```sh
for test in character_nickname_tab_test field_status_board_main_test; do
    XDG_DATA_HOME="$(mktemp -d)" "$GODOT" --path . --resolution 2048x919 --rendering-method gl_compatibility --script "res://tests/$test.gd" -- --source523-pack="$SOURCE523" --from-map
done
```

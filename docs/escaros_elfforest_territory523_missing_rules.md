# 에스카로스 · 요정 숲 방어전 · 영지 퀘스트 523 — 연결 범위와 표에 없는 규칙

기준: 원본 523 정의 ZIP(`source.zip`, sha256 `d5192c3c…4f1832`). 오프라인 1인 플레이.
코드: `scripts/content523/escaros523.gd`, `elfforest523.gd`, `territory_quest523.gd`(표 모델),
`scripts/content523/content523.gd`(진행·저장 키 `content523`), `content523_panel.gd`(메뉴 "에스카로스·요정 숲"),
`scripts/maps/current523_aden_play_controller.gd`(콘텐츠 입장 시 Land 안 규칙 면제), `world.content523_enter_land`.
시험: `tests/content523_test.gd`(합성 행, `tools/ci_core.py` 등록).

## 1. 표 목록과 연결 상태

### 에스카로스 (`Escaros*` 6개 + 연결 표)

| 표 | 행 | 연결 |
| --- | ---: | --- |
| EscarosConstant | 11 | `EscarosDungeonID 314` → **CompetitionDungeon 314**(경쟁 던전), `VillageTerritoryID 201094`, `ArtifactUseCoolTime 5000`(ms) 사용. 나머지(효과 스프라이트·HUD 지연·Action 상태효과·안내 주기)는 표시 연출 |
| CompetitionDungeon / View / Land | 1 / 1 / 2 | 입장 이동 `LandTeleportId 14074`(아데나 100,000, `Prerequisite MinLevel 85`) → 마을 Territory 201094(Land 47954 비탄의 동굴). 필드 Land 47964 |
| EarthObjectSpawn + EarthObjectUnit(`LandTeleportID`) + EarthObjectAttribute(`Range`) | 마을 24행 중 텔레포터 | 마을 → 필드(14084, 100,000, Lv85, Range 12칸), 필드 → 마을(14104, 무료), 마을 → 오렌(14094). Range 안에서만 사용 |
| EscarosZone | 7 | Territory 상자 진입 시 지역 이름 안내 |
| EscarosLandmark / Group | 18 / 9 | 그룹별 `Prob` 추첨으로 하나씩 표시 → 조사 시 `Reward 152974`(RewardType **Einasad**, 100) |
| EscarosArtifact | 5 | 1~5라운드 아티팩트. `ActivationRange`(칸) 안 `TouchdownDelaySec` 대기 → 터치다운 횟수 기록(`ArtifactUseCoolTime` 간격) |
| EscarosArtifactRankReward | 수천 | **미지급**(순위 보상, 아래) |
| BuffClass/BuffBonus(65894~65934) | 5 | ExperienceAdditionPercent 50000 / UIUnit 10000 = **5%**. 터치다운 시 **15분** 적용(사용자 결정 2026-11-13) |
| LandTimeLimitGroup 31594 | 1 | 7시간(25200초)·충전 상한 50400초·WeeklyWed. 기존 맵 시간 정책 그대로(상시 오픈 정책이면 면제, 원본 조건 정책이면 기존 맵 시간 풀) |

필드 Land 47964의 몬스터는 기존 원문 필드 개체군(`NpcSpawnPackTerritory`)이 그대로 배치·드롭한다(262 스폰 묶음).

### 요정 숲 방어전 (`ElfForestDefense*` 5개)

| 표 | 행 | 연결 |
| --- | ---: | --- |
| ElfForestDefenseGrade | 6 | GradeNo 0~5 → SpecialDungeon 342~392 → LandTeleport(아데나 10,000, MinLevel 80) → `[방어전][N승] 듀펠게넌 잔당 토벌` Land 51122~51172. 누적 승리 수 이하 GradeNo 입장(사용자 결정 2026-11-13) |
| ElfForestDefenseBlessing / Type | 4 / 4 | 운디네·실프·클레이·이그니스 가호 선택 저장, 우위 속성 표시. **효과 미적용**(아래) |
| ElfForestDefenseRewardGroup / Set | 12 / 12 | WinNo 1~12 → 퀘스트 100308~100418(Goal `ArenaWin` 1~12회) → 누적 승리가 WinNo 이상이면 원본 보상 지급(각 1회) |

Land는 `IdealNumberOfPlayer 30`, `LandChannelTypeID 1`: 30인 팀 콘텐츠다. 파티던전(파티 전용)은 아니므로 제외 대상이 아니지만,
팀·승리 규칙이 없어 1인으로는 입장·사냥까지만 된다.

### 영지 퀘스트 (`TerritoriesQuest*` 4개)

| 행 | 영지 | 목표 | 상태 |
| --- | --- | --- | --- |
| 1 | [무너지는 섬] 1라운드 지역(44631) | ItemCollect 고대 주화(동) 100개, 600초 | **연결** · 보상 [무너지는 섬] 1단계 보상 상자 |
| 11 | [무너지는 섬] 2라운드 지역(44641) | ItemCollect 은빛 고대 주화 100개, 600초 | **연결** · 보상 2단계 보상 상자 |
| 21 | 3라운드 지역(44651) | CanRank "최후의 1인으로 살아남기" | 불가: 다른 플레이어 필요, 보상이 Ranking 행 |
| 42 | 없음(Territories 0) | 없음 | 빈 행 |
| 52 / 62 | [아덴 카니발] 1·2라운드 | PK "숨어있는 늑대" 처치 | 불가: 플레이어 처치 |
| 72 | [아덴 카니발] 3라운드 | CanRank | 불가 |

진행: 영지 상자 안에 들어가면 시작(`TimeoutSecond`), 진행 중 습득한 `Goal.GoalClassID` 원본 아이템 수(시련의 탑 ItemCollect와 같은 방식),
`AutoComplete false` → 창에서 완료, 시간 초과 시 실패. 주화는 그 Land 몬스터의 원본 드롭(NpcItemDropView)으로 얻는다.

## 2. 표에 없는 규칙 (지어내지 않음 · 기록만)

### 에스카로스
1. **아티팩트 버프 지속 단위**: `EscarosArtifact.BuffDuration = 15`에 단위가 없다 → 사용자 결정 2026-11-13으로 **분**(아래 4절).
2. **라운드 일정**: `StartRoundNo 1`~`EndRoundNo 5`, `HotWeeklyOpenTimeGroupId 1074`가 있으나 어느 시각에 몇 라운드 아티팩트가 활성인지 표에 없다
   → **TWILIGHT 근사(근거 약함), 2026-11-17**: 핫타임(1074 → WeeklyOpenTimeEntity, KR `DurationMinutes` 30) 30분에 5라운드가 든다고 보고 라운드당 6분,
   혼자 하는 게임이라 이 30분 주기를 하루 종일 반복한다. 지금 라운드의 아티팩트만 터치다운된다(`content523.current_round`, 끄기 `APPROX_ROUNDS`).
3. **터치다운 순위·보상**: `EscarosArtifactRankReward`(순위 1~500)는 서버 전체 순위다. 1인 순위 판정이 없다. "터치다운 사열 몬스터"(설명 1233478)의 등장 규칙도 없다.
   → **TWILIGHT 근사(근거 약함), 2026-11-17**: 로컬 기록 기준 순위 — 이 기기의 기록이 그 순위의 1위. 아티팩트마다 1~500위가 모두 같은 Reward라
   (명예 코인 10,000 · 드래곤의 성수 · 숙련 옵션 변경 티켓 · 축복 부여 주문서 · 수호석), 그 주(수요일 05시 시작)에 한 번 이상 터치다운했으면 주 1회 받는다.
   사열 몬스터는 계속 없음.
4. **랜드마크 재추첨 주기·조사 거리**: Prob 추첨 시점과 조사 범위가 없다. 자체: 한국시간 05시 일일 키로 추첨(같은 날 같은 결과), 기존 마을 NPC 대화 거리(190px) 안에서 조사, 하루 1회 보상.
5. **아인하사드 100의 단위**: Reward Amount를 그대로 축복 포인트에 더한다(루틴 523 미션 보상과 같은 기존 규칙).
6. **경쟁 던전 서버 조건**: 경쟁(타 서버 PvP)·`DungeonState`·ServerLimitSet은 오프라인에서 판정하지 않는다. `CompetitionDungeonLand` 입장 보류는 콘텐츠 입장에서만 면제.

### 요정 숲 방어전
7. **승리 판정**: 방어전 승리(ArenaWin) 조건이 표에 없다 → 사용자 결정 2026-11-13의 자체 규칙(아래 4절).
8. **등급 상승**: 승리 수 → GradeNo 규칙이 없다 → 사용자 결정: 누적 승리 N회면 GradeNo ≤ N 입장(5승 이상 전 단계). 승리 보상 주간 초기화(QuestResetType 21)는 해석하지 않고 누적 1회씩
   → **TWILIGHT 근사, 2026-11-17**: QuestResetType 표가 ZIP에 없어 요일 근거가 없으므로 기존 주간 초기화(지배석 `week_key`, **수요일 05시 KST**;
   LandTimeLimitGroup ContentsResetScheduleType WeeklyWed와 같은 요일)로 승리 보상 수령과 "이번 주 승리"를 매주 초기화. 단계 개방은 계속 누적 승리 기준.
9. **가호 효과**: `StatusEffectID`(4262~4292)의 효과 표(StatusEffect)가 ZIP에 없고 `StatusEffectAttr` 한 행(유형 178)만 있어 해석 불가 → 선택만 저장. 우위 속성의 상대(적 팀/몬스터)도 없다.
10. **팀 구성·30인 채널**: 팀 배정 규칙이 없다.
11. **이벤트 기간**: 시간 그룹 32562 / 퀘스트 StartTime·EndTime 274238~274248 — 기존 "종료 시즌 로컬 반복" 결정을 따른다(맵 시간 정책).

### 영지 퀘스트
12. **경기 진행**: 무너지는 섬(CompetitionDungeon 121)은 마을(44611)에서 라운드 지역으로 서버가 옮기는 대전이다. 이동 시점이 표에 없어
    **자체: 창에서 퀘스트 영지 상자로 바로 이동**(무료, Land MinLevel 등 Land 조건은 기존 판정).
13. **재도전 주기**: 없음 → 자체: 퀘스트별 하루 1회(성공·실패 모두).
14. **우편 지급**: `FromMailTextID`/`SubjectMailTextID`의 우편함이 게임에 없다 → 완료 시 가방으로 바로 지급(523 아이템 공급자).
15. **주화 소비**: ItemCollect 완료 시 주화를 회수하는지 표에 없다 → 회수하지 않는다.
16. **플레이어 드롭**: Land 속성 `PlayerItemDrop`(사망 시 주화 10~20% 떨어뜨림)은 다른 플레이어가 주울 때만 의미 → 미적용.

## 3. 실제 Main 확인 (원본 팩 `--source523-pack`, 2026-11-13)

- 에스카로스: 메뉴 입장 → 마을 Land 47954(아데나 100,000 차감), 마을 NPC 18 배치, 진실의 석판 조사 아인하사드 200→300,
  같은 날 재조사 거부, 텔레포터 "뷔오"(Range 12) → 필드 47964(100,000 차감), 필드 개체군 137구역 등록·15마리 생존,
  커스번 처치 경험치 획득, 필드 랜드마크 엔리쉬 조사 +100, 침묵의 칼날 터치다운 기록, 저장 후 다시 불러오기 → 필드 위치·진행 유지.
  필드의 112개 스폰 묶음은 기존 개체군 정책의 일정 묶음(scheduled_pack)이라 배치되지 않는다(기존 정책 그대로).
- 요정 숲 방어전: 0단계 → Land 51122(아데나 10,000), 환영 도살자 2마리 처치·경험치 획득, 가호 선택 저장.
- 영지 퀘스트: 무너지는 섬 1라운드 영지 이동 → 퀘스트 1 시작(600초), 목표 100개 달성 후 완료 → "무너지는 섬 1단계 보상 상자" 가방 지급
  (빈 NoReward 행은 건너뜀). 몬스터 8마리 처치에서는 주화가 떨어지지 않아 실제 습득 집계는 합성 시험으로만 확인했다
  (NpcItemDropView는 확률 없는 보기 표라 드롭률은 기존 드롭 정책을 따른다).

## 4. 사용자 결정 2026-11-13

1. **아티팩트 버프 = 15분**: 터치다운하면 그 아티팩트의 BuffClass(ExperienceAdditionPercent 50000/10000 = 경험치 +5%)를
   `BuffDuration` 분(15분) 동안 적용한다. 같은 아티팩트를 다시 터치다운하면 15분으로 다시 시작, 다른 아티팩트 버프는 각각 따로.
   남은 시간은 게임 안 시간으로 줄고 저장(`content523.escaros.buffs`, 남은 초)·불러오기 후 그대로 이어진다. 기존 버프 소비처
   (`world._active_item_buff_total("xp")`)로 반영. 라운드 일정·1인 순위 보상은 2-2·2-3 근사(2026-11-17).
2. **요정 숲 방어전 승리(자체 규칙)**: 단계에 입장하면 도전 시작. 그 Land에 나타난 몬스터(기존 개체군 `source_spawn_metrics().alive`)를
   전부 처치해 1마리 이상 처치 후 살아 있는 몬스터가 0이 되면 승리 1회(마지막 처치 전 새로 나타난 몬스터도 처치해야 함).
   Land를 떠나면 도전 종료(승리 없음). 누적 승리로 GradeNo ≤ 승리 수 단계 입장, WinNo 1~12 원본 승리 보상
   (QuestReward → Reward, 표 그대로)을 승리 수 이상일 때 각 1회 수령.
   보상 행 중 523 아이템 공급자가 지급하지 못하는 품목은 이름을 밝혀 미지급(오림 보상과 같은 방식). 실제 팩에서
   `113892 [은총][충전-아인하사드] 드래곤의 다이아몬드`(WinNo 1·2·4·5·7·8·10·11)는 공급자가 거부("정상 원본 아이템 ID 확인 실패",
   다이아 충전 상품 미지급 결정과 같은 계열)해 그 단계는 받을 것이 없어 열린 채 남는다.
   - 실제 Main 확인 중 발견: 기존 원문 필드는 플레이 중(레벨 상승 등) 현재 Land 조건을 다시 판정하는데, 요정 숲·무너지는 섬 Land의
     `BlockLoginEnter`가 그때 보류가 되어 사냥 중 레벨이 오르면 필드가 닫혔다. 그래서 이 콘텐츠 Land에서는 저장 위치 복원·재판정에서도
     `BlockLoginEnter`를 면제한다(자체: 그 Land 안에서 불러오기 해도 그 자리 유지).
3. 랜드마크·영지 퀘스트 하루 1회(한국시간 05시), 무너지는 섬 영지 직행은 **그대로 유지**.

### 실제 Main 확인 (원본 팩, 사용자 결정 반영 후)

- 터치다운: 에스카로스 필드 침묵의 칼날 → 버프 "[에스카로스] 아티팩트 1지역 버프 (침묵의 칼날)" 약 897초 남음, 경험치 배율 1.00 → **1.05**.
  저장·다시 불러오기 후 남은 시간 이어짐(894초), 남은 시간이 0이 되면 버프 해제·배율 1.00.
- 요정 숲: 0단계 입장 → 나타난 몬스터를 모두 처치(18마리, 25초) → **1승**, 1단계 열림 → 저장·불러오기 후 1승 유지 → 1단계 Land 51132 입장.
  3승까지 반복 → 0~3단계 열림, WinNo 3 보상 "종합 신비한 뽑기팩 상자" 지급, 재수령 거부. WinNo 1(드래곤의 다이아몬드)은 공급자 거부로 보존.

## 5. 남은 사용자 결정 항목

- ~~아티팩트 라운드 일정과 1인 터치다운 순위 보상~~ → 2-2·2-3 근사(2026-11-17, 사용자 방침 "근사치로 다 넣어").
- ~~요정 숲 승리 보상의 주간 초기화~~ → 2-8 근사(수요일 05시).
- 시험: `tests/content523_approx_test.gd`.

## 6. 화면 정리 (2026-12-23)

- **랜드마크**: 버튼을 누르면 원본 `UI/FloatingUi/LandMark_Popup_Story.csb`가 뜬다(`scripts/content523/landmark_story_popup.gd`).
  제목 `Label_Title`은 랜드마크 이름, 본문은 `EscarosLandmark`의 원문 이야기, `Btn_Ok_Normal`/`Btn_Ok_Disabled`는 조사 가능 여부(가까이·오늘 미조사)다.
  보상 받기는 기존 조사(`examine_landmark`)를 그대로 부른다. 지급·거부 조건은 바뀌지 않는다.
  TWILIGHT 선택: 떠 있는 창이라 그 아래의 메뉴 화면은 창이 열린 동안 숨긴다. 원본 본문 노드(500×242, 17pt) 한 장에 다 들어가지 않는
  긴 이야기는 같은 노드를 줄 단위로 이어 붙이고 `ListView` 안에서 스크롤한다. 뒤로 가기는 이 창을 먼저 닫는다.
- **터치다운 보상 문구**: 1~500위 보상이 같고(2-3) 1인 순위가 없으므로 "순위"·"1위"를 표시하지 않고
  "N라운드 (아티팩트 이름) 터치다운 보상"으로 적는다. 받는 조건·품목·수량은 2-3 그대로다.
- **순위 창은 넣지 않음**: 원본 `TouchDown_Popup`의 순위 행 프리팹(`TOUCHDOWN_LIST_POPUP`)이 팩에 없다. 1인이라 순위를 매길 근거도 없다.
- **같은 이름 텔레포터 여러 개**: 메뉴 버튼은 마을의 `EarthObjectSpawn` 행마다 하나씩이다. "뷔오" 5개와 "영광의 협곡 포털"은 모두 필드 Land 47964의
  같은 도착 상자(아데나 100,000)로, "루아" 2개는 오렌 마을(Land 4, 무료)로 간다. 스폰 위치(칸)만 다르다. 하나로 합치려면
  버튼을 (도착 Land, 상자, 비용)으로 묶고 가장 가까운 스폰의 Range로 사용 가능 여부를 판정해야 한다(이번에는 바꾸지 않음).
- 시험: `tests/escaros_landmark_popup_main_test.gd`(실제 Main, 원본 팩).

### 요정 숲 방어전 원본 화면

`scripts/ui/original_ui/source_main_elf_defense_window.gd`: 메뉴 "요정 숲·영지 활동" → "요정 숲 방어전 입장·보상" → 원본
`Mission_Dungeon_ElfDefense`(던전 창 `Mission_Dungeon_All`의 쪽). 규칙·비용·보상·저장은 그대로다.

- 원본: 배경·제목·뒤로·보상 단추, 승리 보상 행 자리와 행·카드·칸 장면.
- 자체(원본 근거 없음): 카드 6장을 이 화면에 바로 놓음, 행에는 지금 받을 수 있는 첫 보상(없으면 받을 수 있는 첫 미수령 보상)을 보임,
  보상 단추는 12행을 두 줄로 보임(배경 그림 숨김), 안내 글 자리에는 이 게임의 규칙과 마지막 결과를 씀, 입장하면 창을 닫음.
- 숨김: 매칭·대표 캐릭터·승패율·등급 감소, 현재 몬스터 타입, 상점, 도움말(원본 `HelpBox_Mission_ElfDefense`가 팩에 없음), 등급 단추.
- 원본 경로(미적용): `SeasonDungeon` 62행 "요정 숲 방어전"(`ALL_DUNGEON_ELF_FOREST_DEFENSE_ARENA_PAGE_ROOT`)과
  `UIDungeonCategory` "시즌 던전" → 던전 창의 시즌 던전 쪽에서 연다.

## 7. 아티팩트 이동 (사용자 요청 2026-12-23 "에스카로스 아티펙트 순간이동 구현")

원본 근거
- 도움말 `HELPBOX_MISSION_ESCAROS` 4쪽: "쟁취한 아티팩트의 힘을 사용하면, 에스카로스 어디에서든 아티팩트로 이동할 수 있을 것이다!"
- 도착: `EscarosArtifact.TeleportTerritoriesID`(아티팩트 둘레의 상자, 5곳). 재사용: `EscarosConstant.ArtifactUseCoolTime` 5000ms.
- 문구: `UITextData` 49064 "아티팩트가 활성화되지 않았습니다.", `UIErrorTextData` 24578 "아티팩트를 사용할 수 없는 상태입니다."
- 화면: 원본 `Set_T_Cen_ArtiFact.csb`는 설치된 UI 팩에 없다. `Atlas_Hud`의 원본 아이콘(`Hud_Slot_Artifact_*`, `Hud_Artifact_*`)을 화면 위 가운데에 직접 배치했다.

표에 없어 정한 것 (TWILIGHT 근사)
- **쟁취**: 이번 주(수요일 05시 시작)에 터치다운한 아티팩트. 도움말의 "1주에 한 번 성채의 문이 열릴 때"와 기존 주간 기록을 따랐다.
- **어디에서든**: 아티팩트가 있는 Land 47964. 마을(Land 47954)에서 필드로 가는 유료 이동은 건너뛰지 않는다.
- **비용**: 표에 비용이 없어 무료.
- **재사용 시간**: 아티팩트 다섯이 함께 쓴다.
- **도착 자리**: 상자 안에서 무작위로 고르되, 설 수 있고 아티팩트까지 걸어갈 수 있는 칸만.
- **사용 불가**: 사망, 기절, 공포, 속박, 이동 잠금, 돌진 중, 이동 금지 효과. Land 47964의 `NoTeleport`는 아티팩트 이동을 막지 않는다.
- 자동 사냥은 켜진 채 도착한 곳에서 새로 시작한다(줍던 아이템과 경로는 버림).

미구현: 이동 연출. 원본 `TeleportEffect`(레벨별 출발·도착 스프라이트)는 이 게임의 다른 순간이동에도 연결돼 있지 않다.
시험: `tests/escaros_artifact_move_main_test.gd`.

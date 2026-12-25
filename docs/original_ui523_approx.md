# 원본 523 UI 창: 비워 둔 값의 근사·출처 기록

사용자 방침(2026-11-16 09:30): 원본 데이터에 없는 동작이나 수치는 웹 검색(리니지M 실제 화면·가이드)으로 근사치를 정해 적용하고, 그 값을 이 문서에 "TWILIGHT 근사(출처 URL)"로 모은다.

- 그림이 없는 것은 계속 비워 둔다(이미지를 만들지 않음).
- 게임에 기능 자체가 없는 것은 근사하지 않고 보고만 한다.
- 원본 테이블이나 CSB에 값이 있는 것은 근사가 아니라 원본 값을 쓴다. 이 경우 "원본"으로 적는다.

## 적용한 값

| 창 | 항목 | 구분 | 적용 값 | 근거 |
|---|---|---|---|---|
| 스탯 (Elixir_Tab_StatInfo_Group_Stat) | 확장 질문 창 | 원본 문구, 창은 대체 | UITextData 49464 문구를 Common_MessageBox에 표시하고 지불·보유 수량을 덧붙임. 전용 씬(Elixir_Popup_Extand)과 성공 연출은 UI 팩에 없음 | https://lineagem.plaync.com/board/update/view?articleId=60e4fefc29dc5c0001a58f16 |
| TJ의 쿠폰 합성 재도전 (Recovery_All_Compose) | 등급 카드의 확률 보기 | 원본 | 덱·등급별 원본 합성 규칙의 SuccessProbability ÷ 10,000 %. 같은 행으로 `scripts/tj/runtime.gd`가 굴리며, 서버 조건이 맞는 행 하나일 때만 표시함 | 원본 BuffCardMergeRule |
| 검색 키패드 (ItemBook/Inventory/Production/Trade_Popup_Keypad) | 입력 글자색 | 원본 | 흰색 (255,255,255,255) | 각 키패드 CSB TextField의 widget color가 흰색. 빈칸 글자는 Cocos TextFieldTTF 기본값인 127 회색(이미 적용됨). 근사 필요 없음 |
| 스킬 카드 강화 (SkillCard_Popup_Enchant) | 강화 전후 Lv·Exp·게이지 | 원본 형식 | `Lv.%d`, `Exp` 소수 4자리 % (원본 자리 표시 `00.0000%`), 게이지는 먹인 뒤 경험치 ÷ 필요 경험치 | 원본 CSB 자리 표시 + 기존 levelup quote 값 (#573) |
| 스킬 카드 강화 (SkillCard_Popup_Enchant) | 성공 확률 버튼 | 원본 | 기존 levelup quote의 원본 강화 확률(예: 66.7%) | 원본 표 · 실제 후기 "첫 시도 66.7%, 두 번째 33.3%" https://www.inven.co.kr/board/lineagem/5063/10729 |
| 카드 다시 뽑기 (CardChange_Popup_Retry) | 뽑기 확률 | 기능 규칙 | 같은 등급 후보 N종 중 1장, 각 1/N(지금 카드 제외). card523_swap execute가 균등하게 뽑음 | `scripts/cards/card_swap523.gd` |
| 장비 강화 (Enchant_All Nd_Enchant_Multi) | 최대 개수, 거절·중지 문구 | 원본 | 35개(ConstantData 53162), UITextData 48882·48912·59094 | 523 표 |
| 장비 강화 (Enchant_All Nd_Enchant_Multi) | 푸른색/붉은색 테두리, 필요 수량, 중지 | 원본 | 목표가 안전이면 Enchant_Base_Bless, 비안전이면 Enchant_Base_Unsafety. 목표까지의 주문서와 수수료가 모자라면 시작하지 않음. 중지하면 그때까지의 강화만 남음 | https://lineagem.plaync.com/board/update/view?articleId=60883ab85e566a0001de051f |
| 장비 강화 (Enchant_All ListView_Item) | 고른 장비 칸 배치 | TWILIGHT 근사 | Common_Slot 71px 6열 2행 | 목록 크기 426×142가 71의 6×2배. 행 씬은 UI 팩에 없음 |
| 장비 강화 (Enchant_All Nd_Slot_Multi) | 가운데 칸 내용 | TWILIGHT 근사 | 주문서와 소지 수량 | 바로 아래 글자가 "주문서 필요 수량"이고 장비는 ListView_Item에 따로 있음 |
| 장비 강화 (다중) | 굴림 간격, 게이지 | TWILIGHT 근사 | 0.8초마다 1회, 굴리는 단계의 Nd_Gauge가 0→100% | ConstantData 55444 AutoEnchantRepeatInterval 800(자동 강화 값). 다중 전용 값은 표에 없음 |
| 장비 강화 (다중) | 동일 장비 선택 기준 장비의 붉은 테두리 | 원본 동작, 색은 근사 | 마지막에 고른 장비에 Common_Slot Img_Enchant(흰 테두리)를 붉게 칠함 | https://lineagem.plaync.com/board/update/view?articleId=641a05b8c19a0110e2d3edf4 |
| 장비 강화 (다중) | 제목 글자 | TWILIGHT 근사 | "+2 이름 외 N개를 강화 하시겠습니까?" | 단일 강화 제목 형식. 다중 제목 문자열은 표에 없음 |
| 장비 강화 | 전체 결과 화면(Enchant_Result)이 뜨는 단계 | 원본 값, 비교 기준은 추론 | ItemEnchantProbabilityGroup.ShowEnchnatEffectLevel 이상에서 전체 화면, 미만은 강화 창 안 배너(Enchant_Popup_Message Success/Fail, 1.3초, 터치 없음). 저주·속성 주문서도 같은 그룹 값 | 523 표 91개 그룹(무기 6, 갑옷 4, 장신구류 4, 뼈·마족·룬 0 등). 값을 강화 전 단계와 비교하는 것은 추론: 6과 4가 첫 비안전 단계이고, 장인의 무기 주문서는 값도 9, 쓸 수 있는 단계도 +9부터 |
| 장비 강화 | 기준 단계 미만에서 소실된 뒤 | TWILIGHT 설정 | 아무 장비도 선택하지 않은 상태로 둠 | 배너는 터치를 막지 않아, 이어 누르면 고르지 않은 장비가 강화될 수 있음 |
| 장비 강화 (다중) | 쓸 수 있는 주문서 | 원본 | ItemEnchantScrollGroup.IsMultiEnchantUse가 참인 주문서만. 안내 문장은 TWILIGHT 근사 | 523 표 |
| 장비 강화 | 주문서 목록 순서 | 원본 | 이벤트 > 각인 > 비각인, 같은 종류는 삭제 시간이 가까운 것부터. 속성은 지령 > 수령 > 화령 > 풍령. 종류는 이름의 "(이벤트)"·"(각인)"으로 구분(근사) | https://lineagem.plaync.com/board/update/view?articleId=641a05b8c19a0110e2d3edf4 |
| 장비 강화 (다중) | 일괄 사용의 소모 순서 | 추론 | 목록과 같은 순서 | 같은 공지에 "속성 및 삭제 시간에 따라 결정"이라고만 있음 |
| 장비 강화 (다중) | 일괄 사용으로 묶는 범위 | 추론 | 같은 강화 그룹이고 축복 상태도 같은 주문서. [퀘스트] 주문서와 퀘스트 보상 주문서는 제외(TWILIGHT 설정) | 공지는 이벤트·각인·비각인을 합친다고만 적음 |
| 장비 강화 (다중) | 끝났을 때 전체 화면 | 추론 | 위 단계 이상을 굴린 장비가 있을 때만 끝에 한 번, 아니면 창 안 배너 "목표 달성 k/n" | 다중 전용 규칙은 자료에 없어 단일 규칙을 그대로 적용 |
| 장비 강화 (다중) | 실패·소실 뒤 진행 | 사용자 결정 2026-12-22 | 나머지 장비를 계속 강화함. 중지, 주문서·아데나 부족, 사망에서만 멈춤. 없어지거나 잠긴 장비는 그 장비만 건너뜀 | 원본에 실패 뒤 규칙이 적힌 곳이 없음. 중단 문구가 49011(주문서를 사용할 수 없는 상태)뿐이라 추정 |
| 장비 강화 (다중) | AUTO | 사용자 결정 2026-12-22 | 다중 탭에서 뺌 | 공개된 근거는 축복·은총 부여뿐 |
| 장비 강화 (다중) | 결과 제목의 목표 달성 k/n, 줄마다 달성·소실·유지·하락·강화 불가·잠김·없음·중지·미진행 | TWILIGHT 근사 | 장비마다 끝난 상태를 단계 옆에 적음 | 결과 줄은 서버가 채워 표에 문자열이 없음 |
| 장비 강화 위 시스템 메시지 | 위치 | TWILIGHT 근사 | 창이 열려 있으면 84px 아래 | 원본 자리(600,140)가 강화 시작 버튼(600,150)과 겹침 |
| 몬스터 도감 (MonsterBook_CollectionView Nd_Story) | 스토리 여는 방법 | TWILIGHT 근사(근거 약함) | 선택한 도감 행을 한 번 더 누르면 스토리, Btn_Close로 닫음. 제목·내용은 원본 StoryTitleDescID·StoryContentDescID, 잠금은 StoryOpenLevel 단계 보상 수령 전 | 원본 CSB에 스토리를 여는 버튼이 따로 없음 |
| 몬스터 도감 (MonsterBook_CollectionView Nd_Grade) | 등급 행 순서 | TWILIGHT 해석 | 전체, 신화, 전설, 영웅, 희귀, 고급, 일반 (높은 등급부터). 등급 이름과 ID는 원본 Grade.DescID(1 일반 … 5 전설, 32 신화)이고 MonsterBook_Class 프리팹 글자와 같음. 도감 컬렉션 탭에서는 등급 목록을 숨김 | 원본 데이터에 행 순서와 컬렉션 탭 표시 여부가 없음 |
| 몬스터 도감 (Nd_Story/Nd_MonsterList) | 대표 몬스터 행 | TWILIGHT 해석 | NpcClassForNpcGroup → NpcRepresentativeSpawnView 순서. 이름·레벨·출현 지역이 모두 같은 행은 한 번만 보이고, 지역은 스폰 팩의 첫 지역 이름. 스토리가 잠겨 있어도 목록은 보임 | 원본 데이터에 같은 이름의 변형 NPC를 합치는 규칙과 잠금 중 표시 여부가 없음 |
| 성물 제단 (Change_PrayView Panel_Altar) | 제단별 장소 | 원본 | 성물 덱(98) 장소마다 Change_Pray_Btn 표식을 SpotAsset 좌표(제단 그림 왼쪽 위 기준)에 놓음. 가운데 앞은 실렌의 제단 | 원본 표 MagicDollExpeditionSpotAsset, HelpBox_Change_Pray 그림 |
| 용병 파견 (Change_Popup_Synergy) | 적용하기 | TWILIGHT 해석 | 고른 시너지의 카드 가운데 파견할 수 있는 4장을 용병단에 넣음. 4장이 안 되면 단추가 꺼짐 | 원본에는 선택 표시와 적용하기 단추만 있고 누른 뒤의 동작은 확인되지 않음 |
| 카드 다시 뽑기 (CardChange_Popup_Retry) | 목록 보기 | 기능 데이터 | quote의 후보 전부와 각 1/N을 합성 확률 창(Common_Compose)의 줄로 표시. 원본이 여는 창은 미확인 | quote.candidates |
| 카드 다시 뽑기 (CardChange_All) | 다시뽑기 카드 컬렉션 보기 | 원본 장면, 내용은 근사 | CardChange_Popup_CollectionView: 이 창 목록의 카드와 카드별 컬렉션 수, 고른 카드의 컬렉션과 카드, 그 카드를 얻으면 완성되는 컬렉션의 옵션. 위 목록이 이 창의 카드라는 것은 추정 | UITextData 47472, 장면의 안내 문구, world.card_collections |
| 카드 다시 뽑기 (CardChange_Popup_Retry) | 주의 사항 | 기능 규칙 | "다시 뽑은 결과는 카드 확정을 눌러야 획득, 확정 전에는 원래 카드 유지, 영웅 이상만" | 사용자 결정 2026-11-16. 원본 문구는 현금·마일리지 안내라 쓰지 않음 |

## TWILIGHT 근사(근거 약함): 정렬·필터 선택지

원본 문자열 테이블(UIStaticTextData/UITextData)에는 선택지 문구가 "정렬", "레벨 별 정렬", "등급 별 정렬"밖에 없다. 웹 검색으로도 실제 화면의 선택지를 확인하지 못했다. 검색어는 "리니지M 변신 목록 정렬 등급순", "리니지M 인벤토리 정렬 버튼 옵션", "리니지M 스킬 카드 강화 재료 정렬 자동 등록"이었다. 사용자 지시(2026-11-16 "근사치로 다 넣어")에 따라, 리니지M 화면에서 흔히 쓰는 등급순·이름순·수량순·진행 상태로 근사한다. 각 창의 첫 선택지는 원본 버튼에 적힌 문구 그대로다.

| 창 | 버튼 | TWILIGHT 근사(근거 약함) |
|---|---|---|
| 몬스터 도감 (MonsterBook_CollectionView Btn_Sort) | 모두 보기 | 모두 보기 / 진행 중 / 완료. 완료는 모든 단계 보상을 받은 도감 |
| 제작 목록 (Production_Tab_List Btn_Sort) | 아이콘 토글 | 제작 가능 우선. 기존 quote가 허용하는 제작이 먼저 오고, 각 묶음은 원래 순서를 유지 |
| 변신·인형·성물 목록 (Change_DetailView Btn_Sort2) | 전체 | 전체(원래 순서) / 등급순(높은 등급 먼저) / 이름순 |
| 스킬 카드 강화 재료 (SkillCard_Popup_Enchant Btn_Sort) | 전체 | 전체(기능 순서) / 수량순(많은 것 먼저) / 이름순 |

## 변신·인형·성물 목록과 상세 (Change_DetailView)

- 수량과 스킬 각성 레벨: 가진 카드 위에 원본 `Change_Card_A_Amount`의 Text_2(가진 장수)와 Label_Level(Lv.)을 얹는다. 원본 도움말 그림에서는 파견 화면의 카드에 이 표시가 있다. 목록에도 있는지는 미확인이라 TWILIGHT 근사다. 합성 창의 오른쪽 목록은 등록할 수 있는 중복 장수를 같은 자리에 적는다(TWILIGHT 근사).
- 카드 잠금: 원본 `Change_Upgrade_Info_Swap`의 Nd_Lock(Btn_Lock / Btn_Unlock)과 UITextData 439 · 440. 잠근 카드는 합성, 옵션 각성, 스킬 각성 경험치의 재료 목록에서 빠지고, 목록 카드에 프리팹의 Sp_Lock이 켜진다. 잠금 목록은 빠른 변신 목록처럼 캐릭터의 ui_preferences(`card_locks523`)에 있다.
- 컬렉션 보기 (n): 글은 UITextData 48051, n은 고른 카드가 들어간 컬렉션 수다. 누르면 그 카드로 거른 컬렉션 창을 연다. 원본이 거르는지는 미확인이라 TWILIGHT 근사다.
- 가지지 않은 카드의 즉시 변신 · 즉시 소환은 꺼진 모양이다. 원본이 끄는지는 미확인이다.

## 각성 카드 표시 (Change_Card_A / Change_Card_A_Amount)

사용자 보고(2026-12-05 "카드 보기에서 각성카드들 각성이펙트가 안보여 … 카드컬렉션에서 구분이 안돼 원본참조"). `scripts/ui/original_ui/source_main_card_awaken_mark.gd`.

- 원본 노드: 각 등급 카드 프리팹의 숨김 `Panel_Root/Panel_Fx`(희귀 이상은 Fx_Border_Glow `Fx_Simbol_01.png`@Atlas_Common과 Fx_Border_Seet `Fx_Seet_CardBorder_White_00.png`@Atlas_Z_Fx_Seet_CardBorder_White 테두리 빛), `Change_Card_A_Amount`의 숨김 `Panel/Sp_Awaken`(`Com_Icn_Awaken.png`@Atlas_Common2).
- TWILIGHT 근사(근거 약함): 어느 패널을 각성 상태에서 켜는지는 원본 표에 없다. 옵션 각성(BuffCardOptionAwakenGroup)과 컬렉션 IsAwaken 카드가 모두 영웅 이상이고 Panel_Fx 테두리 빛도 그 등급용(일반·고급 프리팹의 노드 이름 Sp_Fx_Legend)이므로, 각성한 카드(카드 보기)와 IsAwaken 컬렉션 카드에 Panel_Fx와 Sp_Awaken을 켠다. Amount 패널은 왼쪽 아래 기준(62,71)이라 가운데 기준 카드 칸에 (-62,71)만큼 옮겨 얹는다.
- 테두리 시트는 첫 프레임만 정지 표시한다. 카드 프리팹의 어느 클립이 이 시트를 돌리는지 데이터에 없다.
- 팩에 장면이나 텍스처가 없으면 카드는 전과 같이 그대로 둔다(대체 그림 없음). 상세 화면의 `CardSample_Awaken`(빈 Default/Sprite.png 자리)은 원본이 채우는 자산을 알 수 없어 비워 둔다.
- 컬렉션 카드를 누르면 이름 뒤에 카드의 덱(변신·마법인형·성물)과 "각성 카드"를 함께 알린다. 마법인형 컬렉션 10개는 변신 카드를 요구하고, 41개 이름은 변신·마법인형 덱에 모두 있다.

## 아이템 컬렉션 (ItemBook_All)

- 분류는 ItemBookCollectionSubCategory와 UIItemBookDisplayTabCategory의 연결·표시 우선순위를 따른다. ‘진행 중’은 남은 슬롯이 적은 컬렉션을 먼저 보여 준다. 상단 상태 버튼은 한 번 누를 때마다 상태를 바꾼다.
- ‘모든 효과’는 ItemBook_Tab_Filter를 열고, CollectionBonusFilter에서 UseItemBook인 항목을 우선순위대로 표시한다. 효과를 선택하고 적용하거나, 선택을 저장해 다시 불러올 수 있다. 선택 저장은 TWILIGHT의 기존 캐릭터별 UI 설정을 사용한다. [리니지M 컬렉션 조회 기능 개선 안내](https://lounge.plaync.com/feed/51721)
- 상세의 획득처 버튼은 선택한 원본 ItemClass의 일반 획득처를 연다. 제작 버튼은 같은 ID에 연결된 활성 제작식만 보여 주고 선택한 제작식으로 이동한다. 출처나 제작식 목록을 닫으면 컬렉션 선택이 유지된다.
- 거래소 시세와 일괄 구매, 상세 강화 비교, 별도 효과 상세 패널은 연결되지 않았다.
- 등록 가능 알림(레드닷)과 맨 위 정렬: 가방에 있는 장비·스택이 아직 등록하지 않은 카드의 원본 조건(ItemClassID·강화·축복·수량, 착용 중 제외)을 채우면 그 컬렉션은 등록 가능하다. 96레벨 증표 컬렉션은 증표가 있고 미등록 카드가 남았을 때 등록 가능하다. 등록 가능한 행은 정렬·필터를 거친 목록의 맨 위로 올라가고(나머지 순서 유지), 행의 원본 Icon_New(Icn_Slot_New)가 켜진다. 전체 메뉴의 장비 컬렉션 타일은 원본 MainMenu_Collection의 Panel/Sp_New(Hud_IconNew)를 켠다. 원본 타일이 없으면 타일 모서리에 작은 빨간 점(TWILIGHT 그림)을 쓴다. 판정은 item_book523 런타임이 캐시하고, 가방(ownership_revision, 동기화 키)·등록 리비전·증표 상태가 바뀔 때만 다시 계산한다. 메뉴를 열 때 한 번 다시 계산한다.
- TWILIGHT 근사(근거 약함) · 맨 위 정렬과 탭 레드닷: 원본 클라이언트의 정렬 규칙과 탭 알림 노드는 확인하지 못했다. 탭은 버튼 아래에 Sp_New나 Sp_RedDot라는 원본 노드가 있을 때만 켜고, 그 노드가 없으면 아무것도 그리지 않는다. 카드 컬렉션(변신·마법인형)은 첫 획득 때 자동으로 완성되고 등록 단계가 없어 이 알림의 대상이 아니다. 원본 UI 팩이 없을 때 여는 TWILIGHT 장비 컬렉션 화면(447개 가이드 데이터)도 정렬을 바꾸지 않는다.

## 보류한 것

| 창 | 항목 | 이유 |
|---|---|---|
| 카드 다시 뽑기 (CardChange_All) | 상품 안내 | 현금 상품 안내라 TWILIGHT에 해당 기능이 없음. 그 자리는 자체 기능인 보유 카드 / 확정 대기 전환에 쓴다 |
| 스케줄 | 정렬 | 스케줄 목록 기능 자체가 없음 |

## 그림이 없어 비운 것 (변경 없음)

- 던전·시련 던전 썸네일
- 위치 그림(SpecialDungeon/Challenge Mini·FullAssetID)
- 오림 스킬 그림
- 현황판 카테고리 그림
- 보상 아이콘 중 원본 아이콘을 모르는 것

## 기능이 없어 보고만 한 것 (변경 없음)

- 혈맹 기억장소
- 스케줄 목록·무접속 플레이
- 확정 합성·실패 이력
- 성급 강화
- 디버프·발동 마법 목록
- 재화 획득처

각 창 스크립트 머리의 "Left empty" 또는 "Not connected" 주석을 참고한다.

## 선택 보상 (Common_Reward_SelectBox)

- 수량 선택 줄: 원본 버튼(+1/+10/Max/직접입력/초기화)이 한 번에 열 상자 수를 정하고, "모두 확인 (N)"이 그만큼 연다. 직접입력은 공용 키패드를 쓴다. 하나씩만 여는 상자는 버튼이 비활성 모습이다.
- TWILIGHT 근사: 창 제목은 연 상자의 이름이고(사용자 523.1335), 보상을 고르면 "보유 수량 : N" 자리에 고른 보상 이름을 표시한다.

## 미스터리 카드 합성 (MysteryCard_All)

- 도전 등급: TWILIGHT 근사(근거 약함). TWILIGHT 미스터리 카드는 한 번 뽑아 설정 확률로 영웅, 아니면 희귀를 준다. 그래서 4장 중 영웅 카드만 "선택 가능"으로 두고, 실패는 원본 안내문대로 하위 등급인 희귀 획득으로 표시한다. 희귀·전설·신화 카드는 "선택 불가"다.
- 확률 보기: 기존 아이템 사용 규칙의 표시 문구(설정 확률과 풀)를 그대로 보여 준다.

## 수호성 찾기 (SkillTree_RandomOpen)

- 카드 고르기: TWILIGHT 근사(근거 약함). 원본은 카드를 끌어 선 위에 놓는다. 여기서는 남은 카드(실패 카드 제외)를 Card_GuidBox에 한 줄 최대 8장으로 가운데 정렬해 놓고, 누르면 고른다. 줄이 넘치면 상자 안에 맞게 줄인다. 원본 슬롯의 수호석 비용은 먼저 확인창으로 묻는다(기존 화면과 같음).

## 오만의 탑 리스트 (OmanTower_All)

- 진입: TWILIGHT 근사(근거 약함). 원본은 다층 이동 주문서로 이 창을 연다. TWILIGHT에는 그 주문서가 없으므로, 순간이동 창의 "던전" 탭을 "오만의 탑" 버튼으로 바꿔 이 창을 연다.
- 층 행: 월드에 있는 오만의 탑 맵(oman_01 ~ oman_10)만 "N층"으로 보여 준다. 누르면 순간이동 창이 그 층을 선택한다. 가격·레벨 확인과 이동은 기존 순간이동 규칙이 맡는다.

## 거래소 (Trade_All, 로컬 거래소)

- 필요한 추가 리소스: 거래소 원본 UI(추가 리소스 UI39 이상) 및 검증된 523 아이템 정의. 원본 화면이 없을 경우 별도 캡처 구매 패널을 열지 않고 이용 불가 사유를 표시한다. 원본 CSB 아이콘은 설치된 이미지·효과 장면 팩이 모두 정확한 경우에만 원본 슬롯에서 재생한다.
- 원본: 검색 분류(UITradeMarketCategory·DescData_Korean 이름), 품목 분류(UITradeMarketCategoryMappingView), 거래 가능 여부(ItemClass.IsTradable), 로컬 상품 가격 범위(ItemTradeMarketPolicyValue KR: 10~9,999,999 다이아).
- 시세 참고: `data/exchange/frozen_snapshot.json`(2026-11-12 대표 서버 1,506건)의 일반·무강화·무속성 다이아 표본의 `묶음 가격 ÷ 묶음 수량`만 읽는다. 동일 ItemClass의 단가 중앙값을 우선 적용한다. 직접 관측치가 없으면 같은 상위 분류·같은 GradeID, 그다음 같은 GradeID의 품목별 중앙값을 비교한다. 같은 품목의 여러 관측치가 여러 품목인 것처럼 반영되지는 않는다. 비교값이 없으면 화면에 표시하되 자동 구매 매물이 없다. 수집 상품 이름/판매자/원본 거래 ID/재고/변형은 가져오지 않는다.
- 로컬 매물: 설치된 TWILIGHT 아이템 카탈로그에 등록되어 있고 거래 가능하며 실제 지급기가 인정하는 품목만 매일 KST 05:00 기준 한 묶음씩 공급한다. 장비 1개, 재료 최대 1,000개, 기타 스택 최대 10개이며 원본 스택 한도를 넘지 않는다. 시세에서 가져오거나 가격에 맞춰 수량을 바꾸지 않는다. 계산한 총액은 올림하고 10 다이아 최저가를 적용한다 (예: 단가 0.005, 1,000개면 총 10 다이아, 표시 단가 0.01). 9,999,999 다이아를 넘는 경우 자동 매물은 없다. 아이템과 가상 다이아는 기존 원자 저장으로 함께 반영한다.
- 신규 판매 등록 제거: 가방 선택·가격 입력·등록 확인·재등록을 제공하지 않으며, 예전 호출 역시 수수료나 아이템에 손대지 않고 거부한다. 기존 미회수 매물이 있는 경우에만 원본 탭 자리에 ‘기존 매물 회수’를 표시한다. 예전에 등록한 판매 중/만료 매물은 기존 방식으로 돌려받고, 판매 완료 매물은 기록된 매각 시각과 기존 7% 세율로 정산한다. 기존 저장 데이터와 정산 내역, 별도 과거 외부 스냅샷 내역은 이전 형식을 유지한다. 외부 스냅샷을 게임 내에서 구매하는 메뉴 경로는 없다.
- 연결하지 않음: 월드 거래소(온라인 전용 안내), 일괄 구매(Trade_Popup_Purchase_Batch는 523 클라이언트에 Atlas_Hud 그림이 없어 팩에서 뺌), 일괄 수정, 재등록, 체크박스, 검색 조건 필터, 클래스 필터, 정렬, 즐겨찾기, 툴팁, 컬렉션·제작 이동.

## 비법서 제작 진입 (Production_All)

- TWILIGHT 근사(근거 약함). 원본 제작 창에는 GachaCraft 진입점이 없다. 그래서 비어 있던 "이벤트" 탭에 "비법서 제작"이라는 이름을 붙이고, 누르면 기존 제작 화면을 비법서 제작 패널이 열린 채로 띄운다(renewal_hud.open_gacha_craft523).

## 버프 정보 창 디버프·발동 마법 탭 (Inventory_Buff_Info_All)

- 디버프 탭: 플레이어에게 지금 걸린 효과만 보여 준다. player.gd의 상태 타이머(스턴·사일런스·홀드·공포·중독·출혈)와 몬스터가 건 원본 BuffClass 효과(patch523_npc_spells.player_buffs, IsGood=false; 이름은 BuffClass DescID, 설명은 EffectDescID, 아이콘은 OnIconID)이다. 몬스터가 건 이로운 BuffClass(IsGood=true)는 버프 탭에 붙는다.
- 발동 마법 탭: 착용 장비에서 전투 런타임이 실제로 굴리는 발동(patch523_equipment_combat.active의 다섯 종류)만 보여 준다. 마법 발동은 발동 SpellClass 이름·아이콘, 나머지는 장비 이름과 원본 확률·수치이다. 지속 시간 칸은 비운다(발동에는 남은 시간이 없음).
- 상태 타이머 다섯 가지에는 원본 BuffClass가 없어 아이콘 칸을 비운다(그림을 만들지 않음).
- TWILIGHT 근사(근거 약함) · 빈 목록 안내 문구: 원본 세 탭의 안내 문구가 모두 "사용 중인 버프가 없습니다."로 같고 523 문자열 표에 다른 문구가 없어, 디버프 탭은 "적용 중인 디버프가 없습니다.", 발동 마법 탭은 "발동하는 마법이 없습니다."로 바꿔 쓴다.

## 스킬 창 탭·버튼·슬롯 표시 (Skill_All)

- 탭 글자(2026-12-22): 전체 · 정령 · 전용(Panel_MythSkill) · 특수(Panel_EquipSkill). 근거는 UIStaticTextData_Korean의 SKILL_TAB_BTN\PANEL_ALL · PANEL_SKILL · PANEL_MYTHSKILL · PANEL_EQUIPSKILL 행이다. 전에는 MythSkill 탭에 CSB 글자 "특수"를, EquipSkill 탭에 자체 글자 "착용"을 썼다. 아래쪽 버튼도 표(SKILL_ALL\MENU_BUTTON\BTN_SKILLCARD)대로 "스킬카드"이다(CSB는 "스킬 카드"). 상세 보기 · 속성 변경 · 디버프 · "사용 가능한 착용 스킬이 없습니다."는 표와 CSB가 같다.
- 표를 CSB보다 우선한 근거: 표는 화면 노드 경로(TextDesc)로 글자를 정한다. 원본 UI 843장면의 글자 5,646개 가운데 5,622개에 행이 있고, 5,221개는 CSB와 같으며 401개가 다르다(줄바꿈 문자 차이는 같은 것으로 셈). 다른 행 가운데 운영 중인 안내는 표에 있다(MONSTERBOOK_ALL\LABEL_COLLECTIONGUIDE는 2026년 10~11월 기간 안내, CSB는 기간 없는 문구). 따라서 표가 화면에 덮어쓰는 글자라고 추정한다. 클라이언트 실행 화면으로 직접 확인한 것은 아니다(미확인). 표에도 "Text Label" 같은 자리 글자와 오래된 글이 섞여 있어 다른 창에 일괄 적용하지 않는다.
- 표에서 매번 읽지 않고 상수로 둔다. 21,046행을 읽는 데 매번 약 0.12~0.15초가 걸리고 TextDesc 색인이 없다. tests/original_ui_skill_window_tabs_test.gd가 정의 표가 있을 때 상수와 실제 행을 비교한다.
- 탭별 목록: 전체(목록 전부), 정령(요정만: 원소 계열 스킬, 기록 school fire·earth·water·wind, ScrollView_Special), 전용(카드에 묶인 스킬: 원본 SpellLearnLimit.LimitBuffCardID → 기록 approx_required_card, ScrollView_MythSkill), 특수(착용 장비가 주는 스킬: 기록 equipment_spell523, Nd_ItempEquip과 착용 스킬 안내. 개방한 수호성 사용 스킬: 기록 guardian:<노드>).
- TWILIGHT 근사(근거 약함) · 탭 분류: 원본 클라이언트의 탭 분류 규칙은 표에 없다(미확인). ScrollView 이름(Special·MythSkill·EquipSkill), SpellLearnLimit의 [신화] 카드 스킬, ItemBonus EquipSpellClassID를 근거로 나눴다. 정령 탭은 요정에게만 보인다. UITextData_Korean 44674 "{0} 스킬이 활성화됐습니다. 스킬창의 특수 탭을 확인해 주세요."가 특수 탭을 말한다. 표에 적힌 규칙은 하나이다: UIStaticTextData_Korean SKILLTREE_TOOLTIP\PANEL_2\LABEL_HELP "사용 스킬은 활성화 했다면 스킬 - 특수 탭에서 사용이 가능합니다."(개방한 수호성 사용 스킬). 그래서 질리언의 리젠 바디·리젠 하트·토탈 리젠은 개방한 뒤에만 특수와 전체에 나온다(2026-12-22). 그림과 설명은 원본 SpellClass 행(IconID, EffectDescID)의 것이다. 상세의 "재료" 줄(명예 코인 개수)이 원본 상세에도 있는지와 특수 탭 안의 순서(지금은 등급·이름순)는 미확인이다. UITextData_Korean 46452 "수호성 사용 스킬" · 46462 "장비 스킬" · 46472 "사용 가능한 {0}이 없습니다."가 어느 화면의 글자인지도 미확인이다. 전용 탭은 카드에 묶인 스킬 기록이 없어 현재 모든 직업에서 비어 있다.
- 원본 장면과 다른 점(바꾸지 않음): 탭 줄의 새 스킬 표시(Sp_New)는 언제 켜는지 미확인이라 뺐다. 탭 사이 간격 70은 Skill_Tab_Btn 패널 너비이고 줄 시작 위치는 근사이다. 슬롯 배열(4칸, 간격 78)은 Slot_Skill 버튼 크기로 놓았고 원본 배열 규칙은 미확인이다. 슬롯의 Aura·Target·Self·Party·Increase·Auto·Repair·Infinity·Nd_Grace 표시와 Slot_Skill의 재사용 효과·번호·광전사 표시는 뺐다. 누른 스킬의 이름 표시는 Skill_All에 없는 자체 동작이다(사용자 요청 2026-12-08). 표에는 커스텀 탭(SKILL_ALL\ND_CUSTOM "자동 사용 간격", SKILL_TAB_CUSTOM)도 있으나 이 팩의 Skill_All에는 노드가 없어 만들지 않았다.
- 버튼: 스킬 카드는 스킬 카드 창을 연다. 속성 변경(요정, Elemental 계열)은 원본 GameClassSpellGroup을 다루는 기존 스킬 계열 전환 화면을 연다. 디버프(마법사, MagicMaster 계열)는 원본 장면에 있지만 지금은 숨긴다(2026-11-21에 뺀 상태 유지). 다른 직업에는 계열 버튼이 없다(원본 Skill_All에 그 직업 버튼이 없음).
- 슬롯: Label_CoolTime은 world.skill_cooldowns의 남은 재사용 시간이다. Text_Amount는 퀵슬롯과 같은 원본 수량(탄약·누적 충전)만 쓰고, 가방 재료만 쓰는 스킬에는 수량을 표시하지 않는다(사용자 보고 2026-12-08). 착용 장비가 주는 스킬에는 원본 장비 스킬 표시(Sp_Item_Equip_Spell_Icon)를 켠다. 0.25초마다 갱신한다.
- 160개 고정 절단을 없앴다. 보이는 줄 근처만 노드로 만들기 때문에 200개가 넘어도 마지막 스킬까지 스크롤하고 선택할 수 있다.

## 스킬 상세 (ToolTip_HudType_Skill)와 소환 명령 (Set_T_Cen_TargetLayout_Summon)

- 스킬 창의 상세 보기와 슬롯 길게 누르기가 원본 상세를 연다. 설명은 SpellClass.EffectDescID → DescData_Korean 원문이다. 원문이 없는 스킬(대부분 맵·장비 스킬)만 게임 기록의 설명을 쓴다. 원문은 효과의 원본 설명이며 TWILIGHT의 근사 수치까지 적지는 않는다. 공격 스킬은 게임이 쓰는 기본 피해 한 줄을 앞에 둔다.
- 선택한 스킬을 이름이 떠 있는 동안 한 번 더 누르면 사용한다. 원본 근거: Tutorial_Scene_18_3 "실드 마법을 선택하세요."와 Tutorial_Scene_18 "실드 마법을 사용하세요."가 같은 자리를 가리킨다(70·71도 같다). 이름이 사라지면(3초) 다시 선택부터인 것은 가방과 맞춘 것이고 원본의 대기 시간은 미확인이다.
- 스킬이나 가방 아이템의 이름이 떠 있을 때 빈 퀵슬롯을 누르면 그 자리에 등록한다. 원본 근거: Tutorial_Scene_65·74·81·84 "아이템이나 스킬을 선택한 상태에서 비어있는 퀵 슬롯을 터치하면, 바로 사용할 수 있도록 퀵 슬롯 지정 됩니다." 이름이 떠 있는 동안(3초)과 창이 열려 있을 때로 줄인 것은 전투 중 오등록을 막으려는 TWILIGHT 규칙이다.
- 스킬 길게 눌러 끌기의 손가락 흔들림 허용(`scripts/ui/pointer_transfer.gd`). 규칙: 누른 곳에서 10 이내에 머문 채 0.30초가 지나고, 그때 손가락이 더 멀어지지 않고 있으면(최근 0.1초) 스킬을 집는다. 그 전에 10을 넘거나 계속 멀어지는 손가락은 목록 스크롤이다. 하나의 동작이 둘 다가 될 수는 없다.
  - 원본 값: ConstantData 1001 `LongPressMoveThreshold` = 10. 단위는 표에 없어 미확인이다. 원본 화면 설계(1200×675)의 점으로 읽으면 이 게임의 입력 단위(1280×720 기준 뷰포트 단위)로 10.7이고, 목록 스크롤 시작 거리(`TOUCH_SCROLL_DISTANCE` 10, 같은 단위)를 넘지 않게 10으로 막았다. 화면 픽셀로 읽으면 2000×897(배율 1.246)에서 8.0이라 역시 10 안이다. 전에는 근거 없는 3이어서 4 이상 밀린 채 멈춘 손가락은 스킬을 집지 못했다.
  - 화면 밀도(dpi)로 나누지 않는다. 원본 값이 있고, 밀도로 계산한 다른 기준은 휴대전화에서 모두 10을 넘어 결과가 같다: Cocos2d-x `ui::ScrollView`의 자식 터치 취소 거리 7/160인치(v3 소스의 MOVE_INCH, 3.0과 3.6은 5점), Android 터치 슬롭 8dp(GestureDetector는 길게 누르는 중 이 거리를 넘으면 취소). 배율 1.246에서 7/160인치는 약 285dpi, 8dp는 약 249dpi부터 10을 넘는다. 예로 440dpi이면 15.5와 17.7이다(시험 기기의 실제 dpi는 미확인). dpi를 쓰면 저밀도 PC 화면(96dpi, 배율 1)에서만 4.2로 줄어 같은 결함이 되돌아온다.
  - 원본 ConstantData 52784 `ScrollMoveInchNumerator` = 49는 이름으로 보아 인치 기준 스크롤 거리의 분자로 보이나 쓰임과 분모는 미확인이라 쓰지 않았다. `HoldLongPressTriggerTime` 50과 `ChargeLongPressTriggerTime` 200도 어디에 쓰는지 미확인이다. 0.30초는 기존 값 그대로이다.
  - Godot ScrollContainer의 기본 deadzone은 0이고, 이 게임의 자체 목록은 8을 쓴다. 원본 스킬 창은 ScrollContainer가 아니어서 관계없다.
  - TWILIGHT 근사 · "멀어지지 않는 0.1초": 원본에 있는지 미확인이다. 거리만 보면 초속 33보다 느린 스크롤이 0.30초에 스킬로 집힌다. 0.1초는 Android가 탭과 스크롤을 가르는 TAP_TIMEOUT 100ms이다. 1 이하의 멀어짐은 떨림으로 본다. 그래서 초속 10보다 느리게 움직이는 손가락은 멈춘 것으로 친다.
  - 화면이 멈춘 동안은 손가락을 볼 수 없다. 누른 자리(3 이내)에서 마지막으로 보인 손가락이 0.1초 넘게 멈춘 프레임을 지나며 0.30초 넘게 제자리였을 때만 그 시간을 기다린 것으로 치고, 이미 멀어지던 손가락은 치지 않는다. 보통 프레임에서는 손가락이 마지막으로 보인 때까지만 센다. 0.22~0.3초 쉬고 넘기는 손가락이 도착에 걸린 한 프레임 때문에 스킬로 집히지 않게 하려는 것이다. 누른 직후부터 0.30초 넘게 멈춘 화면에서 한 빠른 스크롤은 길게 누르기와 구별할 수 없다(입력에 시각이 없음). 전과 같이 길게 누르기로 치며, 목록 안에서 놓으면 아무 일도 없다.
  - 출처: https://github.com/cocos2d/cocos2d-x/blob/v3/cocos/ui/UIScrollView.cpp · https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/view/ViewConfiguration.java · https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/view/GestureDetector.java · https://github.com/godotengine/godot/blob/4.7/scene/gui/scroll_container.cpp . 원본 클라이언트의 Cocos 판과 실제 길게 누르기 코드는 미확인이다.
- 수호성 사용 스킬은 자동 사용을 받지 않는다. 원본 SpellClass 여섯 행(57601·57611·57621·79203·79213·79223)이 모두 IsAuto=false이다.
- 긴 설명은 원본 ListView_BasicInfo(터치·잘라내기 켜짐) 안에서 스크롤한다.
- TWILIGHT 근사(근거 약함) · 안 배운 스킬의 "획득처 / 마법 상인"과 "조건" 줄: 원본 상세에 이런 줄이 있는지 미확인이다. "획득처"·"마법 상인"은 원문에 있는 말이고, "조건"은 자체 제목이다. 획득처 줄은 TWILIGHT에서 책을 파는 곳이고, 원문 안의 [획득처 : …]는 원본의 획득처이다.
- 소환 스킬(배운 뒤)은 상세와 함께 원본 소환 버튼을 띄운다: 공격 → attack, 방어 → guard, 휴식 → stay, 해제 → dismiss. 네 명령의 뜻은 서먼 가디언의 원본 설명문(SpellClass 38021)에 적혀 있다.
- TWILIGHT 근사(근거 약함) · 따라오기: 원본에 없는 다섯 번째 버튼이다. 기존 명령을 없애지 않으려고 원본 버튼을 한 번 더 썼다. 현재 명령의 고리 표시와 쓸 수 없는 버튼의 덮개, 상세 옆에 함께 띄우는 것도 원본에서 확인하지 못했다.

## 스킬 카드 합성 확률 창 (Common_Compose, 2026-12-22)

스킬 카드 창 합성 탭의 "합성 확률" 버튼은 한 줄 메시지 대신 원본 창을 스킬 카드 창 위에 연다. 코드는 `scripts/ui/original_ui/source_main_compose_probability_window.gd`, 장면은 설치된 `ui_icons/complete_pack/original_ui.json`에서 위치와 해시로 읽고(`source_selected_scene_records.gd`), 그림과 글꼴은 메인 UI 팩의 것을 쓴다. 휴대폰용 게임 팩에는 이 세 장면의 .csb 파일이 없으므로(2026-12-22 시드 세션 확인) .csb 파일을 찾지 않는다.

원본에서 확인한 것
- 장면 UI/CommonUi/Common_Compose.csb와 줄 장면 Common_List_Compose_Title.csb, Common_List_Compose_Info.csb. 배치·그림·글자 크기·글자색(카드 이름과 등급은 아래 참고)·목록 크기(342×305)는 장면 그대로다. 메인 UI 팩(ui52)에는 없고 전체 UI 목록에만 있다.
- 글: UITextData_Korean 49984 "합성 성공 확률은 {0}%입니다.", 53924 "합성 확률", 57213 "합성 성공 확률", 54064 "등급 합성". 아래 안내 문장은 UIStaticTextData_Korean의 COMMON_COMPOSE\ND_NOTICE\LABEL 행("여섯째 자리")을 쓴다. CSB 글자는 "여섯째자리"로 띄어쓰기만 다르다.
- 성공 확률: BuffCardRuleMergeView 덱 41. 일반 → 영웅 1%, 영웅 → 전설 12%, 전설 → 신화 11%. 합성 시도 보상이 없어(RewardFailPoint 0) Nd_TryInfo는 띄우지 않는다.
- 카드별 확률 표시는 장면의 자리 표시 "00.00000%"와 같은 소수 다섯 자리다.

원본이 아닌 것 · 미확인
- 이 버튼이 바로 이 장면을 여는지는 이름과 글로 추정했다. 클라이언트 코드가 없어 미확인이다.
- 카드별 확률은 이 게임의 실제 추첨 그대로다: 먼저 성공을 굴리고, 성공하면 목표 등급 후보 중 하나를 균등하게 뽑는다(`skill_card523.merge_execute`). 후보가 n장이면 한 장은 100/n %이고 합은 100%다. 후보는 현재 직업이 배울 수 있는 카드이고 `skill_card_extra523`의 추가 카드도 들어간다. 원본 서버의 후보와 가중치는 미확인이다. 반올림 때문에 화면의 숫자를 더하면 끝자리가 조금 다를 수 있다(예: 16.66667% × 6).
- 카드별 확률은 "성공했을 때"의 몫이다. 안내 문장의 "개별 확률의 합은 100%"에 맞춘 해석이며 원본의 계산은 미확인이다.
- 제목 줄의 등급은 재료 등급이다("[일반] 등급 합성" 아래에 영웅 카드). 대괄호는 장면의 "[등급]"을 따랐다. 결과 등급을 적는지, 대괄호를 남기는지는 미확인이다. 비슷한 행 51128 "{0} 등급 합성"은 쓰지 않는다.
- 카드 순서는 합성 후보 목록의 순서(BuffCard ID)이다. 원본의 순서는 미확인이다. 카드 이름과 등급 글자의 등급 색은 다른 카드 화면과 같은 규칙(TWILIGHT 근사)이다.
- 재료를 등록하지 않아도, 가진 카드가 없어도 왼쪽에서 고른 등급으로 연다. 합성 탭에는 늘 고른 등급이 있고 성공 확률과 후보는 등급만으로 정해지기 때문이다.
- 확정 합성은 전처럼 "확정 합성 (일반 414장 → 영웅 1장, 100%)" 한 줄이다. 원본에서 이보다 맞는 화면이나 글을 찾지 못했다.
- 이 장면이 없는 팩이거나 받을 수 있는 후보가 없으면 전처럼 49984 문장 한 줄을 보여 준다.
- 닫 기와 뒤로 가기 키는 이 창만 닫고, 열린 동안 뒤의 창은 눌리지 않는다. 창을 열어도 견적 토큰·비용·저장·난수는 그대로다. 장면의 Fx_Popup 두 노드는 파일 이름이 비어 있어 띄우지 않는다.
- 지금 직업별 후보는 영웅 5~7장, 전설 4~6장, 신화 1~2장이라 목록은 스크롤 없이 다 보인다. 길어지면 원본 ListView 안에서 스크롤한다.

## 카드 합성 확률 창 (변신 · 마법인형 · 성물, 2026-12-22)

카드 합성 창(Change_DetailView_Mix)의 "합성 확률" 버튼은 자체 문장 대신 위와 같은 원본 창(Common_Compose)을 연다. 스킬 카드와 같은 코드 `scripts/ui/original_ui/source_main_compose_probability_window.gd`를 쓰고, 휴대폰에 없는 .csb 세 파일은 여기서도 찾지 않는다.

원본에서 확인한 것
- 장면의 두 절반 Nd_Info(합성 확률)와 Nd_TryInfo(합성 시도 보상 확률)는 둘 다 (0, 0)에 있고 제목이 같은 자리(-142, 235)에 겹친다. 배경은 385×538 하나, 닫 기 버튼도 가운데 하나뿐이다. 그래서 나란히 두지 않고 한 번에 하나만 보여 준다. 목록 크기는 342×305와 342×365이다.
- 성공 확률은 이 게임이 굴리는 값(FUSION_WEIGHTS)이고 원본 BuffCardRuleMergeView 덱 1 / 2 / 98의 SuccessProbability와 같다: 일반 35, 고급 17, 희귀 12, 영웅 11, 전설 11, 신화 100%.
- 합성 시도 보상의 후보와 확률은 원본 표의 것이다: BuffCardRuleMergeView의 FailRewardPurchaseID에 이어진 GotChaEntityView의 카드와 Probability(합 1,000,000). 실제로 보상을 받을 때 쓰는 `source_fusion_points523.reward`를 그대로 읽는다. 후보는 희귀 / 영웅 / 전설 순서로 변신 24 / 30 / 1장, 마법인형 10 / 16 / 1장, 성물 10 / 13 / 1장이다.
- 보상 제목 줄 "[영웅] 등급 합성 시도 보상"은 받는 카드의 등급을 적는다. 원본 도움말(UIStaticTextData CHANGE_POPUP_HELPBOX)이 "희귀4장 합성 실패 시, 영웅 등급의 합성 시도 보상 횟수 1회 증가"라고 쓰기 때문이다.

이 게임의 실제 추첨
- 성공하면 목표 등급 카드 중 하나를 균등하게 뽑는다. 목록은 `fuse()`가 뽑는 바로 그 목록(`card_draw_fusion.pools`)을 읽는다. 추첨 코드는 바꾸지 않았고, 모든 종류·등급에서 실제 `fuse()` 결과와 목록이 같은지 시험한다. (2026-12-24부터 `card_fusion523.fusion_pools`: 원본 IsMergeOut 카드만.) 한 장의 몫은 100/n %이다. 원본에서 합성으로 나오지 않는 카드(IsNoMergeOut)는 목록에 없고, 재료로는 쓸 수 있다. 보유·잠금은 결과에 영향이 없다.
- 카드 수(재료 일반 / 고급 / 희귀 / 영웅 / 전설 / 신화): 변신 37 / 70 / 40 / 31 / 1 / 1, 마법인형 21 / 15 / 16 / 23 / 1 / 1, 성물 20 / 11 / 10 / 13 / 1 / 1.
- 목록은 보이는 줄만 만든다(제목 45, 카드 25 높이 그대로).

원본이 아닌 것 · 미확인
- "합성 확률" 버튼이 이 장면을 여는지, 보상 절반을 무엇이 여는지는 클라이언트 코드가 없어 미확인이다. 장면에는 두 절반을 바꾸는 버튼이 없다. 보상 절반은 창 아래 "합성 시도 보상" 옆 ? 버튼으로 연다(TWILIGHT 근사). 선택한 등급과 상관없이 희귀 · 영웅 · 전설 합성의 보상을 한 목록에 차례로 보여 준다. 확인할 수 없는 보상은 빼고, 하나도 없으면 전처럼 도움말 한 줄이 나온다.
- 원본에서 ? 버튼은 도움말 창(Change_Popup_HelpBox)을 열 것으로 보인다(미확인). 그 글은 "보상을 수령해야만 추가 합성이 가능"하다고 하는데 이 게임은 점수를 이월하므로 맞지 않고, 카드 목록도 고정된 글이라 쓰지 않았다.
- 원본 서버의 성공 후보와 가중치는 미확인이다. 합성 확률 제목 줄의 등급(재료 등급)·대괄호·카드 순서·등급 색은 스킬 카드와 같은 근사이다.
- 유일은 합성이 없다. 버튼을 누르면 UITextData 49708 "해당 등급은 합성할 수 없습니다."가 나온다.
- 빨간 안내 문장(y -274)은 뒤 창의 실패 점수 게이지(y -278)와 겹쳐 보인다. 두 장면의 원래 자리가 그렇고 원본이 어떻게 처리하는지는 미확인이다. 글을 읽을 수 있게 창이 열린 동안만 게이지를 숨긴다(TWILIGHT 근사).
- 장면이나 표가 없으면 전의 문장을 보여 준다.

카드 합성 창의 문장
- 바꾼 것: 유일 안내(Label_Tip02) → UITextData 49708. 자동 등록할 카드가 없을 때 → 21243 "자동 등록할 카드가 없습니다.". 재료 없이 합 성을 누를 때 → 이 창의 UIStaticTextData 행 CHANGE_DETAILVIEW_MIX\ND_CARD_CHANGE\ND_CARDMIX\ND_CARD\LABEL_MESSAGE "카드 등록 시 합성을 할 수 있습니다.". 재료가 모자랄 때 → UIErrorTextData 30078 "합성에 필요한 재료가 부족합니다."(스킬 카드 합성과 같은 행. 원본이 이 창에서 쓰는지는 미확인).
- 일부만 바꾼 것: Label_Tip은 이 창의 원본 행 ND_CARDMIX\LABEL_TIP "왼쪽 카드를 선택해 주세요."를 쓰되, 여기서는 목록이 오른쪽에 있어 "오른쪽"으로 적는다. 전의 긴 문장은 옆 글과 겹쳤다. 유일을 고르면 숨긴다.
- 원래 원본 꼴인 것: "고급 ~ 희귀 1장 획득 가능!"(LABEL_TIP02), "고급 카드 3장 추가"(NODE_CONDITION\LABEL_DUMMY).
- 남긴 자체 문장: 확정 합성 안내(원본 BuffCardRuleFixedMergeView의 덱 1 · 2 행은 IsUse가 거짓이고 덱 98 행은 없다. 이를 알리는 원본 문장은 찾지 못했다), 보상 자료가 없을 때의 ? 도움말 두 문장, 확률 장면이나 후보 자료가 없을 때의 성공률 문장.

## 카드 뽑기 결과의 자동 사용 (BM_Gacha Nd_Option)

- 원본 노드와 글: Nd_Auto(자동 사용), Nd_Auto_Option(영웅 등급 이상 획득 시 중지), Btn_Auto, Btn_Auto_Stop. 도움말 `HelpPopup_BMShop_Option`은 잔여 소지 수량이 0이 될 때까지 사용, 중지 버튼, 영웅 등급 이상 카드에서 종료, 뽑기팩 사용을 끝내면 체크 해제를 적는다. 네 규칙을 그대로 따른다.
- 한 팩씩 쓰는 일은 재사용 단추와 같은 처리(`_retry`)라 소모, 추첨, 저장은 그대로다.
- TWILIGHT 근사: 체크하면 재사용 단추 자리가 자동 사용 단추가 되고 누르면 시작한다. 카드를 연 뒤 다음 팩까지의 쉬는 시간(약 1초)도 근사다.

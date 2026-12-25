# 오림의 흔적(OrimsTrail) 523 — 연결 범위와 표에 없는 규칙

기준: 원본 523 정의 ZIP(`source.zip`, sha256 `d5192c3c…4f1832`)의 `OrimsTrail*` 26개 표 +
`UIOrimsTrailCharacter`/`UIOrimsTrailStage` 2개 표(합 28개). 오프라인 1인 플레이.
코드: `scripts/orim523/orim523.gd`(표 모델), `scripts/orim523/orim523_run.gd`(진행 규칙),
`scripts/orim523/orim523_hud.gd`(진행 화면을 부르는 곳, 원본 UI 팩이 없을 때의 패널), `scripts/dungeons/dungeon_play_service.gd`(실행·저장),
`scripts/maps/current523_aden_play_controller.gd`(`enter_source_land`).

## 1인 콘텐츠 여부

- 오림의 흔적 10개 Land(48752~48842, AssetPath `13459/`~`13468/`)는 모두 `Land.IdealNumberOfPlayer = 1`.
  → **파티던전이 아니라 1인 콘텐츠**로 판단해 연결했다.
- UI 추가 팩의 `Mission_Popup_Party_Orim.csb`, `CutScene_Dungeon_Party_Orim_{Experiment,Followers,Trap}.csb`는
  별도의 "파티 오림" 던전이다. 사용자 결정(파티던전 제외)에 따라 **연결하지 않았다**.

## 표별 행 수와 연결 상태

| 표 | 행 | 연결 |
| --- | ---: | --- |
| OrimsTrailStage | 20 | 일반 10 + 하드 10. TeleportTerritoryID → Territories → Land로 **원본 지도 입장**, TimeLimit 420초 |
| UIOrimsTrailStage | 11 | StageIndex별 이름·이야기·장 배경(`StageBgAssetID`)(0번 "테스트" 행은 Stage가 없어 미사용) |
| OrimsTrailCharacter | 6 | 영웅 HP(250~450)·시작 스킬 적용. 4명은 직접 선택, 히든 카드는 6명 중 추첨(사용자 결정 2026-12-24) |
| UIOrimsTrailCharacter | 5 | 영웅 선택 카드 5행: 이름·색(`ColorID` → ColorTable)·그림(`CharacterImageAssetID`)·스킬 그림(`IconID`)·효과 글·시작 스킬(`SkillInfoDescID`)·이야기. 43번 "히든 캐릭터" 행은 추첨 카드이며 히든 카드로 쓴다 |
| OrimsTrailExperience | 198 | 일반 99 + 하드 99 레벨 누적 경험치 |
| OrimsTrailSpellGroup | 48 | 스킬 그룹 이름·설명 |
| OrimsTrailSpellClass | 288 | 48그룹 × Lv0~5, 유형(Attack/Utility/Synergy), IsHidden, NameColorID(카드 이름 색) |
| OrimsTrailSpellType / SpellMaxCount | 3 / 3 | 유형별 보유 한도 Attack 5 · Utility 3 · Synergy 1 |
| OrimsTrailMultipleSpellCastGroupEntity | 729 | 스킬 레벨별 시전 묶음(Order) → 원본 SpellClass 373종 |
| OrimsTrailSynergySpellCombination(+Requirement) | 7 (+28) | 4개 그룹 보유 시 시너지 스킬 카드 제시 |
| OrimsTrailSynergySpellCombinationReward | 7 | 시너지별 최초 1회 원본 보상 상자 지급(사용자 결정) |
| OrimsTrailRerollCurrencyCost | 10 | 스킬 카드 다시 고르기 1~5회 10, 6~10회 20 |
| OrimsTrailBuff | 4 | 준비 강화 비용(아데나 20만/30만/50만, 다이아 20) + BuffClass 원본 보너스(이동·공격속도 25/25/10%) |
| OrimsTrailNpc / NpcType | 244 / 8 | 역할(Monster/MiddleBoss/Boss/HealingSphere/PointBox/OpalBox/Last*) + NpcClass HP·MP·AC·MR·Exp, NpcAttack 243종 |
| OrimsTrailSpawn | 2110 | 초 단위 웨이브, NpcClassID/NpcGroupID(그룹 140개), Count, TerritoriesID(20행) |
| OrimsTrailReward | 80 | 클리어 보상 → **원본 523 아이템으로 지급** |
| OrimsTrailBossKillRewardSection | 60 | 보스 처치 때 남은 시간 구간별 행운 보상 개수 |
| OrimsTrailCareReward | 60 | 구간별 케어 보상(SectionID가 위 보스 처치 구간을 가리킨다 → 보스 처치 때만) |
| OrimsTrailLuckyReward | 140 | 가중치 행운 보상(합 390) |
| OrimsTrailConstant | 20 | 표시만(유형 이름 없음, 아래) |
| OrimsTrailSeason | 1 | 2026-09-09 KR 시즌 — 기존 "종료 시즌 로컬 반복" 결정 유지 |
| OrimsTrailMessage / MessageType / StageMessage | 872 / 54 / 886 | **미연결**(아래) |
| OrimsTrailExpSound | 20 | 사운드 — 사용자 결정으로 범위 밖 |

실제 팩(Main, `--source523-pack`)에서 읽은 수: 스테이지 20, 영웅 6, 스킬 그룹 48, 스킬 레벨 288,
시전 묶음 288, 원본 SpellClass 373, 시너지 7, NPC 244(공격 243), NPC 그룹 140, 레벨 99+99,
다시 고르기 10, 준비 강화 4.

## 연결한 규칙(표 값 그대로)

- 입장: 스테이지의 원본 Land로 이동(Territory 상자 안 첫 통행 가능 셀). Land 속성 `MinLevel 80` 확인.
  `NoTeleport`·`TurnOffAutoForTeleport`·`NoPurplePushOnDie`·`NpcBuff`는 Land 안 규칙이라 입장을 막지 않는다.
  끝나면(클리어·실패·포기) 출발 지점으로 돌아온다.
- 원본 지도에서 출발할 때는 도착 좌표·귀환 지점·오림 진행 기록·입장료를 같은 저장에서 확정한다. 지도 준비 또는 저장이
  거절되면 도전 횟수와 입장료를 유지하고 창을 열어 둔다. 저장 결과가 불확실하면 다시 불러올 때까지 재입장을 중지한다.
  전수 대조표 #697의 일반 첫 장은 `OrimsTrailStage` #2 → `Territories` #224812 → `Land` #48752(`13459/`)다.
  검증용 `tests/orim_source_entry_main_test.gd`는 원본 UI46 버튼과 523 정의, Main 저장을 사용하며 지도 도착 결과를 제어한다.
- 영웅: 선택한 영웅의 HP가 오림 HP. 오림 몬스터의 NpcAttack 주사위 피해(일반 10, 준보스 30, 보스 45)에 그 Land의
  NpcBuff 피해를 더해 플레이어가 아니라 영웅 HP를 깎고, 0이 되면 실패. 사냥터용 2배·보스 HP 절반 규칙은 적용하지 않는다.
- 경험치: 처치한 NpcClass.Exp(오림 NPC 대부분 100) × (1 + 보유 `ExperienceAdditionPercent`) → OrimsTrailExperience 레벨.
- 스킬 카드: 레벨업마다 후보 = 보유 스킬(최고 레벨 미만) + 새 스킬(유형 한도 미만, Lv0 IsHidden 제외)
  + 요구 그룹을 모두 보유한 시너지. 고르면 해당 그룹 레벨 +1.
  효과가 없는 스킬(고스트 바디)은 후보에서 뺀다(`orim523_run.works`).
- 자동 시전: 보유 스킬마다 시전 묶음 하나. 자세한 것은 아래 "스킬 실행 규칙".
- 지속 효과: `HPPlus`(영웅 최대 HP), `MoveSpeedBonus`/`AttackSpeedBonus`(%), `BossPierceDamageReductionPercent`(보스 피해 %).
  백분율은 `BonusType.UnitID → UIUnit.Denominator(10000)`로 해석.
- 웨이브 배치: `TerritoriesID`가 있는 20행은 원본 Land의 그 Territory 상자 안에 배치.
- 보상: Reward 행의 ItemClassID·Amount·ItemBlessCodeID를 기존 523 아이템 공급자(`patch523_stage_view.stage_one`)로
  원본 아이템 지급. 공급자에 없는 아이템은 이름과 이유를 남기고 **지급하지 않는다**(대체 없음).
- 오림 NPC 외형: NpcClass.Sprite를 523 원본 스프라이트 뱅크에서 그대로 사용(`orim523_actor_view.gd`, 필드 NPC와
  같은 기본 동작 묶음). 팩에 없는 보스 몸 2종은 **같은 보스의 다른 원본 몸으로 대체**한다
  (`BOSS_BODY_ALTERNATES`: 주인 바포메트 23590 → 14316 암흑의 바포메트, 결박된 네크로맨서 23965 → 8470 네크로맨서.
  원본 보스 대사 그림과 생김새를 맞춰 골랐다. 원본 몸이 팩에 들어오면 자동으로 원본을 쓴다).
  걷기·공격·피격 동작이 없는 상자·회복 구슬·마지막 상자(43종)는 필드 몸과 같은 방법으로 가진 동작만 써서 원본 그대로 그린다
  (전에는 몸이 거절되어 필드 몬스터 모습을 빌렸다).
- 오림의 증표(226862): 기존 523 아이템 공급자가 "비장비 물리 수량·소비 소유자 연결 대기"로 거절한다.
  이 한 품목만 기존 던전 대응 아이템 `TWILIGHT · 오림의 증표`로 받는다(원본 소유자가 생기면 원본으로 바뀜).
- 저장: 영웅 HP·레벨·경험치·보유 스킬·제시 카드가 `source_dungeon_play.active.orim`에 저장되고 다시 불러온다.
  처치 기록은 10초 묶음 저장(사용자 결정), 보스·종료·보상은 즉시 저장.

## 진행 규칙 (2026-12-23~24, 원본 표·도움말 그림 기준)

- **시계**: 도착이 저장되고 이동 화면이 걷힌 뒤 시작한다. 플레이한 시간만 센다. 느린 프레임은 엔진이 실제로 움직인
  만큼(물리 단계 상한)만 세고, 일시정지·백그라운드·지도 이동 화면·게임 종료는 세지 않는다. 저장 키 `started`·`last`·`duration`은
  그대로이고(`started`를 멈춘 만큼 뒤로 민다) 선택 키 `active.played`(초)를 더했다. 이 키가 없는 옛 저장은 마지막으로 나온
  웨이브의 `Second`부터 이어 간다. 카드를 고르는 동안 멈출지는 표에 없어 멈추지 않는다(`ORIM_CARD_STOPS_CLOCK` 하나로 바꾼다).
- **몬스터 이동**: `NpcClass` 몸의 걷기 동작 시간(뱅크 action-0, 16틱/24 = 1칸 0.667초 → 1.5칸/초) × `NpcAttribute` 692 →
  BuffClass `MoveSpeedBonus`/`MoveSpeedDecrease`(박쥐 +300%, 돌진 +50%, 보스 +45%, 저속 −25% …). 칸은 화면 px가 아니라
  원본 칸(체비쇼프)이다. 영웅은 원본 걷기 2.25칸/초 × 오림 보너스만 받고 캐릭터의 장비·버프 속도는 빠진다.
- **몬스터 공격**: 사거리 `NpcAttack.Range` 1칸, 간격은 공격 동작 시간(17틱/24 = 0.708초). 추적 포기·귀환·격노 없음.
- **Land NpcBuff**: 부여된 행(LandAttribute 504 → 73001~73081)의 `MeleeDamage`를 그대로 더한다: 2장부터 +1,1,2,2,3,3,4,4,5.
  버프 이름은 '1. 게렝의 집'부터라 원본 안에서 한 장 어긋난다. 이름이 아니라 부여된 행을 따른다.
- **회복 구슬** 80642: `NpcAttribute` 31 → SpellClass 76512 '회복 구슬 힐' `SpellDamageBase` 100. 다가가면 회복하고 사라진다.
  자동 시전은 구슬을 치지 않는다.
- **오팔 상자**: `NpcAttribute` 702 = 2 → 레벨 +2(카드 두 번). 아래 표 18.
- **결과**: 최종 보스 처치 = 즉시 클리어(도움말 그림 '최종 보스 처치 시 즉시 클리어!') + 클리어·케어·행운 보상.
  420초 생존 = 클리어 보상만(SeasonDungeon #18 목표 '제한 시간 동안 생존하기'). 사망·이탈 = 실패, 보상 없음.
  실패한 도전은 귀환한 뒤 닫힌다. 출발 지점이 거절되면 한 번만 마을로 보내고(TWILIGHT 근사: 원본은 서버가 귀환 위치를 정함),
  마을도 거절되면 그 자리에서 도전을 닫는다. 매초 다시 시도하지 않는다. 저장된 자체 설정 `care`·`live_limit`·`heal_percent`는 남아 있지만 영웅 진행에는 쓰지 않는다.
- **캐릭터**: 원본은 모든 능력치가 초기화되고 자동 마법만 적을 잡는다. 진행 중에는 캐릭터의 공격·기술·AUTO가 동작하지 않고,
  오림 개체는 `take_hero_damage`(자동 마법)로만 다친다. 캐릭터 HP는 줄지 않는다.
- 9·10장 증표 상자(Territories 225832·225852)는 `LandID`가 8장(48822)으로 적혀 있지만 좌표는 그 장의 시작 위치 옆이다. 좌표를 따른다.

### TWILIGHT 근사 상수 (`dungeon_play_service.gd`)

| 상수 | 값 | 이유 |
| --- | --- | --- |
| `ORIM_LIVE_CAP` | 30 | 원본 계획은 420초까지 1,255마리이고 동시 제한이 적혀 있지 않다. 측정값은 아래. 상자·구슬·준보스·보스는 자리를 기다리지 않는다 |
| `ORIM_WAVE_STALE` | 20초 | 자리가 없어 밀린 웨이브를 버려 몬스터 종류가 원본 시간표를 따르게 한다 |
| `ORIM_RING_CELLS` | 화면 밖 1~3칸 | `RelativeShapeID` 표가 없다. 화면 가장자리 바로 밖의 걸을 수 있는 곳, 없으면 안쪽 |
| `ORIM_CELL_ROUNDING` | 0.5칸 | 원본은 칸 단위로 서고 여기서는 칸 사이에도 선다. 거리는 가장 가까운 칸으로 반올림 |
| `ORIM_STRANDED_SECONDS` | 4초 | 다른 몸에 밀려 길이 없는 칸에 선 몬스터가 자리만 차지하지 않게 가장자리에서 다시 나온다. 스턴·수면·빙결·홀드로 멈춘 동안은 세지 않아 그 자리에 남는다 |
| 구슬 접근 거리 | 2칸 | `NpcAttribute` 43 = 2를 거리로 읽었다. 속성 이름 표가 없다 |
| 마지막 구슬 95441 | 100 | 주문 연결이 없어 일반 구슬과 같은 양 |

측정(헤드리스, 4코어 PC, 다른 작업이 함께 도는 중, 원본 SP2 몸, 물리 1단계당 전체 스크립트 시간): 살아 있는 개체 0 → 0.4ms,
16 → 5.8ms, 30 → 11.1ms, 45 → 13.9ms. 개체 하나 약 0.3ms(몸 그리기 0.15~0.2, 판단 0.06~0.09)이고 생성 한 번 약 5ms라
한 단계(0.1초)에 하나씩만 만든다. 휴대폰 실측은 하지 못했다. 45는 60Hz 한 프레임(16.7ms)을 거의 다 쓰므로 30으로 정했다.
죽은 일반 몬스터의 기록은 저장 때 지운다(1,000건이면 저장 검사 36ms, 30건이면 4.7ms).

## 스킬 실행 규칙 (2026-12-24)

파일: `orim523_skill_rules.gd`(원본 행 → 값, 근사값 전부), `orim523_cast.gd`(실행), `orim523_summon.gd`(소환수),
`orim523_effects.gd`(그림).
48그룹 288레벨 가운데 **고스트 바디 6레벨만 빠진다**. 원본 효과는 "충돌을 무시"(`IgnoreMoveOccupy`)와 피격 경직 무시인데, 이 게임의
오림에서는 영웅이 몬스터에 막히지도 피격 경직을 받지도 않아 카드가 아무것도 바꾸지 못한다. 몸이 길을 막는 원본 규칙을 넣으면 그때 되살린다.

- **시전 묶음**: 위 표 8번. 재시전 주기 = 첫 주문 CastDelay × (1 − 쿨타임 감소). 이계의 마왕은 30초(Lv5는 30분, 한 판에 한 번)마다,
  아마겟돈은 9~4초마다 시작한다. 공격으로 시작하는 묶음은 닿는 적이 있어야 시작하고, 버프·소환·장판·오라는 적이 없어도 시작한다.
- **모양**: 자신 둘레는 `TargetAreaRadius`(대재앙 10칸). 관통은 CastRange까지, `BackwardPathCount`가 있으면 대상 뒤 그 칸수까지.
  연쇄는 맞은 적에서 `ChainReactionRange` 안의 다음 적으로 `ChainReactionCount`번(소환 화살의 Scattering은 첫 대상에서 퍼짐).
- **장판**: 깔린 자리에 남아 `SpellPlateInterval`마다 그 위의 적을 친다(파이어 월 4초 동안 0.2초마다 40. 카드 글 "지속적으로 피해").
  디버프는 `SpellPlateDebuffEveryTime`이 있을 때만 매번, 없으면 적마다 한 번.
- **디버프**: 확률 `SpellHitProbabilityBase`(최대 `…Max`) − `NpcSpecialResistance`, 시간 `SpellDebuffMin/MaxDuration`. 이동과 공격을 모두 막는 버프
  (빙결·홀드·수면·스턴)는 `apply_stun`(홀드 저항이면 `apply_hold`도), 이동만 막으면 `apply_hold`, `MoveSpeedDecrease`는 `apply_slow`,
  독·화상은 `apply_poison`. 보스·준보스는 원본 저항 1000%라 스턴·홀드·빙결·수면에 걸리지 않는다. 판타즘의 수면은 맞으면 깬다(`IsEraseOnAttacked`).
- **영웅**: 무적, `DamageReduction`(먼저) 뒤 `DamageReductionPercent`, 회복, 흡혈(실제 깎은 HP의 %), 헬 사이드의 처치당 HP 1.
  피격 발동(`InvokeOption` 2): 확률은 버프 행, 재발동은 그 주문의 CastDelay, `Param2` 최소 대미지, `Param4` 빗나가도 발동.
  올마이티의 카운터 배리어(11)는 증폭율이 0이라 그림뿐이다. 대시의 +150%는 2초이고, 피해 5 감소(버프 83201)는
  `IsEraseOnAttacked`라 처음 맞는 한 대에만 듣고 지워진다(맞지 않아도 2초 뒤 끝난다). 어비스의 감속은 적에게만 걸린다.
- **소환**: 근거리·원거리·마법·공허·기르타스·골렘 모두 자기 NpcAttack 행과 주문, `NpcAttribute` 692 속도로 싸운다. 적은 소환수를 공격하지 않는다.
  끝날 때 `NpcAttribute` 31의 주문(골렘 자폭, 기르타스 파이어 스톰)을 쓴다.
- **저장**: 묶음·버프·장판·소환은 메모리에만 있다. 불러오면 처음부터 다시 시작한다. 카드를 고르는 동안 모두 멈추고, 판이 끝나면 모두 사라진다.
- **새로고침**: 히든 스킬(토탈 리커버리·바다의 분노·슬로우 오라)은 새로고침 카드에서만 나온다. 배운 뒤의 레벨은 보통 카드로 나온다.
  시너지는 새로고침에 나오지 않는다(공식 안내). 확률 창은 `orim523_run.card_chances()`로 레벨업·새로고침 두 경우를 나눠 보여 준다.
- **그림**: `orim523_effects.gd`. 스킬 행의 `EffectSpriteID`·`EffectExplosionSpriteID`·`CasterEffectSpriteID`·`SuccessEffectSpriteID`를 기존 이펙트
  재생기로 그린다. `SpellEffectTypeID` 1·11은 날아가서 터지고, 64는 관통선을 따라가고, 21·31은 대상이나 시전자 자리에서 나온다.
  빙결·수면·스턴·감속·화상과 영웅의 배리어·오라는 버프의 `StatusEffectID`(StatusEffectAttr 8·48) 그림이 상태가 끝날 때까지 몸에 붙는다.
  같은 그림은 한 칸에 한 프레임 한 번, `EffectObjectRestrictDelay`가 있으면 그 시간 안에 다시 나오지 않는다. 그림은 판정을 바꾸지 않는다.
  시험 표시(`TestSpell`) 행은 오림 시전 묶음에 들어 있는 것만 그린다(파이어 월·라이트닝·아마겟돈).
  카드 창이 열리면 날아가던 것과 터지던 것은 끝나고, 장판·상태·소환수는 그 자리에 멈췄다가 이어진다. 판이 끝나면 모두 사라진다.
- **휴대폰**: 조리본에는 이펙트가 모두 `loop = false`로 들어 있어 언제나 그렇게 요청하고, 오래 가는 그림은 끝날 때마다 다시 튼다.
  조리본에 없는 그림은 그냥 그리지 않는다(효과는 그대로). 소환수 몸도 같다. 다른 그림으로 대신하지 않는다.
- **그리지 않는 것**: 치명타 그림(`CriticalEffectSpriteID`: 오림 스킬에는 치명타 공식이 없다), 독의 몸 색(StatusEffectAttr 18·28·38: 뜻을 모른다),
  원본 은행에 없는 26845(페이트 사이클 속박)·26856(올마이티 오라). 2507은 원본부터 빈 그림이다.

### TWILIGHT 근사·추정 상수 (`orim523_skill_rules.gd`)

| 상수 | 값 | 이유 |
| --- | --- | --- |
| `LINE_HALF_CELLS` | 0.75칸 | 관통선·장판의 반폭. 여기서는 몸이 칸 사이에도 선다 |
| `RETRY_MS` | 100ms | 닿는 적이 없을 때 다시 살피는 간격 |
| `MIN_PERIOD_MS`, `COOLDOWN_CAP` | 50ms, 90% | 원본 최소 CastDelay가 50. 쿨타임 감소가 그 아래로 내리지 않는다 |
| `POISON_SECONDS` | 1초 | 독 간격이 원본에 없다. 이 저장소의 기존 규칙(평균 주사위/1초) |
| 디버프 시간·저항 | 최소~최대 균등, 확률에서 저항을 뺌 | 고르는 방법이 원본에 없다 |
| `DASH_MS` | 200ms | 대시 행의 NextSpellDelay(원본). 방향은 움직이는 쪽, 서 있으면 바라보는 쪽 |
| `SUMMON_LIFE_SHARE` | 95% | **결정(추정)**: 한 번에 하나, 교체 없음, 스킬 최고 레벨 CastDelay의 95% 동안 |
| `SUMMON_LIFE_LIMIT_MS` | 420초 | 이계의 마왕은 최고 레벨이 30분이라 Lv0~4는 자기 CastDelay(30초)의 95%. 그대로 두면 지배자가 한 판에 14명까지 쌓인다 |
| `COMPANIONS` | 30행 | `UncontrollableCompanionID` 표가 없다. 이름·레벨 순서로 NpcClass와 1:1(추정) |
| `SUMMON_SETS` | 2981·3011 하나, 2991 둘 | `NpcSummonSet` 표가 없다. Lv4 카드 글 "소환 수량 증가"를 둘로 읽음 |
| `SUMMON_CAP` | 12 | 휴대폰 부하. 넘으면 가장 오래된 소환수가 먼저 사라지고 `summons_over`에 센다 |
| `SUMMON_SIGHT`/`FOLLOW`/`LEASH` | 8/2/11칸 | 소환수가 적을 찾는 거리, 따라오는 거리, 영웅 곁으로 돌아오는 거리 |
| `SUMMON_HIT_SHARE` | 0.5 | 공격 동작의 가운데에서 맞는다. `FixedDelayTime`은 같은 행의 재사용 시간, `Prob`은 가중치로 읽음 |
| `FX_FLYING` | 1, 11, 64 | **추정**: `SpellEffectTypeID`의 이름 표가 없다. 이 값의 행은 볼트·화염구·칼날·라이트닝이다 |
| `FX_STANDING_ACTION` | 3 | **추정**: 상태·장판 그림의 두 동작 0·3은 걷는 몸·선 몸용이다. 선언된 동작이 없을 때 3을 쓴다 |
| `FX_FLIGHT_SPEED` | 900px/초 | 날아가는 속도가 원본에 없다. 이 게임의 보통 마법 투사체 속도. 피해는 시전할 때 바로 들어간다 |
| `FX_WALL_STEP` | 2칸 | 불꽃 하나의 폭이 약 4칸이라 칸마다 놓으면 검고 노란 띠가 된다. 화상 판정은 모든 칸 그대로 |
| `FX_SHOTS`/`FX_SUMMON_SHOTS`/`FX_LOOPS`/`FX_SPARE` | 24/14/20/6 | 휴대폰 부하와 시야. 넘으면 그 그림만 생략하고 `dropped`에 센다. 오래 가는 그림(20)은 영웅의 배리어·오라 > 장판 > 적의 상태 순서로, 자리가 없으면 낮은 쪽의 가장 오래된 것이 비켜 준다 |
| `FX_STEP` | 1/30초 | 원본 프레임은 1/24초 이상이다 |
| 그리는 순서, `FX_BEFORE_PX` | 260×450px | 자신 둘레 범위와 장판은 몸 아래, 나머지는 몸들과 같은 앞뒤 순서. 영웅 앞(좌우 260px, 아래 450px)에 서는 그림은 큰 그림이 닿는 거리라 모든 몸 아래에 그린다. 날아가는 것은 작고 짧아 그대로 둔다. 영웅이 가려지지 않게 한다. 원본의 순서는 모른다 |
| `HIDDEN_CHANCE` | 5% | **결정(추정)**: 새로고침 카드 한 장마다, 그 유형의 빈 칸이 있을 때만 |

측정(헤드리스 PC, 원본 몸, 몬스터 30): 스킬 실행은 프레임당 공격 스킬 다섯 0.05ms, 장판·오라 0.15~0.19ms, 소환수 하나 약 0.2ms(대부분 몸 그리기).
물리 1단계는 8.0~8.9ms로 전(8.2~8.7ms)과 같다. 소환 몸을 처음 만드는 프레임은 40ms까지 걸리고, 그 뒤에는 몸을 다시 쓴다.
스킬 표를 읽는 데 입장할 때 한 번 0.1~0.25초가 더 든다. 휴대폰 실측은 하지 못했다.
그림(조리본, 휴대폰과 같은 경로): 프레임당 다섯 공격 스킬 0.15~0.2ms, 한도 44장이 모두 찼을 때 0.4~0.6ms가 더 든다.
기본 팩에 아직 없는 그림 22장: 상태 176·13128·15873·17806·18953·19594·20641·20642·21731·21769·22073·22229·22586·22721·23327·23354·23459·26842·26939,
장판 27307·27326, 기르타스 주문 26990. 앞의 19장은 조리 도구가 이미 고르고, 뒤의 3장(시험 표시 행이거나 동작이 둘)은 `cook_actors.gd`의 `orim` 항목이 새로 고른다.
같은 자동 조종으로 1장 카스파를 돌린 생존 시간(시드 1~16, 3배속, 프레임 간격 고정, 스킬 규칙을 넣기 전 → 지금): 중앙값 160초 → 247초,
레벨 13 → 14.5. 보스까지 간 판 0 → 4, 보스 처치 0 → 0, 420초 생존 0 → 1.
전(초): 167 232 83 110 103 118 193 206 100 150 152 104 238 189 228 227. 지금: 241 420 340 110 252 297 238 329 136 112 338 298 153 278 187 232.
같은 시드도 돌릴 때마다 다르다(전을 두 번 재면 중앙값 151초와 160초). 멈춘 적이 화면 밖으로 옮겨지던 잘못이 있을 때 잰 값은 243초였다.

## 표에 없는 규칙(만들지 않음 / 자체값으로 표시)

| # | 규칙 | 표에 있는 것 | 없는 것 | 현재 처리 |
| --- | --- | --- | --- | --- |
| 1 | 레벨업 카드 수 | 후보 조건 | 몇 장 보여 주는지 | **자체 3장**(`OFFER_COUNT`) |
| 2 | 카드 선택 중 정지 | — | 표에는 없음. 공식 업데이트 안내가 이 상태를 "일시 정지 상태"라고 적는다 | **원본대로 정지**(`ORIM_CARD_STOPS_CLOCK`): 시간·시전·몬스터·영웅이 멈춘다. 정지 시간을 포함해 30분(`ORIM_OPEN_SECONDS`)이 지나면 실패. 게임을 꺼 둔 시간은 세지 않는다(자체값) |
| 3 | 히든 영웅 | 원본은 "히든 캐릭터" 카드 1장(UIOrimsTrailCharacter 43, DescData 1761993 "[기존4+히든2 캐릭터] 중 정해진 확률로 1인 등장"). 공식 업데이트 안내(2024-03-20)도 같다 | 추첨된 영웅을 보여 주는 시점, 확률(공개된 곳 없음) | **사용자 결정(2026-12-24): 원본대로 영웅 4명 + 히든 카드.** 추첨은 입장할 때 6명 중 1명, 확률은 추정(4번). 진행 중이던 판은 고른 영웅으로 이어진다. 스위치 `orim523_entry.HIDDEN_AS_ONE_CARD` |
| 4 | 영웅 `Probability`(175×4 + 150×2 = 1000) | 값. 3번의 글과 합 1000이 히든 카드의 추첨 확률임을 뒷받침(추론) | — | 히든 카드 추첨에 사용(17.5% ×4, 15% ×2, 추정)(`orim523_entry.hero_of`) |
| 5 | 영웅 `Sp 20`, 스킬 `MPCost`/`SpellMaterialItemAmount` | 값 | SP 소모·회복 규칙 | 미사용(스킬 비용 없음) |
| 6 | 영웅 외형 | `SpriteID`(6종 모두 팩에 있음) | 영웅 동작(액션) 묶음 | **TWILIGHT 근사(2026-11-16)**: 오림 진행 중 영웅 원본 스프라이트를 플레이어 위에 그리고 플레이어 자신의 그림은 숨긴다. 동작은 오림 NPC와 같은 핵심 동작 묶음(ListSprAction 대기 3·걷기 0·공격 1·피격 2·죽음 8)을 쓴다(아래) |
| 7 | 시전 묶음 `TargettingTypeID` | 원시값 5종(2/12/22/32/44, 729행) | 이름 표(TargettingType에 없는 번호) | **추정**(카드 글로 읽음): 12 가장 가까운 적, 2 무작위, 44 보스·준보스, 32 자신. 22는 가장 가까운 적으로 처리(근사). 모양은 SpellClass의 TargettingTypeID(1 자신 둘레, 2 대상, 52 관통) |
| 8 | 시전 묶음 `NextSpellDelay` | 416행 > 0 | 묶음이 주기보다 길 때 | 묶음 하나가 첫 주문의 CastDelay마다 시작하고 Order 순서로 NextSpellDelay만큼 띄워 이어진다. 뒤 항목 자신의 CastDelay는 쓰지 않는다. 앞 묶음이 남아 있어도 다음 묶음은 제때 시작한다(근사) |
| 9 | 피해 공식 | `SpellDamageBase`, 대미지 증가 `InvokeOption` 10 | 명중·방어·치명. 그래서 회피·AC·대미지 리덕션 감소 디버프는 효과가 없다. `IsOverlappedDamageReduction`의 뜻 | 고정 피해(마법) × 대미지 증가 × 보스 피해 |
| 10 | 미적용 보너스 | — | 몬스터에게 뜻이 없는 행(아이템·줍기·텔레포트·회복 금지, 회피, AC), 기르타스 포이즌 플라워의 `MinCastRange` 3과 `IgnoreMoveOccupy`(고스트 바디) | 보관만. 나머지는 "스킬 실행 규칙"대로 적용 |
| 11 | 스킬 연출 | `EffectSpriteID` 등 | 투사체 속도, 그리는 순서, `SpellEffectTypeID` 이름 | 연결함(위 "그림") |
| 12 | 웨이브 배치 모양 | `RelativeShapeID`(2090행, 10종) | RelativeShape 표 없음 | 화면 바로 밖 고리(근사 `ORIM_RING_CELLS`) |
| 13 | `Randomly`(2090행) | 값 | 의미 | 미사용 |
| 14 | `Second > 420` 웨이브 | 220행 | 420초 이후 의미 | 생성하지 않음(기존) |
| 15 | 그룹 웨이브 수 | `NpcGroupID` + `Count`(1080행) | 그룹 크기와 Count의 관계 | 기존 자체 설정 `group_size` |
| 17 | 회복 구슬 | 80642 → SpellClass 76512, 100 | 접근 거리의 뜻(`NpcAttribute` 43 = 2), 마지막 구슬 95441의 주문 | 원본 100, 거리 2칸·마지막 구슬 100은 근사 |
| 18 | 증표/오팔 상자 내용 | `NpcItemDropView`: 오림 NPC 220종이 226862(오림의 증표) 드롭. 오팔 상자 20종 `NpcAttribute` 702 = 2 | 드롭 확률·수량(View 표). 702의 이름(시험용 상자 이름 '(+1짜리)'의 값이 1) | 기존 자체 증표 드롭 유지. 오팔 상자는 **TWILIGHT 근사**로 레벨 +2 |
| 19 | 증표 드롭 강화 버프 72362 | `NpcItemDropProbabilityMultiple 10000`(적용 조건 112/462) | 조건 의미 | 원본 값 미적용(기존 자체 ×1.1) |
| 20 | 시너지 보상 | 7행 → Reward 314131(299361 시너지 스킬 보상 상자) | 지급 시점(최초 1회/매회) | **사용자 결정: 시너지별 최초 1회** |
| 21 | 입장 재화·횟수 | Constant 22=174, 92=10. 버튼의 원본 그림도 아인하사드 + "10". 안내문은 하루 기본 1회 + 추가 1회. UITextData 52052 "도전 횟수를 1회 충전 하시겠습니까?" | Constant 유형 이름(19종 번호만). 추가 1회의 가격: Constant 42·52·62 = 4(다이아)·50·1로 읽었고 한국·대만·일본 이용자 글이 50 다이아로 일치(공식 아님) | **사용자 결정(2026-12-24): 원본대로 일반·하드를 합쳐 하루 무료 1회, 50 다이아로 1회 충전**(`EXTRA_TRIES`, `EXTRA_TRY_*`). 입장은 아인 174 × 10. 확인창을 거쳐 충전하고, 쓰지 않으면 다음날 사라진다. 바뀌기 전 같은 날의 일반·하드 입장은 합쳐서 센다. 버튼은 "도전 (남은/하루)", 다 쓰면 "도전 불가"와 52002 |
| 22 | 다시 고르기 재화 | 횟수별 비용 | 재화 종류 | 기존 자체 설정(다이아 4) |
| 23 | 보스 처치 시간 구간 경계 | 60행(0~28/28~40/…) | 경계 포함 규칙, 420/480 | 기존 자체 규칙(높은 하한 우선) |
| 24 | 케어 보상 발동 | 60행, SectionID → BossKillRewardSection | 발동 조건을 적은 글 | 보스 처치 때만(추론) |
| 25 | 행운 보상 추첨 | 가중치 | 복원 여부·분포 | 기존 자체 설정(복원 추첨) |
| 21a | 준비 강화 결제 시점 | OrimsTrailBuff 4행의 재화·값, 화면 "추적 준비 · 버프 구매" | 누르는 즉시 결제인지 입장 때인지, 몇 번의 도전에 적용되는지 | **TWILIGHT 근사**: 입장 전에는 고르기만 하고 도전할 때 입장 비용과 한 번에 결제·저장, 그 도전에만 적용. 입장이 거절되면 아무것도 빠지지 않는다. 진행 중에는 전처럼 즉시 결제 |
| 26 | 대사·안내 | Message 872, StageMessage 886, MessageType 54 | `RemainTime`(92~405)의 재생 시점, 대화 연출과 음성 실행 | `[입장]` 120행의 원문은 원본 지도 입장 저장이 끝난 뒤 화면과 기록에 표시. 좌우 대사 띠는 `RemainTime`에 연결(아래 "진행 화면") |
| 27 | 원본 UI 창 | UI 추가 팩 `main_pack5`에 `Mission_Dungeon_TracesOrim{,_Chapter,_Achievement}.csb`, `Mission_Dungeon_PanelOrim.csb`, `Hud_Minimap_Orim{Boss,Box,HealingSphere}.csb`, `Atlas_Orim_Traces1` | 창 노드 바인딩 | 레벨업 스킬 카드 선택은 원본 `Hud_TracesOrim_Skill`로 연결(아래 "레벨업 카드 창"). 필드 상태는 `Set_T_Top_TracesOrim`으로 연결(아래 "진행 화면"). 클라이언트에 없는 프레임 1개(`Img_Line`)는 원본에서도 숨긴 노드라 뺀다 |
| 28 | Land `NpcBuff 73001` 등 | 부여 행과 `MeleeDamage` | — | 몬스터 피해에 더함(위 진행 규칙) |

### 오림 입장 대사와 보스 완료 저장

전수 대조표 #684·#697·#698. 첫 장 카스파의 `OrimsTrailStageMessage` #2902는
`OrimsTrailMessage` #2782의 `[입장]` 문구와 `DescData_Korean` #1471352를 가리킨다.
20단계와 6영웅의 조합마다 입장 문구가 하나다. 문구를 성공한 원본 지도 입장 직후
기존 화면 알림과 기록에 보인다. 이 표시 시점은 TWILIGHT의 입장 경로를 따른다.

보스 완료 저장이 거부되면 오림 지도와 보상 청구 전 상태를 유지한다. 같은 도전의 완료가
저장된 뒤 기존 기란 귀환을 실행한다. 원본 UI46과 S32/TI2를 장착한 Main에서 1장 입장,
안내, 첫 웨이브 NPC #79052, 카스파 자동 시전 피해, 보스 #79142, 완료 저장 거부·재시도,
귀환, 보상 저장 거부·재시도 및 정산 후 재접속까지 31개 검사를 통과했다. 시험용 시계와
마지막 타격으로 보스 시점을 재현했다.
| 29 | 영웅 부활 | — | 규칙 없음 | HP 0 = 실패 |

## 입장 화면 (2026-12-23)

- 장 배경: `UIOrimsTrailStage.StageBgAssetID` → AssetView(Image/UIImage/Img_Orim_Chapter01~10.png). 장을 넘기면
  원본 클립 `Fx_Next`/`Fx_Before`로 두 그림이 밀린다. 고른 영웅 그림은 `CharacterImageAssetID`.
  원본 그림은 모두 있다. 공개된 휴대폰 게임 팩에는 1·2장과 카스파만 있어, 3~10장과 나머지 영웅 그림은
  추가 팩을 설치하기 전까지 **그 그림만** 비어 있다(화면과 카드는 열린다).
- 영웅 선택: 원본 팝업. 세 장면은 UI 팩에 없어 전체 UI 목록에서 정확한 구간+SHA로 읽는다. 목록이 없는
  설치에서는 전처럼 누를 때마다 다음 영웅으로 바뀐다. 카드 터치가 선택만 하는 것, `Btn_Clear`(둥근 화살표)가
  다시 고르기인 것은 노드 이름과 그림에서 읽은 추론이다.
- 제온·메이브는 자기 카드 행이 없다: 그림·색·이야기는 43번 행, 이름은 OrimsTrailCharacter, 스킬 이름은
  OrimsTrailSpellGroup, 스킬 그림은 시작 스킬 첫 시전의 SpellClass.IconID.
- 문구: UITextData 51982(영웅 미선택)·51992(레벨)·52002(횟수 소진)·52042(도전)·52062(포기).
- 안내문(UIStaticTextData `MISSION_DUNGEON_TRACESORIM\LABEL_NOTICE`)에서 뺀 것: 끝난 시즌 기간,
  "이벤트 종료 후 초기화", "서버 통합 계정 기준". 숨겨진 스킬 줄은 새로고침이 실제로 주게 되어 2026-12-24에 넣었다.
  2번 줄의 횟수는 원본 문구 그대로다.
- 확인: `tests/orim_entry_main_test.gd`(실제 Main, 터치).

## 영웅 외형 — TWILIGHT 근사 (2026-11-16, PR `feat/approx523-orim-hero`, 지시 "오림 영웅 외형 액션 선택")

- 표에 있는 것: `OrimsTrailCharacter.SpriteID`(카스파 23755 · 발터자르 23765 · 메르키오르 23760 · 세마 23770 · 제온 25543 · 메이브 25555).
- 표에 없는 것: 영웅 스프라이트의 동작(어떤 ListSprAction을 대기·이동·공격에 쓰는지).
- 근사(근거 약함): 오림 NPC 외형이 이미 쓰는 **핵심 동작 묶음**(대기 3 · 걷기 0 · 공격 1 · 피격 2 · 죽음 8, `current523_source_bank_selection.CORE_ACTIONS`)을 영웅에도 쓴다.
  영웅 스프라이트에 그중 하나라도 없으면 플레이어 자신의 외형을 그대로 둔다(대체 그림 없음).
- 연결: `dungeon_play_service._orim_hero_visual` — 오림 진행(active) 중이면 고른 영웅의 외형 노드(`orim523_actor_view.configure_hero`)를 플레이어에 붙이고
  플레이어의 움직임 상태(대기·걷기·공격 순번·사망)로 매 프레임 진행, 플레이어 그림은 `player.appearance_override_active`로 숨긴다. 진행이 끝나면 지우고 원래 외형으로 돌아간다.
  스위치 `ORIM_HERO_VISUAL`. 저장에는 아무것도 더하지 않는다(진행 중 영웅 ID에서 매번 다시 만든다).
- 확인: `tests/orim523_hero_visual_test.gd`(실제 Main, 원본 팩).

## 레벨업 카드 창 — 원본 연결 (2026-12-23)

이전 기록의 "표에 아이콘 열 없음"은 틀렸다. 카드의 그림과 글은 표에 모두 있다.

코드: `scripts/orim523/orim523_cards.gd`(카드 값), `scripts/ui/original_ui/source_main_orim_skill_window.gd`(창),
`source_orim_skill_slots.gd`(스킬 칸), `source_main_orim_skill_popup.gd`(팝업 2개). 검사: `tests/orim_skill_cards_main_test.gd`.

| 카드 부분 | 원본 값 |
| --- | --- |
| 스킬 그림 | 시전 묶음 첫 행(Order 1)의 `SpellClass.IconID` → 원본 그림. 288레벨 모두 있음 |
| 효과 글 | 같은 행의 `SpellClass.EffectDescID` → `DescData_Korean`, `Label_SkilInfo_Full`에 표시(장면에서 켜져 있는 쪽. `Label_SkilInfo_Basic`은 숨긴 채 둔다). 가장 긴 글 7줄이 원본 칸(160 × 130) 안에 들어간다 |
| 이름과 색 | `OrimsTrailSpellClass.Name`에서 `(Lv n)`을 뺀 이름, 색은 `NameColorID` → `ColorTable` |
| 레벨 | 항상 `Lv.0`~`Lv.4`, 마지막 단계는 `Lv.Max`(원본 도움말 그림 `Img_Tooltip_TracesOrim02/03`) |
| 테두리 | 유형별 `Skill_Attack/Utility/Synergy`, 마지막 단계는 `Skill_Max` / `Skill_Max_Synergy` |
| 보유 스킬 칸 | `Hud_Orim_SkillSlotGroup` 공격 5 · 유틸리티 3 · 시너지 1(없으면 자물쇠) |
| 연출 | `Fx_On` → `Fx_Loop`, 새로고침 뒤 `Fx_Refresh` → `Fx_Loop`. 움직임 줄이기 설정이면 `Fx_Loop` 첫 화면에 멈춘다 |
| 시너지 돋보기 | `Common_Synergy_OrimSkill`, 조합 7행과 필요 스킬 4개(`DisplayPriority` 순). 조건을 모두 만족한 행은 `Nd_Bg_On` |
| 확률 버튼 | `Common_Probability_OrimSkill`. 레벨업 카드와 새로고침 카드의 후보와 확률을 나눠 보여 준다. 두 제목("레벨이 오를 때 나오는 카드", "새로고침으로 나오는 카드")은 자체 글이다 |

두 팝업의 장면은 기본 UI 팩에 없어 설치된 전체 UI 목록에서 위치와 SHA가 맞는 기록만 읽는다(`.csb` 파일은 열지 않음).
뒤로 가기는 팝업만 닫고, 카드 선택은 닫지 않는다. 카드는 원본 `Scale` 키로 다 뒤집힌 뒤, 단추는 원본 `Alpha` 키로 다 나타난 뒤에만 터치를 받는다:
`Fx_On`에서 카드 53, 새로고침 73, 시너지 돋보기와 확률 단추 90프레임, `Fx_Refresh`에서 카드 252프레임부터.
새로고침은 새 카드 값을 치르는 단추라 `Fx_Refresh`에서도 카드와 같이 252프레임을 기다린다(TWILIGHT 근사: 원본 단추는 그동안에도 보인다).
`Fx_Refresh`는 235프레임에서 시작하므로 이 기다림은 17프레임, 약 0.3초다(클립 전체 235~315는 약 1.3초). 4초가 아니다.
그동안과 카드를 고를 때까지 진행 시계, 영웅, 몬스터, 소환수, 피해가 모두 멈춘다(`tests/orim_run_hud_main_test.gd`가 실제 프레임으로 5초 동안 확인).
누르면 연출을 건너뛴다는 근거는 원본에 없다: 장면에 건너뛰기 단추나 글이 없고, 표의 "연출 스킵" 글은 제작·토템 등 다른 창의 것이다.
뒤 배경 `Black_BG`가 터치를 받는 것(콜백 이름 없음)만으로는 무엇을 하는지 알 수 없다. 그래서 건너뛰기를 넣지 않았다.

TWILIGHT 근사(표에 없는 것):

- `새로고침 ({0})`(UITextData 51544)의 숫자: 남은 새로고침 횟수로 표시한다. 무엇을 세는지는 표에 없다. 51574는 같은 글에 숫자 색만 더한 행인데 색 값이 표에 없어 쓰지 않는다.
- 확률: 카드 한 장이 그 스킬일 확률이다. 표시 자릿수는 원본 글자(`0.00000%`)와 같은 다섯째 자리까지이고 그 아래는 버린다. 원본의 스킬별 확률 값은 표에 없고, 게임의 뽑기는 후보를 같은 확률로 고른다. 새로고침 카드는 숨은 스킬 5%(추정)를 뺀 나머지를 같은 확률로 나눈다.
- 시너지 창에서 배우지 않은 스킬은 레벨 없이 `Skill_Disabled`로 테두리를 어둡게 한다. 원본이 언제 이 노드를 켜는지는 표에 없다.
- 팝업이 열린 동안 뒤의 보유 스킬 칸은 숨긴다. 두 팝업의 안내 글이 그 자리에 겹쳐 놓여 있기 때문이다.
- `IsHidden` 스킬은 새로고침 카드에서만 나온다(위 5% 추정). `Sp_Hidden` 표시가 붙는다.

## 진행 화면 — 원본 연결 (2026-12-24)

코드: `source_orim_run_hud.gd`(화면), `source_orim_top_bar.gd`(위 막대의 기록), `source_orim_talk.gd`(좌우 대사),
`source_orim_map_marks.gd`(미니맵 표시), `source_orim_minimap_timers.gd`(미니맵 시계), 숨김과 되돌림은 `source_main_hud.gd`
(모두 `scripts/ui/original_ui/`). 검사: `tests/orim_run_hud_main_test.gd`(실제 Main, 2000×897, 터치).

| 부분 | 원본 장면과 값 |
| --- | --- |
| 레벨과 경험치 막대 | `Set_T_Top_TracesOrim`(MainScene 600,670). 일반은 주황, 하드는 `Nd_Gauge_Orim_Hard`. 막대는 그 레벨의 시작부터 다음 레벨까지 |
| 증표 수 | 같은 장면의 `Nd_ItemInfo`와 클립 `Fx_ItemInfo_On`(140~160). 원본 장면에서는 처음부터 켜져 있다. 첫 증표를 주울 때까지 숨기는 것은 TWILIGHT 근사(아래) |
| 남은 시간 | `Hud_Mission_Time`("남은시간") 안의 `Set_L_Top_TracesOrim_Time`: NORMAL/HARD와 `00:00:00` |
| 초상화와 HP | `Hud_CharInfo_Orim`, `OrimsTrailCharacter.PortraitNode`·`PortraitAssetID`. HP·MP는 원래 게이지에 영웅 값(`Hp`, `Sp`)을 쓴다 |
| 스킬 칸 | `Hud_Orim_SkillSlotGroup` 공격 5 · 유틸리티 3 · 시너지 1, 돋보기는 시너지 스킬 조합 창. 장면에 재사용 시간 노드가 없어 재사용 시간은 표시하지 않는다 |
| 보스 앞 대사 | `OrimsTrailStageMessage`(장·영웅) → `OrimsTrailMessageType` GroupID 2는 왼쪽 `Set_L_Top_Orim_Character`, 12는 오른쪽 `Set_R_Top_Orim_Boss`(그림 `Value`), 글은 `DescData_Korean`, 클립 `Fx_On` 5~210. 중간 보스(남은 210~201초)와 보스(110~92초) 앞뒤에 나온다 |
| 미니맵 표시 | `OrimsTrailNpcType.AssetID`의 `Map_Orim_*` 그림과 `Order` 순서. 보스가 미니맵 밖이면 가장자리에 방향 화살표 |
| 미니맵 시계 | `Hud_Minimap_Orim{Boss,Box,HealingSphere}`의 `Fx_Start`, 도착할 때 `Fx_Appearance`/`Fx_Off` |

`Set_T_Top_TracesOrim`은 설치된 어떤 목록에도 기록이 없어 원본 csb의 노드 값을 코드에 적었다. 나머지 목록 밖 장면은 전체 UI 목록에서
위치와 SHA가 맞는 기록만 읽는다. 막대나 스킬 칸을 만들 수 없으면 전처럼 일반 패널이 나오고 HUD를 숨기지 않는다. 다른 부분은 그 부분만 빠진다.

진행 중 숨기는 것: 퀵슬롯과 쪽 번호, 채팅(전투 기록) 단추, 공격, AUTO, 대상, SELF, 카드 교체, 재화, 축복 잎, HP 옆 물약, 전투 기록 글, "보스 기술".
이동 막대, 줍기, 위 메뉴(상점·가방·스킬·퀘스트·전체), 미니맵, "기란 마을로"는 남는다. 그리기만 바꾸므로 퀵슬롯 내용과 설정은 그대로이고,
클리어·사망·포기·시간 종료·귀환·불러오기 어느 쪽으로 끝나도 모두 되돌아온다.
카드를 고르는 동안 "Buff"는 카드 창 아래에 깔리고, 주운 아이템 상자는 닫힌다.

TWILIGHT 근사·추정(표에 없는 것):

- 숨기는 목록: 523 표에 없다. 도움말 그림 `Img_Tooltip_TracesOrim02`("자동으로 스킬 시전! 이동만 조작 가능!")와 자리 겹침으로 정했다.
- 채팅 단추(`Btn_Chat_Open_Off`)는 할 일이 있는 단추지만 원본 자리가 공격 스킬 둘째 칸과 겹쳐 숨긴다. 도움말 그림의 그 자리에도 스킬 칸만 있다.
  전체 메뉴에도 전투 기록 항목이 없어, 진행 중에는 전투 기록 창을 열 수 없다. 기록은 계속 쌓이고 끝나면 단추로 본다.
- 증표 수는 가진 개수이고 증표를 주울 때 클립을 튼다. 원본 장면은 `Nd_ItemInfo`를 처음부터 켜 두지만, 여기서는 그 판에서 처음 주울 때까지 숨긴다. 숨기는 클립이 장면에 없어 한 번 나오면 남는다.
- `RemainTime`은 420초 가운데 남은 초로 읽는다. 불러온 판에서 이미 지난 대사는 다시 하지 않는다.
- 회복 구슬 표시의 빛과, 위 막대 위를 지나가는 빛(`FX_Hud_Bar*`)은 넣지 않았다.
- 미니맵 시계의 그림은 그 몸이 서 있는 동안 시간 없이 남는다.
- MP 자리의 `Sp`는 쓰는 규칙이 표에 없어 늘 가득 차 있다.

하지 않은 것: "○○ 등장" 문구(GroupID 32)는 어느 장면이 보여 주는지 표에 없다. 입장 컷인(GroupID 22, `CutScene_OrimHero_*`)은
그림묶음 `Atlas_Z_Fx_Seet_Cutscene_Orim`이 기본 팩에 없어 문구만 전처럼 알림으로 보인다.
영웅 머리 위 HP·MP 막대는 도움말 그림에만 보이고 장면을 찾지 못했다.

공개된 휴대폰 기본 팩(`game-47cdd35e`)에 없는 그림: 카스파 밖 영웅 5명의 초상화, 바포메트 밖 보스 15명의 대사 그림,
남은시간 뒤 배경 `UI/MainImg/Hud_quest_BG.png`. 앞의 둘과 배경은 추가 팩 a9의 목록에 있다. 없을 때는 틀·띠·글만 나온다.

## 결과 화면 — 원본 연결 (2026-12-24)

코드: `scripts/ui/original_ui/source_main_orim_result_window.gd`(창), `dungeon_play_service.gd`의 `orim_result`(판이 끝날 때 얼려 둔 값),
여닫기는 `source_main_hud.gd`. 검사: `tests/orim_result_main_test.gd`(실제 Main, 2000×897, 터치).

| 끝 | 원본 화면 | 보상 |
| --- | --- | --- |
| 최종 보스 처치 | `Hud_TracesOrim_RewardBox`("행운 보상 획득", `Fx_On`→`Fx_Loop`) → `Mission_Result`의 `Fx_Dungeon_Clear` | "보스 처치 보상"(`Nd_Reward_OrimBoss`: 케어 + 행운), "던전 성공 보상"(`Nd_Reward`) |
| 420초 생존 | `Fx_Dungeon_Clear` | "던전 성공 보상"만. 보스 칸은 없다 |
| 사망·포기·걸어 나감·30분 | `Fx_Dungeon_Fail` | 없음 |

- 행운 보상의 배경은 그 장의 `UIOrimsTrailStage.StageBgAssetID`. 칸은 원본 `Common_Slot`이고, 보상 행 하나가 칸 하나다(그림·수량). 칸을 누르면 이름과 정보가 나온다.
  칸이 목록보다 많으면 옆으로 끈다. 게임에서 쓰지 않기로 한 물품은 입장 화면처럼 칸이 없고, 지급할 때 이름을 알린다.
- 다음으로 넘어가는 누르기는 원본 `Button_Close`가 나타나는 프레임(클리어 120, 실패 390)부터, 상자는 `Fx_On`이 끝난 뒤부터 받는다.
  화면이 뜨기 전부터 눌려 있던 손가락은 세지 않는다. 뒤로 가기도 누르기와 같다. 움직임 줄이기 설정이면 멈춘 화면으로 바로 나온다.
- 지급은 마지막 화면을 닫을 때 전과 같은 `claim()`이 한 번 한다. 저장이 거부되거나 닫기 전에 게임을 끄면 보상은 던전 창의 "보상 받기"에 남는다.
- 두 장면은 기본 UI 색인에 없어 전체 UI 목록에서 위치와 SHA로 읽는다. 읽을 수 없으면 전처럼 알림 글이 나온다. 상자만 만들 수 없으면 결과로 바로 간다.

TWILIGHT 근사·추정(표에 없는 것):

- 순서: 상자가 먼저, 결과가 다음. 두 화면의 순서를 적은 자료가 없다.
- 여는 때: 돌아오는 이동이 끝난 뒤. 원본이 던전 안에서 보여 주는지는 모른다.
- 상자 자리(`Nd_Box`)에 행운 보상 칸을 놓는다. 원본은 여기서 상자 애니메이션 `Spine_Lucky_Reward_Box`를 틀지만 이 게임에는 재생기가 없다.
  같은 이유로 결과 화면 왼쪽(`Spine_Character`)은 비어 있다. 소리도 넣지 않았다.
- `ConstantData` 55484 `OrimBossKillRewardTimeout` 60000(60초로 읽힘)은 무엇이 끝나는지 적혀 있지 않아 쓰지 않는다. 화면은 누를 때까지 남는다.

공개된 휴대폰 기본 팩에는 두 장면의 기록과 그림이 모두 있다. 없는 것은 행운 보상 뒤 3~10장 배경뿐이고(추가 팩 a9 목록에 있음) 그때는 배경만 빠진다.

## 장 열기 (2026-12-24)

- 1장은 일반·하드 모두 처음부터 열려 있고, N장을 깨면 N+1장이 일반·하드 모두 열린다. 열린 장은 하루 횟수 안에서 다시 할 수 있다.
  공식 글은 일반을 깨면 같은 단계의 하드가 열린다는 것까지다. **하드로 깨도 다음 장이 열리는 것은 추정**이다.
- 저장: 새 선택 항목 `source_dungeon_play.orim_opened`(1~10, 열린 마지막 장). 클리어와 같은 저장에 들어간다.
- 옛 저장(항목이 없음): 오림에 한 번이라도 들어간 흔적(`attempts`의 `orim`/`normal`/`hard`, 진행 중인 판, 시너지 기록, 옛 영수증)이 있으면
  **10장까지 모두 열어 둔다.** 옛 저장은 들어갔다가 진 장을 적지 않았고 깬 장(`orim_clears`)도 따로 적은 뒤부터만 있어, 깬 기록만 보고 잠그면
  이미 들어가 본 장을 잃을 수 있기 때문이다. 흔적이 없으면 1장부터다.
- 화면: 원본 오림 장면과 장 장면에는 자물쇠 노드가 없다. 그래서 잠긴 장은 원본의 못 누르는 단추 `Nd_Disable`("도전 불가")와 붉은 `Text_Reason`으로 보인다.
  글은 UITextData 44854 "이전 스테이지를 클리어해야 합니다."(시련의 탑 글들 사이에 있다. 오림에도 쓰는지는 추론). 장 넘기기는 막지 않는다.
  `begin()`도 비용과 횟수를 쓰기 전에 거절한다.

## 남은 작업과 이유

- 영웅 원본 외형: 위 근사로 연결(동작 묶음은 근사).
- 오림의 증표 226862의 523 소유자(소비처) 연결.
- 원본 오림 업적 6개(QuestView 99912~99962)와 시즌 상점(증표 사용처) 연결.
- 원본 오림 UI csb 창 바인딩: 레벨업 카드 창과 그 팝업 2개, 진행 화면, 결과 화면은 연결했다.
- 위 표의 "없는 규칙" 중 1·3·20·21·오림의 증표는 아래 사용자 결정으로 정했다.

## 실제 Main 확인(실제 팩 `--source523-pack`, 레벨 85 저장)

- 오림 NPC 정의: 부속 자료 없이 표에서 244종(유형 244, 그룹 140) 생성 → 입장 가능(이전: "실행 부속 자료 필요"로 입장 불가).
- 1스테이지(일반, Stage 2) 카스파로 입장 → 아덴(Land 4)에서 원본 Land 48752 "게렝의 집"으로 이동.
- 원본 외형 오림 NPC 16마리 동시 생성(외형 실패 0), 자동 시전(파이어 볼 CastDelay 2000ms)으로 28마리 처치,
  NpcClass.Exp로 오림 Lv 8, 스킬 카드 3장 → 다시 고르기(10 다이아) → 선택, 준비 강화(헤이스트) 이동속도 +25%.
- 저장 → 불러오기: 같은 도전, 영웅 HP·레벨·경험치·스킬·카드 유지.
- (아래 기록은 진행 규칙을 바꾸기 전의 것이다.) 320초 보스 "대마법사 게렝" 등장 → 처치 → 클리어(보상 9행) → 출발 지점(아덴)으로 귀환.
- 보상 받기: 명예 코인 1100, 마법인형 제작 코인 1100, 변신 제작 코인 1100, 성물 제작 코인 1000,
  드래곤의 성수(이벤트, 원본 #231162) 1 = 원본 523 아이템, 오림의 증표 350 = 대응 아이템.
- 저장 → 불러오기: 영수증 유지, 인벤토리 변화 6종 유지.
- 오림 Land 안에서 저장한 뒤 다시 시작해도 523 원문 필드로 복원(Land 속성 `NoTeleport` 등이 복원을 막지 않음).

## 사용자 결정 2026-11-13

| 항목 | 결정 | 구현 |
| --- | --- | --- |
| 레벨업 카드 수 | **유지: 3장** | `orim523_run.gd` `OFFER_COUNT = 3` |
| 입장 재화·횟수 | **유지: 아인하사드 174 × 10, 하루 1회** | 기존 자체 설정(`entry_currency 174`, `entry_cost 10`, `attempts 1`) |
| ↳ 2026-12-24 변경 | **원본대로**: 일반·하드 합쳐 무료 1회 + 50 다이아 1회 | `orim523_entry.EXTRA_TRIES` |
| 오림의 증표 | **유지: 대응 아이템 지급** | 523 공급자에 없을 때 `TWILIGHT · 오림의 증표` |
| 히든 영웅(제온·메이브) | **처음부터 열기** — 영웅 6명 모두 선택. HP·시작 스킬은 원본 그대로 | `HIDDEN_SELECTABLE = true`, 영웅 선택 팝업 카드 6장 |
| ↳ 2026-12-24 변경 | **원본대로**: 영웅 4명 + 히든 카드(6명 중 추첨) | `orim523_entry.HIDDEN_AS_ONE_CARD = true`, 카드 5장 |
| 시너지 보상 상자 | **시너지별 최초 1회** — 처음 그 시너지 스킬을 배울 때 지급, 저장에 지급 기록, 다시 도전해도 다시 주지 않음. 상자는 원본 표 그대로 | `OrimsTrailSynergySpellCombinationReward.RewardID → Reward`의 아이템(299361 시너지 스킬 보상 상자)·수량·축복을 523 아이템 공급자로 지급. 지급 기록은 `source_dungeon_play.receipts["orim_synergy:<CombinationID>"]`. 공급자가 거절해 아무것도 지급하지 못하면 기록을 남기지 않아 나중에 지급 가능 |

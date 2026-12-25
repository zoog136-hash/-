# 뱅가드 · 위크 엘리멘탈 · 플라잉 소드 — 원본 행 연결

사용자 결정 "모두 원본대로". 점검표: `docs/audit/SKILL_AUDIT523_20261223.md`의 `vanguard_estimated_profile`, `weak_elemental_wrong_effect`, `flying_sword_stun_hit_final_blow`.
시험: `tests/vanguard_weak_flying_main_test.gd` (기대값은 원본 행에서 읽는다).

## 뱅가드 (SpellClass 55454)

| 하위 주문 | 원본 행 | 게임 동작 |
|---|---|---|
| 99011 | 반경 5, TargetLimitCount 3, PreferSelectedTarget 1, 무기 피해 + 200 + 15d10, 65%(최소 20%, 최대 99%), 80951을 4초, IgnoreAttackResult 1 | 내 주위 5칸의 적 3명(선택한 대상 우선, 나머지는 가까운 순). 명중하면 피해. 무방비는 빗나가도 따로 판정한다. |
| 99871 | 반경 3, 30%, 81881 이동 속도 -60%, 10초, 인원 행 없음 | 3칸 안의 모든 적 |
| 99001 | 81011을 8초 | 피격 모션 제거, 다른 유저에게 받는 피해 -10% |
| 99321 | 81191을 7초, Defence_Reinforce | 리포스트 발동 확률 +30%p. 돌진을 튕겨내는 확률 +20%p는 게임에 돌진 공격이 없어 쓰이는 곳이 없다. |

- 무방비(80951): 몬스터와 AI 유저는 마법·스킬을 쓰지 못한다. AI 유저는 물약과 귀환도 쓰지 못한다.
- 대상 종류 352는 적대 유저만 가리킨다. 적대가 아닌 AI 유저는 맞지 않는다. 몬스터 적용은 2026-11-16 결정.
- 코드: `scripts/skills/area_bundle523.gd`.

근사(표에 없는 것)

- 칸 = 48px, `TargetLimitCountOrder` 1 = 가까운 순.
- `SpellHitProbabilityByLevel`, `SpellHitProbabilityMultiplier`는 계산식이 표에 없어 다른 상태 이상과 똑같이 넣지 않는다.
- 무방비에는 `SpecialResistanceTypeID` 행이 없다. 다른 침묵과 같이 침묵 내성과 보스 보정을 받는다.

넣지 않은 것

- 특정 스턴의 확정 적중: 99411~99881(확률 100%, 80951 제거)은 있으나 쇼크 스턴 등에서 그 주문으로 바꾸는 `ConditionChangeSpellID` 61·171의 정의 표가 523 자료에 없다.
- `DecreaseCasterSpellProb` 18행(적용 유형 391 SpellNode, 뿌리 노드 2061·3761·7741)과 `IncreaseCasterSpellProb` -100%(61254 세인트 퍼니셔 #카운터): 플레이어에게 거는 쪽의 주문 확률이다. 이 게임에는 그 주문을 플레이어에게 쓰는 적이 없다.
- `CannotResetTarget`: 플레이어의 대상 지정을 푸는 적이 없다.
- `IgnoreReflect`, `CannotEraseOnAttackedLimitations`: 받는 곳이 없다.

## 위크 엘리멘탈 (SpellClass 95292)

- 피해도 약화도 없다. 대상의 속성 저항을 읽어 "취약 속성"을 알리고, 그 속성 주문의 그림을 대상 위에 보인다: 불 95302(26339), 물 95312(26341), 바람 95332(26345), 땅 95322(26343).
- AUTO는 쓰지 않는다(재사용 0.1초에 MP만 쓰게 된다).
- 근사: 고르는 규칙이 표에 없다. 저항이 가장 낮은 속성을 취약 속성으로 본다. 둘이나 셋이 같으면 모두 이름을 알리고 그림은 불·물·바람·땅 순서의 첫 번째, 넷이 모두 같으면 "없음"이고 그림도 없다.
- 코드: `scripts/skills/weak_elemental523.gd`.

## 플라잉 소드 (SpellClass 96412, BuffClass 80172)

스턴 적중 +10%p, 결정타 확률 +5%p, 결정타 증폭 +5%p는 이미 각각 한 번씩 적용되고 있었다(실제 값으로 확인). 이동·시전 속도 +5%도 그대로다. 바꾼 것은 원본 자료가 없을 때 쓰는 예비 수치뿐이다.

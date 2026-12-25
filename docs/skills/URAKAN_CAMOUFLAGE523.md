# 우라칸 이동 공격과 카므플라주 위장 (2026-12-25)

근거: 원본 523 표(`SpellClass`, `SpellBonus`, `BuffClass`, `BuffBonus`, `DescData_Korean`). 감사 항목 `urakan_move_attack_and_immunities`, `camouflage_only_speed`.

## 우라칸 (70091 → 107193 → BuffClass 84823, 6초)

| 원본 행 | 적용 |
|---|---|
| MoveAttack 1 | 걷는 동안(조이스틱, 바닥 터치, AUTO 이동) 평소 공격 간격으로 일반 공격. 이동은 멈추지 않는다. `scripts/skills/move_attack523.gd` |
| IgnoreDamageMotionDelay 1, CannotLoot 1 | 버프가 켜진 동안만(받는 곳은 엔진 D) |
| IgnorePercentOfMoveSpeedDecrease 1000000 | 몬스터 주문의 MoveSpeedDecrease를 무시. `world._effective_move_speed_multiplier` |

- MoveAttack을 가진 버프는 원본 전체에서 84823 하나다. SpellMoveAttack(SpellCategory 413)을 쓰는 주문도 107753 하나이고 보너스 행이 없다.
- 추정: 버튼을 누르지 않아도 공격이 시작되는 것, 선택한 대상이 없으면 사거리 안의 가장 가까운 대상을 치는 것. 표에는 켜짐(1)만 있고 설명은 "이동 중 일반 공격 활성화"다. 선택한 대상이 사거리 밖이면 다른 대상을 치지 않는다.
- 선택한 대상이 적대가 아닌 AI 유저면 걷는 것만으로는 치지 않는다(PK 방지). 공격 버튼이나 AUTO로만 친다.
- IgnorePercentOfMoveSpeedDecrease는 같은 행을 가진 다른 버프(클리어(베테랑) 63704, 린드비오르 각성 67591, 썬더 아머 70261·70281, 세인트 카운터 74342, 패링 75868)도 같은 받는 곳을 쓴다.

## 카므플라주 (96682 → BuffClass 79032, 300초)

| 원본 행 | 적용 |
|---|---|
| CastRange 8, 대상 "8칸 내 NPC" | 8칸 안에 보이는 몬스터가 있어야 한다. 없으면 비용 없이 거절. AI 유저는 대상이 아니다 |
| SpellChangeCasterShape 1, CustomBonusForBuff SpecialSpriteID·SpecialNameDesc | 그 몬스터의 원본 몸과 이름으로 표시. 몸을 그릴 수 없으면 원래 모습 |
| ResetTarget 1 | 플레이어 자신의 선택 대상 해제(세인트 스턴 설명 "선택 대상 초기화"와 같은 행) |
| StopActionByTargetting 1 | 플레이어를 쫓던 몬스터와 AI 유저가 한 번 추적을 멈춤 |
| 설명 "스킬 사용 불가(버프 제외)" | SpellCategory 2(SpellBuff)가 아닌 기술과 타격 기술은 거절 |
| FinalSpell 97432 → 80562 CannotLoot | 끝난 뒤 10초 동안 줍기 불가 |
| IsEraseOn*, MPCostPercent, MinMPCost, CannotLoot, FixedMoveSpeedBonus | 엔진 D |

- 선공 몬스터는 다시 알아볼 수 있다. 막는 행(NpcTendencyToPassive)은 쉐도우 하이딩 21523에만 있다.
- 다른 맵, 사망, 직업 변경, 저장 불러오기에서는 위장과 버프가 함께 끝난다. 원본 표에 이 경우의 행이 없어 정한 규칙이다. 불러오기와 사망, 직업 변경 뒤에는 줍기 불가 10초가 없다.
- 예전 저장의 버프(위장 기록이 없음)는 남은 시간 동안 그대로 유지된다.
- AUTO는 이 기술을 쓰지 않는다.

## 적용하지 않은 것

- IgnoreMoveOccupy(충돌 무시 이동), CannotUseSiegeZone, LightRadius -20: 받는 곳이 없다.
- 뜻을 적은 행이 없어 읽지 않은 것: 우라칸 ClientSelectedTarget 1(트리플 애로우, 포우 슬레이어와 같은 행), RollbackMotionDelay 1, 카므플라주 IgnoreSelectSigleObjectTarget 1.
- 우라칸의 반복 피해 107203과 종료 폭발 107233은 엔진 C, 한손검 3칸은 엔진 D.

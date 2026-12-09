# 원본 근거 확인: 스킬 피해 11행 · 회복 8행 (2026-12-09)

메인 지시 5번에 따른 기록입니다. 원본 523 테이블(`pack523/tables/source.zip`)에 값과 연결 근거가 있으면 원본대로 연결하고, 없으면 현재 상태를 유지하면서 근거가 없다는 사실을 남깁니다.

조사 방법(최적화·크래시 조사 세션, 원본 팩 환경):
- 출발점: `data/skills/player_skills523_bindings.json`의 `spell_id`
- 추적 경로: `SpellBonus → Bonus`
  - unit=SpellClassID인 Bonus 전체(SpellClassID, ChangeSpecialSpellClassID, ToggleOnSpellClassID 등)는 재귀로 따라갔습니다.
  - BuffClassID는 BuffBonus로 따라갔습니다.
- 대상 Bonus: SpellDamageBase, SpellDamageDiceNumber, SpellDamageDiceSpotCount, SpellAttackType, HPRestoration, HPRestorationPercent, HealIncreaseBySP, MPRestoration
- 찾은 행의 적용(BonusApplicationType/Target)은 모두 0/0이었습니다.

## 연결한 행

| 스킬 | spell_id | 원본 | 처리 |
|---|---|---|---|
| 하울 | 48551 | 48551 #메인 →(NextSpellClassID, 적용 1/1; 708742 / 2105192) 114842 #SpellCastAll →(SpellClassID 0/0; 708682 / 2105132) 114342 #대미지: SpellDamageBase L0 85 (spell_bonus 705062 / bonus 2091602; L1~L4 90/95/100/105), SpellDamageDiceNumber 10 (705132 / 2091672), SpellDamageDiceSpotCount 2 (705122 / 2091662), SpellAttackType 1 → **85 + 10d2** (주사위는 L0 행만) | `player_skills523.original_damage_values`가 시작 스펠의 NextSpellClassID와 SpellClassID 자식을 따라가 85 + 10d2로 연결합니다. 피해 행이 있는 자식이 정확히 하나일 때만 연결하며, 114842의 형제 114352 #연출에는 피해가 없습니다. 자신에게 피해 행이 있는 스펠(예: 룬 스턴)은 링크를 따라가지 않습니다. |
| 클리어 | 54703 | 66692 HPRestorationPercent 350000 (441692 / 1198712, L0) | 이미 `recovery_rules523`로 연결되어 있으며 값이 같습니다. 변경 없음. |
| 드래곤 포스 | 35443 | 69163 HPRestorationPercent L0 500000 / L1 700000 / L2 850000 / L3 950000 | 이미 `recovery_rules523`로 연결되어 있으며 값이 같습니다. 변경 없음. |

Percentage 분모: 테이블에 직접 정의는 없습니다. 정황 근거로 1,000,000 = 100%로 봅니다.
- 반드시 맞아야 하는 유틸 스펠(클리어 #해제 66431)의 SpellHitProbabilityBase/Max가 1,000,000입니다.
- 1,000,000을 넘는 Percentage 값은 없습니다.
- 기존 `recovery_rules523.percent_denominator`와 같은 해석입니다.

## 근거 없음 (현재 상태 유지)

| 스킬 | spell_id | 결과 |
|---|---|---|
| 트리플 애로우 | 350 | 대상 행 없음. 토글 스킬(ToggleOnSpellClassID 119642)이며 119642에도 없음. |
| 슬로우 | 47432 | 대상 행 없음 |
| 사일런스 | 71 | 대상 행 없음 |
| 디스인트그레이트 | 63 | 대상 행 없음 |
| 래피드 샷 | 17324 | 대상 행 없음 |
| 포우 슬레이어 | 29092 | 대상 행 없음 |
| 썬더 그랩 | 29152 | 대상 행 없음 |
| 파워 그립 | 48611 | 대상 행 없음 |
| 사이드 그랩 | 62684 | 대상 행 없음 |
| 스태틱 필드 | 69581 | 대상 행 없음 |
| 쉐도우 리커버리 | 57982 | 대상 행 없음 |
| 노마드 | 95982 | 대상 행 없음 |
| 플라즈마 다이브 | 69601 | 69631 (회복)에 RestorationID만 있음(L0~L3: 2/12/22/32). 참조 테이블이 523 source.zip에 없어 수치 근거 없음. |
| 라이프 스트림 | 95662 | 95682 파티원 RestorationID 272, 95692 자신 RestorationID L0~L3 152/242/252/262. 참조 테이블 없음. |
| 힐 | 바인딩 없음 | spell_id가 없음(local_design_missing12 자체 설계). 이름이 같은 SpellClass 후보는 바인딩 정책상 근거가 아님. |
| 다크 라이즈 | 바인딩 없음 | 같은 이름의 SpellClass 없음. |

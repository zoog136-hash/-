# 원본 수호성 창 슬롯 배치

원본 523 수호성 창(`UI/SkillTree/SkillTree_All.csb`)의 연결도는 클라이언트 코드가
`ScrollView_SkillTree` 안에 슬롯 아이콘과 연결선을 만들어 넣는다. 원본 자료에 있는 것:

| 원본 값 | 출처 |
| --- | --- |
| 슬롯 격자 좌표 `UIPosX` 1~12, `UIPosY` 1~5 | `SkillTreeSlot` 표 |
| 선행 슬롯 | `SkillTreeSlotPrerequisite` 표 |
| 스크롤 영역 888×430, 안쪽 크기 900×430(가로 스크롤) | `SkillTree_All` `ScrollView_SkillTree` |
| 슬롯 아이콘 86×86 (`Btn_Icon_Skill` / `Btn_Icon_Bonus`) | `SkillTree_Icon_Skill.csb` / `SkillTree_Icon_Bonus.csb` |
| 연결선 조각 32×8 (`SkillTree_Icon_Line.png`) | `Atlas_SkillTree` |

표와 CSB에 없는 것: 격자 한 칸의 화면 간격. 클라이언트의 도움말 그림
`Img_Tooltip_SkillTree01.png`(`Atlas_Texture5`, 600x339, 1200x675 화면을 절반으로 줄인 실제
화면)에서 슬롯 중심을 재어 정했다(2026-12-24, `data/growth/guardian_window_layout.json`,
이 파일 하나에서만 조정). 그 전에는 가로 간격 118을 추정으로 썼다.

* 가로·세로 간격 86: 그림에서 이웃한 슬롯 중심이 가로·세로 모두 43px(1~7열, 1~5행).
  원본 높이 430이 정확히 5칸이다. 12칸은 스크롤 영역 888보다 넓어 가로로 민다.
* 첫 칸 중심 (64, 43): 그림의 첫 칸 x 47.3px = 화면 94.7, 스크롤 영역 왼쪽에서 64.7,
  세로로 같은 방법이 내는 값(44.1)이 1만큼 커서 1을 뺐다. 오차 1 안팎.
* 연결선: 원본 `SkillTree_Icon_Line` 조각을 두 슬롯 중심 사이 거리만큼 가로로 늘리고 그
  방향으로 돌린다(새 그림 없음). 앞(선행) 슬롯이 열려 있으면 `Nd_Normal`, 아니면
  `Nd_Disable`: 그림에서 열린 파이어 붐과 닫힌 다음 슬롯 사이의 선은 켜져 있다.

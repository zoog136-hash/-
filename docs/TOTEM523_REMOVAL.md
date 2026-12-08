# 523 토템 삭제 (사용자 결정 2026-12-08)

사용자 결정 2026-12-08: "토템 다 삭제해". 원본 표·리소스·토템 모듈은 그대로 두고 게임 연결만 끊는다.
코드: `scripts/world.gd`의 `TOTEMS_REMOVED523`, `scripts/ui/renewal_hud.gd`의 `open_totems`.
테스트: `tests/totem523_removal_test.gd`(ci_core 등록).

## 처리

- **효과**: 토템 피해·명중·마법 명중·AC·리덕션·PVE 리덕션·리덕션 관통·맵 경험치·능력치 레코드·
  토템 전투(배리어·피격·적중·틱)를 모두 0/미호출로 둔다(`_totem_bonus`가 0).
- **진행**: 몬스터 처치가 토템 진행도를 올리지 않는다. 토템 변환·성장/제작 요청은 거부한다.
- **UI**: 전체 메뉴의 원본 칸 23(토템)은 빈 칸으로 남긴다. 원본 토템 창과 TWILIGHT 토템 화면은 열리지 않는다.
- **세이브**: `totem_state`·`totem_combat_settings`는 기존 그대로 읽고 다시 쓴다(값 보존, 되돌리기 가능).
- **베이크**: `totem_runtime.gd`·`current523_totem_input.gd`는 시작 베이크 생산자 키에 들어가므로 바꾸지 않는다.
- 비CI 토템 테스트(`totem_*_test.gd`, `TWILIGHT_TOTEM_PACK` 필요)는 모듈 자체 검증이라 그대로 둔다.

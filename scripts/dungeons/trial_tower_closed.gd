extends RefCounted
## 시련의 탑 is closed (사용자 결정 2026-12-10, 3 "닫기"): the original floors
## exist as Land maps but the 523 tables carry no monsters for them (0
## NpcSpawnPackTerritory relations on all 200 floor Lands; goals are only
## AnyNpcKill counts and ItemCollect), so neither the original map route nor
## the TWILIGHT "현재 지역 도전" adaptation (twilight_local, local_tower_host)
## is offered. Every entry is hidden or refused; a run saved while it was
## open ends on load with no reward and no charge. The original TrialTower
## rows themselves stay in the data.
const CLOSED: bool = true
const REASON: String = "시련의 탑은 닫혀 있습니다."

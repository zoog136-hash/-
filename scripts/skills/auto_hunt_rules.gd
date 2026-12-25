extends RefCounted
## 설정 > 조작 > 자동 탐색 / 자동 사냥 제어 (Option_Tab_Hunt): what AUTO's
## target search and automatic casts follow. The values are read again only when
## a setting changes (Prefs.revision); untouched, every rule is off.
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
## 선공 몬스터 우선 탐색.
var aggressive_first: bool = false
## 매너 모드: 타 플레이어가 먼저 공격 중인 몬스터는 자동사냥 탐색 제외.
var manner: bool = false
## PVP 시 물약 자동 사용 조건 100%.
var pvp_potion: bool = false
## 자동 사냥시 최소 잔여 HP / MP 설정, percent of the maximum (0: none).
var hp_percent: int = 0
var mp_percent: int = 0
## 최소 잔여 MP 설정 시 버프 스킬 사용.
var buffs_ignore_mp: bool = true
## Safety Zone 자동 버프 사용: on / off / Move (동작 감지).
var safe_zone: String = "on"
var _revision: int = -1

func refresh() -> void:
	if _revision == Prefs.revision: return
	_revision = Prefs.revision
	aggressive_first = Prefs.setting(Prefs.AGGRESSIVE_FIRST_KEY)
	manner = Prefs.setting(Prefs.MANNER_KEY)
	pvp_potion = Prefs.setting(Prefs.PVP_POTION_KEY)
	hp_percent = Prefs.slider_amount(Prefs.HP_MIN_KEY) if Prefs.enabled(Prefs.HP_MIN_KEY, true) else 0
	mp_percent = Prefs.slider_amount(Prefs.MP_MIN_KEY) if Prefs.enabled(Prefs.MP_MIN_KEY, true) else 0
	buffs_ignore_mp = Prefs.enabled(Prefs.MP_BUFF_KEY, true)
	safe_zone = str(Prefs.value(Prefs.SAFE_ZONE_KEY, "on"))

## 매너 모드: an AI user attacked this monster first and still fights it. A clan
## raid boss is everybody's.
func leaves(monster: TwilightMonster) -> bool:
	return manner and monster.ai_user_first and is_instance_valid(monster.ai_user_foe) and not monster.has_meta("clan523_raid")

## The automatic item settings of this moment: in PvP the HP potions go by
## 100%, whatever the slider says. 물약 자동 사용 Off stays Off.
func item_settings(world: Node, settings: Dictionary) -> Dictionary:
	refresh()
	if pvp_potion and world.ai_users != null and world.ai_users.player_in_pvp(): settings["hp_percent"] = 100
	return settings

## Around one automatic pass: what a cast in it must leave. A cast by hand
## never sees a reserve.
func begin(world: Node, buff: bool = false) -> void:
	refresh()
	if hp_percent + mp_percent == 0 or not world.player.auto_enabled or world.original_skills == null: return
	var shown: Dictionary = world.hud.character_state
	world.original_skills.auto_reserve_hp = ceili(float(shown.get("max_hp", world.max_hp)) * hp_percent / 100.0)
	if not (buff and buffs_ignore_mp): world.original_skills.auto_reserve_mp = ceili(float(shown.get("max_mp", world.max_mp)) * mp_percent / 100.0)

func end(world: Node) -> void:
	if world.original_skills == null: return
	world.original_skills.auto_reserve_hp = 0
	world.original_skills.auto_reserve_mp = 0

## Slotted buffs and items wait in a safety zone: always with Off, while the
## character stands still with 동작 감지.
func held_in_safe_zone(world: Node) -> bool:
	refresh()
	if safe_zone == "on" or world.field_map == null or not world.field_map.is_safe(world.player.global_position): return false
	return safe_zone == "off" or not (world.player.has_manual_movement() or world.player.path_index < world.player.click_path.size())

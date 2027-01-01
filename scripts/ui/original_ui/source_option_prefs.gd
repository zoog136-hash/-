extends RefCounted
## The values the original 523 설정 window (Option_All, source_main_option_window)
## stores for its rows: one ConfigFile (OPTION_PATH, section "option523"),
## keyed "<tab>/<row path>" (the row's original node path under its page),
## each value the row's original choice name ("Active" / "Inactive", "30",
## "60", "All", "Low", ...) or a 0..100 slider percent. A static cache keeps
## reads cheap for the game code that applies them (frame cap, auto-hunt
## search range, combat numbers, warnings): no file read per frame.
## Rows whose TWILIGHT owner already has a setting (master volume, HP 회복제
## auto-use, 이펙트 간소화 ...) keep that owner; only the remaining rows live here.
const OPTION_PATH="user://twilight_option523.cfg"
const SECTION="option523"

## Rows the game applies (window key -> meaning):
const FPS_KEY="sound/Content_1/FPS"
const SCREEN_KEY="sound/Content_1/Screen"
const SEARCH_KEY="control/ListView_Search/Panel_1"
const QUEST_FIRST_KEY="control/ListView_Search/Panel_2"
const AGGRESSIVE_FIRST_KEY="control/ListView_Search/Panel_3"
## 매너 모드: AUTO leaves a monster another user attacked first.
const MANNER_KEY="control/ListView_Search/Panel_4"
## PVP 시 물약 자동 사용 조건 100%.
const PVP_POTION_KEY="control/ListView_AutoControl/Panel_PotionPvp"
const POWER_SAVE_KEY="control/ListView_AutoControl/Panel_12"
## 퀵 슬롯 우선 순위 사용: AUTO skills in slot order, or in a new random order per pass.
const SLOT_ORDER_KEY="game/ListView/Panel_Priority"
## 출력 > 호칭 / 선택 대상 강조 / 발동형 스킬 이펙트 출력 범위.
const CHARACTER_NICKNAMES_KEY="output/ListView_1/Panel_CharacterNickName"
const TARGET_MARK_KEY="output/ListView_1/Panel_Target"
const INVOKE_FX_KEY="output/ListView_2/Panel_Invoke"
## 게임 > 대상 선택 상태 유지 / 픽업 셀렉터 사용 / 버추얼 패드 대상 선택.
const KEEP_TARGET_KEY="game/ListView/Panel_Maintain"
const PRESS_NAME_KEY="game/ListView/Panel_Selecter"
const PAD_SELECT_KEY="game/Nd_Select"
const PAD_RANK_KEY="game/Nd_Select/Nd_Rank/"
## 5 순위 퀘스트 몬스터: nothing to choose (pad_target_ranks).
const PAD_QUEST_RANK=5
## 조작 > 자동 사냥 제어 (auto_hunt_rules).
const HP_MIN_KEY="control/ListView_AutoControl/Panel_Hp_Minimum"
const MP_MIN_KEY="control/ListView_AutoControl/Panel_Mp"
const MP_BUFF_KEY="control/ListView_AutoControl/Panel_Mp_Skill"
const SAFE_ZONE_KEY="control/ListView_AutoControl/Panel_4"
## 오프라인 보상, in the place of the original's 파티 참여 신청 수신 (no party here).
const OFFLINE_REWARD_KEY="control/ListView_AutoControl/Panel_10"
const DRAG_LOCK_KEY="control/ListView_AutoControl/Panel_Drag"
## 조작 > 자동 획득 (loot_pickup_rules).
const LOOT_BUTTON_KEY="control/ListView_AutoGet/Panel_1"
const LOOT_EQUIPMENT_KEY="control/ListView_AutoGet/Panel_2"
const LOOT_FIRST_KEY="control/ListView_AutoGet/Panel_3"
const LOOT_POTION_KEY="control/ListView_AutoGet/Panel_4"
const LOOT_SCROLL_KEY="control/ListView_AutoGet/Panel_5"
const LOOT_ETC_KEY="control/ListView_AutoGet/Panel_6"
const LOOT_WEIGHT_KEY="control/ListView_AutoGet/Panel_7"
## The four boxes of the two rows, as original ItemAcquisitionSubCategory IDs:
## 일반 / 특수 / 장비 강화 / 던전 이동 and 재화 / 일반 재료 / 특수 재료 / 그 외.
const LOOT_BOXES={LOOT_SCROLL_KEY:[41,51,61,71],LOOT_ETC_KEY:[1,11,21,31]}
const PAD_KEY="game/ListView/Panel_Pad"
const DAMAGE_KEY="output/ListView_2/Panel_Damage"
const MISS_KEY="output/ListView_2/Panel_Miss"
## 출력 > 드롭 아이템 이름 출력 / 플레이어 캐릭터 이름 출력 (Option_Tab_Etc).
const DROP_NAMES_KEY="output/ListView_1/Panel_DropItem"
const CHARACTER_NAMES_KEY="output/ListView_1/Panel_CharacterName"
const WARN_POTION_KEY="notice/Nd_Potion"
const WARN_HP_KEY="notice/Nd_Hp"
const WARN_WEIGHT_KEY="notice/Nd_Weight"
const WARN_ATTACK_KEY="notice/Nd_Attack"

## 게임 프레임 조절: 낮음 30, 보통 60 (the TWILIGHT cap), 높음 0 (no cap: the
## display's own refresh rate).
const FPS_CAPS={"Low":30,"Normal":60,"High":0}
## 탐색 범위 in source cells around the AUTO start point (hunt_range.gd); Off has
## no limit. 60 셀 is the authored default.
const SEARCH_RADIUS={"30":30,"60":60,"90":90,"off":0}
## 자동 절전모드: minutes without a touch before the 절전 모드 screen opens
## (power_saving_mode.gd); the frames drop to the idle cap with it.
const POWER_SAVE_MSEC={"5m":300000,"30m":1800000,"60m":3600000}
## 아이템 줍기 / 장비 아이템 자동 획득: the lowest original Grade.GradeValue taken
## (고급 2, 희귀 3; the 특수 grade is above every numbered one).
const LOOT_GRADES={"All":0,"Premium":2,"Rare":3}
## 아이템 자동 획득 무게 제한: the row's own labels read 49% 이하 / 82% 이하.
const LOOT_WEIGHTS={"50%":49,"80%":82,"off":0}
## Rows nobody has touched yet show what the game does, not the authored mark:
## AUTO always collected every kind of item, at any weight, took the nearest
## monster first (also one an AI user fights), drank by the slider in PvP too, and a quick slot page always turned with a swipe.
const UNTOUCHED={
	AGGRESSIVE_FIRST_KEY:"off",MANNER_KEY:"off",PVP_POTION_KEY:"off",DRAG_LOCK_KEY:"off",OFFLINE_REWARD_KEY:"on",WARN_ATTACK_KEY:"off",
	LOOT_WEIGHT_KEY:"off",
	LOOT_SCROLL_KEY+"/Nd_Checkbox_Group/1":"on",LOOT_SCROLL_KEY+"/Nd_Checkbox_Group/2":"on",
	LOOT_SCROLL_KEY+"/Nd_Checkbox_Group/3":"on",LOOT_SCROLL_KEY+"/Nd_Checkbox_Group/4":"on",
	LOOT_ETC_KEY+"/Nd_Checkbox_Group/1":"on",LOOT_ETC_KEY+"/Nd_Checkbox_Group/2":"on",
	LOOT_ETC_KEY+"/Nd_Checkbox_Group/3":"on",LOOT_ETC_KEY+"/Nd_Checkbox_Group/4":"on",
}
## Slider rows: default percent, unit text and the value range they map to.
const SLIDERS={
	"notice/Nd_Potion":{"default":50,"min":0,"max":100,"format":"%d개 이하"},
	"notice/Nd_Hp":{"default":35,"min":5,"max":95,"format":"%d%% 미만"},
	"notice/Nd_Weight":{"default":80,"min":5,"max":100,"format":"%d%% 초과"},
	"control/ListView_AutoControl/Panel_Hp_Minimum":{"default":0,"min":0,"max":100,"format":"%d%%"},
	"control/ListView_AutoControl/Panel_Mp":{"default":0,"min":0,"max":100,"format":"%d%%"},
	"sound/Content_0/AmbientSound":{"default":100,"min":0,"max":100,"format":"%d"},
	"sound/Content_0/EffectSound":{"default":100,"min":0,"max":100,"format":"%d"},
	"sound/Content_1/WarningSound":{"default":100,"min":0,"max":100,"format":"%d"},
}

static var _cache: Dictionary={}
static var _loaded: bool=false
## Bumped on every change (callers that cache derived values compare it).
static var revision: int=0

static func _load() -> void:
	if _loaded:return
	_loaded=true
	_cache={}
	var file:=ConfigFile.new()
	if file.load(OPTION_PATH)!=OK or not file.has_section(SECTION):return
	for key: String in file.get_section_keys(SECTION):_cache[key]=file.get_value(SECTION,key)

## Drops the cache (tests that replace the file). Not named reload(): on a
## preloaded script that calls Script.reload(), which also puts revision back to 0.
static func reload_saved() -> void:
	_loaded=false
	_load()
	revision+=1

static func has(key: String) -> bool:
	_load()
	return _cache.has(key)

static func value(key: String, fallback: Variant=null) -> Variant:
	_load()
	return _cache.get(key,fallback)

static func store(key: String, stored: Variant) -> bool:
	_load()
	var file:=ConfigFile.new()
	file.load(OPTION_PATH)
	file.set_value(SECTION,key,stored)
	if preload("res://scripts/skills/save_file_writer.gd").write_text(OPTION_PATH,file.encode_to_text())!=OK:return false
	_cache[key]=stored
	revision+=1
	return true

static func enabled(key: String, fallback: bool=true) -> bool:
	var stored: Variant=value(key)
	if stored==null:return fallback
	return str(stored) in ["Active","Normal","on","true"]

## A switch of UNTOUCHED: its stored value, else what the game does.
static func setting(key: String) -> bool:
	return enabled(key,UNTOUCHED[key]=="on")

static func slider(key: String) -> int:
	var spec: Dictionary=SLIDERS.get(key,{})
	return clampi(int(value(key+"#slider",spec.get("default",0))),0,100)

## The slider's value in its own range (e.g. 5..95 %).
static func slider_amount(key: String) -> int:
	var spec: Dictionary=SLIDERS.get(key,{"min":0,"max":100})
	return int(round(lerpf(float(spec.get("min",0)),float(spec.get("max",100)),float(slider(key))/100.0)))

static func active_fps() -> int:
	return int(FPS_CAPS.get(str(value(FPS_KEY,"Normal")),60))

## Chebyshev cells of the auto-hunt search (0: no limit).
static func search_radius_cells() -> int:
	return int(SEARCH_RADIUS.get(str(value(SEARCH_KEY,"60")),60))

## The ticked ranks of 버추얼 패드 대상 선택, in order.
static func pad_ranks() -> Array[int]:
	var ranks: Array[int]=[]
	for rank: int in range(1,7):
		if rank!=PAD_QUEST_RANK and enabled(PAD_RANK_KEY+str(rank),false):ranks.append(rank)
	return ranks

static func loot_grade(key: String) -> int:
	return int(LOOT_GRADES.get(str(value(key,"All")),0))

static func loot_weight_percent() -> int:
	return int(LOOT_WEIGHTS.get(str(value(LOOT_WEIGHT_KEY,UNTOUCHED[LOOT_WEIGHT_KEY])),0))

## Milliseconds without a touch before the 절전 모드 screen and, while auto
## hunting, the idle frame cap (0: never, the authored default).
static func power_save_msec() -> int:
	return int(POWER_SAVE_MSEC.get(str(value(POWER_SAVE_KEY,"off")),0))

## 설정 > 환경 > 효과음: the gain (dB) the effect voices add to their own.
static func effect_gain_db() -> float:
	return linear_to_db(maxf(0.001,float(slider("sound/Content_0/EffectSound"))/100.0))

static func damage_numbers() -> bool:
	return enabled(DAMAGE_KEY,true)

static func miss_numbers() -> bool:
	return enabled(MISS_KEY,true)

static func drop_item_names() -> bool:
	return enabled(DROP_NAMES_KEY,true)

static func character_names() -> bool:
	return enabled(CHARACTER_NAMES_KEY,true)

## 추정: the original pages show it On (사냥) and Off (게임); On is how the
## game always played.
static func quickslot_in_order() -> bool:
	return enabled(SLOT_ORDER_KEY,true)

## 발동형 스킬 이펙트 출력 범위. Only the player's own skills trigger with a
## picture here, so 모든 캐릭터 and 내 캐릭터만 look the same.
static func invoke_effects() -> bool:
	return str(value(INVOKE_FX_KEY,"All"))!="Hide"

static func virtual_pad() -> bool:
	return enabled(PAD_KEY,true)

## {vibrate, amount} of a 알림 warning row (Nd_Potion / Nd_Hp / ...).
static func warning(key: String) -> Dictionary:
	return {"vibrate":enabled(key,UNTOUCHED.get(key,"on")=="on"),"amount":slider_amount(key) if SLIDERS.has(key) else 0}

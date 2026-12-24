extends RefCounted
## 오림의 흔적 entry screen data (source_main_dungeon_window's 오림 page, its
## hero popup, dungeon_play_service's entry quote): the original rows of the
## chapter and hero pictures, the hero cards and the client's sentences.
## Reads only. Rules stay in orim523_run.gd and dungeon_play_service.gd.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const RUN = preload("res://scripts/orim523/orim523_run.gd")

## true (user decision 2026-12-24, the original way): the five
## UIOrimsTrailCharacter rows, four heroes and the 히든 캐릭터 card, which is one
## of all six heroes drawn at the entry. false: one card per hero (the decision of
## 2026-11-13). The odds are 추정: no original page prints them, the weights are
## OrimsTrailCharacter.Probability (175 x4, 150 x2 = 17.5% / 15%).
const HIDDEN_AS_ONE_CARD := true
## The day's extra tries (user decision 2026-12-24, the original way): normal and
## hard share settings.attempts free ones, then this many can be charged. "추가
## 1회" is the client's own notice. The price is 추정: OrimsTrailConstant rows 42,
## 52, 62 hold 4 (다이아), 50 and 1 without naming them, and players' posts of three
## countries say 50 다이아.
const EXTRA_TRIES := 1
const EXTRA_TRY_CURRENCY := 4
const EXTRA_TRY_COST := 50
## The drawn card's id in the menu (its row names no OrimsTrailCharacter).
const DRAW_ID := 900000
## UIOrimsTrailCharacter row of the 히든 캐릭터 card.
const HIDDEN_ROW := 43

## UITextData_Korean sentences of this screen: id -> the same text for a
## launch without the tables.
const TEXTS := {
	44854:"이전 스테이지를 클리어해야 합니다.",
	51982:"캐릭터를 선택하세요.",
	51992:"레벨 {0} 이상의 캐릭터만 입장 가능합니다.",
	52002:"1일 이용 가능한 모든 횟수를 소진하였습니다.",
	52042:"오림의 흔적에 도전하시겠습니까?",
	52052:"오림의 흔적 도전 횟수를 1회 충전 하시겠습니까?",
	52062:"오림의 흔적 진행을 포기하시겠습니까?",
}

static func text(id: int, value: String = "") -> String:
	var found: String = "" if SOURCE.not_installed() else str(SOURCE.row("UITextData_Korean",id).get("Description","")).strip_edges()
	return (found if not found.is_empty() else str(TEXTS.get(id,""))).replace("{0}",value)

## UIStaticTextData_Korean MISSION_DUNGEON_TRACESORIM\LABEL_NOTICE (constants:
## its key TextDesc has no index to read by), without what this game does not
## do: the ended season's dates (도전 기간 : 2026.09.09 ~ 2026.09.23), "스테이지
## 진행 정보는 이벤트 종료 후 초기화" and "(서버 통합 계정 기준)".
const NOTICE_RESET := "오림의 흔적에서는 캐릭터의 모든 능력치가 초기화됩니다."
const NOTICE_TRIES := "하루 기본 %d회, 추가 %d회 도전 가능하며, 미사용한 도전 횟수는 다음날 초기화 되어 소멸됩니다."
const NOTICE_HIDDEN := "오림의 흔적 플레이 중 스킬 새로 고침 시, 정해진 확률에 따라 숨겨진 스킬을 습득할 수 있습니다."
const NOTICE_SYNERGY := "4개의 특정한 스킬 조합 조건을 만족하면, 시너지 스킬이 활성화됩니다."

static func notice(attempts: int) -> String:
	return "1. %s\n2. %s\n3. %s\n4. %s" % [NOTICE_RESET, NOTICE_TRIES % [attempts,EXTRA_TRIES], NOTICE_HIDDEN, NOTICE_SYNERGY]

static func _i(value: Variant) -> int:
	return int(value) if typeof(value) in [TYPE_INT,TYPE_FLOAT] else 0

static func _described(id: Variant) -> String:
	return "" if _i(id) <= 0 else str(SOURCE.row("DescData_Korean",_i(id)).get("Description","")).replace("\r\n","\n").strip_edges()

## AssetView ID of a chapter's background (UIOrimsTrailStage.StageBgAssetID).
static func chapter_asset(stage_index: int) -> int:
	for row: Dictionary in SOURCE.related("UIOrimsTrailStage","OrimsTrailStageIndex",stage_index):
		return _i(row.get("StageBgAssetID"))
	return 0

## AssetView ID of a payment's picture (Currency.AssetID).
static func currency_asset(currency: int) -> int:
	return _i(SOURCE.row("Currency",currency).get("AssetID"))

## AssetView ID of an Icon row (Icon.AssetID).
static func icon_asset(icon: int) -> int:
	return _i(SOURCE.row("Icon",icon).get("AssetID"))

## [r, g, b] 0-255 of UIOrimsTrailCharacter.ColorID, [] without one. The
## column holds ColorTable IDs (their Names are UIOrimsTrailCharacter_<ID>_ColorID).
static func _rgb(color_id: int) -> Array:
	var value: String = str(SOURCE.row("ColorTable",color_id).get("Value",""))
	if value.length() != 6 or not value.is_valid_hex_number(): return []
	return [value.substr(0,2).hex_to_int(), value.substr(2,2).hex_to_int(), value.substr(4,2).hex_to_int()]

static var _cards: Dictionary = {}

## The hero popup's cards in menu order: {id, name, subtitle, story, skill,
## effect, rgb, picture (CharacterImageAssetID), portrait (PortraitAssetID, 0
## for the drawn card), icon (the starting skill's, also an AssetView ID), drawn}.
static func cards() -> Array[Dictionary]:
	var sha: String = str(SOURCE.identity().get("source_sha256",""))
	if _cards.get("sha","") == sha and _cards.has("list"): return _cards.list
	var found: Array[Dictionary] = []
	if not sha.is_empty():
		for hero: Dictionary in RUN.selectable({"characters":RUN.MODEL.menu_characters()}):
			if HIDDEN_AS_ONE_CARD and bool(hero.hidden): continue
			found.append(_hero_card(hero))
		if HIDDEN_AS_ONE_CARD: found.append(_ui_card(SOURCE.row("UIOrimsTrailCharacter",HIDDEN_ROW),DRAW_ID))
	_cards = {"sha":sha,"list":found}
	return found

static func card(id: int) -> Dictionary:
	for entry: Dictionary in cards():
		if int(entry.id) == id: return entry
	return {}

static func _ui_card(ui: Dictionary, id: int) -> Dictionary:
	return {"id":id, "name":str(ui.get("Name","")), "subtitle":str(ui.get("SubTitle","")), "story":_described(ui.get("StoryDescID")),
		"skill":_described(ui.get("SkillInfoDescID")), "effect":_described(ui.get("EffectDescID")), "rgb":_rgb(_i(ui.get("ColorID"))),
		"picture":_i(ui.get("CharacterImageAssetID")), "portrait":0, "icon":icon_asset(_i(ui.get("IconID"))), "drawn":id == DRAW_ID}

## 제온 and 메이브 have no UIOrimsTrailCharacter row of their own: their card
## takes the picture, colour and story of the 히든 캐릭터 row (its story tells
## and subtitle tell both) and the name, skill and skill picture of their own rows.
static func _hero_card(hero: Dictionary) -> Dictionary:
	var row: Dictionary = SOURCE.row("OrimsTrailCharacter",int(hero.id))
	var entry: Dictionary = {}
	if not bool(hero.hidden):
		for ui: Dictionary in SOURCE.related("UIOrimsTrailCharacter","OrimsTrailCharacterID",int(hero.id)):
			entry = _ui_card(ui,int(hero.id))
	else:
		entry = _ui_card(SOURCE.row("UIOrimsTrailCharacter",HIDDEN_ROW),int(hero.id))
		entry.name = str(hero.name)
		var start: Dictionary = SOURCE.row("OrimsTrailSpellClass",_i(row.get("OrimsTrailSpellClassID")))
		entry.skill = "[%s]" % str(SOURCE.row("OrimsTrailSpellGroup",_i(start.get("SpellGroupID"))).get("Name",""))
		# No original short effect sentence: the card's two lines cannot hold
		# the skill's own description.
		entry.effect = entry.skill
		var first: Dictionary = {}
		for cast: Dictionary in SOURCE.related("OrimsTrailMultipleSpellCastGroupEntity","CastGroupID",_i(start.get("CastGroupID"))):
			if first.is_empty() or _i(cast.get("Order")) < _i(first.get("Order")): first = cast
		entry.icon = icon_asset(_i(SOURCE.row("SpellClass",_i(first.get("SpellClassID"))).get("IconID")))
	if entry.is_empty(): return {"id":int(hero.id), "name":str(hero.name), "subtitle":"", "story":"", "skill":"", "effect":"", "rgb":[], "picture":0, "portrait":0, "icon":0, "drawn":false}
	entry.portrait = _i(row.get("PortraitAssetID"))
	return entry

## The hero a run starts with: `id` itself, or for the drawn card one hero by
## OrimsTrailCharacter.Probability (their sum is the whole).
static func hero_of(model: Dictionary, id: int, rng: RandomNumberGenerator) -> int:
	if id != DRAW_ID: return id
	var whole: int = 0
	for hero: Dictionary in model.get("characters",[]): whole += int(hero.get("probability",0))
	if whole <= 0: return 0
	var at: int = rng.randi_range(0,whole-1)
	for hero: Dictionary in model.characters:
		at -= int(hero.get("probability",0))
		if at < 0: return int(hero.id)
	return 0

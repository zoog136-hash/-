extends RefCounted
## The original 523 상점 product 클래스 성별 변경 (MarketPurchase_Korean 85582,
## 이벤트 tab, 800 다이아, once a month): the character's class keeps everything
## and takes its other sex (ClassAssets / Gender 1 남, 2 여).
##
## The product gives no item: MarketProduct 117762 is Unit 281
## (AdditionalServiceID) 82. The original server changes the character after it
## was logged out ("구매 시 접속 종료"); here the change is part of the paying
## save, and the player goes to the character selection, from where the
## character is built anew with its new sex.
##
## Refused as CLASSGENDERCHANGE_TAB_NOTICE and DescData 1556742 say: inside a
## 월드 던전 and for a class of one sex (마검사). The line about 확정 대기 skill
## cards is hidden in the original csb (Label_Notice_1_4) and is not applied.
const SRC = preload("res://scripts/resources/current523_definition_rows.gd")
const PURCHASE: int = 85582
## MarketProduct.UnitID "AdditionalServiceID" and this service's ID.
const SERVICE_UNIT: int = 281
const SERVICE: int = 82
## MarketPurchaseRestriction type 12 stands only on service offers (1241 rows,
## most of them server moves). No table names it; the conditions the original
## texts give are refusal() below.
const SERVICE_RULE: int = 12
const WORLD_DUNGEON: int = 274
const MALE: int = 1
const FEMALE: int = 2

## {character, from, to} while the one save that pays for a change is written.
## Everything else that would store another sex stays refused.
static var _change: Dictionary = {}
## The original line the character selection shows once after a change.
static var _farewell: String = ""

static func text(table: String, id: int, fallback: String) -> String:
	var found: String = "" if SRC.not_installed() else str(SRC.row(table, id).get("Description", "")).replace("\r", "").strip_edges()
	return found if not found.is_empty() else fallback

static func question() -> String:
	return text("UITextData_Korean", 52782, "클래스 성별 변경을 구매하시겠습니까?\n상품을 구매하면 변경을 위해 접속이 종료됩니다.")

static func failed() -> String:
	return text("UITextData_Korean", 52712, "클래스 성별 변경 요청이 실패했습니다.")

## "기사(여)", the {0}({1}) of UITextData 45201.
static func title(job: String, gender: int) -> String:
	return "%s(%s)" % [job, "남" if gender == MALE else "여"]

static func sentence(job: String, gender: int) -> String:
	return text("UITextData_Korean", 45201, "{0}({1}) 클래스로 변경합니다.").replace("{0}", job).replace("{1}", "남" if gender == MALE else "여")

## The sex the character can change to, 0 without one.
static func other(world: Object) -> int:
	var now: int = int(world.get("source_gender_id"))
	if now not in [MALE, FEMALE]: return 0
	var next: int = FEMALE if now == MALE else MALE
	return next if next in world.source_class_genders(str(world.get("job_class"))) else 0

## "" when the character may buy the change now.
static func refusal(world: Object) -> String:
	if world == null: return failed()
	if other(world) == 0:
		return text("UITextData_Korean", 52722, "{0} 클래스는 구매할 수 없습니다.").replace("{0}", str(world.get("job_class")))
	# The sex is part of the account's character record.
	if world.CHARACTER_ACCOUNT.session.is_empty(): return failed()
	if world.death_recovery.blocked() or int(world.hp) <= 0: return "사망한 상태에서는 이용할 수 없습니다."
	if in_world_dungeon(int(world.orim_current_land().get("land_id", -1))):
		return text("UIErrorTextData_Korean", 16552, "월드 던전에서는 이용할 수 없습니다.")
	return ""

static func in_world_dungeon(land_id: int) -> bool:
	if land_id <= 0 or SRC.not_installed(): return false
	for link: Dictionary in SRC.related("CompetitionDungeonLand", "LandID", land_id):
		if int(SRC.row("CompetitionDungeon", int(link.get("CompetitionDungeonID", 0))).get("DungeonCategoryID", 0)) == WORLD_DUNGEON: return true
	return false

## --- The offer in the shop's own rules ------------------------------------------

static func is_service(purchase_id: int, product: Dictionary) -> bool:
	return purchase_id == PURCHASE and int(product.get("UnitID", 0)) == SERVICE_UNIT and int(product.get("ClassID", 0)) == SERVICE and int(product.get("Amount", 0)) == 1

static func is_service_rule(purchase_id: int, row: Dictionary) -> bool:
	return purchase_id == PURCHASE and int(row.get("MarketRestrictionTypeId", 0)) == SERVICE_RULE and int(row.get("Value", 0)) == 1

## "각 서버별 매월 1회" (DescData 1556742): once a month for all characters of
## the account together. The others cannot play meanwhile, so their purchases
## are read once, on entry. `account`: the save's account part, if any.
static func bought_elsewhere(account: Variant) -> Array:
	var result: Array = []
	if not account is Dictionary: return result
	for record: Variant in account.get("characters", []):
		if not record is Dictionary or record.get("id") == account.get("selected") or not record.get("state") is Dictionary: continue
		var shop: Variant = record.state.get("source_shop")
		var purchases: Variant = shop.get("purchases") if shop is Dictionary else null
		var rows: Variant = purchases.get(str(PURCHASE)) if purchases is Dictionary else null
		if not rows is Array: continue
		for row: Variant in rows:
			if row is Dictionary and row.has_all(["at", "quantity"]): result.append({"at":int(row.at), "quantity":int(row.quantity)})
	return result

## --- The one save that stores another sex ---------------------------------------

static func begin(character: String, from: int, to: int) -> bool:
	if not _change.is_empty() or character.is_empty() or from == to or not from in [MALE, FEMALE] or not to in [MALE, FEMALE]: return false
	_change = {"character":character, "from":from, "to":to}
	return true

static func end() -> void:
	_change = {}

## The sex the save now being written may store for a character of sex `from`.
static func stored_gender(from: int) -> int:
	return int(_change.to) if not _change.is_empty() and int(_change.from) == from else from

## Whether that save changes the account's record of `character` (sex `from`) to `asked`.
static func stores(character: String, from: int, asked: Variant) -> bool:
	return not _change.is_empty() and _change.character == character and int(_change.from) == from and (asked is int or asked is float) and int(asked) == int(_change.to)

## --- After the save -----------------------------------------------------------------

## Leaves for the character selection. When that cannot be done the character
## is redrawn where it stands.
static func leave(world: Object) -> bool:
	_farewell = text("UIErrorTextData_Korean", 28032, "클래스 성별 변경 요청으로\n캐릭터 접속이 종료되었습니다.")
	if world.return_to_character_lobby(): return true
	_farewell = ""
	world._sync_card_class_variant()
	world._invalidate_equipment_static()
	world._restore_equipped_visuals()
	world._update_hud("gender_change523.leave")
	return false

static func take_farewell() -> String:
	var result: String = _farewell
	_farewell = ""
	return result

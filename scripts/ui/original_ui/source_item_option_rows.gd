extends RefCounted
## The option lines an original 523 item tooltip shows, read from the
## original definition rows (no TWILIGHT labels or field list):
##   ItemBonus (ItemClassID, IsPossession false) -> Bonus -> BonusType
##   -> UIBonusTypeView (same ID): IsShowOnToolTip, DescID (the line's name),
##   DescPriority, ValuePrefixDescID ("+" / "-"), Denominator, UnitDescID ("%").
## A Bonus listed in HideToolTipBonus is not shown. A TrueFalse unit
## ("양손 무기", "관통 효과") is its name alone. A SpecialResistanceType /
## ElementalResistanceType application puts its target's DescID before the
## name ("스턴" + "적중" -> "스턴 적중", "땅" + "속성 저항" -> "땅 속성 저항").
## Order: the view's DescPriority 1..4 first (작은 대상 대미지 1, 큰 대상
## 대미지 2, 무기 명중 3, 추가 대미지 4; AC 1), then the remaining lines in
## ItemBonus row order. [] when the definitions are not installed or the item
## has no shown option, so callers keep their record fallback.
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const FISHING=preload("res://scripts/content523/angling_removed523.gd")
const TARGET_TABLES: Dictionary={"SpecialResistanceType":"SpecialResistanceType","ElementalResistanceType":"ElementalType"}
static var _hidden: Dictionary={}
static var _hidden_generation: int=-1

static func _whole(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value))

static func _desc(id: Variant) -> String:
	if not _whole(id) or int(id)<=0:return ""
	return str(SOURCE.row("DescData_Korean",int(id)).get("Description","")).strip_edges()

static func _hidden_bonuses() -> Dictionary:
	var generation: int=SOURCE.cache_generation()
	if generation!=_hidden_generation:
		_hidden={}
		for row: Variant in SOURCE.rows("HideToolTipBonus"):
			if row is Dictionary and _whole(row.get("BonusID")):_hidden[int(row.BonusID)]=true
		_hidden_generation=generation
	return _hidden

## [[name, value], ...] in the original tooltip order.
static func rows(item_class_id: int) -> Array:
	if item_class_id<=0 or SOURCE.not_installed():return []
	var hidden: Dictionary=_hidden_bonuses()
	var first: Array=[]
	var rest: Array=[]
	var links: Array=SOURCE.related("ItemBonus","ItemClassID",item_class_id)
	links.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("ID",0))<float(b.get("ID",0)))
	for link: Dictionary in links:
		if link.get("IsPossession")!=false or not _whole(link.get("BonusID")):continue
		if hidden.has(int(link.BonusID)):continue
		var line: Dictionary=line_of(SOURCE.row("Bonus",int(link.BonusID)))
		if line.is_empty():continue
		if int(line.priority)>0:first.append(line)
		else:rest.append(line)
	first.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.priority)<int(b.priority))
	var out: Array=[]
	for line: Dictionary in first+rest:out.append([line.name,line.value])
	return out

## One Bonus row as {name, value, priority}, or {} when its view hides it.
static func line_of(bonus: Dictionary) -> Dictionary:
	if bonus.is_empty() or not _whole(bonus.get("BonusTypeID")) or not _whole(bonus.get("Value")):return {}
	var view: Dictionary=SOURCE.row("UIBonusTypeView",int(bonus.BonusTypeID))
	if view.is_empty() or view.get("IsShowOnToolTip")!=true or str(SOURCE.row("BonusType",int(bonus.BonusTypeID)).get("Name","")).begins_with(FISHING.BONUS_PREFIX):return {}
	var name: String=_desc(view.get("DescID"))
	if name.is_empty():return {}
	var application: String=str(SOURCE.row("BonusApplicationType",int(bonus.get("BonusApplicationTypeID",0))).get("Name","")) if _whole(bonus.get("BonusApplicationTypeID")) and int(bonus.BonusApplicationTypeID)>0 else ""
	if not application.is_empty():
		if not TARGET_TABLES.has(application):return {}
		var target: String=_desc(SOURCE.row(TARGET_TABLES[application],int(bonus.get("BonusApplicationTargetID",0))).get("DescID"))
		if target.is_empty():return {}
		name=target+" "+name
	var unit: String=str(SOURCE.row("Unit",int(view.get("UnitID",0))).get("Name","")) if _whole(view.get("UnitID")) else ""
	var value: String=""
	if unit=="TrueFalse":
		if int(bonus.Value)==0:return {}
	elif unit in ["Value","Percentage","ValuePercent","Weight"]:
		var amount: float=float(bonus.Value)
		if _whole(view.get("Denominator")) and int(view.Denominator)>0:amount/=float(view.Denominator)
		var prefix: String=_desc(view.get("ValuePrefixDescID"))
		# The prefix is the sign of a positive value ("+" bonus, "-" for AC);
		# a negative value (무기 명중 -3) shows its own sign instead of "+-3".
		if amount<0.0:
			amount=-amount
			prefix={"+":"-","-":"+"}.get(prefix,"-")
		var number: String=str(int(amount)) if is_equal_approx(amount,roundf(amount)) else String.num(amount,2)
		value=prefix+number+_desc(view.get("UnitDescID"))
	else:return {}
	return {"name":name,"value":value,"priority":int(view.get("DescPriority",0)) if _whole(view.get("DescPriority")) else 0}

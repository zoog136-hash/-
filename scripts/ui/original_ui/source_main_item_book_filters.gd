extends RefCounted
## The 523 collection UI's category and effect vocabulary. This is a read-only
## view of the authenticated definitions used by the existing ItemBook runtime.
const WEIGHT_RULE = preload("res://scripts/combat/weight_penalty523.gd")

var _source: Object
var categories: Array[Dictionary] = []
var effects: Array[Dictionary] = []
var _tabs: Dictionary = {}
var _category_by_grade: Dictionary = {}
var _effect_names: Dictionary = {}
var _bonus_types: Dictionary = {}

func _init(source: Object) -> void:
	_source = source
	var reader: RefCounted = source.reader
	for row: Dictionary in reader.rows("ItemBookCollectionMainTabType"):
		_tabs[str(row.Name)] = int(row.ID)
	for row: Dictionary in reader.rows("ItemBookCollectionSubCategory"):
		_category_by_grade[Vector2i(int(row.MainTabType),int(row.Grade))] = int(row.SubCategory)
	for row: Dictionary in reader.rows("UIItemBookDisplayTabCategory"):
		if not row.get("IsVisible",false) or not source.server_allowed(int(row.get("ServerLimitSetID",0))):continue
		var name: String = _name(int(row.DescID))
		if not name.is_empty():categories.append({"id":int(row.ID),"name":name,"priority":int(row.DisplayPriority)})
	categories.sort_custom(_by_priority)
	for row: Dictionary in reader.rows("CollectionBonusFilter"):
		if not row.get("UseItemBook",false):continue
		var id: int = int(row.BonusTypeID)
		var name_id: int = int(row.get("DisplayDescID",0))
		if name_id == 0:name_id = int(reader.row("BonusType",id).get("DescID",0))
		var name: String = _name(name_id)
		if name.is_empty():continue
		if id == WEIGHT_RULE.FREE_BONUS_ID:name = WEIGHT_RULE.shown(name)
		_effect_names[id] = name
		effects.append({"id":id,"name":name,"priority":int(row.Priority)})
	effects.sort_custom(_by_priority)

static func _by_priority(a: Dictionary,b: Dictionary) -> bool:
	if int(a.priority)==int(b.priority):return int(a.id)<int(b.id)
	return int(a.priority)<int(b.priority)

func _name(id: int) -> String:
	return str(_source.reader.row("DescData_Korean",id).get("Description","")).strip_edges()

func category(tab: String,grade: int) -> int:
	return int(_category_by_grade.get(Vector2i(int(_tabs.get(tab,0)),grade),0))

func name_of_effect(id: int) -> String:
	return str(_effect_names.get(id,""))

func matches_effect(row: Dictionary, selections: Array[int]) -> bool:
	if row.owner=="growth96":
		for effect: Dictionary in row.effects:
			if int(effect.raw.BonusTypeID) in selections:return true
	else:
		for link: Dictionary in _source.collection(str(row.id)).get("effect_links",[]):
			var id: int = int(link.bonus_id)
			if not _bonus_types.has(id):
				_bonus_types[id] = int(_source.reader.row("Bonus",id).get("BonusTypeID",0))
			if _bonus_types[id] in selections:return true
	return false

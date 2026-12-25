extends RefCounted
## What the original level-up card of one 오림 skill shows. The first SpellClass
## of its cast group (Order 1) supplies the picture (IconID) and the text
## (EffectDescID), OrimsTrailSpellClass the name and its colour (NameColorID).
## Its own file: orim523.gd is an input of the dungeon523 startup bake.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")

static func _i(value: Variant) -> int:
	return int(value) if typeof(value) in [TYPE_INT,TYPE_FLOAT] else 0

## {title, effect, spell, color, type, max, hidden} of skill `gid` at `level`,
## read once per level; {} for a level the tables lack.
static func view(model: Dictionary, gid: int, level: int) -> Dictionary:
	var views: Dictionary = model.get_or_add("card_views",{})
	var key: String = "%d:%d" % [gid,level]
	if views.has(key): return views[key]
	var group: Dictionary = model.get("groups",{}).get(gid,{})
	var row: Dictionary = group.get("levels",{}).get(level,{})
	if row.is_empty(): return {}
	var cast: Array = model.casts.get(_i(row.get("cast_group")),[])
	var spell: int = int(cast[0].spell) if not cast.is_empty() else 0
	var found: Dictionary = {"title":title(str(row.get("name",""))),"spell":spell,"type":str(group.get("type","")),
		"effect":str(_row("DescData_Korean",_i(_row("SpellClass",spell).get("EffectDescID"))).get("Description","")).replace("\r",""),
		"color":_rgb(_i(_row("OrimsTrailSpellClass",_i(row.get("id"))).get("NameColorID"))),
		"max":level>=int(group.get("max_level",level)),"hidden":bool(row.get("hidden",false))}
	views[key] = found
	return found

static func _row(table: String, id: int) -> Dictionary:
	return {} if id<=0 or SOURCE.not_installed() else SOURCE.row(table,id)

## "파이어 볼(Lv 0)" -> "파이어 볼": the level has its own label on the card.
static func title(name: String) -> String:
	var at: int = name.rfind("(")
	return name.left(at).strip_edges() if at>0 and name.substr(at+1).strip_edges().to_lower().begins_with("lv") else name

## ColorTable.Value (Type 1 = RGB888 hex, some rows with "#") as [r, g, b];
## [] keeps the authored colour.
static func _rgb(id: int) -> Array:
	var row: Dictionary = _row("ColorTable",id)
	var hex: String = str(row.get("Value","")).trim_prefix("#")
	if _i(row.get("Type"))!=1 or hex.length()!=6 or not Color.html_is_valid(hex): return []
	var color: Color = Color.html(hex)
	return [color.r8,color.g8,color.b8]

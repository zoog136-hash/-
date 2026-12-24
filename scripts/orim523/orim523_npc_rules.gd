extends RefCounted
## What the Orim run needs of its monsters beyond orim523.gd's model: the Land's
## damage bonus, their speed, the healing sphere and the opal box. Added to the
## same cached model once, when a run needs it. Its own file: orim523.gd is an
## input of the dungeon523 startup bake, and a change there makes every phone
## build that bake again.
const MODEL = preload("res://scripts/orim523/orim523.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
## NpcAttributeTypeID numbers the Orim NPC rows use. The original has no name
## table for them: 692 points at the move-speed BuffClass (72032 … 73731), 31 at
## the healing sphere's SpellClass 76512, 702 is 2 on every 오팔 상자; 43 (2 on
## the healing sphere) read as its approach distance in cells is an inference.
const NPC_SPEED_BUFF := 692
const NPC_SPELL := 31
const NPC_LEVEL_BONUS := 702
const NPC_APPROACH_CELLS := 43
const ADDED := "npc_rules"

static func installed() -> Dictionary:
	return extend(SOURCE,MODEL.installed())

static func _i(value: Variant) -> int:
	return int(value) if typeof(value) in [TYPE_INT,TYPE_FLOAT] else 0

## Adds to `data` (MODEL.build's result) stages[].npc_damage and npc[].speed_pct,
## heal, approach_cells, level_bonus, solid; returns `data`.
static func extend(src: Variant, data: Dictionary) -> Dictionary:
	if not data.get("ok",false) or data.has(ADDED): return data
	var units: Dictionary = {}
	for row: Dictionary in src.rows("Unit"): units[_i(row.ID)] = str(row.get("Name",""))
	var denominators: Dictionary = {}
	for row: Dictionary in src.rows("UIUnit"): denominators[_i(row.get("UnitID"))] = _i(row.get("Denominator"))
	var targeting: Dictionary = {}
	for row: Dictionary in src.rows("TargettingType"): targeting[_i(row.ID)] = str(row.get("Name",""))
	var attribute_names: Dictionary = {}
	for row: Dictionary in src.rows("LandAttributeType"): attribute_names[_i(row.ID)] = str(row.get("Name",""))
	for stage: Dictionary in data.stages.values():
		stage["npc_damage"] = _land_damage(src,int(stage.land_id),units,denominators,attribute_names)
	for npc_id: int in data.npc:
		var npc: Dictionary = data.npc[npc_id]
		var attributes: Dictionary = {}
		for attribute: Dictionary in src.related("NpcAttribute","NpcClassID",npc_id): attributes[_i(attribute.get("NpcAttributeTypeID"))] = _i(attribute.get("Value"))
		var speed_buff: int = int(attributes.get(NPC_SPEED_BUFF,0))
		npc["speed_pct"] = _buff_sum(src,speed_buff,"MoveSpeedBonus","MoveSpeedDecrease",units,denominators) if speed_buff>0 else 0.0
		npc["heal"] = int(MODEL._spell(src,int(attributes[NPC_SPELL]),units,denominators,targeting).get("effects",{}).get("damage",0)) if attributes.has(NPC_SPELL) else 0
		npc["approach_cells"] = int(attributes.get(NPC_APPROACH_CELLS,0))
		npc["level_bonus"] = int(attributes.get(NPC_LEVEL_BONUS,0))
		npc["solid"] = npc.row.get("IsOccupyLandTile",true)!=false
	data[ADDED] = true
	return data

## Sum of one bonus over a BuffClass: `plus` minus `minus`, a percentage unit
## through its UIUnit denominator (150.0 = +150 %), a value unit as it is.
static func _buff_sum(src: Variant, buff_id: int, plus: String, minus: String, units: Dictionary, denominators: Dictionary) -> float:
	var total: float = 0.0
	for link: Dictionary in src.related("BuffBonus","BuffClassID",buff_id):
		var bonus: Dictionary = MODEL._one(src,"Bonus",_i(link.get("BonusID")))
		var type: Dictionary = MODEL._one(src,"BonusType",_i(bonus.get("BonusTypeID")))
		var name: String = str(type.get("Name",""))
		if name!=plus and (minus.is_empty() or name!=minus): continue
		var value: float = float(_i(bonus.get("Value")))
		if str(units.get(_i(type.get("UnitID")),""))=="Percentage":
			var denominator: int = int(denominators.get(_i(type.get("UnitID")),0))
			if denominator<=0: continue
			value /= float(denominator)
		total += value if name==plus else -value
	return total

## The NpcBuff the Land gives its NPCs (LandAttribute): their melee damage bonus.
static func _land_damage(src: Variant, land_id: int, units: Dictionary, denominators: Dictionary, attribute_names: Dictionary) -> int:
	var total: float = 0.0
	for row: Dictionary in src.related("LandAttribute","LandID",land_id):
		if str(attribute_names.get(_i(row.get("LandAttributeTypeID")),""))=="NpcBuff": total += _buff_sum(src,_i(row.get("Value")),"MeleeDamage","",units,denominators)
	return int(round(total))

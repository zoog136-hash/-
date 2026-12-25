extends RefCounted
## The published whole-point index is still a compatibility boundary. At
## runtime keep 523 fractions until the whole bag is added up. The factor
## two lets TWILIGHT halve odd ammunition before rounding. No save field.
const OPTIONS=preload("res://scripts/item_options.gd")
const FIELDS=preload("res://scripts/loot/current523_native_fields.gd")
const AMMO=preload("res://scripts/shop/source523_ammo.gd")
const MAX_UNITS: int=9223372036854775807
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
## Holy waters (축복의 성수 소·중·특대, 지배의 탑: Weight 0) and awakening books
## (각성서: Weight 63) are kept under records of their own owners, which carry
## no original weight: their ItemClass.Weight is read by ID.
const ORIGINAL_ROW_IDS: Array[int]=[117284,117294,118143,163724,75184,75194,95624,118992]
var _pinned: Dictionary={}
var scale: int=2
var _numerator: int=0
var _ammo: Dictionary={}

var _policy: Dictionary={}
var _rows: Dictionary={}
var _weights: Dictionary={}
var _expected: Dictionary={}

func reset(policy: Dictionary, original_names: Dictionary={}) -> void:
	_policy=policy
	_rows.clear()
	_weights.clear()
	_expected.clear()
	_ammo.clear()
	_pinned.clear()
	scale=2*maxi(1,int(policy.get("source_units_denominator",1)))
	_numerator=maxi(0,int(policy.get("points_numerator",0)))
	# Unit.Weight → UIUnit.Denominator 100. The existing baked 3/351
	# estimate identifies the old whole-point index, never the runtime unit.
	if policy.get("mode")=="twilight_estimate" and _numerator==3 and scale==702:
		scale=200
		_numerator=1

	# Explicit name bindings in item_weight_rules have both original and
	# rounded host values. Do not reinterpret ordinary overrides.
	if _numerator>0:
		for key: String in original_names:
			var row: Dictionary=original_names[key]
			if row.has("source_weight_raw"):
				_remember(key,int(row.source_weight_raw),int(row.points))

func _remember(key: String, raw: int, expected: int) -> void:
	@warning_ignore("integer_division")
	if _numerator<=0 or raw<0 or raw>MAX_UNITS/2/_numerator:return
	var units: int=raw*2*_numerator
	_weights[key]=units
	_expected[key]=expected

func _resolve(key: String) -> void:
	var row: Dictionary=_rows[key]
	_rows.erase(key)
	var proof: Dictionary=OPTIONS._bulk_source_weight_input(row,_policy)
	if proof.get("ok",false):
		var compact: Dictionary=FIELDS._weight_fields_for_binding(row)
		_remember(key,int(compact.source_weight),int(proof.weight))

## UI labels must not round a just-below-limit bag into the next band.
## State has already passed through a float for compatibility with old HUDs.
static func displayed_percent(current: float, capacity: float, factor: int=1) -> float:
	if capacity<=0:return 0.0
	return floorf(current*100.0*factor/capacity+0.000000001)/factor

static func is_ammunition(record: Dictionary) -> bool:
	return AMMO.FAMILIES.has(int(record.get("source_item_class_id",0))) or (record.get("source_m_native_item",false) and FIELDS.field(record,"source_category_name") in ["Arrow","Bullet","Sting"])

func track(record: Dictionary) -> void:
	var key: String=str(record.get("name",""))
	if not key.is_empty() and record.get("source_projection")=="current523_original_typed_game_dto_v1":
		_rows[key]=record
		_weights.erase(key)
		_expected.erase(key)

func register(record: Dictionary) -> void:
	var key: String=str(record.get("name",""))
	if key.is_empty():return
	if not is_ammunition(record):
		if record.get("source_m_native_item",false):track(record)
		return
	var raw: Variant=FIELDS.field(record,"source_weight",record.get("source_weight_raw"))
	_ammo[key]=-1
	if _numerator>0 and (raw is int or raw is float) and raw>=0 and raw==floorf(float(raw)):
		_ammo[key]=int(raw)*_numerator
	if record.get("source_m_native_item",false):
		_ammo[key+" · 축복"]=_ammo[key]
		_ammo[key+" · 저주"]=_ammo[key]

## `key` weighs what the original row `id` says. Read on the first weighing.
func pin(key: String, id: int) -> void:
	if not key.is_empty():_pinned[key]=id

func _resolve_pinned(key: String, index: Dictionary) -> void:
	var raw: Variant=SOURCE.row("ItemClass",int(_pinned[key])).get("Weight")
	_pinned.erase(key)
	if raw is int or raw is float:_remember(key,int(raw),index.get(key,-1))

func unit(key: String, index: Dictionary) -> int:
	var ammo: int=int(_ammo.get(key,-2))
	if ammo>=0:return ammo
	if _rows.has(key):_resolve(key)
	if _pinned.has(key):_resolve_pinned(key,index)
	if _weights.has(key):
		var precise: int=_weights[key]
		if _expected[key]==index.get(key,-1):return precise
	if key.begins_with("[원본 보상] "):return 0
	var points: int=maxi(0,int(index.get(key,0 if key=="아데나" else 3)))
	@warning_ignore("integer_division")
	return points*(scale/2 if ammo==-1 or key=="화살" or key=="총알" else scale)

func total(bag: Dictionary, index: Dictionary) -> int:
	var result: int=0
	for key: String in bag:
		var count: int=int(bag[key])
		if count<=0:continue
		var units: int=unit(key,index)
		@warning_ignore("integer_division")
		if units>0 and count>(MAX_UNITS-result)/units:return MAX_UNITS
		result+=units*count
	return result

## `bag` with `changes` (name: count, may be negative) is heavier than `world`
## can carry.
static func over(world: Object, bag: Dictionary, changes: Dictionary={}) -> bool:
	var policy: Variant=world.get("carried_weight")
	if policy==null:policy=new()
	var units: int=policy.total(bag,world.item_weight_index)
	for key: String in changes:units+=policy.unit(key,world.item_weight_index)*int(changes[key])
	return units>int(world._carrying_capacity())*int(policy.scale)

func points(units: int) -> int:
	@warning_ignore("integer_division")
	return units/scale+int(units%scale!=0)

## Opening has already debited the box and staged every reward in this bag.
## Receipts identify physical units. Inventory counts already include them.
func box_refusal(_bag: Dictionary, _index: Dictionary, _capacity: int, _openings: int) -> String:
	# Shop package owner hook. Opening owned boxes is explicitly allowed
	# above capacity. Acquisition, purchases and encumbrance still use total().
	return ""

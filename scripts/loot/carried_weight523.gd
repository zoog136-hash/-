extends RefCounted
## The published whole-point index is still a compatibility boundary. At
## runtime keep 523 fractions until the whole bag is added up. The factor
## two lets TWILIGHT halve odd ammunition before rounding. No save field.
const OPTIONS=preload("res://scripts/item_options.gd")
const FIELDS=preload("res://scripts/loot/current523_native_fields.gd")
const AMMO=preload("res://scripts/shop/source523_ammo.gd")
const MAX_UNITS: int=9223372036854775807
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

func unit(key: String, index: Dictionary) -> int:
	var ammo: int=int(_ammo.get(key,-2))
	if ammo>=0:return ammo
	if _rows.has(key):_resolve(key)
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

func points(units: int) -> int:
	@warning_ignore("integer_division")
	return units/scale+int(units%scale!=0)

## Opening has already debited the box and staged every reward in this bag.
## Receipts identify physical units. Inventory counts already include them.
func box_refusal(bag: Dictionary, index: Dictionary, capacity: int, openings: int) -> String:
	var projected: int=total(bag,index)
	if projected<=capacity*scale:return ""
	# Keep sub-point overages visible without rounding them down to the cap.
	@warning_ignore("integer_division")
	var whole: int=projected/scale
	var shown: String=str(whole)
	if projected%scale!=0:
		shown=String.num(float(projected)/float(scale),3)
	var advice: String="수량을 줄여 주세요" if openings>1 else "가방을 비워 주세요"
	return "무게 한도 초과 · %d개 개봉 시 %s/%d · %s" % [openings,shown,capacity,advice]

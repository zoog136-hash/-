extends RefCounted
## Keep the published startup index in whole host points. Only ammunition
## needs a finer scale: twice the configured source denominator, so an odd
## source Weight is halved before conversion or rounding. No save field.
const FIELDS=preload("res://scripts/loot/current523_native_fields.gd")
const AMMO=preload("res://scripts/shop/source523_ammo.gd")
const MAX_UNITS: int=9223372036854775807
var scale: int=2
var _numerator: int=0
var _ammo: Dictionary={}

func reset(policy: Dictionary) -> void:
	_ammo.clear()
	scale=2*maxi(1,int(policy.get("source_units_denominator",1)))
	_numerator=maxi(0,int(policy.get("points_numerator",0)))

static func is_ammunition(record: Dictionary) -> bool:
	return AMMO.FAMILIES.has(int(record.get("source_item_class_id",0))) or (record.get("source_m_native_item",false) and FIELDS.field(record,"source_category_name") in ["Arrow","Bullet","Sting"])

func register(record: Dictionary) -> void:
	var key: String=str(record.get("name",""))
	if key.is_empty() or not is_ammunition(record):return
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

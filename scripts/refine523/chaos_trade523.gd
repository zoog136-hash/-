extends RefCounted
## Session-local projection. The client supplies the rows, TWILIGHT chooses
## the scoring, range selection, single award and flat cost conventions.
const D = preload("res://scripts/resources/current523_definition_rows.gd")
const A = preload("res://scripts/equipment523/alchemy.gd")
const Owner = preload("res://scripts/refine523/bless_refine523_service.gd")
const POLICY = {"evaluation_mode":"additive_v1","cost_mode":"flat_recipe_group_v1",
	"range_mode":"inclusive_v1","server_limit_mode":"unrestricted_only","server_limit_set_id":0}
const STEP := 1 # Positive, per enchant level.
const SLOTS := 5
var _pack: Dictionary = {}

func _prepare() -> void:
	if not _pack.is_empty():return
	var tables: Dictionary={}
	for key: String in ["Grade","AlchemyRecipeType","AlchemyConstants","AlchemyConstantByRecipeGroup",
			"AlchemyElementalEnchantPriceGroup","AlchemyBlessPriceGroup"]:
		tables[key]=D.rows(key)
	var prices: Array=[]
	for original: Dictionary in D.rows("AlchemyEnchantPriceGroup"):
		var price:=original.duplicate()
		# Base scores and group bonuses are 523 data. The small positive
		# slope between bonus thresholds is local. Never edit a cached row.
		price.Price=int(original.Price)+STEP*int(original.Enchant)
		prices.append(price)
	tables.AlchemyEnchantPriceGroup=prices
	var items: Dictionary={}
	for key: String in ["AlchemyItem","AlchemyResult"]:
		var rows: Array=[]
		for row: Dictionary in D.rows(key):
			if row.get("RecipeTypeID")!=63 or row.get("ServerLimitSetID",0)!=0:continue
			rows.append(row)
			var id:=int(row.ItemClassID)
			if not items.has(str(id)):
				var raw:=D.row("ItemClass",id)
				if raw.get("TestItem")==false:items[str(id)]={"raw":raw}
		tables[key]=rows
	_pack={"tables":tables,"items":items}

func evaluate(materials: Array, level: int) -> Dictionary:
	if materials.size()<3 or materials.size()>SLOTS:return _fail("희귀 이상 2개 포함 장비 3~5개를 선택하세요.")
	_prepare()
	var ids: Array=[]
	for mat: Dictionary in materials:ids.append(mat.instance_id)
	var q:=A.quote(_pack,{"kind":"alchemy","recipe_type":63,"material_ids":ids},
			{"player_level":level,"materials":materials,"policy":{"alchemy":POLICY}})
	if not q.ok:
		return _fail("희귀 이상 장비 2개가 필요합니다." if q.error=="material_grade_slots_unsatisfied" else "연금 재료와 강화 상태를 확인하세요.")
	var pool: Array=[]
	var seen: Dictionary={}
	var totals: Dictionary={}
	for id: int in q.alchemy.result_ids:
		var row:=A.Common.find(_pack,"AlchemyResult",id)
		if row.is_empty() or seen.has(id):return _fail("결과 목록을 확인할 수 없습니다.")
		seen[id]=true
		var grade:=int(_pack.items[str(int(row.ItemClassID))].raw.GradeID)
		totals[grade]=int(totals.get(grade,0))+int(row.Probability)
		pool.append(row)
	q.pool=pool
	q.totals=totals
	return q

func quote(world: Node, ids: Array) -> Dictionary:
	var materials: Array=[]
	var counts: Dictionary={}
	for uid: String in ids:
		if world._is_instance_equipped(uid):return _fail("장착 중인 장비는 보존합니다.")
		var info:=Owner.equipment(world,uid)
		if not info.ok:return _fail(info.reason)
		if info.element_level!=0 or not info.element.is_empty():return _fail("속성 가공 장비는 보존합니다.")
		counts[info.name]=int(counts.get(info.name,0))+1
		if counts[info.name]>world.inventory.get(info.name,0):return _fail("장비 수량을 다시 확인하세요.")
		materials.append({"instance_id":uid,"source_id":info.item_class_id,"name":info.name,
			"level":info.enchant,"bless_code":info.bless})
	var q:=evaluate(materials,world.level)
	if q.ok:q.materials=materials
	return q

func commit(world: Node, ids: Array, expected: Dictionary) -> Dictionary:
	var q:=quote(world,ids)
	if not q.ok:return q
	if q!=expected:return _fail("재료가 변경되었습니다. 다시 확인하세요.")
	if world.gold<q.gold_cost:return _fail("아데나가 부족합니다.")
	var inventory: Dictionary=world.inventory.duplicate()
	var instances: Dictionary=world.item_instances.duplicate()
	for mat: Dictionary in q.materials:
		Owner._remove(inventory,instances,{"uid":mat.instance_id,"name":mat.name})
	var rng:=RandomNumberGenerator.new()
	var before: int=world.rng.state
	rng.state=before
	var roll:=A.roll(_pack,q,rng)
	if not roll.ok:return _fail("연금 결과를 확인할 수 없습니다.")
	var out: Dictionary=roll.output
	var grant: Dictionary={"item_class_id":int(out.source_id),"amount":out.amount,"bless_raw":out.bless_code,"enchant":out.level}
	var staged:=Owner._grant(world,inventory,instances,world.gold-q.gold_cost,[grant],
		{"kind":"twilight_chaos_v1","table":"AlchemyResult","output_row_id":roll.result_id,"score":q.alchemy.score})
	if not staged.ok:return _fail("결과 지급 불가 · 재료와 아데나를 보존했습니다.")
	var payload: Dictionary=staged.overrides
	var bag: Variant=world.hud.get("lineage_inventory_ui")
	if not is_instance_valid(bag) or not bag.purchase_fits_slots(payload.inventory,payload.item_instances,world.ui_preferences.get("item_locks",{})):
		return _fail("가방 공간이 부족합니다.")
	if world.carried_weight.total(payload.inventory,world.item_weight_index)>world._carrying_capacity()*world.carried_weight.scale:
		return _fail("연금 후 무게 한도를 초과합니다.")
	world.rng.state=rng.state
	if world._save_game_durable(true,payload)!=OK:
		world.rng.state=before
		return _fail("저장 실패 · 재료와 아데나를 보존했습니다.")
	Owner._apply(world,payload,staged.acquired_classes)
	return {"ok":true,"grant":grant,"result_id":roll.result_id}

static func _fail(reason: String) -> Dictionary:
	return {"ok":false,"reason":reason}

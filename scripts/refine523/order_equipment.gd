extends RefCounted
## TWILIGHT request: expand the *input* to the existing Order transactions.
## Neither the 523 reader nor the common dissolve/Chaos equipment owner changes.
const BASE = preload("res://scripts/refine523/bless_refine523_service.gd")
const RULES = BASE.RULES
const SOURCE = RULES.SOURCE
static var _generation: int = -1
static var _by_grade: Dictionary = {}

# Only RefineItem rows, never the equipment catalogue. Resolve and validate
# the actual cost, materials and outputs through the 523 rule owner below.
static func _sources(grade: int) -> Array:
	if SOURCE.verified_key().is_empty(): return []
	if _generation != SOURCE.cache_generation():
		_by_grade.clear()
		for row: Dictionary in SOURCE.rows("RefineItem"):
			var raw := RULES.item_row(int(row.ItemClassID))
			if raw.get("TestItem") != false or BASE.RETIRED_ITEMS.item(row.ItemClassID): continue
			var tier := int(raw.get("GradeID",-1))
			if tier < 0: continue
			_by_grade.get_or_add(tier,[]).append({"id":int(row.ItemClassID),"rank":int(row.Enchant),
				"category":int(raw.CategoryID),"row":int(row.ID),"group":int(row.RefineItemGroupID)})
		_generation = SOURCE.cache_generation()
	return _by_grade.get(grade,[])

# Within one grade prefer the same equipment, then the same category.
# Never borrow an enhancement above the offered item. Break ties by row ID,
# independently of bag order, language and RNG.
static func _pick(rows: Array, id: int, category: int, level: int) -> Dictionary:
	var best: Dictionary = {}
	var best_match := -1
	for row: Dictionary in rows:
		if row.rank > level or row.rank < 0: continue
		var affinity := 2 if id == row.id else (1 if category == row.category else 0)
		if affinity < best_match: continue
		if affinity == best_match and (row.rank < best.rank or (row.rank == best.rank and row.row > best.row)): continue
		best = row
		best_match = affinity
	return best

static func recipe(world: Node, uid: String) -> Dictionary:
	var exact := BASE.refine_recipe(world,uid)
	# A malformed or retired exact row must never silently change products.
	if exact.get("code") != "not_refine_target": return exact
	var target := BASE.equipment(world,uid)
	if not target.ok: return target
	var grade := int(target.raw.get("GradeID",-1))
	var match_row := _pick(_sources(grade),target.item_class_id,int(target.raw.CategoryID),target.enchant)
	if match_row.is_empty(): return BASE._fail("이 등급과 강화 수치에 맞는 질서의 연금 결과가 없습니다","no_grade_recipe")
	var entry := RULES.refine_entry(match_row.id,match_row.rank)
	if not entry.ok: return entry
	if entry.group_id != match_row.group or entry.input.ItemClassID != RULES.ADVANCED_BLESS_POWDER_ITEM:
		return BASE._fail("질서의 연금 재료 확인 실패","group_changed")
	return {"ok":true,"target":target,"entry":entry,"expanded":true}

static func identity(plan: Dictionary) -> Array:
	if not plan.get("ok",false): return []
	return [plan.target.uid,plan.target.item_class_id,plan.target.enchant,plan.target.bless,plan.entry.group_id,plan.entry.target_row.ID]

static func snapshot(world: Node, with_dissolve: bool = false) -> Dictionary:
	var result := BASE.snapshot(world) if with_dissolve else {
		"installed":RULES.installed(),"refine":[],"powder":int(BASE.powder_owned(world).total),
		"gold":int(world.gold),"refine_contents_enabled":RULES.refine_contents_enabled()}
	if not result.installed: return result
	var rows: Array = []
	var ids: Array = world.item_instances.keys()
	ids.sort()
	for key: Variant in ids:
		var held: Variant = world.item_instances[key]
		if not held is Dictionary or held.has(BASE.STACK.RECEIPT) or not held.get("record") is Dictionary or not BASE.D.equipment(held.record): continue
		var plan := recipe(world,str(key))
		if not plan.ok: continue
		var target: Dictionary = plan.target
		var input: Dictionary = plan.entry.input
		var output: Dictionary = plan.entry.outputs[0]
		var name: String = BASE.D.definition_id(str(int(output.ItemClassID))).get("native_record",{}).get("name","")
		rows.append({"uid":target.uid,"label":"+%d %s" % [target.enchant,target.name],
			"min":int(input.MinAmount),"max":int(input.MaxAmount),"min_percent":RULES.percent_text(int(input.MinProbability)),
			"max_percent":RULES.percent_text(int(input.MaxProbability)),"cost":plan.entry.cost,"input":input,
			"output_enchant":int(output.Enchant),"output_name":name,"special_inputs":plan.entry.special_inputs.size(),
			"identity":identity(plan),"expanded":plan.get("expanded",false)})
	result.refine = rows
	return result

static func quote(world: Node, uid: String, mode: String) -> Dictionary:
	var plan := recipe(world,uid)
	if not plan.ok: return plan
	if not plan.get("expanded",false): return BASE.refine_quote(world,uid,mode)
	var registration := RULES.registration(plan.entry,mode)
	if not registration.ok: return registration
	var powder := BASE.powder_owned(world)
	if powder.total < registration.amount:
		return BASE._fail("상급 축복의 가루가 부족합니다 (%d/%d)" % [powder.total,registration.amount],"powder")
	if world.gold < plan.entry.cost:
		return BASE._fail("아데나가 부족합니다 (%d/%d)" % [world.gold,plan.entry.cost],"adena")
	plan["registration"] = registration
	plan["requests"] = BASE._debit_requests(powder.stacks,registration.amount)
	plan["cost"] = plan.entry.cost
	return plan

# Re-read the actual held UID and compare the visible target and recipe before
# rolling or staging anything. Original rows retain the original transaction.
static func execute(world: Node, uid: String, mode: String, shown: Array) -> Dictionary:
	var q := quote(world,uid,mode)
	if not q.ok: return q
	if identity(q) != shown: return BASE._fail("장비 또는 결과가 변경되었습니다. 다시 선택하세요.","changed")
	if not q.get("expanded",false): return BASE.refine(world,uid,mode)
	var debit := BASE.STACK.stage_debit(world,q.requests)
	if not debit.ok: return BASE._fail(str(debit.get("reason","가루 차감 준비 실패")),"debit")
	var staged: Dictionary = debit.overrides
	staged.gold = int(world.gold)-int(q.cost)
	var rng := RandomNumberGenerator.new()
	var before: int = world.rng.state
	rng.state = before
	var roll := rng.randi_range(0,RULES.SCALE-1)
	var success: bool = roll < q.registration.probability
	var acquired: Dictionary = {}
	var result := {"ok":true,"kind":"refine","success":success,"target_physical_id":uid,
		"roll":roll,"cost":q.cost,"registered_amount":q.registration.amount,"probability":q.registration.probability,
		"detail":"질서의 연금 실패 · 대상 장비는 돌아왔습니다"}
	if success:
		var output := RULES.pick_output(q.entry,rng)
		BASE._remove(staged.inventory,staged.item_instances,q.target)
		var origin := {"kind":"source523_refine","table":"RefineOutput","refine_item_group_id":q.entry.group_id,
			"target_physical_id":uid,"target_item_class_id":q.target.item_class_id,"target_enchant":q.target.enchant,
			"registered_amount":q.registration.amount,"probability":q.registration.probability,"roll":roll,
			"output_row_id":int(output.ID),"twilight_grade_template":int(q.entry.target_row.ID)}
		var grant := {"item_class_id":int(output.ItemClassID),"amount":1,"bless_raw":q.target.bless,"enchant":int(output.Enchant)}
		var awarded := BASE._grant(world,staged.inventory,staged.item_instances,staged.gold,[grant],origin)
		if not awarded.ok: return BASE._fail(str(awarded.get("error","연금 결과 지급 준비 실패")),"grant")
		awarded.overrides.consumable_state = staged.consumable_state
		staged = awarded.overrides
		acquired = awarded.acquired_classes
		result["output_item_class_id"] = grant.item_class_id
		result["output_enchant"] = grant.enchant
		result.detail = "질서의 연금 성공 · +%d %s" % [grant.enchant,BASE.D.definition_id(str(grant.item_class_id)).get("native_record",{}).get("name","")]
	world.rng.state = rng.state
	if world._save_game(true,staged) != OK:
		world.rng.state = before
		return BASE._fail("질서의 연금 저장 실패 · 재료·아데나·장비 보존","save")
	BASE._apply(world,staged,acquired)
	return result

extends "res://tests/clan_merchant_purchase_main_test.gd"
## 군주 글로잉 오라 1·2·3단계 and 총사 셋팅 업 books of the 혈맹 상인 (user
## report 2026-11-30 / 2026-12-01: rows with no skill behind them). Their
## original spells (SpellClass 377, 378, 30941, 17694) have no compiled
## spell-pack binding; 셋팅 업 (세팅 업) takes its original passive rows
## (레벨별 Max HP, 무게 보너스) through player_skills523.NAMED_SOURCE_PASSIVES,
## while TWILIGHT has the skill under the same name and stage (TWILIGHT 근사,
## patch523_skill_book.named_local). Original 523 only (user rule 2026-12-08):
## a skill with no original spell binding is runtime-blocked, and (decision
## 2026-12-10, non-original exposure) its book is not offered at all: with the
## real pack, on the actual Main without a clan, the 혈맹 상인 does not list
## these rows, a direct quote is refused with "원본 523 스킬이 없는 자체 스킬",
## and nothing enters the bag. Without the pack (CI) the mapping rule and the
## shared shelf rule are checked.
const NAMED_BOOK := preload("res://scripts/loot/patch523_skill_book.gd")
## MerchantGoods ID -> local skill learned.
const AURA_ROWS: Array = [["군주",3651,"lm_67a562a21c491bd8"],["군주",3661,"lmref_27fce1a2027a5545"],["군주",15291,"lmref_56e95f66864baebd"],["총사",13214,"lm_bb72bb1d8a2a8d4d"]]
var evidence: Dictionary = {}

func run() -> void:
	snapshot_user("user://")
	_aura_rules()
	root.size = Vector2i(2408,1080)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"군주"),"normal Main entry as 군주"):
		await frames(10)
		var ctl: Variant = world.hud.get("original_main_ui_controller")
		var runtime: Variant = world.get("source_shop")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and runtime != null and runtime.npc_definitions.problem.is_empty() and not runtime.npc_definitions.loaded_sha256.is_empty()
		evidence["pack_mode"] = pack_mode
		if pack_mode: await _aura_route()
	print("CLAN_MERCHANT_AURA_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_mode":pack_mode,"evidence":evidence}, pack_mode, "혈맹 상인 aura route as 군주")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _aura_rules() -> void:
	check(NAMED_BOOK.NAMED_LOCAL.size() == 4 and NAMED_BOOK.NAMED_LOCAL.get(377) == "lm_67a562a21c491bd8" and NAMED_BOOK.NAMED_LOCAL.get(17694) == "lm_bb72bb1d8a2a8d4d","글로잉 오라 1·2·3단계 and 셋팅 업 name the existing skills")
	check(preload("res://scripts/skills/player_skills523.gd").NAMED_SOURCE_PASSIVES.get("lm_bb72bb1d8a2a8d4d") == 17694,"세팅 업 reads the original 셋팅 업 passive rows")
	check(NAMED_BOOK.named_local({}).is_empty() and NAMED_BOOK.named_local({"spell_class_id":35112}).is_empty(),"no other spell is mapped (콜 클랜 stays unmapped)")
	var runtime_source: String = FileAccess.get_file_as_string("res://scripts/shop/source523_shop_runtime.gd")
	check(runtime_source.contains("var own: String = book_own_skill_problem(item_id)") and runtime_source.contains("catalog.original_spell_bound(skill)"),"the shared shelf/quote rule hides a book whose skill has no original spell binding")

func _stats() -> Dictionary:
	var out: Dictionary = {}
	for key: String in ["meleeDamage","meleeHit","rangedDamage","sp","mr","damageReduction","hp","weight"]: out[key] = float(world.original_skills.stat(key))
	out["carrying"] = float(world._carrying_capacity())
	return out

func _aura_route() -> void:
	var spawns: Array = _clan_merchant_spawns()
	if not check(not spawns.is_empty(),"a 혈맹 상인 is placed in town"): return
	var runtime = world.source_shop
	var catalog = world.original_skills.catalog
	world.level = maxi(int(world.level), 80)
	world._update_hud()
	check(not world.clan523.has_clan(),"the character has no clan")
	for pair: Array in AURA_ROWS:
		var row_id: int = int(pair[1])
		var skill_id: String = str(pair[2])
		if str(world.job_class) != str(pair[0]):
			if not check(QA.enter_game(world,str(pair[0])),"class window switches to "+str(pair[0])): continue
			world.level = maxi(int(world.level), 80)
			await frames(4)
		var window: Object = await _open_by_touch(spawns[0])
		if not check(window != null,"a touch on the 혈맹 상인 opens the original store"): return
		var index: int = -1
		var goods: Array = window.goods()
		var unbound: Array = []
		for at: int in goods.size():
			if int(goods[at].id) == row_id: index = at
			var listed_problem: String = runtime.book_own_skill_problem(int(goods[at].get("class_id",0)))
			if not listed_problem.is_empty(): unbound.append(int(goods[at].id))
		evidence["listed_unbound_%s" % str(pair[0])] = unbound
		# Original 523 only (user rule 2026-12-08, skill_catalog.original_spell_bound;
		# decision 2026-12-10): these books' spells (SpellClass 377, 378, 30941,
		# 17694) have no original spell binding, so the row is not offered at all.
		check(index < 0,"row %d is not listed (no original 523 skill behind it)" % row_id)
		check(unbound.is_empty(),"no listed skill book lacks an original spell binding %s" % str(unbound))
		_fund(runtime,row_id)
		var held_before: Dictionary = world.inventory.duplicate(true)
		var quote: Dictionary = runtime.quote_merchant(row_id,1)
		evidence[str(row_id)] = str(quote.get("reason",""))
		check(not quote.get("ok",false) and str(quote.get("reason","")).contains("원본 523 스킬이 없는 자체 스킬"),"row %d is refused to a %s: no original 523 skill behind it (%s)" % [row_id,str(pair[0]),str(quote.get("reason",""))])
		var record: Dictionary = catalog.record_for(skill_id)
		check(bool(record.get("runtime_blocked",false)) and int(catalog.learned.get(skill_id,0)) == 0,"%s stays blocked and unlearned" % skill_id)
		check(world.inventory == held_before,"row %d: nothing enters the bag" % row_id)
		if window.is_open(): window.close()
		await frames(2)

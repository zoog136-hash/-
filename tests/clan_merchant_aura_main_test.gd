extends "res://tests/clan_merchant_purchase_main_test.gd"
## 군주 글로잉 오라 1·2·3단계 and 총사 셋팅 업 books of the 혈맹 상인 (user
## report 2026-11-30 / 2026-12-01: rows with no skill behind them). Their
## original spells (SpellClass 377, 378, 30941, 17694) have no compiled
## spell-pack binding; 셋팅 업 (세팅 업) takes its original passive rows
## (레벨별 Max HP, 무게 보너스) through player_skills523.NAMED_SOURCE_PASSIVES,
## while TWILIGHT has the skill under the same name and stage (TWILIGHT 근사,
## patch523_skill_book.named_local). With the real pack, on the actual Main
## without a clan: each book is bought with the Store_All row tap -> keypad 1 -> 확 인,
## read with two touches on its bag slot, shows in the skill window, and the
## passive raises the character's stats. Without the pack (CI) the mapping
## rule is checked.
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
		for at: int in goods.size():
			if int(goods[at].id) == row_id: index = at
		if not check(index >= 0,"row %d is listed" % row_id): window.close(); continue
		_fund(runtime,row_id)
		var quote: Dictionary = runtime.quote_merchant(row_id,1)
		if not check(quote.get("ok",false),"row %d is on sale to a 군주: %s" % [row_id,str(quote.get("reason",""))]): window.close(); continue
		var name: String = str(quote.name)
		var bought: Dictionary = await _buy_row(window,index)
		check(bought.get("ok",false) and int(world.inventory.get(name,0)) >= 1,"row %d %s: bought into the bag (%s)" % [row_id,name,str(bought.get("reason",""))])
		if window.is_open(): window.close()
		await frames(2)
		var before: Dictionary = _stats()
		var learned: bool = await _read_book(name)
		var record: Dictionary = catalog.record_for(skill_id)
		check(learned and int(catalog.learned.get(skill_id,0)) > 0,"%s: two bag touches learn %s (%s)" % [name,str(record.get("name",skill_id)),str(world.hud.message_label.text)])
		check(int(world.inventory.get(name,0)) == 0,"%s: the book is used up" % name)
		var after: Dictionary = _stats()
		var raised: Array = []
		for key: String in after:
			if after[key] > before[key]: raised.append("%s %+d" % [key,int(after[key]-before[key])])
		evidence[skill_id] = {"name":str(record.get("name","")),"raised":raised}
		check(not raised.is_empty(),"%s raises the character's stats: %s" % [str(record.get("name",skill_id)),str(raised)])
		if skill_id == "lm_bb72bb1d8a2a8d4d":
			# Original BuffClass 52054 at level 80: HPPlus 700, CarryPlus 30000 (Weight /100).
			check(int(after.hp - before.hp) == 700 and int(after.weight - before.weight) == 300 and int(after.carrying - before.carrying) == 300,"세팅 업 at level 80: Max HP +700, 무게 +300 (원본 행): %s" % str(raised))
		# The skill window shows the learned skill.
		world.hud.open_skills_workspace(skill_id)
		await frames(3)
		var view: Variant = world.hud.get("skills_view")
		check(is_instance_valid(view) and str(view.selected.get("id","")) == skill_id,"the skill window shows %s" % str(record.get("name",skill_id)))
		if world.hud.workspace.visible: world.hud._close_workspace()
		await frames(2)
	# Re-buying a learned book's row is refused (original LimitRepeatedBuyCardID).
	_fund(runtime,3651)
	var again: Dictionary = runtime.quote_merchant(3651,1)
	evidence["rebuy"] = str(again.get("reason",""))

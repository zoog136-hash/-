extends "res://tests/clan_merchant_purchase_main_test.gd"
## 군주 글로잉 오라 1·2·3단계 and 총사 셋팅 업 books of the 혈맹 상인 (user
## report 2026-11-30 / 2026-12-01; decision 2026-12-10 option (b)). Their
## original spells (SpellClass 377, 378, 30941, 17694) have no compiled
## spell-pack binding. Each is built from its own original rows
## (scripts/skills/clan_book_spells523.gd: SpellClass, SpellBonus, BuffClass,
## BuffBonus, BuffGroup, SpellLearnLimit) as the source-built skill
## "m523:spell:<ID>", so the 2026-12-08 own-skill gate
## (skill_catalog.original_spell_bound) passes for it legitimately; no
## same-named TWILIGHT skill stands in (the former NAMED_LOCAL route is gone and
## those local rows stay blocked). With the real pack, on the actual Main
## without a clan, for the class each SpellLearnLimit row allows: the row is
## listed, bought with the Store_All row tap -> keypad 1 -> 확 인, read with two
## touches on its bag slot, the original spell is learned, the skill window
## shows it, and the character's stats change by exactly the BuffBonus values
## this test reads from the original rows itself (one buff of the
## non-overlapping BuffGroup: the higher stage replaces the lower). A class the
## rows do not allow is refused. Without the pack (CI) the rules are checked.
const NAMED_BOOK := preload("res://scripts/loot/patch523_skill_book.gd")
const CLAN_BOOK := preload("res://scripts/skills/clan_book_spells523.gd")
const ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
## [class the original allows, MerchantGoods ID, SpellClass ID].
const AURA_ROWS: Array = [["군주",3651,377],["군주",3661,378],["군주",15291,30941],["총사",13214,17694]]
## The former local stand-ins; they stay blocked (no original binding).
const LOCAL_SKILLS: Array[String] = ["lm_67a562a21c491bd8","lmref_27fce1a2027a5545","lmref_56e95f66864baebd","lm_bb72bb1d8a2a8d4d"]
## catalog stat() keys the rows reach (clan_book_spells523 receivers).
const STAT_KEYS: Array[String] = ["meleeDamage","meleeHit","rangedDamage","rangedHit","magicDamage","magicHit","def","mr","stunResistance","stunAccuracy","hp","weight"]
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
	var book_source: String = FileAccess.get_file_as_string("res://scripts/loot/patch523_skill_book.gd")
	check(not book_source.contains("NAMED_LOCAL") and not book_source.contains("named_local") and book_source.contains("source_built_book"),"no named-local stand-in: the books resolve to the source-built original spell")
	check(not FileAccess.get_file_as_string("res://scripts/skills/player_skills523.gd").contains("NAMED_SOURCE_PASSIVES"),"the local 세팅 업 no longer reads the 셋팅 업 rows as a stand-in")
	check(CLAN_BOOK.SPELLS == [377,378,30941,17694] and CLAN_BOOK.skill_id(377) == "m523:spell:377" and CLAN_BOOK.spell_of("m523:spell:30941") == 30941 and CLAN_BOOK.spell_of("m523:spell:35112") == -1 and CLAN_BOOK.spell_of("lm_67a562a21c491bd8") == -1,"only SpellClass 377, 378, 30941 and 17694 are source-built here (콜 클랜 stays unmapped)")
	check(CLAN_BOOK.record({}, {"군주":8}).is_empty() and CLAN_BOOK.record({"row":{"ID":35112}}, {"군주":8}).is_empty(),"no row, no other spell: nothing is built")
	var runtime_source: String = FileAccess.get_file_as_string("res://scripts/shop/source523_shop_runtime.gd")
	check(runtime_source.contains("var own: String = book_own_skill_problem(item_id)") and runtime_source.contains("catalog.original_spell_bound(skill)"),"the shared shelf/quote rule still hides a book whose skill has no original spell binding")
	var catalog_source: String = FileAccess.get_file_as_string("res://scripts/skills/skill_catalog.gd")
	check(catalog_source.contains("if not original_spell_bound(record):") and catalog_source.contains("\"원본 523 스킬이 없는 자체 스킬\""),"the 2026-12-08 own-skill gate stays for every other skill")

## The values the original rows give for `spell` at `level`: SpellBonus
## BuffClassID -> BuffBonus (MinSpellLevel 0, highest CharacterLevel threshold
## at or below `level` per type) -> catalog stat key, read here independently of
## clan_book_spells523 (only its receiver mapping is shared).
func _row_stats(spell: int, level: int) -> Dictionary:
	var buff: int = -1
	for link: Dictionary in ROWS.related("SpellBonus","SpellClassID",spell):
		var bonus: Dictionary = ROWS.row("Bonus",int(link.BonusID))
		if str(ROWS.row("BonusType",int(bonus.get("BonusTypeID",-1))).get("Name","")) == "BuffClassID": buff = int(bonus.Value)
	var best: Dictionary = {}
	for link: Dictionary in ROWS.related("BuffBonus","BuffClassID",buff):
		if int(link.MinSpellLevel) != 0 or int(link.CharacterLevel) > level: continue
		var bonus: Dictionary = ROWS.row("Bonus",int(link.BonusID))
		var kind: Dictionary = ROWS.row("BonusType",int(bonus.BonusTypeID))
		var name: String = str(kind.Name)
		var stat: String = ""
		if CLAN_BOOK.STATUS_RECEIVERS.has(name):
			stat = str(CLAN_BOOK.STATUS_RECEIVERS[name].get(str(ROWS.row("SpecialResistanceType",int(bonus.BonusApplicationTargetID)).get("Name","")),""))
		elif CLAN_BOOK.STAT_RECEIVERS.has(name) and int(bonus.BonusApplicationTypeID) == 0:
			stat = str(CLAN_BOOK.STAT_RECEIVERS[name][0])
		if stat.is_empty(): continue
		var units: Array[Dictionary] = ROWS.related("UIUnit","UnitID",int(kind.UnitID))
		var denominator: float = float(units[0].Denominator) if units.size() == 1 else 0.0
		var value: float = float(bonus.Value) / denominator if denominator > 0.0 else float(bonus.Value)
		if not best.has(stat) or int(link.CharacterLevel) > int(best[stat].level): best[stat] = {"level":int(link.CharacterLevel),"value":value}
	var out: Dictionary = {}
	for stat: String in best: out[stat] = float(best[stat].value)
	return out

func _stats() -> Dictionary:
	var out: Dictionary = {}
	for key: String in STAT_KEYS: out[key] = float(world.original_skills.stat(key))
	out["world_melee_damage"] = float(world._melee_damage_stat())
	out["world_magic_damage"] = float(world._magic_damage_stat())
	out["world_magic_hit"] = float(world._magic_accuracy_stat())
	out["world_mr"] = float(world._effective_mr())
	out["world_defense"] = float(world._effective_defense())
	out["world_stun_resistance"] = float(world._stun_resistance_stat())
	out["world_stun_accuracy"] = float(world._stun_accuracy_stat())
	out["world_max_hp"] = float(world._effective_max_hp())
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
	for spell: int in CLAN_BOOK.SPELLS:
		var built: Dictionary = catalog.record_for(CLAN_BOOK.skill_id(spell))
		check(built.get("id") == CLAN_BOOK.skill_id(spell) and catalog.original_spell_bound(built) and not bool(built.get("runtime_blocked",false)) and int(built.get("source_spell_class_id",-1)) == spell,"SpellClass %d is a source-built original skill (%s)" % [spell,str(built.get("name",""))])
		evidence["unread_%d" % spell] = built.get("unread523",[])
	# Memory added (serialized size as a proxy): the 4 records and 4 profiles.
	var built_records: Array = CLAN_BOOK.SPELLS.map(func(spell: int) -> Dictionary: return catalog.record_for(CLAN_BOOK.skill_id(spell)))
	evidence["memory_bytes"] = {"records":var_to_bytes(built_records).size(),"profiles":var_to_bytes(catalog.source523.get("_clan_book_profiles")).size()}
	for local: String in LOCAL_SKILLS:
		var record: Dictionary = catalog.record_for(local)
		check(record.get("id") != local or (bool(record.get("runtime_blocked",false)) and not catalog.original_spell_bound(record)),"the former stand-in %s stays blocked" % local)
	var previous: Dictionary = {}
	for pair: Array in AURA_ROWS:
		var job: String = str(pair[0])
		var row_id: int = int(pair[1])
		var spell: int = int(pair[2])
		var skill_id: String = CLAN_BOOK.skill_id(spell)
		if str(world.job_class) != job:
			if not check(QA.enter_game(world,job),"class window switches to "+job): continue
			world.level = maxi(int(world.level), 80)
			previous = {}
			await frames(4)
		# A class the original rows do not allow is refused, and nothing changes.
		var other: int = 13214 if job == "군주" else 3651
		_fund(runtime,other)
		var held_other: Dictionary = world.inventory.duplicate(true)
		var refused: Dictionary = runtime.quote_merchant(other,1)
		check(not refused.get("ok",false) and str(refused.get("reason","")).contains("직업 조건") and world.inventory == held_other,"row %d is refused to a %s by its class (%s)" % [other,job,str(refused.get("reason",""))])
		var window: Object = await _open_by_touch(spawns[0])
		if not check(window != null,"a touch on the 혈맹 상인 opens the original store"): return
		var index: int = -1
		var goods: Array = window.goods()
		var unbound: Array = []
		for at: int in goods.size():
			if int(goods[at].id) == row_id: index = at
			var listed_problem: String = runtime.book_own_skill_problem(int(goods[at].get("class_id",0)))
			if not listed_problem.is_empty(): unbound.append(int(goods[at].id))
		evidence["listed_unbound_%s" % job] = unbound
		check(unbound.is_empty(),"no listed skill book lacks an original spell binding %s" % str(unbound))
		if not check(index >= 0,"row %d is listed to a %s" % [row_id,job]): window.close(); continue
		_fund(runtime,row_id)
		var quote: Dictionary = runtime.quote_merchant(row_id,1)
		if not check(quote.get("ok",false),"row %d is on sale to a %s: %s" % [row_id,job,str(quote.get("reason",""))]): window.close(); continue
		var name: String = str(quote.name)
		var bought: Dictionary = await _buy_row(window,index)
		check(bought.get("ok",false) and int(world.inventory.get(name,0)) >= 1,"row %d %s: bought into the bag (%s)" % [row_id,name,str(bought.get("reason",""))])
		if window.is_open(): window.close()
		await frames(2)
		var before: Dictionary = _stats()
		var learned: bool = await _read_book(name)
		var record: Dictionary = catalog.record_for(skill_id)
		check(learned and int(catalog.learned.get(skill_id,0)) > 0,"%s: two bag touches learn the original spell %d %s (%s)" % [name,spell,str(record.get("name","")),str(world.hud.message_label.text)])
		check(int(world.inventory.get(name,0)) == 0,"%s: the book is used up" % name)
		check(catalog.enabled(record),"%s is active for a level %d %s" % [str(record.get("name","")),int(world.level),job])
		var after: Dictionary = _stats()
		# One buff of the non-overlapping group applies: this stage replaces the
		# previous one, so the change is this stage's rows minus the previous stage's.
		var expected: Dictionary = _row_stats(spell,int(world.level))
		var changes: Dictionary = {}
		var mismatched: Array = []
		for key: String in STAT_KEYS:
			var want: float = float(expected.get(key,0.0)) - float(previous.get(key,0.0))
			var got: float = float(after[key]) - float(before[key])
			if not is_zero_approx(got): changes[key] = got
			if not is_equal_approx(want, got): mismatched.append("%s want %s got %s" % [key,str(want),str(got)])
		evidence[str(spell)] = {"row":row_id,"name":str(record.get("name","")),"changes":changes,"expected":expected}
		check(not expected.is_empty() and mismatched.is_empty(),"%s: the stats change by the original BuffBonus rows %s" % [str(record.get("name","")),str(mismatched if not mismatched.is_empty() else changes)])
		# The values reach the character's real combat numbers.
		var world_checks: Dictionary = {"meleeDamage":"world_melee_damage","magicDamage":"world_magic_damage","magicHit":"world_magic_hit","mr":"world_mr","def":"world_defense","stunResistance":"world_stun_resistance","hp":"world_max_hp","weight":"carrying"}
		for key: String in world_checks:
			if not changes.has(key): continue
			var moved: float = float(after[world_checks[key]]) - float(before[world_checks[key]])
			check(moved > 0.0,"%s raises %s (%+.0f)" % [str(record.get("name","")),str(world_checks[key]),moved])
		if changes.has("stunAccuracy"):
			check(float(after.world_stun_accuracy) > float(before.world_stun_accuracy),"%s raises the stun accuracy (%s -> %s)" % [str(record.get("name","")),str(before.world_stun_accuracy),str(after.world_stun_accuracy)])
		previous = expected
		# The skill window shows the learned skill.
		world.hud.open_skills_workspace(skill_id)
		await frames(3)
		var view: Variant = world.hud.get("skills_view")
		check(is_instance_valid(view) and str(view.selected.get("id","")) == skill_id,"the skill window shows %s" % str(record.get("name",skill_id)))
		if world.hud.workspace.visible: world.hud._close_workspace()
		await frames(2)
		# The learned spell survives a save and a reload of the skill state.
		check(world._save_game(true) == OK,"the learned state is saved")
		var state: Dictionary = catalog.export_state()
		catalog.import_state({"original_skill_state":state})
		check(int(catalog.learned.get(skill_id,0)) > 0,"%s stays learned after the state round trip" % skill_id)
	# Re-buying a learned book's row (original LimitRepeatedBuyCardID).
	if str(world.job_class) != "군주" and QA.enter_game(world,"군주"):
		world.level = maxi(int(world.level), 80)
		await frames(4)
	_fund(runtime,3651)
	var again: Dictionary = runtime.quote_merchant(3651,1)
	evidence["rebuy"] = str(again.get("reason",""))

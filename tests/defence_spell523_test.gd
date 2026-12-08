extends SceneTree
## 강화 단계 방어 발동 (InvokeOption type 2 Defence_Spell): 포세이돈의 방패
## (#197571, +0: 5% per hit, spell 65081 HP 340 + 1d20, minimum damage 10) and
## 린드비오르의 완력 (#221301, +0: 5%, spell 70751 MP 90 + 1d20). Physical rows
## answer melee hits, BySpellAttack rows answer magic hits. Without the
## original definition ZIP only the static rules are checked.
const D = preload("res://scripts/crafting/defence_spell523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("DEFENCE_SPELL523_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func wear(world: Node, id: int) -> bool:
	world.equipped_items.clear(); world._invalidate_equipment_static()
	world.inventory = {}; world.item_instances = {}
	var staged: Dictionary = INVENTORY.stage(world,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok",false), "grant #%d (%s)" % [id,str(staged.get("error",""))]): return false
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	var physical: String = ""
	for key: String in world.item_instances: physical = key
	world._equip_or_acquire_item(world.item_instances[physical].record,false,physical)
	world._invalidate_equipment_static()
	return check(world._is_instance_equipped(physical), "#%d is worn" % id)

func hits(world: Node, count: int, damage: int, kind: String, pool: String) -> Dictionary:
	var fired: int = 0; var low: int = 1 << 30; var high: int = 0; var options: Dictionary = {}
	world.rng.seed = 523
	for i: int in count:
		world.hp = 100; world.mp = 0
		D.on_hit(world,damage,kind)
		for entry: Dictionary in D.fired:
			fired += 1; options[entry.option] = true
			var amount: int = int(entry.restored.get(pool,0))
			low = mini(low,amount); high = maxi(high,amount)
	return {"fired":fired,"low":low,"high":high,"options":options.keys()}

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world, "기사"), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	check(D.spell(65081)=={"hp":[340,1,20]} and D.spell(70751)=={"mp":[90,1,20]}, "restoration spells (%s, %s)" % [str(D.spell(65081)),str(D.spell(70751))])
	check(D.item_options(197571,0,1).size()==2 and int(D.item_options(197571,0,1)[0].probability)==50000, "포세이돈의 방패 +0: two 5%% rows")
	if wear(world,197571):
		var melee: Dictionary = hits(world,400,50,"melee","hp")
		check(melee.fired>=8 and melee.fired<=40 and melee.low>=341 and melee.high<=360 and melee.options==[10181], "melee hits: ~5%% heal 341..360 from the physical row (%s)" % JSON.stringify(melee))
		var magic: Dictionary = hits(world,400,50,"magic","hp")
		check(magic.fired>=8 and magic.options==[10191], "magic hits use the BySpellAttack row (%s)" % JSON.stringify(magic))
		var small: Dictionary = hits(world,400,5,"melee","hp")
		check(small.fired==0, "a hit below the minimum damage 10 never heals")
		evidence["poseidon"] = {"melee":melee,"magic":magic}
		# The actual monster hit path calls the owner after the damage lands.
		var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
		world.monsters_root.add_child(monster)
		monster.setup({"name":"대상","hp":100,"atk":1,"speed":0,"drop":[]},world.player,world,null)
		monster.set_physics_process(false); monster.global_position = world.player.global_position
		var landed: int = 0
		world.rng.seed = 7
		# The start village is a safe zone (hits are ignored there).
		var field: Variant = world.field_map
		world.field_map = null
		for i: int in 600:
			world.hp = maxi(1000, world._effective_max_hp() / 2)
			world._resolve_player_hit(monster,200,"melee")
			landed += D.fired.size()
		world.field_map = field
		check(landed>=5, "real monster hits fire the defence heal (%d of 600)" % landed)
		monster.queue_free()
	if wear(world,221301):
		var mana: Dictionary = hits(world,400,50,"melee","mp")
		check(mana.fired>=8 and mana.low>=91 and mana.high<=110, "린드비오르의 완력: MP 91..110 (%s)" % JSON.stringify(mana))
		evidence["lindvior"] = mana
	world.equipped_items.clear(); world._invalidate_equipment_static()
	check(D.active(world).is_empty(), "unequipped: no defence invoke")
	world.queue_free()
	await process_frame

func run() -> void:
	check(D.TYPE_ID == 2, "Defence_Spell InvokeOption type")
	if not SOURCE.not_installed(): await runtime()
	print("DEFENCE_SPELL523_RESULT " + JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "Defence_Spell invoke rows on actual Main")))
	quit(0 if failures.is_empty() else 1)

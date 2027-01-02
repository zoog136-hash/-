extends SceneTree
## Run in a disposable user profile (isolated in ci_core). Actual Main death,
## floor buttons, automatic pickup, and JSON saves on an open test grid.
const QA = preload("res://tests/qa_class_selection.gd")
const MONEY = preload("res://scripts/loot/currency_drops.gd")
const FIELD = "m523_land_4"
const RATES = preload("res://scripts/loot/hunt_drop_rates523.gd")
var failures: Array[String] = []
var checks: int = 0
var w: Node

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("HUNT_DIAMOND_FAIL ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func grid() -> void:
	w.field_map = null
	w.astar = AStarGrid2D.new()
	w.astar.region = Rect2i(0,0,12,12)
	w.astar.cell_size = Vector2.ONE * w.tile_size
	w.astar.update()
	w.player.global_position = w._cell_to_world(Vector2i(5,5))
	w.ground_loot.activate(FIELD)

## A paid kill that leaves `target` 다이아 (0: none), by the seed that gives it.
func kill(payout: int, target: int, summoned: bool = false) -> TwilightMonster:
	var probe := RandomNumberGenerator.new()
	for candidate: int in 500:
		probe.seed = candidate
		if RATES.diamonds(probe) == target:
			w._hunt_diamond_rng.seed = candidate
			break
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	w.monsters_root.add_child(actor)
	actor.global_position = w.player.global_position
	actor.gold_reward = payout
	actor.exp_reward = 0
	actor.drop_items.clear()
	actor.set_meta("summoned",summoned)
	actor.died.connect(w._on_monster_died)
	actor.take_damage(actor.hp)
	actor.set_physics_process(false)
	return actor

func balance() -> int: return int(w.inventory.get(MONEY.DIAMOND,0))

func exercise() -> void:
	grid()
	var start: int = balance()
	var gold: int = w.gold
	kill(0,1)
	kill(100,1,true)
	check(w.gold == gold and w.ground_loot.records.is_empty(),"unpaid and summoned kills")
	var paid: TwilightMonster = kill(100,1)
	var paid_gold: int = w.gold
	paid.died.emit(paid)
	if not check(paid_gold > gold and w.gold == paid_gold and balance() == start and w.ground_loot.views.size() == 1,"one paid life, adena now, one floor stack"): return
	var id: String = w.ground_loot.views.keys()[0]
	var record: Dictionary = w.ground_loot.records[id]
	check(TwilightGroundLootManager.hunt_diamond(record) and record.quantity == 1,"minimum and wallet identity")
	check(not w._collect_ground_drop(w.ground_loot.views[id]),"visibility grace")
	if not check(w._save_game(true) == OK,"save unclaimed"): return
	w._restore_ground_drops([])
	w._load_game(true)
	grid()
	if not check(w.ground_loot.views.has(id) and balance() == start,"reload preserves floor only"): return
	var view: Button = w.ground_loot.views[id]
	view.set("visible_since",Time.get_ticks_msec()-1000)
	view.pressed.emit()
	check(w.loot_pickup.selected_id == id,"floor click selects")
	w.loot_pickup.request_selected()
	check(balance() == start+1 and not w._collect_ground_drop(view),"manual claim once")
	# Half of the paid kills leave none: no floor row, and no word of a drop.
	w.hud.message_label.text = ""
	gold = w.gold
	var batches: int = w.ground_loot.records.size()
	kill(100,0)
	check(w.gold > gold and w.ground_loot.records.size() == batches and w.ground_loot.views.is_empty() and not w.hud.message_label.text.contains("떨어졌습니다"),"a paid kill without 다이아: %s" % w.hud.message_label.text)
	kill(100,3)
	if not check(w.ground_loot.views.size() == 1,"upper boundary stack"): return
	view = w.ground_loot.views.values()[0]
	var snapshot: Array = w._ground_drops_snapshot()
	check(view.get_meta("quantity") == 3,"maximum")
	view.set("visible_since",Time.get_ticks_msec()-1000)
	w.player.auto_enabled = true
	w._run_auto_ground_pickup()
	w.player.auto_enabled = false
	check(balance() == start+4 and w.hud.currency_balances.get(MONEY.DIAMOND) == start+4 and w.ground_loot.records.is_empty(),"AUTO pays wallet and updates HUD")
	if not check(w._save_game(true) == OK,"save after pickup"): return
	w.inventory[MONEY.DIAMOND] = start
	w._load_game(true)
	grid()
	check(balance() == start+4 and w.ground_loot.records.is_empty(),"reload after pickup cannot pay again")
	var bad: Dictionary = snapshot[0].duplicate(true)
	# Ten, times the most a dungeon boss multiplies its drops by.
	# A pile of ten of the earlier rule still lies in a save and is picked up.
	snapshot[0].quantity = 10
	bad.quantity = 10*preload("res://scripts/monsters/dungeon_boss_rules523.gd").max_quantity()+1
	w._restore_ground_drops([bad,snapshot[0],snapshot[0]])
	check(w.ground_loot.records.size() == 1 and w.ground_loot.records.values()[0].quantity == 10,"invalid and duplicate rows")
	view = w.ground_loot.views.values()[0]
	view.set("visible_since",Time.get_ticks_msec()-1000)
	check(w._collect_ground_drop(view) and balance() == start+14,"an older pile is picked up whole")
	w._restore_ground_drops([])
	var state: int = w.rng.state
	w._roll_drop(paid,true,{},false)
	var ordinary: int = w.rng.state
	w.rng.state = state
	w._roll_drop(paid,true,{},true)
	check(w.rng.state == ordinary,"same item RNG state")

## The rule by itself over many kills of fixed seeds.
func rates() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 20270102
	var kills: int = 200000
	for boss: Array in [[1.0,1,0.5,1.8],[4.0,4,1.0,6.6],[12.0,12,1.0,19.8]]:
		var hits: int = 0
		var sum: int = 0
		var least: int = 1000
		var most: int = 0
		for i: int in kills:
			var amount: int = RATES.diamonds(dice,boss[0],boss[1])
			if amount == 0: continue
			hits += 1
			sum += amount
			least = mini(least,amount)
			most = maxi(most,amount)
		var mean: float = float(sum)/hits
		check(absf(float(hits)/kills-boss[2]) < 0.005 and absf(mean-boss[3]) < boss[3]*0.02 and least == maxi(1,roundi(boss[1]*0.3)) and most == 3*boss[1],"x%d: %.4f of the kills, %.3f each, %d to %d" % [boss[1],float(hits)/kills,mean,least,most])
	# A kept share takes its own item only, and draws nothing for the others.
	var entry := func(id: int) -> Dictionary: return {"item_name":str(id),"quantity":1,"source_m_drop_proof":{"source_item_class_id":id}}
	for chance: float in [1.0,4.0,12.0]:
		var left: int = 0
		var others: bool = true
		for i: int in kills/4:
			var drops: Array[Dictionary] = [entry.call(7),entry.call(4141),entry.call(8)]
			var names: Array = RATES.kept(drops,dice,chance).map(func(row: Dictionary) -> String: return row.item_name)
			left += int(names.has("4141"))
			names.erase("4141")
			others = others and names == ["7","8"]
		check(others and absf(left*4.0/kills-minf(1.0,0.15*chance)) < 0.006,"퓨어 엘릭서 x%d: %.4f are left, the others as they were" % [chance,left*4.0/kills])
	var plain: Array[Dictionary] = [entry.call(7),{"item_name":"no proof","quantity":2}]
	var state: int = dice.state
	check(RATES.kept(plain,dice) == plain and dice.state == state,"no draw without the item")

func simultaneous() -> void:
	grid()
	w._clear_drops()
	var start := balance()
	var gold: int = w.gold
	var xp: int = w.experience
	for amount: int in [1,2,3,2]:
		var actor := kill(100,amount)
		actor.died.emit(actor)
	if not check(w.gold>gold and w.experience>xp and w.ground_loot.records.size()==4 and w.ground_loot.views.size()==4,"four paid lives, one reward each immediately"): return
	var earned_gold: int = w.gold
	var earned_xp: int = w.experience
	var ids: Array = w.ground_loot.records.keys()
	var view: Button = w.ground_loot.views[ids[0]]
	view.set("visible_since",Time.get_ticks_msec()-1000)
	check(w._collect_ground_drop(view) and not w._collect_ground_drop(view) and balance()==start+1,"same frame pickup after existing grace")
	w.ground_loot.activate("m523_land_5")
	check(w.ground_loot.views.is_empty() and w.ground_loot.records.size()==3,"map departure keeps unclaimed drops")
	grid()
	if not check(w._save_game(true)==OK,"save after partial pickup"): return
	w._restore_ground_drops([])
	w._load_game(true)
	grid()
	check(w.gold==earned_gold and w.experience==earned_xp and balance()==start+1 and not w.ground_loot.records.has(ids[0]),"reload partial payout")
	for id: String in ids.slice(1):
		if not check(w.ground_loot.views.has(id),"unclaimed drop retained"): return
		view = w.ground_loot.views[id]
		view.set("visible_since",Time.get_ticks_msec()-1000)
		w.player.global_position = view.get_meta("world_position")
		check(w._collect_ground_drop(view) and not w._collect_ground_drop(view),"remaining claim once")
	if not check(w._save_game(true)==OK,"save after all claims"): return
	w._load_game(true)
	grid()
	check(w.ground_loot.records.is_empty() and balance()==start+8 and w.gold==earned_gold and w.experience==earned_xp,"no lost or repeated payment")

func run() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.save_timer = -100000
	if check(QA.enter_game(w),"Main entry"):
		w._clear_monsters()
		w._clear_drops()
		exercise()
		simultaneous()
		rates()
	w.queue_free()
	await process_frame
	print("HUNT_DIAMOND_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

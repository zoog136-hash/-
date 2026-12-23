extends SceneTree
## The expedition diamond conversion (kept_diamond_conversion523.gd) with two
## characters of one account on actual Main with the pack. The bag and the
## expedition record (issued) belong to each character; the warehouse is the
## account's (account_store SHARED). Each character converts its own bag
## stacks when it loads; the shared warehouse stack converts exactly once,
## by the first character that loads while it is not locked for it; a stack
## one character keeps locked converts at another character's next load;
## nothing is converted twice.
## Fixtures (not original values): what an older build left after
## withdrawals: "(탐험 113892:1:0)" stacks with the issued record.
## Runs only when no account file exists yet; otherwise it reports skipped.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const ACCOUNT=preload("res://scripts/characters/account_store.gd")
const CATALOG=preload("res://scripts/characters/class_catalog.gd")
const KEPT=preload("res://scripts/loot/kept_diamond_conversion523.gd")
const KEY_A="113892:1:0"
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("KEPT_DIAMOND_ACCOUNTS_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func total(counts: Dictionary, id: int) -> int:
	var sum: int=0
	for name: Variant in counts:
		if str(name).ends_with("원본#%d" % id):sum+=int(counts[name])
	return sum

func open_main(store: Object, id: String) -> Node:
	if not check(store.open().get("ok",false) and store.select_character(id).get("ok",false),"character %s selected" % id):return null
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-100000
	await QA.wait_for_aden_source(self,world)
	await frames(20)
	return world

func close(world: Node) -> void:
	if is_instance_valid(world):world.queue_free()
	await frames(3)

func leftovers(world: Node, bag: int, warehouse: int) -> void:
	var ex: Variant=world.expedition_local
	var name: String=ex.inventory_name(KEY_A)
	ex.state.issued[KEY_A]=name
	if bag>0:world.inventory[name]=bag
	if warehouse>0:world.warehouse.stacks[name]=warehouse
	ex.install_inventory_definitions()
	world.legacy_item_marker.erase(KEPT.KEY)

func main() -> void:
	ACCOUNT.session.clear()
	var catalog=CATALOG.new()
	if not check(catalog.configure(),"original class catalog"):return
	var store=ACCOUNT.new()
	if not check(store.open().get("ok",false),"new account"):return
	var a: Dictionary=store.create_character("다이아기사",1,1,catalog)
	var b: Dictionary=store.create_character("다이아요정",2,2,catalog)
	if not check(a.get("ok",false) and b.get("ok",false),"two characters"):return
	# B: its own bag stack ×2 (and its issued record).
	var world: Node=await open_main(store,str(b.id))
	if world==null:return
	if not check(world.get_expedition_catalog().ready(),"expedition catalog ready"):return
	var name: String=world.expedition_local.inventory_name(KEY_A)
	leftovers(world,2,0)
	check(world._save_game(true)==OK,"B saved with its leftovers")
	await close(world)
	# A: its own bag stack ×3 and the shared warehouse stack ×4.
	world=await open_main(store,str(a.id))
	if world==null:return
	var a_bag_549: int=total(world.inventory,549)
	leftovers(world,3,4)
	check(world._save_game(true)==OK,"A saved with its leftovers")
	await close(world)
	# A loads: its bag and the shared warehouse convert.
	world=await open_main(store,str(a.id))
	if world==null:return
	check(not world.inventory.has(name) and total(world.inventory,549)==a_bag_549+3,"A: its bag stack converts: %d" % total(world.inventory,549))
	check(not world.warehouse.stacks.has(name) and total(world.warehouse.stacks,549)==4,"A: the shared warehouse stack converts: %d" % total(world.warehouse.stacks,549))
	check(world._save_game(true)==OK,"A saved")
	await close(world)
	# B loads: only its own bag; the warehouse is not converted again.
	world=await open_main(store,str(b.id))
	if world==null:return
	check(not world.inventory.has(name) and total(world.inventory,549)==2,"B: its own bag stack converts: %d" % total(world.inventory,549))
	check(total(world.warehouse.stacks,549)==4 and not world.warehouse.stacks.has(name),"B: the warehouse keeps 549 ×4, converted once")
	check(KEPT.candidates().all(func(pair: Array) -> bool:return not world.inventory.has(pair[0]) and not world.warehouse.stacks.has(pair[0])),"B holds none of the old names")
	check(world._save_game(true)==OK,"B saved")
	evidence["b_marker"]=world.legacy_item_marker.get(KEPT.KEY,{})
	await close(world)
	# A again: nothing more.
	world=await open_main(store,str(a.id))
	if world==null:return
	check(total(world.inventory,549)==a_bag_549+3 and total(world.warehouse.stacks,549)==4,"A again: nothing more")
	await close(world)
	# B puts another old stack in the shared warehouse and keeps it locked.
	world=await open_main(store,str(b.id))
	if world==null:return
	world.warehouse.stacks[name]=6
	(world.ui_preferences.get_or_add("item_locks",{}) as Dictionary)[name]=true
	check(world._save_game(true)==OK,"B saved its locked warehouse stack")
	await close(world)
	world=await open_main(store,str(b.id))
	if world==null:return
	check(world.warehouse.stacks.get(name,0)==6 and total(world.warehouse.stacks,549)==4,"B: its locked stack is untouched")
	await close(world)
	# A, already converted, loads: the stack B left in the shared warehouse converts.
	world=await open_main(store,str(a.id))
	if world==null:return
	check(not world.warehouse.stacks.has(name) and total(world.warehouse.stacks,549)==10,"A: B's stack in the shared warehouse converts at A's next load: %d" % total(world.warehouse.stacks,549))
	check(world._save_game(true)==OK,"A saved")
	await close(world)
	world=await open_main(store,str(b.id))
	if world==null:return
	check(total(world.warehouse.stacks,549)==10 and not world.warehouse.stacks.has(name),"B: converted once; its lock entry under the old name names nothing now")
	await close(world)

func finish(ran: bool) -> void:
	ACCOUNT.session.clear()
	print("KEPT_DIAMOND_ACCOUNTS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran,"evidence":evidence},ran,"two characters of one account on actual Main")))
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	check(KEPT.candidates().any(func(pair: Array) -> bool:return pair[1]==KEY_A) and KEPT.candidates().size()==6,"the six exact names include the key")
	var definitions: bool=not preload("res://scripts/resources/current523_definition_rows.gd").not_installed()
	if FileAccess.file_exists(ACCOUNT.DEFAULT_PATH) or not definitions:
		await finish(false)
		return
	await main()
	await finish(true)

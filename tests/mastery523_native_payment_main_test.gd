extends SceneTree
## Actual Main with the original 523 pack: weapon mastery pays its original
## material (상급 축복의 가루, ItemClass of MasteryPointPayment) and its
## 숙련 옵션 변경 티켓 (184652) from native receipted stacks, as the pack's
## player holds them, per receipt (current523_native_stack); the ticket's
## canonical record is the pack's own catalog record; boot registration is
## reported, and installing again is idempotent.
const Core = preload("res://scripts/mastery/mastery523.gd")
const Unit = preload("res://tests/mastery523_effects_repair_test.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const NATIVE = preload("res://tests/qa_native_grant.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label); printerr("MASTERY_NATIVE_FAIL: ",label)

func normalized(value: Variant) -> Variant: return JSON.parse_string(JSON.stringify(value))
func _initialize() -> void: call_deferred("run")

func finish() -> void:
	print("MASTERY_NATIVE_PAYMENT_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	if preload("res://tests/pack_presence.gd").absent(self,"MASTERY_NATIVE_PAYMENT_RESULT","original mastery tables"):return
	var world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false); world.save_timer = -100000.0
	check(QA.enter_game(world),"actual class confirmation")
	world.player.set_physics_process(false); world.field_population.set_process(false)
	for actor: Node in world.monsters_root.get_children(): actor.set_physics_process(false)
	var runtime = world.weapon_mastery
	check(runtime.enabled and runtime.core.source_mode == "original_tables","actual Main compiles mastery from the original 523 pack: "+str(runtime.core.source_status))
	if not runtime.enabled: finish(); return
	# Ticket registration: the pack's catalog record of 184652 is the ticket.
	check(runtime.ticket_problem.is_empty(),"boot ticket registration succeeded: "+runtime.ticket_problem)
	var bag_before: Dictionary = world.inventory.duplicate(true)
	var instances_before: Dictionary = world.item_instances.duplicate(true)
	var installed: Dictionary = runtime.install_reset_ticket()
	check(installed.ok and installed.get("existing",false) and runtime.install_reset_ticket().ok and world.inventory == bag_before and world.item_instances == instances_before,"installing again is idempotent and grants nothing: "+str(installed))
	var target: Dictionary = runtime.reset_ticket.record()
	var catalog_ticket: Dictionary = world._find_catalog_item_record(str(target.name),str(target.sourceId))
	check(runtime.reset_ticket.native_exact(catalog_ticket) and runtime.reset_ticket.owned_ids(world).ok,"the pack's own 184652 catalog record is the canonical ticket")
	var forged: Dictionary = catalog_ticket.duplicate(true); forged["source_item_class_id"] = 184653
	check(not runtime.reset_ticket.native_exact(forged),"another ItemClass under the ticket name is not the ticket")
	# Point purchase with native powder.
	var material: Dictionary = runtime.core.operations.point_purchase.material
	var unit_cost: int = int(runtime.core.tables.MasteryPointPayment[0].Cost)
	var point_amount: int = int(runtime.core.tables.MasteryPointPurchaseView[0].PointAmount)
	check(runtime.quote("purchase",1).get("reason") in ["material_identity_unresolved","insufficient_material"],"no powder: purchase refused")
	var powder: String = NATIVE.grant(world,int(material.ID),unit_cost*3)
	check(not powder.is_empty(),"native powder stack granted: "+NATIVE.last_error)
	if powder.is_empty(): finish(); return
	world.gold = 10000000; world.inventory[world.CURRENCY_DROP.DIAMOND] = 5000
	check(world._save_game(true) == OK,"ordinary Main fixture save")
	check(runtime.balance(1682) == unit_cost*3,"balance counts the native powder stack: %d" % runtime.balance(1682))
	world.ui_preferences.item_locks[powder] = true
	check(runtime.quote("purchase",1).get("reason") == "material_locked","locked native powder cannot be spent")
	world.ui_preferences.item_locks.erase(powder)
	var quoted: Dictionary = runtime.quote("purchase",1)
	check(quoted.ok,"native powder pays the point purchase quote: "+str(quoted))
	var saved_sha: String = FileAccess.get_sha256(world.save_path())
	var held: String = JSON.stringify([world.inventory,world.item_instances,runtime.state])
	world.equipment_collections.test_save_writer = func(_p: String,_d: Dictionary) -> Error: return ERR_CANT_CREATE
	check(not runtime.execute("purchase",1,0,0,runtime.state.duplicate(true)).ok,"purchase write failure rejected")
	check(JSON.stringify([world.inventory,world.item_instances,runtime.state]) == held and FileAccess.get_sha256(world.save_path()) == saved_sha,"write failure keeps powder receipts and state")
	world.equipment_collections.test_save_writer = Callable()
	var bought: Dictionary = runtime.execute("purchase",1,0,0,runtime.state.duplicate(true))
	check(bought.ok,"native powder purchase commits: "+str(bought))
	check(runtime.balance(1682) == unit_cost*2 and int(world.inventory.get(powder,0)) == unit_cost*2 and runtime.core.record(runtime.state,1).points == str(point_amount),"exact original material spent per receipt and exact points credited")
	# A partly used stack's ledger row is flattened on the next load (user
	# decision 2026-12-05, native_stack_compact.gd): compare what it proves.
	var committed: String = JSON.stringify(normalized([world.inventory,runtime.state]))
	world._load_game(true)
	check(JSON.stringify(normalized([world.inventory,runtime.state])) == committed and runtime.balance(1682) == unit_cost*2,"reload preserves the native debit and points")
	# Ticket reset with native tickets.
	runtime.state = Core.fresh()
	runtime.state.weapons["1"] = Unit.owned(runtime.core,1,1)
	var grade: int = int(runtime.core.tables.MasteryGradeView[0].GradeID)
	runtime.state.weapons["1"].colors["1"] = [grade,grade,grade,grade]
	runtime.state.weapons["1"].locks["1"] = [true,true,false,false]
	var ticket: String = NATIVE.grant(world,184652,5)
	check(ticket == str(target.name),"native ticket stack granted under the canonical ticket key: "+ticket+" "+NATIVE.last_error)
	if ticket.is_empty(): finish(); return
	check(world._save_game(true) == OK,"ticket fixture save")
	check(runtime.balance(1814) == 5,"balance counts the native ticket stack: %d" % runtime.balance(1814))
	var offer: Dictionary = runtime.quote("reset",1,0,0,"ticket")
	check(offer.ok and int(offer.charge.CurrencyID) == 1814 and int(offer.charge.Cost) == 2,"original ticket amount for two locks: "+str(offer))
	var diamonds: int = int(world.inventory[world.CURRENCY_DROP.DIAMOND]); var gold: int = int(world.gold)
	var reset: Dictionary = runtime.execute("reset",1,0,0,runtime.state.duplicate(true),"ticket")
	check(reset.ok,"native ticket reset commits: "+str(reset))
	check(runtime.balance(1814) == 3 and int(world.inventory.get(ticket,0)) == 3 and int(world.inventory[world.CURRENCY_DROP.DIAMOND]) == diamonds and int(world.gold) == gold,"exactly two tickets spent per receipt and no currency")
	check(runtime.state.weapons["1"].locks["1"][0] and runtime.state.weapons["1"].locks["1"][1],"locked fields preserved in the paid reset")
	committed = JSON.stringify(normalized([world.inventory,runtime.state]))
	world._load_game(true)
	check(JSON.stringify(normalized([world.inventory,runtime.state])) == committed and runtime.balance(1814) == 3,"reload preserves the native ticket debit and reset")
	world.ui_preferences.item_locks[ticket] = true
	check(runtime.quote("reset",1,0,0,"ticket").get("reason") == "material_locked","locked native tickets cannot be spent")
	finish()

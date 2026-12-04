extends "res://tests/source_accessory_enchant_routes_main_test.gd"
## The observed +4 engraved protection cloak loss, with the original bag,
## EnchantScene, installed 523 tables and one disposable knight profile.
const CLOAK: int = 2872
const POWDER: int = 3732
const SCROLL: int = 138

func run() -> void:
	if OS.get_environment("TWILIGHT_ENCHANT_POWDER_QA")!="1" or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size=Vector2i(1280,720)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.save_timer=-100000.0
	if check(QA.enter_game(world,"기사"),"enter Main with a selected knight"):
		await QA.wait_for_aden_source(self,world)
		await frames()
		world.set_process(false)
		world.player.set_physics_process(false)
		world.background_save_enabled=false
		world.background_transactions_enabled=false
		world.gold=5000000
		await _exercise_powder(world)
	world.queue_free()
	await frames()
	print("SOURCE523_ENCHANT_POWDER_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _exercise_powder(world: Node) -> void:
	var cloak: Dictionary=world._catalog_item_from_source_id("m523:item:2872")
	check(world.PATCH523_ENHANCE.observed_vaporize_powder(cloak,4,1)==5
		and world.PATCH523_ENHANCE.observed_vaporize_powder(cloak,3,1)==0
		and world.PATCH523_ENHANCE.observed_vaporize_powder(cloak,4,2)==0,
		"the original amount is limited to the observed cloak, enhancement and blessing")
	var stock: Array = [
		{"item_class_id":CLOAK,"amount":2,"bless_raw":1,"enchant":4},
		{"item_class_id":CLOAK,"amount":1,"bless_raw":1,"enchant":3},
		{"item_class_id":SCROLL,"amount":4,"bless_raw":1,"enchant":0},
		{"item_class_id":POWDER,"amount":2,"bless_raw":1,"enchant":0},
	]
	if not check(SUPPLY.commit(world,stock,{"kind":"qa_original_enchant_powder"}),"save actual original cloaks, scrolls and ordinary powder"):return
	var powder_key: String=world._catalog_item_from_source_id("m523:item:3732").name
	var baseline: int = int(world.inventory.get(powder_key,0))
	var forge: RefCounted=await open_armor_scroll(world,SCROLL)
	if forge==null:return
	var candidate: Dictionary=_cloak_at(forge,4)
	if not check(not candidate.is_empty(),"choose the exact +4 engraved cloak in the original window"):return
	var refusal_at: String=FileAccess.get_sha256(world.save_path())
	var scroll_uid: String=instance_id(world,SCROLL)
	var old_scroll: int=int(STACK.proof(world,scroll_uid).remaining)
	var destroy_threshold: float = 100.0-float(candidate.get("destroy_chance",0.0))
	if not check(destroy_threshold<100.0 and _choose_roll(world,destroy_threshold,100.0),"the original chance permits vaporization"):return
	var previous_rng: int=world.rng.state
	var rejected: Array[bool]=[]
	world.equipment_collections.test_save_writer=func(_path: String,_payload: Dictionary) -> Error:
		rejected.append(true)
		return ERR_CANT_CREATE
	await tap_enchant(forge,candidate.target_id)
	world.equipment_collections.test_save_writer=Callable()
	check(rejected.size()==1 and world.item_instances.has(candidate.instance_id) and int(world.inventory[powder_key])==baseline
		and int(STACK.proof(world,scroll_uid).remaining)==old_scroll and world.rng.state==previous_rng
		and FileAccess.get_sha256(world.save_path())==refusal_at,"failed commit preserves the cloak, scroll, powder, RNG and saved bytes")
	forge=await open_armor_scroll(world,SCROLL)
	if forge==null:return
	await tap_enchant(forge,candidate.target_id)
	if not check(not world.item_instances.has(candidate.instance_id) and int(world.inventory[powder_key])==baseline+5
		and int(STACK.proof(world,scroll_uid).remaining)==old_scroll-1,"a successful retry removes one cloak and scroll and grants five ordinary powder once"):return
	world.hud._close_workspace()
	world._load_game(true)
	await frames()
	check(not world.item_instances.has(candidate.instance_id) and int(world.inventory[powder_key])==baseline+5,"reload retains exactly the committed reward")
	await open_bag(world)
	var shown: int=0
	var rows: int=0
	for row: Dictionary in world.hud.lineage_inventory_ui._inventory_entries():
		if row.name==powder_key:
			shown+=int(row.amount)
			rows+=1
	check(shown==baseline+5 and rows==1,"ordinary powder from either source appears in one bag stack")
	forge=await open_armor_scroll(world,SCROLL)
	if forge==null:return
	candidate=_cloak_at(forge,4)
	if not check(not candidate.is_empty() and _choose_roll(world,0.0,float(candidate.success_chance)),"select the success case on a second +4 cloak"):return
	await tap_enchant(forge,candidate.target_id)
	check(int(world.item_instances.get(candidate.instance_id,{}).get("level",0))==5 and int(world.inventory[powder_key])==baseline+5,"enhancement success gives no destruction payout")

func _cloak_at(forge: RefCounted, level: int) -> Dictionary:
	for row: Dictionary in forge._candidates:
		if int(row.get("level",-1))==level and str(row.get("name","")).contains("보호 망토"):return row
	return {}

func _choose_roll(world: Node, low: float, high: float) -> bool:
	var probe := RandomNumberGenerator.new()
	for seed_value: int in 512:
		probe.seed=seed_value
		var roll: float=probe.randf_range(0.0,100.0)
		if roll>=low and roll<high:
			world.rng.seed=seed_value
			return true
	return false

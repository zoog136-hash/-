extends SceneTree
## One-time conversion of expedition diamonds already owned
## (kept_diamond_conversion523.gd, run inside the load-time legacy item
## migration) on actual Main with the pack. Fixture: what an older build left
## after expedition withdrawals of 113892 / 113902: bag and warehouse stacks
## "<Name> (탐험 113892:1:0)" with the expedition's issued record, a locked
## stack, a bless-2 and an enchanted key, an existing 549 stack and a quick
## slot on the old name. Checked:
## - a real load converts the exact stacks: bag and warehouse each
##   keep their totals (549 before + converted = after), the quick slot
##   follows, issued[key] stays, refused / locked stacks are pending with a
##   reason, the loaded file is kept once as .pre-kept-diamond523-<sha>;
## - a failed save during that load and a kill before any save leave the
##   file as it was, and the next load converts once;
## - the next ordinary save holds the result: every other path of the parsed
##   save is unchanged (two baseline saves give the paths that always move);
## - a later load converts nothing more; a pending stack converts once
##   unlocked; the older backup loaded converts once; a save whose marker an
##   older build dropped converts nothing, writes no backup and no extra save;
## - the first pass over a 300-entry bag (timing).
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const ITEMS=preload("res://scripts/loot/patch523_item_inventory.gd")
const KEPT=preload("res://scripts/loot/kept_diamond_conversion523.gd")
const SAVE_WRITER=preload("res://scripts/skills/save_writer.gd")
const SAVE_JSON=preload("res://scripts/save/save_json.gd")
const MARKER_KEY="legacy_item_migration523"
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var fail_writes: bool=false

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("KEPT_DIAMOND_CONVERSION_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func writer(path: String, data: Dictionary) -> Error:
	if fail_writes:return ERR_CANT_CREATE
	return SAVE_WRITER.write_text(path,SAVE_JSON.stringify(data))

func parsed() -> Dictionary:
	var value: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return value if value is Dictionary else {}

func sha() -> String:
	return FileAccess.get_sha256(world.save_path())

func backups() -> Array:
	var out: Array=[]
	var dir:=DirAccess.open(world.save_path().get_base_dir())
	if dir==null:return out
	for file: String in dir.get_files():
		if file.begins_with(world.save_path().get_file()+KEPT.BACKUP_SUFFIX):out.append(file)
	return out

## Paths (a/b/c) whose values differ between two parsed saves.
func diff(a: Variant, b: Variant, prefix: String, out: Array) -> void:
	if a is Dictionary and b is Dictionary:
		var keys: Dictionary={}
		for k: Variant in a:keys[k]=true
		for k: Variant in b:keys[k]=true
		for k: Variant in keys:
			var path: String=prefix+"/"+str(k)
			if not a.has(k) or not b.has(k):out.append(path)
			else:diff(a[k],b[k],path,out)
	elif JSON.stringify(a)!=JSON.stringify(b):out.append(prefix)

func kept_total(counts: Dictionary, id: int) -> int:
	var sum: int=0
	for name: Variant in counts:
		if str(name).ends_with("원본#%d" % id):sum+=int(counts[name])
	return sum

func state() -> Dictionary:
	return world.legacy_item_marker.get(KEPT.KEY,{})

func load_again() -> void:
	await world._load_game(true)
	await frames(6)

## What a converted save holds: 549 / 124342 totals and the old names gone.
func summary() -> Dictionary:
	var names: Array=[]
	for name: Variant in world.inventory:
		if str(name).contains("(탐험 1138") or str(name).contains("(탐험 1139"):names.append(str(name))
	names.sort()
	return {"bag549":kept_total(world.inventory,549),"bag124342":kept_total(world.inventory,124342),"wh549":kept_total(world.warehouse.stacks,549),"left":names}

func main() -> void:
	var ex: Variant=world.expedition_local
	if not check(world.get_expedition_catalog().ready(),"expedition catalog ready"):return
	world.equipment_collections.test_save_writer=Callable(self,"writer")
	# One-time load effects first, then two load+save cycles: the paths a
	# load and save move by themselves.
	check(world._save_game(true)==OK,"the character's first save")
	await load_again()
	check(world._save_game(true)==OK,"saved")
	var cycle_a: Dictionary=parsed()
	await load_again()
	check(world._save_game(true)==OK,"saved")
	var moving: Array=[]
	diff(cycle_a,parsed(),"",moving)
	# The older build's leftovers.
	var keys: Dictionary={"a":"113892:1:0","b":"113902:1:0","c":"113892:2:0","d":"113892:1:1"}
	var names: Dictionary={}
	for tag: String in keys:
		names[tag]=ex.inventory_name(keys[tag])
		ex.state.issued[keys[tag]]=names[tag]
	world.inventory[names.a]=5
	world.inventory[names.b]=2
	world.inventory[names.c]=1
	world.inventory[names.d]=1
	world.warehouse.stacks[names.a]=7
	ex.install_inventory_definitions()
	var locks: Dictionary=world.ui_preferences.get_or_add("item_locks",{})
	locks[names.b]=true
	var existing: Dictionary=ITEMS.stage(world,[{"item_class_id":549,"amount":10,"bless_raw":1,"enchant":0}],{"kind":"kept_diamond_conversion_test"})
	if not check(existing.get("ok",false),"an existing 549 stack"):return
	world.inventory=existing.overrides.inventory;world.item_instances=existing.overrides.item_instances
	world.quickslots[0]={"kind":"item","id":names.a}
	# The older save had no conversion marker.
	world.legacy_item_marker.erase(KEPT.KEY)
	check(world._save_game(true)==OK,"the older save")
	var before: Dictionary=parsed()
	var original: PackedByteArray=FileAccess.get_file_as_bytes(world.save_path())
	var restore_original:=func() -> void:
		var file:=FileAccess.open(world.save_path(),FileAccess.WRITE);file.store_buffer(original);file.close()
	check(kept_total(world.inventory,549)==10 and kept_total(world.warehouse.stacks,549)==0,"before: 549 ×10 in the bag, none in the warehouse")
	# A failed save during the load: the file stays, the next load converts once.
	fail_writes=true
	await load_again()
	fail_writes=false
	check(FileAccess.get_file_as_bytes(world.save_path())==original,"a failed save leaves the file as it was")
	# A kill before any save: the file as it was, loaded again.
	restore_original.call()
	await load_again()
	var marker: Dictionary=state()
	evidence["first_load"]=marker
	var done: Dictionary=summary()
	evidence["after"]=done
	check(done.bag549==10+5 and done.wh549==7,"bag: 10 + 5 = %d; warehouse: 0 + 7 = %d" % [done.bag549,done.wh549])
	check(not world.inventory.has(names.a) and not world.warehouse.stacks.has(names.a),"the converted stacks are gone")
	check(world.inventory.get(names.b,0)==2 and world.inventory.get(names.d,0)==1,"the locked and the enchanted stack stay")
	var pending: Dictionary={}
	for row: Dictionary in marker.get("pending",[]):pending[str(row.name)]=str(row.reason)
	check(pending.get(names.b,"")=="locked" and not str(pending.get(names.d,"")).is_empty(),"locked and refused stacks are pending with a reason: "+str(pending))
	evidence["bless2"]={"converted":not world.inventory.has(names.c),"pending":pending.get(names.c,""),"blessed_549":world.inventory.get("드래곤의 다이아몬드 · 원본#549 · 축복",0)}
	check(not world.inventory.has(names.c) or pending.has(names.c),"the bless-2 stack converts or is pending")
	var new_name: String=str(world.quickslots[0].get("id",""))
	check(new_name.ends_with("원본#549") and world.inventory.has(new_name),"the quick slot follows the stack: "+new_name)
	check(ex.state.issued.get(keys.a)==names.a,"issued[key] stays")
	check(backups().size()==1,"the loaded file is kept once: "+str(backups()))
	# The result is saved (the load's own stack-fold save, or the next save).
	check(world._save_game(true)==OK,"the ordinary save")
	var after: Dictionary=parsed()
	check(after.get(MARKER_KEY,{}).has(KEPT.KEY),"the marker is in the save")
	var changed: Array=[]
	diff(before,after,"",changed)
	var expected: Array=["/inventory","/item_instances","/warehouse/stacks","/warehouse/instances","/quickslots","/"+MARKER_KEY+"/"+KEPT.KEY,
		# The bag's own fold of the new receipted stacks into the old 549 stack.
		"/consumable_state/source_native_stack_merges","/consumable_state/source_native_stack_uses"]
	var unexpected: Array=changed.filter(func(path: String) -> bool:return not moving.has(path) and not expected.any(func(prefix: String) -> bool:return path==prefix or path.begins_with(prefix+"/")))
	evidence["changed"]=changed
	evidence["always_moving"]=moving
	check(unexpected.is_empty(),"only the converted paths change: "+str(unexpected))
	# A later load converts nothing more.
	await load_again()
	check(summary()==done and backups().size()==1,"a later load converts nothing more: "+str(summary()))
	# The pending locked stack converts once unlocked.
	world.ui_preferences.item_locks.erase(names.b)
	check(world._save_game(true)==OK,"unlocked and saved")
	await load_again()
	check(not world.inventory.has(names.b) and kept_total(world.inventory,124342)==2,"the unlocked pending stack converts once")
	check(backups().size()==2,"that pass keeps its own loaded file: "+str(backups()))
	var unlocked: Dictionary=summary()
	check(world._save_game(true)==OK,"saved")
	await load_again()
	check(summary()==unlocked,"and only once")
	# The older backup loaded converts once.
	var backup_bytes: PackedByteArray=FileAccess.get_file_as_bytes(world.save_path().get_base_dir().path_join(str(marker.get("backup",""))))
	check(backup_bytes==original,"the first backup is the loaded file byte for byte")
	restore_original.call()
	await load_again()
	check(summary()==done and backups().size()==2,"the older backup converts once, as the first time: "+str(summary()))
	# An older build that dropped the marker: nothing converts, no backup, no extra save.
	check(world._save_game(true)==OK,"saved")
	var downgraded: Dictionary=parsed()
	downgraded[MARKER_KEY].erase(KEPT.KEY)
	for tag: String in ["b","c","d"]:downgraded.inventory.erase(names[tag])
	check(SAVE_WRITER.write_text(world.save_path(),SAVE_JSON.stringify(downgraded))==OK,"an older build's save without the marker")
	var downgraded_sha: String=sha()
	var count: int=backups().size()
	await load_again()
	check(sha()==downgraded_sha and backups().size()==count and state().get("converted",[]).is_empty() and state().get("pending",[]).is_empty(),"nothing to convert: no backup and no extra save")
	# The first pass over a 300-entry bag.
	var bag: Dictionary=world.inventory.duplicate(true)
	for index: int in 300:world.inventory["kept-timing-%03d" % index]=1
	var started: int=Time.get_ticks_usec()
	var timed: Dictionary=KEPT.run(world,{},"",PackedByteArray())
	var usec: int=Time.get_ticks_usec()-started
	world.inventory=bag
	evidence["first_pass_usec_300"]=usec
	check(timed.get("ok",false) and not timed.get("changed",true) and usec<20000,"the first pass over a 300-entry bag: %d µs" % usec)
	world.equipment_collections.test_save_writer=Callable()

func unit() -> void:
	check(KEPT.expedition_key("[은총][충전-아인하사드] 드래곤의 다이아몬드 (탐험 113892:1:0)")=="113892:1:0","expedition key of a kept id")
	check(KEPT.expedition_key("드래곤의 진주 (탐험 887:1:0)")=="" and KEPT.expedition_key("x (탐험 113892:1)")=="" and KEPT.expedition_key("드래곤의 다이아몬드 · 원본#549")=="","other names are not candidates")
	check(KEPT._count_placeholders({"1":{"quest_reward_receipt":{"item_class_id":113892}},"2":{"quest_reward_receipt":{"item_class_id":549}},"3":{"name":"x"}})==1,"placeholders are counted, not converted")

func finish(ran: bool) -> void:
	print("KEPT_DIAMOND_CONVERSION_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran,"evidence":evidence},ran,"the expedition diamond conversion on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	unit()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	await frames(20)
	if not world.get_expedition_catalog().ready():
		await finish(false)
		return
	await main()
	await finish(true)

extends SceneTree
## Conversion of expedition diamonds already owned (kept_diamond_conversion523,
## run inside the load-time legacy item migration) on actual Main with the
## pack and the real _load_game. Fixture: what an older build left after
## expedition withdrawals of 113892 / 113902: bag and warehouse stacks
## "<Name> (탐험 113892:1:0)", a locked stack, a bless-2 stack, an enchanted
## key (not a possible name: untouched), an existing 549 stack and a quick
## slot on the old name. Checked:
## - the six pinned names equal the expedition's inventory_name(key);
## - a load with no hit changes and writes nothing (and its time);
## - a failed save during the converting load leaves the file, items and
##   marker as before; a quit before any save: the next load converts once;
##   loading twice converts the amount once and reuses the same backup;
## - bag and warehouse totals (549 before + converted = after), the quick slot
##   follows, issued[key] stays, a locked stack stays untouched, items with a
##   quest reward receipt name are never touched;
## - the saved file changes only in the converted paths;
## - locked in the bag, unlocked, moved to the warehouse: the next load
##   converts it; backups: the first kept, at most one later one, replaced;
## - the older backup loaded converts once; a dropped marker converts nothing.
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
		if file.begins_with(world.save_path().get_file()+".pre-kept-diamond523-"):out.append(file)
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
	# The pinned names are the expedition's own.
	var pinned: Array=KEPT.candidates().filter(func(pair: Array) -> bool:return ex.inventory_name(pair[1])!=pair[0])
	check(KEPT.candidates().size()==6 and pinned.is_empty(),"the six pinned names equal inventory_name(key): "+str(pinned))
	world.equipment_collections.test_save_writer=Callable(self,"writer")
	# One-time load effects first, then two load+save cycles: the paths a
	# load and save move by themselves.
	check(world._save_game(true)==OK,"the character's first save")
	await load_again()
	check(world._save_game(true)==OK,"saved")
	var moving: Array=[]
	# Several cycles with play time between them: time-driven values
	# (regeneration, its draws) move too.
	for cycle: int in 3:
		var cycle_a: Dictionary=parsed()
		await frames(90)
		await load_again()
		check(world._save_game(true)==OK,"saved")
		var moved: Array=[]
		diff(cycle_a,parsed(),"",moved)
		for path: String in moved:
			if not moving.has(path):moving.append(path)
	# A load with no hit changes and writes nothing.
	var quiet_sha: String=sha()
	var quiet_marker: Dictionary=world.legacy_item_marker.duplicate(true)
	var quiet_count: int=backups().size()
	await load_again()
	check(sha()==quiet_sha and world.legacy_item_marker==quiet_marker and backups().size()==quiet_count,"a load with no hit changes and writes nothing")
	var started: int=Time.get_ticks_usec()
	var none: Dictionary=KEPT.run(world,world.legacy_item_marker,"",PackedByteArray())
	evidence["no_hit_usec"]=Time.get_ticks_usec()-started
	check(not none.changed and is_same(none.marker,world.legacy_item_marker),"no hit: the marker comes back as it was")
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
	world.legacy_item_marker.erase(KEPT.KEY)
	check(world._save_game(true)==OK,"the older save")
	var before: Dictionary=parsed()
	var original: PackedByteArray=FileAccess.get_file_as_bytes(world.save_path())
	var restore:=func(bytes: PackedByteArray) -> void:
		var file:=FileAccess.open(world.save_path(),FileAccess.WRITE);file.store_buffer(bytes);file.close()
	check(kept_total(world.inventory,549)==10 and kept_total(world.warehouse.stacks,549)==0,"before: 549 ×10 in the bag, none in the warehouse")
	# A failed save during the converting load: file, items and marker as before.
	fail_writes=true
	await load_again()
	fail_writes=false
	var unchanged: Dictionary=parsed()
	check(FileAccess.get_file_as_bytes(world.save_path())==original and unchanged.inventory.has(names.a) and not unchanged.get(MARKER_KEY,{}).has(KEPT.KEY),"a failed save leaves the file, its items and its marker as before")
	check(backups().size()==quiet_count+1,"its backup (a byte copy of the unchanged save) may stay: "+str(backups()))
	# A quit before any save: the same file, loaded twice, converts once.
	restore.call(original)
	await load_again()
	var once: Dictionary=summary()
	restore.call(original)
	await load_again()
	var twice: Dictionary=summary()
	check(once==twice and backups().size()==quiet_count+1,"loading the same file twice converts the amount once and reuses one backup: "+str(twice))
	var marker: Dictionary=state()
	evidence["first_load"]=marker
	check(twice.bag549==10+5 and twice.wh549==7,"bag: 10 + 5 = %d; warehouse: 0 + 7 = %d" % [twice.bag549,twice.wh549])
	check(not world.inventory.has(names.a) and not world.warehouse.stacks.has(names.a),"the converted stacks are gone")
	check(world.inventory.get(names.b,0)==2,"the locked stack is untouched")
	check(world.inventory.get(names.d,0)==1,"an enchanted key is not one of the names: untouched")
	evidence["bless2"]={"converted":not world.inventory.has(names.c),"blessed_549":world.inventory.get("드래곤의 다이아몬드 · 원본#549 · 축복",0)}
	check(not world.inventory.has(names.c) and int(world.inventory.get("드래곤의 다이아몬드 · 원본#549 · 축복",0))==1,"the bless-2 stack becomes 549 · 축복 ×1")
	await frames(2)
	var lines: Array=(world.hud.log_history as Array).filter(func(line: String) -> bool:return line.contains("사용할 수 없던 탐험 다이아몬드"))
	evidence["log"]=lines.slice(-1)
	check(not lines.is_empty() and str(lines.back()).contains("13개를 드래곤의 다이아몬드로 바꿨습니다"),"the player is told in one log line: "+str(lines.slice(-1)))
	var new_name: String=str(world.quickslots[0].get("id",""))
	check(new_name.ends_with("원본#549") and world.inventory.has(new_name),"the quick slot follows the stack: "+new_name)
	check(ex.state.issued.get(keys.a)==names.a,"issued[key] stays")
	var first_backup: String=str(marker.get("backup_first",""))
	check(not first_backup.is_empty() and FileAccess.get_file_as_bytes(world.save_path().get_base_dir().path_join(first_backup))==original,"the first backup is the loaded file byte for byte")
	# Items with a quest reward receipt name are never touched.
	var placeholder: String="[원본 보상] "+str(KEPT.NAMES[113892])
	world.inventory[placeholder]=1
	var held: Dictionary=KEPT.run(world,world.legacy_item_marker,"",PackedByteArray())
	check(not held.changed and world.inventory.get(placeholder,0)==1,"a \"[원본 보상]\" item is not a candidate")
	world.inventory.erase(placeholder)
	# The result is saved; only the converted paths change.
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
	var settled: Dictionary=summary()
	await load_again()
	check(summary()==settled and backups().size()==quiet_count+1,"a later load converts nothing more")
	# Locked in the bag, unlocked, moved to the warehouse: the next load converts it.
	world.ui_preferences.item_locks.erase(names.b)
	world.warehouse.stacks[names.b]=int(world.inventory[names.b])
	world.inventory.erase(names.b)
	check(world._save_game(true)==OK,"unlocked and moved to the warehouse")
	await load_again()
	check(not world.warehouse.stacks.has(names.b) and kept_total(world.warehouse.stacks,124342)==2,"the moved stack converts once in the warehouse")
	var latest: String=str(state().get("backup_latest",""))
	check(not latest.is_empty() and state().get("backup_first")==first_backup and backups().size()==quiet_count+2,"a later conversion keeps one more backup: "+str(backups()))
	check(world._save_game(true)==OK,"saved")
	await load_again()
	check(kept_total(world.warehouse.stacks,124342)==2,"and only once")
	# One more later conversion replaces only the previous later backup.
	world.inventory[names.c]=4
	check(world._save_game(true)==OK,"another older stack appears")
	await load_again()
	var latest2: String=str(state().get("backup_latest",""))
	var files: Array=backups()
	check(latest2!=latest and files.has(first_backup) and files.has(latest2) and not files.has(latest) and files.size()==quiet_count+2,"backups stay bounded: the first and the latest later one: "+str(files))
	check(world._save_game(true)==OK,"saved")
	# The older backup loaded converts once, as the first time.
	restore.call(original)
	await load_again()
	check(summary()==twice,"the older backup converts once, as the first time: "+str(summary()))
	# An older build that dropped the marker: nothing converts, no backup, no extra save.
	check(world._save_game(true)==OK,"saved")
	var downgraded: Dictionary=parsed()
	downgraded[MARKER_KEY].erase(KEPT.KEY)
	for tag: String in ["b","d"]:downgraded.inventory.erase(names[tag])
	check(SAVE_WRITER.write_text(world.save_path(),SAVE_JSON.stringify(downgraded))==OK,"an older build's save without the marker")
	var downgraded_sha: String=sha()
	var count: int=backups().size()
	await load_again()
	check(sha()==downgraded_sha and backups().size()==count and not world.legacy_item_marker.has(KEPT.KEY),"nothing to convert: no backup, no extra save, no marker")
	world.equipment_collections.test_save_writer=Callable()

func unit() -> void:
	var names: Array=KEPT.candidates().map(func(pair: Array) -> String:return pair[0])
	check(names.size()==6 and names.has("[은총][충전-아인하사드] 드래곤의 다이아몬드 (탐험 113892:1:0)") and names.has("[은총][충전-아인하사드] 드래곤의 고급 다이아몬드 (탐험 113902:3:0)"),"the six exact names")
	check(KEPT._ro("드래곤의 다이아몬드")=="로" and KEPT._ro("드래곤의 고급 다이아몬드 (각인)")=="으로","the log line's particle")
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

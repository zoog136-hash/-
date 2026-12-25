extends SceneTree
## 축복의 성수 as a count (counted_waters523.gd) with two characters of one
## account file on actual Main: each keeps the count of its own bag, the shared
## warehouse is converted once, and a character that was not loaded yet keeps
## its entries until it is. Needs the original pack.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const WATERS = preload("res://scripts/loot/counted_waters523.gd")
const SYMBOLS = preload("res://scripts/growth/symbol_source523.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const CATALOG = preload("res://scripts/characters/class_catalog.gd")
const MARK = "COUNTED_WATERS_ACCOUNTS_RESULT"
const LARGE = 117304
var checks: int = 0
var failures: Array[String] = []
var w: Node
var store: RefCounted
var name: String = ""
var made: int = 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COUNTED_WATERS_ACCOUNTS_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func frames(count: int) -> void:
	for i: int in count: await process_frame

func open_character(id: String) -> bool:
	if not check(store.open().get("ok", false) and store.select_character(id).get("ok", false), "character %s selected" % id): return false
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer = -100000
	await QA.wait_for_aden_source(self, w)
	await frames(20)
	return true

func leave() -> void:
	check(w._save_game(true) == OK, "saved")
	w._finish_background_save(true)
	w.queue_free()
	await frames(4)

func next_uid() -> int:
	made += 1
	return made

func older(count: int, counts: Dictionary, instances: Dictionary) -> void:
	w.mark_ownership_changed()
	counts[name] = int(counts.get(name, 0)) + count
	for i: int in count: instances["old%d" % next_uid()] = {"name":name,"level":0,"record":SYMBOLS.new().item_record(LARGE)}

func main() -> void:
	ACCOUNT.session.clear()
	var catalog := CATALOG.new()
	if not check(catalog.configure(), "original class catalog"): return
	store = ACCOUNT.new()
	if not check(store.open().get("ok", false), "new account"): return
	var first: Dictionary = store.create_character("성수기사", 1, 1, catalog)
	var second: Dictionary = store.create_character("성수요정", 2, 2, catalog)
	if not check(first.get("ok", false) and second.get("ok", false), "two characters"): return
	name = str(SYMBOLS.new().item_record(LARGE).name)
	var bags: Dictionary = {}
	for id: String in [str(second.id), str(first.id)]:
		if not await open_character(id): return
		older(5 if id == str(first.id) else 8, w.inventory, w.item_instances)
		bags[id] = int(w.inventory[name])
		if id == str(first.id): older(6, w.warehouse.stacks, w.warehouse.instances)
		await leave()
	for id: String in [str(first.id), str(second.id), str(first.id), str(second.id)]:
		if not await open_character(id): return
		check(WATERS.entries(w.item_instances, name).is_empty() and WATERS.entries(w.warehouse.instances, name).is_empty(), "no entry is left for the loaded character")
		check(int(w.inventory.get(name, 0)) == int(bags[id]) and int(w.warehouse.stacks.get(name, 0)) == 6, "its bag and the shared warehouse keep their counts (%s of %d, %s)" % [str(w.inventory.get(name)), int(bags[id]), str(w.warehouse.stacks.get(name))])
		await leave()
	var folder: String = store.path.get_base_dir()
	check(Array(DirAccess.get_files_at(folder)).filter(func(found: String) -> bool: return found.begins_with(store.path.get_file() + WATERS.BACKUP)).size() == 1, "one copy of the account file")

func run() -> void:
	if PRESENCE.absent(self, MARK, "two characters of one account with blessing waters"): return
	if DisplayServer.get_name() == "headless": root.size = Vector2i(1280, 720)
	await main()
	ACCOUNT.session.clear()
	print(MARK, " ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

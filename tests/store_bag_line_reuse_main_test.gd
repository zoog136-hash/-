extends SceneTree
## The original 523 NPC 상점 keeps its built 소지품 lines across opens
## (source_main_store_window _line_pool): a reopen moves each line whose
## slots show the same rows into the new window and builds only the others.
## What the reopened grid shows must equal a complete cold build of the same
## store: per line, its position and every visible node with its text and
## picture. Cases: unchanged bag, more of a shown stack, a new item kind,
## and a closed store whose kept lines are released. Actual Main with the
## private UI pack (--source523-pack); test-only bag edits are never saved.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
var checks: int=0
var failures: Array[String]=[]
var world: Node
var merchant: String=""
## Engine-generated node names (@Node2D@1568) differ between builds.
static var AUTO_NAME: RegEx=RegEx.create_from_string("@(\\w+)@\\d+")

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("STORE_LINE_REUSE_FAIL: ",label)

func _initialize() -> void: call_deferred("run")

## A plain (non-native) original consumable record kept by name, one record per name.
func _plain_counted_name() -> String:
	for rec: Variant in world.catalog_db.get("아이템",[]):
		if not rec is Dictionary or rec.get("source_m_native_item",false):continue
		var name: String=str(rec.get("name",""))
		if name.is_empty() or name=="아데나" or str(rec.get("slot",""))!="consumable" or world._enhancement_kind_for_record(rec)!="":continue
		if int(world.catalog_item_variant_count.get(name,0))>1 or preload("res://scripts/loot/retired_enhancement_items523.gd").record(rec):continue
		return name
	return ""

func frames(count: int=3) -> void:
	for i: int in range(count):await process_frame

func window() -> Object:
	var controller: Object=world.hud.original_main_ui_controller
	return controller.store_window() if controller!=null and controller.has_method("store_window") else null

func open_store() -> void:
	var started: int=Time.get_ticks_usec()
	world.hud.open_npc_shop(merchant)
	var opened: int=Time.get_ticks_usec()-started
	await frames()
	var store: Object=window()
	if store!=null and store.is_open() and store._tab.is_empty():
		check(store.bag_rows().is_empty() and store.line_stats.built==0 and store.line_stats.lookups==0,"purchase and following frames skip the grid")
		started=Time.get_ticks_usec()
		check(store._set_tab("all").get("ok",false),"activate original All category")
		print("SHOP_LIST_BENCH ",JSON.stringify({"pack":true,"open_us":opened,"bag_us":Time.get_ticks_usec()-started,"work":store.line_stats}))
		await frames()

func close_store() -> void:
	world.hud._close_workspace()
	await frames()

static func describe(node: Node, base: Node, into: Array) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:return
	var entry: Array=[AUTO_NAME.sub(str(base.get_path_to(node)),"@$1@",true),node.get_class()]
	if node.has_meta("source_text"):entry.append(str(node.get_meta("source_text").original_options.text))
	if node.has_meta("source_bitmap_text"):entry.append(str(node.get_meta("source_bitmap_text")._options.text))
	if node is Sprite2D and (node as Sprite2D).texture!=null:
		var texture: Texture2D=(node as Sprite2D).texture
		entry.append([texture.resource_path,texture.get_size(),(node as Sprite2D).region_rect if (node as Sprite2D).region_enabled else null])
	into.append(entry)
	for child: Node in node.get_children():describe(child,base,into)

## Every built bag line: [position, visible nodes].
func grid() -> Array:
	var w: Object=window()
	var content: Variant=w._bag.content if w!=null else null
	var lines: Array=[]
	if not content is Node2D:return lines
	for line: Node in (content as Node).get_children():
		if not line is Node2D or line.is_queued_for_deletion():continue
		var nodes: Array=[]
		describe(line,line,nodes)
		lines.append([(line as Node2D).position,nodes])
	lines.sort_custom(func(a: Array,b: Array) -> bool: return (a[0] as Vector2).y<(b[0] as Vector2).y)
	return lines

func cold_grid() -> Array:
	window().discard_lines()
	await open_store()
	var shown: Array=grid()
	check(int(window().line_stats.reused)==0,"a discarded store builds every line cold")
	await close_store()
	return shown

func compare(reopened: Array, cold: Array, label: String) -> void:
	check(reopened.size()==cold.size() and not cold.is_empty(),"%s: the reopened grid has the cold grid's %d lines (reopened %d)" % [label,cold.size(),reopened.size()])
	for i: int in range(mini(reopened.size(),cold.size())):
		if reopened[i]!=cold[i]:
			check(false,"%s: line %d equals a cold build (reopened %s / cold %s)" % [label,i,str(reopened[i]).left(300),str(cold[i]).left(300)])
			return
	check(true,"%s: every line equals a cold build" % label)

func finish(mounted: bool, extra: Dictionary={}) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted}
	result.merge(extra)
	print("STORE_LINE_REUSE_RESULT ",JSON.stringify(PRESENCE.partial(result,mounted,"original store window and its town merchant")))
	if is_instance_valid(world):world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

# Without private artwork keep Main's real inventory, shop model, scroll
# controller, tab callbacks and line reuse. Only the CSB mounts are empty.
class Shell extends Node2D:
	var source_nodes: Dictionary={}

class Scenes extends RefCounted:
	var activate: Callable
	func scene_of(member: String, spec: Dictionary, out: Dictionary, _reads: Dictionary={}) -> Dictionary:
		var scene:=Shell.new()
		if member=="UI/Store/Store_All.csb":
			var prefix: String="Store_Inventory/Nd_Inventory/"
			activate=spec[prefix+"Tab/Btn_All_Off"].activate
			var content:=Node2D.new()
			content.name="SourceOriginalScrollContent"
			scene.add_child(content)
			scene.source_nodes[1]=scene
			out["/"+prefix+"ScrollView"]={"offset":1,"chain":[]}
		return {"ok":true,"scene":scene}

class Probe extends "res://scripts/ui/original_ui/source_main_store_window.gd":
	var eager: bool=false
	func _merchant_goods(_world: Object) -> Array:
		if eager:_tab="all"
		return []
	func _fill_goods(_owner: Node,_world: Object,_root: Node2D,_out: Dictionary) -> Dictionary:
		return {"ok":true}
	func _picture(_root: Node2D,_out: Dictionary,_suffix: String,_record_data: Dictionary,_title: String) -> bool:
		return false

# Isolate the display path from the private scene decoder. Same Main, stock,
# catalogs, and originals-only buyback opening; only name batching changes.
class Buyback extends Probe:
	func _merchant_goods(_world: Object) -> Array:
		_npc_buyback=true
		return []

class BeforeBatch extends Buyback:
	func _prime_rows(_host: Object, _rows: Array, _first: int, _end: int, _classifying: bool=false) -> void:
		pass

const Lookup=preload("res://scripts/catalog_item_lookup.gd")

func compare_lookup() -> void:
	var stock: Dictionary=world.inventory
	var items: Dictionary=world.item_instances
	var source: Array=world.catalog_db.get("아이템",[])
	var local: Array=world.item_db
	world.inventory={}
	world.item_instances={}
	var left: Array=[]
	var right: Array=[]
	for n: int in 15000:
		left.append({"name":"left-%d"%n})
		right.append({"name":"right-%d"%n})
	world.catalog_db["아이템"]=left
	world.item_db=right
	for n: int in 200:world.inventory["stock-%03d"%n]=3
	# Old, complete indexes validate all unseen misses on first encounter.
	Lookup.first_by_name(left,"left-0")
	Lookup.first_by_name(right,"right-0")
	var grids: Array=[]
	for batched: bool in [false,true]:
		var store: Probe=Buyback.new() if batched else BeforeBatch.new()
		store._hud=weakref(world.hud)
		store._tree=Scenes.new()
		Lookup.forget_misses()
		for repeat: int in 2:
			var scans: int=Lookup.miss_scans
			var started: int=Time.get_ticks_usec()
			var result: Dictionary=store.open(world.hud,"")
			var us: int=Time.get_ticks_usec()-started
			scans=Lookup.miss_scans-scans
			check(result.ok and store.line_stats.lookups==32 and store.bag_rows().size()==200,"real buyback default page")
			check(scans==(0 if repeat else (2 if batched else 64)),"miss scans "+str(scans))
			var keys: Array=[]
			for line: int in store._line_pool:keys.append(store._line_pool[line].key)
			if grids.is_empty():grids=keys
			check(grids==keys,"same row bindings across cold and warm opens")
			print("SHOP_LIST_BENCH ",JSON.stringify({"buyback_batch":batched,"repeat":repeat,"rows":200,"catalog":30000,"us":us,"scans":scans}))
			store.close()
		store.discard_lines()
	left.append({"name":"stock-000","slot":"material"})
	check(world._find_catalog_item_record("stock-000").get("slot","")=="material","appended name replaces cached miss")
	world.catalog_db["아이템"]=source
	world.item_db=local
	world.inventory=stock
	world.item_instances=items

func compare_staging() -> void:
	var stock: Dictionary=world.inventory
	var items: Dictionary=world.item_instances
	world.inventory={}
	world.item_instances={}
	for i: int in 200:world.inventory["store-test-%03d"%i]=2
	var store:=Probe.new()
	var scenes:=Scenes.new()
	store._hud=weakref(world.hud)
	store._tree=scenes
	for eager: bool in [true,false]:
		store.eager=eager
		store.discard_lines()
		for iteration: int in 2:
			var started: int=Time.get_ticks_usec()
			var opened: Dictionary=store.open(world.hud,"")
			var elapsed: int=Time.get_ticks_usec()-started
			var work: Dictionary=store.line_stats.duplicate()
			var later: Array=[]
			for frame: int in 5:
				await process_frame
				later.append(store.line_stats.lookups)
			check(opened.get("ok",false) and work.lookups==(32 if eager else 0) and later.count(work.lookups)==5,"five frames do not hide a deferred bag build")
			if not eager:
				check(store.bag_rows().is_empty(),"no purchase inventory model")
				started=Time.get_ticks_usec()
				check(scenes.activate.call().get("ok",false),"activate original category binding")
			var bag_time: int=Time.get_ticks_usec()-started if not eager else 0
			check(store.bag_rows().size()==200 and store.line_stats.lookups==32 and store.line_stats.built==(8 if iteration==0 else 0),"first viewport and unchanged reopen")
			print("SHOP_LIST_BENCH ",JSON.stringify({"pack":false,"eager":eager,"iteration":iteration,"open_us":elapsed,"open":work,"following_lookups":later,"bag_us":bag_time,"bag":store.line_stats}))
			store.close()
			await process_frame
	store.open(world.hud,"")
	scenes.activate.call()
	var unchanged: Node=store._line_pool[1].scene
	var exits: Array=[]
	unchanged.tree_exiting.connect(func() -> void: exits.append(1))
	world.inventory["store-test-000"]=11
	world.mark_ownership_changed()
	store._reveal()
	check(store.line_stats.built==1 and store.line_stats.reused==7 and store.bag_rows()[0].count==11,"changed stock rebuilds one visible line")
	check(exits.is_empty() and unchanged==store._line_pool[1].scene,"unaffected lines stay mounted")
	store._bag.content.position.y=store._bag.top-30*76
	store._reveal()
	check(store.line_stats.lookups<=32+9*4 and store._line_pool.has(30) and not store._line_pool.has(16),"deep jump skips the middle")
	store.close()
	store.discard_lines()
	world.inventory=stock
	world.item_instances=items

func run() -> void:
	# Pack-free: the store reuses kept lines through the line key.
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_store_window.gd")
	check(source.contains("var _line_pool") and source.contains("int(kept.key)==shows") and source.contains("func discard_lines()"),"the store window keeps built lines and reuses a line only when its key matches")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	# Quickslot AUTO potions would drink between the reopen and the cold
	# build (an amount difference unrelated to the store grid).
	for slot: Variant in world.quickslots:
		if slot is Dictionary:(slot as Dictionary)["auto"]=false
	for spawn: Variant in world.field_map.data.get("npc_spawn",[]) if world.field_map!=null else []:
		if spawn is Dictionary and "shop" in spawn.get("source523_actions",[]):
			merchant=str(spawn.get("id",""))
			break
	var ids: Array=world.catalog_item_by_source_id.keys()
	ids.sort()
	var at: int=0
	while at<ids.size() and world.inventory.size()+world.item_instances.size()<60:
		world._grant_playtest_catalog_variant(str(ids[at]),2)
		at+=11
	# Original 523 only (#1513, 2026-12-09): every granted original record is
	# a receipted stack (one slot per receipt). The counted name stack this
	# case grows is a plain original 523 record kept by name (예: 귀환 주문서
	# (각인), data/quickslots/regional_return_523.json).
	var counted: String=_plain_counted_name()
	if not counted.is_empty():world.inventory[counted]=int(world.inventory.get(counted,0))+2
	world._update_hud()
	await frames(30)
	# Without the private UI pack no town merchant is placed and the
	# original store window cannot open: the rest is pack-only.
	if merchant.is_empty():
		compare_lookup()
		await compare_staging()
		await finish(false)
		return
	await open_store()
	var w: Object=window()
	if w==null or not w.is_open():
		await finish(false)
		return
	var first: Array=grid()
	var first_lines: int=int(w.line_stats.built)
	await close_store()
	check(not w.is_open() and not w._line_pool.is_empty(),"closing keeps the built lines out of the freed window")
	# 1. Unchanged bag.
	await open_store()
	check(int(w.line_stats.reused)==first_lines and int(w.line_stats.built)==0,"an unchanged reopen reuses every line (%s)" % str(w.line_stats))
	compare(grid(),first,"unchanged")
	await close_store()
	# 2. More of a shown counted stack.
	var shown_name: String=""
	for row: Dictionary in w.bag_rows():
		if str(row.get("instance_id","")).is_empty() and not row.get("legacy_stack",false) and int(world.inventory.get(str(row.get("name","")),0))>0:
			shown_name=str(row.name);break
	var grown: bool=not shown_name.is_empty()
	check(grown,"a shown slot is a counted name stack ("+counted+")")
	if grown:world.inventory[shown_name]=int(world.inventory[shown_name])+7
	world._update_hud()
	await frames()
	await open_store()
	var reopened: Array=grid()
	var stats: Dictionary=w.line_stats.duplicate()
	await close_store()
	compare(reopened,await cold_grid(),"more of a shown stack")
	check(int(stats.built)==1 and int(stats.reused)==first_lines-1,"only the changed line is rebuilt (%s)" % str(stats))
	# 3. A new item kind.
	while at<ids.size():
		var before: int=world.inventory.size()+world.item_instances.size()
		world._grant_playtest_catalog_variant(str(ids[at]),1)
		at+=13
		if world.inventory.size()+world.item_instances.size()>before:break
	world._update_hud()
	await frames()
	await open_store()
	reopened=grid()
	await close_store()
	compare(reopened,await cold_grid(),"a new item kind")
	# 4. Released lines leave nothing behind.
	await open_store()
	await close_store()
	var kept: Array=w._line_pool.values().map(func(entry: Dictionary) -> Variant: return entry.scene)
	w.discard_lines()
	await frames()
	check(w._line_pool.is_empty() and kept.all(func(scene: Variant) -> bool: return not is_instance_valid(scene)),"discarding frees every kept line")
	await finish(true,{"lines":first_lines})

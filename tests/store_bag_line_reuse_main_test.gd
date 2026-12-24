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
var icon_frames: int=0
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
	if store!=null and store.is_open():
		# The bag paints its icons in per-frame time slices (BAG_ICON_US); a
		# cold first open with the original pack took 55 frames headless
		# (2026-12-19), past the former 40. Only completeness is checked
		# here; how many frames it takes is not this test's subject.
		var waited: int=0
		for i: int in 600:
			if not store._icons_pending:break
			waited+=1
			await process_frame
		icon_frames=maxi(icon_frames,waited)
		check(not store._icons_pending,"every visible original slot has been visited before comparing grids")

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
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted,"icon_frames_max":icon_frames}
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
	var equipment: Callable
	func scene_of(member: String, spec: Dictionary, out: Dictionary, _reads: Dictionary={}) -> Dictionary:
		var scene:=Shell.new()
		if member=="UI/Store/Store_All.csb":
			var prefix: String="Store_Inventory/Nd_Inventory/"
			activate=spec[prefix+"Tab/Btn_All_Off"].activate
			equipment=spec[prefix+"Tab/Btn_Equipment_Off"].activate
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
	func _picture(_root: Node2D,_out: Dictionary,_suffix: String,_record_data: Dictionary,_title: String,_previous: Dictionary) -> bool:
		return false

# Isolate the display path from the private scene decoder. Same Main, stock,
# catalogs, and originals-only buyback opening; only name batching changes.
class Buyback extends Probe:
	# The made-up names are on no original BuyList: the real answer is asked
	# (its name lookups count below), then every row is kept for the grid.
	func _buys(owner: Node,row: Dictionary) -> bool:
		super._buys(owner,row)
		return true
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
			check(scans==(0 if repeat else (2 if batched else 400)),"miss scans "+str(scans))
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

# A cold image owner with in-memory joins and a real, unchanged project
# launcher PNG as the byte fixture. No private pack or replacement game art.
class MeasuredPack extends "res://scripts/resources/source523_image_pack.gd":
	var reads:=0
	var per_frame: Dictionary={}
	var read_us:=0
	var texture_us:=0
	var decode_main_us:=0
	func _decode_png(image: Image, bytes: PackedByteArray) -> Error:
		var start:=Time.get_ticks_usec()
		var error:=super._decode_png(image,bytes)
		decode_main_us+=Time.get_ticks_usec()-start
		return error
	var upload_us:=0
	var uploads:=0
	var off_main:=false
	func _upload(image: Image) -> Texture2D:
		if OS.get_thread_caller_id()!=OS.get_main_thread_id():off_main=true
		var started:=Time.get_ticks_usec()
		var result:=super._upload(image)
		upload_us+=Time.get_ticks_usec()-started
		uploads+=1
		return result
	func _bytes(spec: Dictionary) -> Dictionary:
		reads+=1
		var frame:=Engine.get_process_frames()
		per_frame[frame]=int(per_frame.get(frame,0))+1
		var started:=Time.get_ticks_usec()
		var result:=super._bytes(spec)
		read_us+=Time.get_ticks_usec()-started
		return result
	func _read_texture(path: String, provenance: Dictionary, pending: Variant) -> Dictionary:
		var started:=Time.get_ticks_usec()
		var result:=super._read_texture(path,provenance,pending)
		texture_us+=Time.get_ticks_usec()-started
		return result
	func fixture() -> void:
		_root=OS.get_cache_dir().path_join("store_icons_%d"%Time.get_ticks_usec())
		DirAccess.make_dir_recursive_absolute(_root)
		var file:=FileAccess.open(_root.path_join("manifest.json"),FileAccess.WRITE)
		file.store_string("{}")
		file.close()
		_manifest_sha=FileAccess.get_sha256(_root.path_join("manifest.json"))
		_manifest={"source_tables":{}}
		for table: String in ["ItemClass","Icon","AssetView","AssetType"]:
			_manifest.source_tables[table]={"sha256":_manifest_sha}
		_consumers.ItemClass={}
		_source_tables.ItemClass=[]
		var bytes:=FileAccess.get_file_as_bytes(str(ProjectSettings.get_setting("application/config/icon")).get_basename()+"_192.png")
		var png:=Image.new()
		png.load_png_from_buffer(bytes)
		for index: int in 32:
			var id:=index+1
			var path: String="%02d.png"%id
			file=FileAccess.open(_root.path_join(path),FileAccess.WRITE)
			file.store_buffer(bytes)
			file.close()
			var sha:=FileAccess.get_sha256(_root.path_join(path))
			_members[path]={"file":path,"plain_bytes":bytes.size(),"sha256":sha,"format":"PNG","width":png.get_width(),"height":png.get_height()}
			_assets[id]={"status":"verified_original","path":path}
			_icons[id]={"row_index_zero":index,"asset_id":id}
			_source_tables.ItemClass.append({"ID":id,"IconID":id})
			_consumers.ItemClass[id]={"row_index_zero":index,"roles":{"IconID":id},"source_row_canonical_sha256":sha}
	func cleanup() -> void:
		for path: String in _members:DirAccess.remove_absolute(_root.path_join(path))
		DirAccess.remove_absolute(_root.path_join("manifest.json"))
		DirAccess.remove_absolute(_root)

class IconShell extends Shell:
	const Pixels=preload("res://scripts/ui/original_ui/source_asset_pixels.gd")
	var slots: Dictionary={}
	var bind_us:=0
	func set_bound_source_visual_result(offset: int, owner: Dictionary) -> Dictionary:
		var started:=Time.get_ticks_usec()
		var result:=Pixels.consume_owner_result(owner)
		bind_us+=Time.get_ticks_usec()-started
		if result.ok:slots[offset]=[owner.item_class_id,result.texture]
		return result
	func set_bound_visible(offset: int, value: bool) -> Dictionary:
		return {"ok":value and slots.has(offset)}

class IconScenes extends Scenes:
	var manifest: Dictionary={}
	func scene_of(member: String, spec: Dictionary, out: Dictionary, reads: Dictionary={}) -> Dictionary:
		if member!="UI/FloatingUi/Inventory_Slot_Set.csb":return super.scene_of(member,spec,out,reads)
		for i: int in 4:
			out["/Nd_Slot/Slot_%d/Sp_IconSample"%(i+1)]={"offset":i,"chain":[]}
		return {"ok":true,"scene":IconShell.new()}

class IconStore extends "res://scripts/ui/original_ui/source_main_store_window.gd":
	var slice_us: Dictionary={}
	var decode_us:=0
	# As in Buyback: made-up pictures, not goods a merchant buys.
	func _buys(_owner: Node,_row: Dictionary) -> bool:return true
	func _paint_bag_icons() -> int:
		var start:=Time.get_ticks_usec()
		var result:=super._paint_bag_icons()
		var frame:=Engine.get_process_frames()
		slice_us[frame]=int(slice_us.get(frame,0))+Time.get_ticks_usec()-start
		return result
	func _picture(scene: Node2D,out: Dictionary,suffix: String,record: Dictionary,title: String,previous: Dictionary) -> bool:
		var png: Dictionary=previous.get("png",{})
		decode_us+=int(png.get("decode_us",0))
		png.erase("decode_us")
		return super._picture(scene,out,suffix,record,title,previous)
	func _merchant_goods(_world: Object) -> Array:
		_npc_buyback=true
		return []
	func _fill_goods(_owner: Node,_world: Object,_root: Node2D,_out: Dictionary) -> Dictionary:
		return {"ok":true}

# Same rows and owner. Drain every slot on open and perform the original
# per-slot lookup, so timings and read counts share a single CI runner.
class BudgetIcons extends IconStore:
	func _prepare_icons() -> bool:return false

class EagerIcons extends BudgetIcons:
	func _paint_slice(_deadline: int,_remaining: int) -> int:
		return super._paint_slice(Time.get_ticks_usec()+10000000,32)
	func _picture(scene: Node2D,out: Dictionary,suffix: String,record: Dictionary,title: String,_previous: Dictionary) -> bool:
		return super._picture(scene,out,suffix,record,title,{})

# Drive the same world input route as a tap on the nearby 매입 NPC.
# Only the position, service declaration and CSB mounts are test fixtures.
func tap_buyer(controller: Node) -> void:
	const Coords=preload("res://scripts/maps/world_coordinates.gd")
	var original: Node=world.hud.original_main_ui_controller
	var previous: PlayableField=world.field_map
	var player_position: Vector2=world.player.global_position
	world.hud._close_workspace()
	await frames(3)
	var point: Vector2=root.get_visible_rect().get_center()
	var at: Vector2=Coords.screen_to_world(root,point)+Vector2(0,28)
	world.player.global_position=at+Vector2(60,0)
	world.field_map=PlayableField.new()
	world.field_map.data={"npc_spawn":[{"id":"m523npc:qa-buyer","name":"[아이템 매입 상인] QA","role":"buyback","source523_earth_object_class_id":23,"source523_actions":["buyback"],"position":[at.x,at.y]}]}
	world.hud.original_main_ui_controller=controller
	if "--cold-store-names" in OS.get_cmdline_user_args():
		if started_names==0:
			Names.reset()
			if "--trim-names" in OS.get_cmdline_user_args():
				Names.SOURCE.release_caches()
				# Cold stamp on this one source. Keep verification enabled.
				var table: String="DescData_Korean"
				var name: String="disk_"+table
				var key:=Names.SOURCE._existing_store_key(name,table,Names.SOURCE._bake_key(table))
				var entry:=Names.SOURCE.BAKE._checked_entry(name,key)
				if not entry.is_empty():Names.SOURCE.BAKE.STAMPED.forget(entry.path)
			print("SHOP_NAME_INPUT ",JSON.stringify({"items_disk":Names.SOURCE._tables.get("ItemClass",{}).has("disk"),"labels_disk":Names.SOURCE._tables.get("DescData_Korean",{}).has("disk"),"relation":Names.SOURCE._relations.has("DescData_Korean:ID")}))
		Hitch.enabled=true
		started_names=Time.get_ticks_usec()
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=2
		event.position=point
		event.pressed=pressed
		root.push_input(event,true)
	opened_names=Time.get_ticks_usec()-started_names
	world.hud.original_main_ui_controller=original
	world.world_interactions.clear_selection()
	world.player.global_position=player_position
	world.field_map=previous
	check(controller.store_window_is_open() and controller._store_window._npc_id=="m523npc:qa-buyer","ScreenTouch reached original buyback via Main")

# Distinct opaque + translucent pixels per verified path. These tiny test
# vectors exercise byte identity, independent of the timed launcher sample.
func path_samples(owner: MeasuredPack) -> Dictionary:
	var expected: Dictionary={}
	owner._texture_cache.clear(true)
	for id: int in range(1,33):
		var bytes:=PackedByteArray([id,254-id,7,255, 240,6*id,199,127])
		var source:=Image.create_from_data(2,1,false,Image.FORMAT_RGBA8,bytes)
		replace_member(owner,id,source.save_png_to_buffer(),2)
		expected[id]=PackedByteArray([id,254-id,7,255, 120,3*id,99,127])
	return expected

func replace_member(owner: MeasuredPack, id: int, bytes: PackedByteArray, width: int) -> void:
	var path: String="%02d.png"%id
	var absolute:=owner._root.path_join(path)
	var file:=FileAccess.open(absolute,FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	owner._members[path].merge({"width":width,"height":1,"plain_bytes":bytes.size(),"sha256":FileAccess.get_sha256(absolute)},true)

func check_pixels(store: IconStore, expected: Dictionary, changed: bool) -> void:
	for at: int in 32:
		var line: int=floori(float(at)/4)
		var slot: Array=store._line_pool[line].scene.slots.get(at%4,[])
		var id:=2 if changed and at==31 else at+1
		if changed and at==0:id=9
		check(slot.size()==2 and slot[0]==id and slot[1].get_image().get_data()==expected[id],"bound path and RGBA at slot %d"%at)

func decode_errors(owner: MeasuredPack, host: Node2D, record: Dictionary) -> void:
	owner._texture_cache.clear(true)
	var original:=FileAccess.get_file_as_bytes(owner._root.path_join("01.png"))
	# A valid, hash-matching 2 x 1 PNG declared as 3 x 1 exercises the
	# terminal decoder failure without invalid binary parser diagnostics.
	replace_member(owner,1,original,3)
	var line:=IconStore.IconLine.new()
	line.prepare(host,[record],0,[{"name":record.name}],0,Time.get_ticks_usec()+100000)
	for i: int in 40:
		if line.ready():break
		await process_frame
	if not line.ready() or not line.matches(host,0):
		check(false,"failed PNG did not complete")
		line.cancel()
		return
	var before:=owner.uploads
	var job: Dictionary=line._slots[0]
	check(job.info.reason=="pending_icon_png" and not job.png.has("image"),"verified bytes reached worker and failed decode/size")
	var resolved: Dictionary=line.take(0).info
	var reference:=IconStore.SourceImages.describe_item(record)
	check(resolved.reason=="original_image_decode_failed" and resolved==reference and owner.uploads==before,"failed PNG reports same terminal status and no upload")
	replace_member(owner,1,original,2)

func compare_icons(eager: bool, copies: int, staged: bool=false) -> void:
	var stock: Dictionary=world.inventory
	var items: Dictionary=world.item_instances
	world.inventory={}
	world.item_instances={}
	for i: int in 32:
		var key: String="icon-%02d"%i
		var id:=floori(float(i)/copies)+1
		var label: String="image-%02d"%id
		world.inventory[label]=copies
		world.item_instances[key]={"name":label,"record":{"name":label,"source_m_native_item":true,"source_snapshot":"patch523","source_item_class_id":id}}
	var owner:=MeasuredPack.new()
	owner.fixture()
	var previous: RefCounted=IconStore.SourceImages.active()
	IconStore.SourceImages._pack=owner
	var controller:=preload("res://scripts/ui/original_ui/source_main_hud.gd").new()
	var store: IconStore=EagerIcons.new() if eager else (IconStore.new() if staged else BudgetIcons.new())
	var host:=Node2D.new()
	world.hud.add_child(host)
	store._hud=weakref(world.hud)
	store._tree=IconScenes.new()
	controller._store_window=store
	controller._coordinates=host
	controller._pack=store._tree
	controller._hud=store._hud
	var original: Node=world.hud.original_main_ui_controller
	var conversions: int=IconShell.Pixels._pma_cache.metrics().conversions
	for repeat: int in 2:
		await process_frame
		owner.per_frame.clear()
		store.slice_us.clear()
		var before:=owner.reads
		var spans: Array[int]=[]
		var started:=Time.get_ticks_usec()
		world.hud.original_main_ui_controller=controller
		world.hud.open_npc_shop()
		world.hud.original_main_ui_controller=original
		var opened:=Time.get_ticks_usec()-started
		var immediate:=owner.reads-before
		var last:=started
		var complete: int=-1 if store._icons_pending else 0
		for frame: int in 40:
			await process_frame
			var now:=Time.get_ticks_usec()
			spans.append(now-last)
			last=now
			if complete<0 and not store._icons_pending:complete=frame
		var peak_reads: int=0 if owner.per_frame.is_empty() else owner.per_frame.values().max()
		spans.sort()
		var bind_us:=0
		for line: int in store._line_pool:
			var scene: IconShell=store._line_pool[line].scene
			bind_us+=scene.bind_us
			for i: int in 4:check(scene.slots.get(i,[-1])[0]==floori(float(4*line+i)/copies)+1,"exact physical slot")
		check(store.is_open() and store._line_pool.size()==8 and complete>=0,"Main buyback mounts 32 icons once")
		if not repeat and staged:
			var source_image:=Image.new()
			source_image.load_png_from_buffer(FileAccess.get_file_as_bytes(owner._root.path_join("01.png")))
			source_image.convert(Image.FORMAT_RGBA8)
			var exact:=preload("res://scripts/ui/original_ui/cocos_premultiply_pixels.gd").convert(source_image)
			for line: int in store._line_pool:
				for slot: Array in store._line_pool[line].scene.slots.values():
					check(slot[1].get_image().get_data()==exact.get_data(),"identical Cocos upload bytes")
		if repeat:check(owner.reads==before,"warm reopen skips all picture reads")
		elif eager:check(immediate==32,"eager reference reads every slot on open")
		else:
			check(immediate<=4 and peak_reads<=4 and complete>0,"no full-page burst at open or on a later frame")
			check(owner.reads==32 if copies==1 else owner.reads<32,"reads reflect exact duplicate slots")
		var decoded: int=owner.texture_cache_metrics().misses
		var converted: int=IconShell.Pixels._pma_cache.metrics().conversions-conversions
		check(decoded*copies==32 and converted==decoded,"one decode and PMA conversion per distinct owner "+str([staged,copies,repeat,decoded,converted]))
		check(not owner.off_main and owner.uploads==decoded,"only Main uploads one original per ID")
		var cpu: Array=store.slice_us.values()
		while cpu.size()<40:cpu.append(0)
		cpu.sort()
		print("SHOP_LIST_BENCH ",JSON.stringify({"staged":staged,"cpu_p95":cpu[37],"cpu_max":cpu.back(),"upload_us":owner.upload_us,"worker_decode_us":store.decode_us,"icons":32,"eager":eager,"copies":copies,"decode":decoded,"pma":converted,"repeat":repeat,"open_us":opened,"initial_reads":immediate,"peak_reads":peak_reads,"reads":owner.reads-before,"ready_frame":complete,"frames":40,"p95_us":spans[37],"max_us":spans.back(),"verify_us":owner.read_us,"main_decode_us":owner.decode_main_us,"owner_other_us":owner.texture_us-owner.read_us-owner.decode_main_us-(0 if staged else owner.upload_us),"bind_us":bind_us}))
		if repeat and staged:
			var direct:=IconStore.SourceImages.describe_item(world.item_instances["icon-00"].record)
			direct["ok"]=true
			var normal:=IconShell.Pixels.consume_owner_result(direct)
			check(normal.ok and normal.texture==store._line_pool[0].scene.slots[0][1],"normal owner reuses the exact staged PMA upload")
		store.close()
	if not eager and copies==1:
		# Close before the page finishes. Do not read off-tree lines.
		store.discard_lines()
		var expected:=path_samples(owner)
		await tap_buyer(controller)
		var held_reads:=owner.reads
		store.close()
		await frames(3)
		check(owner.reads==held_reads,"no detached line reads")
		store.open(host,"")
		await frames(40)
		check_pixels(store,expected,false)
		store.close()
		store.discard_lines()
		owner._texture_cache.clear(true)
		await process_frame
		store.open(host,"")
		var removed: WeakRef=weakref(store._line_pool[7].scene)
		check(store._tree.equipment.call().ok and store.bag_rows().is_empty(),"equipment tab discards the incomplete page")
		held_reads=owner.reads
		await frames(3)
		check(owner.reads==held_reads and removed.get_ref()==null,"tab replacement cancels old work")
		check(store._tree.activate.call().ok,"return to All via original callback")
		world.item_instances["icon-31"].record.source_item_class_id=2
		world.item_instances["icon-00"].record.source_item_class_id=9
		world.mark_ownership_changed()
		await frames(40)
		check(store._line_pool[7].scene.slots.get(3,[-1])[0]==2,"changed stock before slot binding uses its new picture")
		check_pixels(store,expected,true)
		store.close()
		store.discard_lines()
		owner._texture_cache.clear(true)
		await process_frame
		store.open(host,"")
		var wallet: int=world.gold
		var bag: Dictionary=world.inventory.duplicate(true)
		check(not store.purchase(1,999999999).ok and not store.sell(1,"image-02","icon-01",true).ok,"pending icons cannot authorize unlisted purchase or sale")
		check(world.gold==wallet and world.inventory==bag,"refused transactions keep bag and wallet")
		await frames(40)
		check_pixels(store,expected,true)
		store.close()
		var pending: Dictionary={}
		world.item_instances["icon-00"].record.source_item_class_id=1
		var record: Dictionary=world.item_instances["icon-00"].record
		if staged:await decode_errors(owner,host,record)
		owner._assets[1].status="unsupported_csb"
		var csb:=IconStore.SourceImages.prepare_item(record,"",pending)
		check(pending.is_empty() and csb.reason=="unsupported_csb" and csb==IconStore.SourceImages.describe_item(record),"animated scene stays with native icon owner")
		owner._assets[1].status="verified_original"
		owner._members["01.png"].sha256="0".repeat(64)
		var refused:=IconStore.SourceImages.prepare_item(record,"",pending)
		check(pending.is_empty() and refused.reason=="file_sha_mismatch","reject changed member even on hot hit")
	store.discard_lines()
	controller.free()
	host.free()
	IconStore.SourceImages._pack=previous
	owner.cleanup()
	world.inventory=stock
	world.item_instances=items
	world.hud._close_workspace()

# Real controller and mounted Store_Inventory. The earlier NPC fixture
# supplies only the position/action. Force the first name-only lookup at
# touch, without fabricating any source identity or texture.
const Names=preload("res://scripts/ui/source523_item_identity.gd")
const Hitch=preload("res://scripts/boot/frame_hitch_log.gd")
var started_names:=0
var opened_names:=0

func cold_names() -> void:
	var controller: Node=world.hud.original_main_ui_controller
	if controller==null or Names.SOURCE.not_installed():
		check(false,"requires the original UI and definitions")
		return
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.inventory={}
	world.item_instances={}
	for name: String in ["각인 장비 상자","마법 망토 (각인)"]:
		world.inventory[name]=1
		world.item_instances[name]={"name":name,"record":{"name":name}}
	var old_grid: Array=[]
	var reference: Dictionary={}
	for attempt: int in 2:
		await tap_buyer(controller)
		var store: Object=window()
		if store==null or not store.is_open():return
		check(store.bag_rows().size()==2,"two legacy names reached the actual grid")
		if attempt==0 and "--require-async-names" in OS.get_cmdline_user_args():
			check(store._icons_pending and Names._by_name.is_empty(),"cold NPC input returned before name scan and icon binding")
		var us: Array[int]=[]
		var last:=started_names
		var ready: int=-1
		var elapsed: int=-1
		var peak_owner:=0
		var peak_icons:=0
		var parts: Dictionary={}
		for i: int in 600:
			var now:=Time.get_ticks_usec()
			peak_owner=maxi(peak_owner,int(Hitch._details.get("store.icon_owner",[0,0,0])[2]))
			peak_icons=maxi(peak_icons,int(Hitch._details.get("store.bag_icons",[0,0,0])[2]))
			for part: String in ["store.names_items","store.names_labels","store.icon_bind","store.icon_scene","store.names_check"]:
				parts[part]=maxi(int(parts.get(part,0)),int(Hitch._details.get(part,[0,0,0])[2]))
			if ready<0 and not store._icons_pending:
				ready=i
				elapsed=now-started_names
			if i>=120 and ready>=0:break
			await process_frame
			now=Time.get_ticks_usec()
			us.append(now-last)
			last=now
		us.sort()
		print("SHOP_NAME_PHASES ",JSON.stringify(parts))
		print("SHOP_NAME_BENCH ",JSON.stringify({"run":attempt,"input_us":opened_names,"frames":us.size(),"ready":ready,"ready_us":elapsed,"owner_peak_us":peak_owner,"icons_peak_us":peak_icons,"frame_max_us":us.back(),"p95_us":us[ceili(0.95*us.size())-1],"names":Names._by_name.size(),"pictures":store._line_pool.get(0,{}).get("pictures",-1)}))
		if attempt==0 and "--require-async-names" in OS.get_cmdline_user_args():
			check(ready>0 and peak_owner<100000 and peak_icons<100000,"cold owner binding never ran the synchronous full scan")
		check(ready>=0 and not Names._by_name.is_empty(),"visible rows completed an exact original lookup")
		check(int(store._line_pool.get(0,{}).get("pictures",0))>0,"the original owner supplied a visible icon")
		if attempt==0:
			reference=Names._by_name.duplicate()
			old_grid=grid()
		else:compare(grid(),old_grid,"verified synchronous owner versus cold store")
		store.close()
		store.discard_lines()
		await frames()
		if attempt==0:
			Names.reset()
			Names._ensure_index()
			check(reference==Names._by_name and Names.by_name("각인 장비 상자")==6161,"every name, item ID, icon and ambiguity equals the original index")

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
	if "--cold-store-names" in OS.get_cmdline_user_args():
		await cold_names()
		await finish(true)
		return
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
		var idle: Array[int]=[]
		await process_frame
		var timestamp:=Time.get_ticks_usec()
		for i: int in 40:
			await process_frame
			var now:=Time.get_ticks_usec()
			idle.append(now-timestamp)
			timestamp=now
		idle.sort()
		print("SHOP_LIST_BENCH ",JSON.stringify({"idle_p50":idle[19],"idle_p95":idle[37],"idle_max":idle.back(),"max_fps":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode()}))
		for copies: int in [1,4]:
			await compare_icons(true,copies)
			await compare_icons(false,copies)
			await compare_icons(false,copies,true)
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

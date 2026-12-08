extends SceneTree
## Real Main + the original main UI: the original blessed-item glint
## (Fx_Item_Bless, source_item_bless_fx.gd) on HUD quick slot item icons, the
## same panel the bag slot of that unit shows. Registration, removal, swap, the
## last unit leaving and the bound unit turning into an unblessed one each
## update it; a quick-slot press still reaches the same use owner.
##   godot --headless --path <repo> --script res://tests/source_quickslot_bless_fx_main_test.gd -- \
##     --source523-pack=<pack> --source-ui=<main ui pack> --source-ui-sha256=<sha>
const QA=preload("res://tests/qa_class_selection.gd")
const INV=preload("res://scripts/loot/patch523_item_inventory.gd")
const FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var w: Node
var hud: Node
var view: RefCounted

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SOURCE_QUICKSLOT_BLESS_FX_FAIL: "+label)
	return ok

func _initialize() -> void:run.call_deferred()

func frames(count: int=6) -> void:
	for i: int in range(count):await process_frame

func finish() -> void:
	print("SOURCE_QUICKSLOT_BLESS_FX_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

## Bag references ("name@@@instance") of the granted units, by bless raw.
func refs(name_prefix: String, bless: int) -> Array[String]:
	var out: Array[String]=[]
	for id: String in w.item_instances:
		var row: Dictionary=w.item_instances[id]
		if not str(row.get("name","")).begins_with(name_prefix):continue
		if int(row.get("record",{}).get("source_bless_raw",0))!=bless:continue
		out.append(str(row.name)+"@@@"+id)
	out.sort()
	return out

func assign(visible: int, reference: String) -> void:
	w._on_quickslot_assignment_requested(int(hud.quickslot_index(visible)),"item",reference)
	await frames()

func panel(visible: int) -> String:
	return view.bless_fx_panel(visible)

func run() -> void:
	root.size=Vector2i(1280,720)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	if not QA.enter_game(w):
		check(false,"enter Main");await finish();return
	await frames(60)
	hud=w.hud
	var controller: Variant=hud.get("original_main_ui_controller")
	view=controller._quickslot_view if is_instance_valid(controller) else null
	if not check(view!=null and view.is_open(),"the original quick slot view is bound (needs --source-ui)"):
		await finish();return
	if not check(FX.pack()!=null,"the original Fx_Item_Bless scene is installed (needs --source523-pack)"):
		await finish();return
	w.field_population.set_process(false)
	w.player.set_physics_process(false)
	for mob: Node in w.monsters_root.get_children():mob.set_process(false);mob.set_physics_process(false)
	w.inventory={};w.item_instances={}
	w.quickslots=[];w._normalize_quickslots()
	for i: int in range(w.quickslots.size()):w.quickslots[i]={}
	w._publish_player_quickslot_hud()
	var grants: Array=[]
	# [item class, bless raw, amount]: 무기 마법 주문서 (일반), 바포메트의 갑옷
	# (영웅), 진명황의 갑옷 (전설), 이실로테의 보호 (신화), 강철 부츠 (고급).
	for spec: Array in [[137,2,3],[137,1,3],[370,2,1],[370,1,1],[111852,2,1],[139951,2,1],[230,2,1],[283894,2,1]]:
		grants.append({"item_class_id":spec[0],"amount":spec[2],"bless_raw":spec[1],"enchant":0})
	if not check(INV.commit(w,grants,ORIGIN),"grant the original items"):
		await finish();return
	hud.refresh_inventory(w.inventory)
	await frames()
	var blessed_scroll: Array[String]=refs("무기 마법 주문서",2)
	var plain_scroll: Array[String]=refs("무기 마법 주문서",1)
	var hero_blessed: Array[String]=refs("바포메트의 갑옷",2)
	var hero_plain: Array[String]=refs("바포메트의 갑옷",1)
	var myth: Array[String]=refs("이실로테의 보호",2)
	evidence["bag"]=w.inventory.keys()
	if not check(not blessed_scroll.is_empty() and not plain_scroll.is_empty() and not hero_blessed.is_empty() and not hero_plain.is_empty() and not myth.is_empty(),"blessed and plain units exist"):
		await finish();return
	# Register.
	await assign(0,blessed_scroll[0])
	await assign(1,hero_plain[0])
	await assign(2,hero_blessed[0])
	await assign(3,myth[0])
	evidence["registered"]=[panel(0),panel(1),panel(2),panel(3)]
	check(panel(0)=="Panel_Fx_Common","a blessed common scroll glints white (%s)" % panel(0))
	check(panel(1)=="","an unblessed hero armour has no glint (%s)" % panel(1))
	check(panel(2)=="Panel_Fx_Legend","a blessed hero armour glints red (%s)" % panel(2))
	check(panel(3)=="Panel_Fx_Myth","a blessed myth item glints gold (%s)" % panel(3))
	# The quick slot shows the same panel as that unit's bag slot.
	var bag_panel: String=FX.wanted(hud.original_main_ui_controller._inventory_view._slots.item_record(hero_blessed[0])) if hud.original_main_ui_controller._inventory_view!=null else FX.wanted(w.item_instances[hero_blessed[0].get_slice("@@@",1)].record)
	check(bag_panel==panel(2),"the quick slot panel is the bag's panel for the unit (%s / %s)" % [bag_panel,panel(2)])
	# The glint sits on the icon and follows its visibility.
	var scene: Node2D=view._hits[2].native_slot_scene
	var icon: Node2D=scene.source_nodes[view.ICON]
	var fx: Node2D=icon.get_parent().get_node_or_null(FX.NODE_NAME)
	check(fx!=null and fx.position==icon.position and fx.get_index()==icon.get_index()+1 and fx.is_visible_in_tree(),"the glint is drawn over the icon, on its centre")
	# Swap.
	w._on_quickslot_edit_requested("swap",int(hud.quickslot_index(1)),int(hud.quickslot_index(2)))
	await frames()
	check(panel(1)=="Panel_Fx_Legend" and panel(2)=="","a swap moves the glint with the item (%s, %s)" % [panel(1),panel(2)])
	# Remove.
	w._on_quickslot_edit_requested("clear",int(hud.quickslot_index(3)),-1)
	await frames()
	check(panel(3)=="","an unregistered slot has no glint (%s)" % panel(3))
	# Replace with another item.
	await assign(1,plain_scroll[0])
	check(panel(1)=="","replacing the item drops the glint (%s)" % panel(1))
	await assign(1,hero_blessed[0])
	check(panel(1)=="Panel_Fx_Legend","replacing back shows it again (%s)" % panel(1))
	# The bound blessed unit leaves; the slot shows the remaining plain unit.
	var hero_id: String=hero_blessed[0].get_slice("@@@",1)
	w._destroy_enhancement_target(str(w.item_instances[hero_id].name),hero_id)
	w._publish_player_quickslot_hud()
	await frames()
	evidence["after_blessed_unit_left"]={"entry":w.quickslots[int(hud.quickslot_index(1))],"panel":panel(1)}
	check(panel(1)=="","when the blessed unit leaves the glint goes (%s)" % panel(1))
	# The last unit leaves (count 0).
	var myth_id: String=myth[0].get_slice("@@@",1)
	await assign(3,myth[0])
	check(panel(3)=="Panel_Fx_Myth","myth registered again (%s)" % panel(3))
	w._destroy_enhancement_target(str(w.item_instances[myth_id].name),myth_id)
	w._publish_player_quickslot_hud()
	await frames()
	check(panel(3)=="","a slot whose last unit left has no glint (%s)" % panel(3))
	# A quick-slot press still reaches the bag's own owner (the entry the
	# glint reads is never written).
	var before: Array=w.quickslots.duplicate(true)
	view.refresh()
	await frames()
	check(w.quickslots==before,"refreshing the glint writes no quick slot entry")
	var scroll_count: int=int(w._quickslot_item_count(w.quickslots[int(hud.quickslot_index(0))]))
	var hit: Dictionary=view._hits.get(0,{})
	check(not hit.is_empty() and hit.entry==w.quickslots[int(hud.quickslot_index(0))],"the pressed slot still carries the registered entry")
	evidence["scroll_count"]=scroll_count
	# Every visible slot blessed: count nodes and the build cost.
	var started: int=Time.get_ticks_usec()
	var units: Array[String]=[]
	units.append_array(refs("무기 마법 주문서",2));units.append_array(refs("바포메트의 갑옷",2));units.append_array(refs("진명황의 갑옷",2))
	units.append_array(refs("강철 부츠",2));units.append_array(refs("빛나는 용사의 갑옷",2))
	for visible: int in range(10):
		await assign(visible,units[visible%units.size()])
	var shown: int=0
	for visible: int in range(10):
		if not panel(visible).is_empty():shown+=1
	evidence["all_blessed"]={"shown":shown,"ms":(Time.get_ticks_usec()-started)/1000.0}
	check(shown==10,"all ten blessed slots glint (%d)" % shown)
	await finish()

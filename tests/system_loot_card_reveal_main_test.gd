extends "res://tests/card_gacha_fusion_shortcut_main_test.gd"
## Mounted pack, clean profile, --native-retry --only=변신
## Exercise the original inventory, result and close controls while an
## unrelated physical receipt arrives. Registration itself is not loot.

func acquire(world: Node) -> bool:
	return SUPPLY.commit(world,[{"item_class_id":274,"amount":1,"bless_raw":1,"enchant":0}],
		{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})

func exercise(world: Node, key: String, category: String) -> void:
	if not check(physical,"physical pack required"): return
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	world._update_hud()
	hud.refresh_inventory(world.inventory)
	await frames(4)
	var menu: Node=controller._menu_scene.source_nodes[preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd").INVENTORY]
	var owner: Control=menu.get_meta("source_button")._input_area
	await tap(owner.get_global_transform_with_canvas()*(owner.size*0.5))
	if not check(hud.original_inventory_is_open(),"inventory button"): return
	await frames(20)
	var point:=await slot_point(hud,reference_of(world,key))
	if not check(point.is_finite(),"bag slot "+category): return
	if not check(acquire(world),"prior actual receipt"): return
	await frames(3)
	var notice: Node2D=controller._loot_notice
	if not check(is_instance_valid(notice) and notice.visible,"notice before draw"): return
	var n:int=hud.system_loot.size()
	await tap(point)
	await tap(point)
	await frames(10)
	var window: RefCounted=controller.feature_window("card_gacha_result")
	if not check(window!=null and window.is_open() and window.category==category,"real result"): return
	check(world.inventory.get(key,0)==2 and hud.system_loot.size()==n,"one debit, no line for registration")
	check(not notice.visible,"draw hides old notice")
	if not check(acquire(world),"receipt during draw"): return
	await frames(3)
	check(hud.system_loot.size()==n+1 and not notice.visible,"log only during reveal")
	await tap(window_point(window,"Nd_ButtonSet/Btn_Open"))
	if not check(await settled(window),"settled faces"): return
	check(not notice.visible,"faces remain unobstructed")
	await tap(window_point(window,"Nd_TopMenu/Btn_Close"))
	await frames(5)
	check(not window.is_open() and notice.visible and hud.system_loot.size()==n+1,"one delayed centre notice after close")
	evidence[category]=n

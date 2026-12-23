extends SceneTree
## The actual Main bag and pickup buttons, in a disposable profile. A small
## walkable grid isolates the item route when the private map is not mounted.
const CLASS_QA = preload("res://tests/qa_class_selection.gd")
const SOURCE_IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
const SOURCE_BANK = preload("res://scripts/resources/current523_source_bank.gd")
const SOURCE_ITEMS = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACKS = preload("res://scripts/loot/current523_native_stack.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const NEARBY = preload("res://tests/hud_pickup_nearby_test.gd")

var world: TwilightWorld
var failures: Array[String]=[]
var checks: int=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:failures.append(message)

func tap(control: Control, point: Vector2) -> void:
	var position: Vector2 = control.get_global_transform_with_canvas() * point
	for pressed: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 12
		touch.position = position
		touch.pressed = pressed
		root.push_input(touch, true)
		await process_frame

func selected_animated_picture(origin: Vector2) -> void:
	var scroll: Dictionary = DROPS.definition_id("255224").get("native_record",{})
	var powder: Dictionary = DROPS.definition_id("117544").get("native_record",{})
	if scroll.is_empty() or powder.is_empty():
		check(false, "the scroll and powder have their original ItemClass records")
		return
	var view: TwilightGroundLoot = world._spawn_ground_drop(scroll.name,origin,1,"",{"item_record":scroll})
	if view == null:
		check(false, "the original scroll spawns through the ground manager")
		return
	view.visible_since = Time.get_ticks_msec() - 1000
	var pickup: Button = world.loot_pickup.pickup_button
	var id: String = str(view.get_meta("id"))
	var amount_before: int = int(world.inventory.get(scroll.name,0))
	var image: Dictionary = SOURCE_IMAGES.describe_item(scroll,scroll.name)
	check(image.get("reason") == "unsupported_csb" and image.get("provenance",{}).get("icon_id") == 89858,
		"the scroll icon resolves to its exact original CSB even without a static texture")
	await tap(view,view.size * 0.5)
	check(world.loot_pickup.selected_id == id and world.loot_pickup.overlay.visible, "touching the floor item selects it")
	var scene: Node = pickup.get_node_or_null("SelectedOriginalIcon/SourceItemIconScene")
	var picture: Dictionary = pickup.get_meta("source523_image",{})
	var animation: Dictionary = picture.get("scene",{})
	check(scene != null and scene.get_child_count() == 1 and animation.get("clip") == "normal"
		and animation.get("source", "").ends_with("Fx_Item_Scroll_Infinity_ArmorEnchant.csb"),
		"the pickup button renders the original scroll animation")
	check(world.ground_loot.records.has(id) and int(world.inventory.get(scroll.name,0)) == amount_before,
		"selecting the picture does not collect the item")
	var png_view: TwilightGroundLoot = world._spawn_ground_drop(powder.name,origin,1,"",{"item_record":powder})
	if png_view != null:
		world.loot_pickup.select(png_view)
		check(pickup.get_node_or_null("SelectedOriginalIcon") == null and pickup.icon is Texture2D,
			"switching to original powder clears the animation and installs its PNG")
		world._restore_ground_drops([world.ground_loot.records[id]])
		view = world.ground_loot.views.get(id)
	else:
		check(false, "the original powder also spawns")
	world.loot_pickup.map_changed()
	check(pickup.icon == null and not world.loot_pickup.overlay.visible, "clearing the selection drops the picture")
	if view == null: return
	# With the original UI the combat pad's own pickup button does the
	# collecting and the panel's button is hidden: a touch on the panel's button
	# reaches nothing. Each touch below is one the player can make. The floor
	# only gives original drops with their drop proof, so these carry one.
	world.loot_pickup.cancel()
	world._clear_drops()
	var helper: SceneTree = NEARBY.new()
	var entry: Dictionary = helper.proven_entry(255224)
	var pad: Control = helper.pickup_control(world.hud)
	helper.free()
	check(not entry.is_empty() and pad != null and pad.is_visible_in_tree() and not pickup.is_visible_in_tree(),
		"the original pickup button is the visible one, and the scroll is a proven drop")
	if entry.is_empty() or pad == null: return
	for way: String in ["original pickup button", "second touch on the floor item"]:
		amount_before = int(world.inventory.get(entry.item_name,0))
		view = world._spawn_ground_drop(entry.item_name,origin,1,"",DROPS.ground_metadata(entry))
		if view == null:
			check(false, "the proven scroll spawns")
			return
		id = str(view.get_meta("id"))
		view.visible_since = Time.get_ticks_msec() - 1000
		await tap(view,view.size * 0.5)
		check(world.loot_pickup.selected_id == id and pickup.get_node_or_null("SelectedOriginalIcon") != null and int(world.inventory.get(entry.item_name,0)) == amount_before,
			"the first touch only selects the scroll (%s)" % way)
		if way.begins_with("original"): await tap(pad,pad.size * 0.5)
		else: await tap(view,view.size * 0.5)
		for frame: int in 6: await process_frame
		check(not world.ground_loot.records.has(id) and int(world.inventory.get(entry.item_name,0)) == amount_before + 1,
			"the %s collects exactly one scroll: %s" % [way,str(world.hud.message_label.text)])
	check(pickup.get_node_or_null("SelectedOriginalIcon") == null and not world.loot_pickup.overlay.visible,
		"successful pickup releases the looping icon")
	var book: Dictionary = DROPS.definition_id("131001").get("native_record",{})
	if book.is_empty():
		check(false, "Blade Stun has its original record")
		return
	var book_view: TwilightGroundLoot = world._spawn_ground_drop(book.name,origin,1,"",{"item_record":book})
	if book_view == null:
		check(false, "the original book also spawns")
		return
	check(is_instance_valid(book_view.fallback_icon_scene), "a missing SP2 body still uses its existing original floor icon")
	await tap(book_view,book_view.size * 0.5)
	var book_image: Dictionary = pickup.get_meta("source523_image",{}).get("scene",{})
	check(book_image.get("source", "").ends_with("Fx_Item_Skill_Spellbook3.csb"), "the floor fallback and pickup selection share the book's original icon")
	world.loot_pickup.cancel()

func restored_physical_picture(origin: Vector2) -> void:
	if not SOURCE_IMAGES.selected():return
	var award: Dictionary=SOURCE_ITEMS.stage(world,[{"item_class_id":137,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	check(award.get("ok",false),"an exact original item can be granted for a floor roundtrip")
	if not award.get("ok",false):return
	var uid: String=""
	for id: String in award.overrides.item_instances:
		if not world.item_instances.has(id):uid=id;break
	if uid.is_empty():
		check(false,"the original unit has a new physical ID");return
	world.inventory=award.overrides.inventory
	world.item_instances=award.overrides.item_instances
	var item: Dictionary=world.item_instances[uid]
	var item_name: String=item.name
	check(world._drop_inventory_reference(item_name+"@@@"+uid,origin),"the existing bag drop action transfers the exact item")
	if world.ground_loot.records.size()!=1:return
	var old: Dictionary=world.ground_loot.records.values()[0].duplicate(true)
	old.erase("item_record")
	var inconsistent: Dictionary=old.duplicate(true)
	inconsistent["item_record"]={"name":item_name}
	world._restore_ground_drops([inconsistent])
	var mismatch: TwilightGroundLoot=world.ground_loot.views.get(old.id)
	if mismatch!=null:mismatch.visible_since=Time.get_ticks_msec()-1000
	check(mismatch!=null and not world._collect_ground_drop(mismatch) and not world.item_instances.has(uid),"a conflicting duplicate record cannot claim a real floor receipt")
	var by_name: Dictionary=world.loot_catalog.get("by_name",{})
	var catalog_record: Dictionary=by_name.get(item_name,{})
	by_name.erase(item_name)
	world._restore_ground_drops([old])
	if not catalog_record.is_empty():by_name[item_name]=catalog_record
	var view: TwilightGroundLoot=world.ground_loot.views.get(old.id)
	check(view!=null and (view.body_drawn() or is_instance_valid(view.fallback_sprite)),"the old floor entry uses its physical item's source picture")
	if view==null:return
	if SOURCE_BANK.options({}).get("ok",false):
		check(view.source_ground_status.get("basis") == "ItemClass.SpriteID"
			and view.source_ground_status.get("sprite_id") == 22
			and view.source_ground_view.get_node_or_null("StaticBody") is Sprite2D,
			"restoring the physical item without a catalog entry uses its exact SP2 body")
	if is_instance_valid(view.fallback_sprite):
		# The floor draws that icon without its black tile ground (2026-12-10).
		check(view.fallback_sprite.texture==preload("res://scripts/loot/ground_loot.gd").floor_icon(SOURCE_IMAGES.describe_item(item.record,item_name).get("texture")),"floor fallback uses exactly the owned item's icon")
	view.pressed.emit()
	view.visible_since=Time.get_ticks_msec()-1000
	world.loot_pickup.pickup_button.pressed.emit()
	var returned: Dictionary=world.item_instances.get(uid,{})
	check(returned.get("sourceId")==item.get("sourceId") and STACKS.proof(world,uid).get("remaining")==1 and not world.ground_loot.records.has(old.id),
		"ordinary pickup restores the physical ID and removes the floor record (present=%s floor=%s locked=%s distance=%s)" % [
			not returned.is_empty(),world.ground_loot.records.has(old.id),world.player.movement_locked,
			world.player.global_position.distance_to(view.get_meta("world_position"))])
	check(not world._collect_ground_drop(view),"restored item cannot be collected twice")
	world._load_game(true)
	check(STACKS.proof(world,uid).get("remaining")==1 and not world.ground_loot.records.has(old.id),"exact receipt and floor removal persist after reload")

func orim_token_picture(origin: Vector2) -> void:
	if not SOURCE_BANK.options({}).get("ok",false): return
	var key := "TWILIGHT · 오림의 증표"
	# Exact record producer used by the Orim death callback. The test only
	# supplies the spawn, without running a full dungeon or overriding a rule.
	var item: Dictionary = world.DUNGEON_PLAY.local_item(key,226862,1)
	var before: int = int(world.inventory.get(key,0))
	var view: TwilightGroundLoot = world.ground_loot.spawn(key,origin,1,"",{"item_record":item})
	check(is_instance_valid(view),"the Orim floor token spawns")
	if view == null: return
	var id: String = view.loot_id
	check(view.source_ground_status.get("basis") == "ItemClass.SpriteID" and view.source_ground_status.get("sprite_id") == 3526
		and is_instance_valid(view.source_ground_view) and view.source_ground_view.get_node_or_null("StaticBody") is Sprite2D
		and is_instance_valid(view.source_name_label) and view.source_name_label.text == "오림의 증표",
		"the Orim token uses its exact original floor picture and name")
	var saved_item: Dictionary = world.ground_loot.records[id].item_record
	check(saved_item == item and not saved_item.has("source_item_class_id"),"presentation does not change its existing local ownership")
	var wrong: Dictionary = item.merged({"declared_source_item":327824},true)
	check(not world.ground_loot.floor_presentation_item({"item_name":key,"item_record":wrong}).has("source_item_class_id"),
		"another token sharing the sprite cannot claim the same source identity")
	view.pressed.emit()
	check(world.loot_pickup.pickup_button.icon != null and world.loot_pickup.pickup_button.get_meta("source523_image",{}).get("item_class_id") == 226862,
		"the actual pickup control uses the declared token's original icon")
	view.visible_since = Time.get_ticks_msec() - 1000
	world.loot_pickup.pickup_button.pressed.emit()
	check(int(world.inventory.get(key,0)) == before+1 and not world.ground_loot.records.has(id),"pickup credits one unit under the existing local key")
	check(world._save_game(true) == OK,"persist the local quantity")
	world._load_game(true)
	check(int(world.inventory.get(key,0)) == before+1 and not world.ground_loot.records.has(id),"the token stays owned after reload")

func run() -> void:
	root.size = Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-10000
	world.field_population.set_process(false)
	check(CLASS_QA.enter_game(world),"actual Main enters through class selection")
	world.player.set_physics_process(false)
	world._clear_monsters()
	world._clear_drops()
	var origin: Vector2=world.player.global_position
	if not world._is_walkable_world(origin):
		world.field_map=null
		world.astar=AStarGrid2D.new()
		world.astar.region=Rect2i(world._world_to_cell(origin)-Vector2i(2,2),Vector2i(5,5))
		world.astar.update()
		world.player.movement_locked=false
	var combat_labels: int=world.combat_vfx.emitted
	world.player.show_miss()
	world.player.show_received_damage(1,true)
	world.player.show_status_text("GUARD")
	check(world.combat_vfx.emitted==combat_labels,"live player receives no overhead combat text")
	var installed: bool=SOURCE_IMAGES.selected()
	if installed:
		restored_physical_picture(origin)
		world.player.movement_locked = false
		orim_token_picture(world.player.global_position)
	if not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty():
		world._clear_drops()
		world.player.movement_locked = false
		await process_frame
		await selected_animated_picture(world.player.global_position)
	world.queue_free()
	await process_frame
	print("GROUND_ORIGINAL_ITEM_LINKS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"source_images":installed}))
	quit(0 if failures.is_empty() else 1)

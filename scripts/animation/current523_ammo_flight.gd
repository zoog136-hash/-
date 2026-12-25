extends RefCounted
## Original 523 projectile of a normal ranged attack (bow arrow, gauntlet
## sting, gun explosion), drawn on the existing TwilightCombatFlights flight:
## the flight keeps speed, obstruction, cancellation and the single hit
## callback; this only follows its position with the original sprite
## (current523_source_effect_selection.select_ammo) and plays the original
## explosion one-shot where the flight hits. The shot resolves even if its
## original visual is unavailable.
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const SELECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const POLICY = preload("res://scripts/animation/source_playback_policy.gd")
const TEXTURE_BUDGET: int = 8*1024*1024
static var last_status: Dictionary = {}

static func _original(record: Dictionary) -> Dictionary:
	if record.is_empty() or not record.get("source_m_native_item",false): return {}
	var row: Variant = FIELDS.full(record).get("source_original_item",{})
	return row if row is Dictionary else {}

## Complete ItemClass rows: worn weapon, then ammunition in the existing order
## (worn quiver equipment, then the stack the shot consumes).
## `shot`: the ammunition the shot was paid with ("" = none); null = the next one.
static func rows(world: Node, shot: Variant = null) -> Dictionary:
	var weapon: Dictionary = _original(world._equipped_weapon_record())
	var ammo: Array = []
	# 엘리멘탈 웨폰's 무형 화살 is drawn as itself, like a bow's own arrow.
	if world.has_method("_shoots_invisible_arrow") and (world._shoots_invisible_arrow() if shot == null else shot == "" and world._elemental_weapon().has("arrow")):
		var given: Dictionary = world._elemental_weapon()
		return {"weapon":weapon,"ammo":[SELECT.SOURCE.table_row("ItemClass",int(given.arrow.item_class_id))],"element_sprite":int(given.arrow.get("element_sprites",{}).get(str(given.get("element","")),0))}
	var quiver: Variant = world.equipped_items.get("offhand",{})
	if quiver is Dictionary and "Quiver" in FIELDS.full(quiver).get("source_equip_slots",[]):
		var row: Dictionary = _original(quiver)
		if not row.is_empty(): ammo.append(row)
	var stack: Dictionary = load("res://scripts/loot/current523_native_stack.gd").call("ammo_record",world,world._current_ammo_name() if shot == null else str(shot))
	var stack_row: Dictionary = _original(stack)
	if not stack_row.is_empty() and not ammo.has(stack_row): ammo.append(stack_row)
	return {"weapon":weapon,"ammo":ammo}

static func _facing(direction: Vector2) -> int:
	return posmod(int(round(direction.angle()/(PI/4.0))),8)

## SPR action 0 is the projectile's own action ("fly" of arrows/stings, the
## gun explosion's only action); the bank plays it like the ground drop effect
## (current523_ground_drop_effect). Flight repeats while the existing flight
## lives (caller loop policy), the explosion is one-shot and frees itself.
const ACTION: int = 0
static func _make(world: Node, inputs: Dictionary, stage: String, facing: int) -> Node2D:
	var picked: Dictionary = SELECT.ammo_sprite(inputs.weapon,inputs.ammo,stage)
	last_status[stage] = picked.duplicate(true)
	if not picked.get("ok",false): return null
	# The chosen school's own arrow, or 무형 화살's while its picture is not installed.
	# (사이하의 활 shoots an arrow of its own, which keeps its picture.)
	var element_sprite: int = int(inputs.get("element_sprite",0)) if stage == "flight" and picked.source_reference.get("weapon_field") != "ShotWithoutArrow" else 0
	var element_view: Node2D = _sprite(picked.options,element_sprite,stage,facing,{},true)
	if element_view != null:
		last_status[stage].erase("options")
		last_status[stage].merge({"status":"configured_original_ammo_effect","sprite_id":element_sprite},true)
		return element_view
	var detail: Dictionary = {}
	var uses_bound_arrow: bool = picked.source_reference.get("weapon_field") == "ShotWithoutArrow"
	var view: Node2D = _sprite(picked.options,int(picked.sprite_id),stage,facing,detail,uses_bound_arrow)
	if view==null:
		last_status[stage] = {"ok":false,"reason":"current523_ammo_effect_bank_unavailable","error":detail.get("error",""),"sprite_id":int(picked.sprite_id)}
		return null
	last_status[stage]["status"] = "configured_original_ammo_effect"
	last_status[stage].erase("options")
	return view

static func _sprite(options: Dictionary, sprite_id: int, stage: String, facing: int, detail: Dictionary = {}, verify_action: bool = false) -> Node2D:
	if sprite_id<=0: return null
	if verify_action and not SELECT._action(options,sprite_id,ACTION).get("ok",false): return null
	var view = PREVIEW.new()
	view.playback_mode_override = POLICY.mode(str(options.manifest_path).get_base_dir())
	var roles := {"idle":ACTION}
	var loops := {"idle":stage=="flight"}
	var configured: bool
	if verify_action and not SELECT.raw_effects_in_play:
		configured=view._configure_reference_bank_internal(str(options.manifest_path),str(options.manifest_sha256),sprite_id,roles,loops,"idle","overlay",{},true)
	else:
		configured=view._configure_reference_bank(str(options.manifest_path),str(options.manifest_sha256),sprite_id,roles,loops,"idle","overlay")
	if not configured:
		detail["error"]=str(view.reference_bank_status.get("error",""))
		view.free()
		return null
	view._is_overlay = true
	view._overlay_facing = posmod(facing+3,8)
	view.source_facing = view._overlay_facing
	view.z_index = 2
	return view

## Source NPC ammunition is selected by its original WeaponType owner.
## The existing flight remains responsible for obstruction, arrival and hit.
static func npc_arrow_options(flights: Node2D, origin: Vector2, aim: Vector2, sprite_id: int, bank: Dictionary) -> Dictionary:
	if not is_instance_valid(flights) or bank.is_empty(): return {}
	var node: Node2D = _sprite(bank,sprite_id,"flight",_facing(aim-origin),{},true)
	if node==null: return {}
	node.set_as_top_level(true)
	node.global_position=origin
	node.hide()
	flights.add_child(node)
	TwilightWorldRenderScale.follow_world(node)
	var token: Dictionary = {"node":node}
	return {"visual_step":_step.bind(token),"visual_end":_remove_flight_visual.bind(token)}

## Flight options for TwilightCombatFlights.launch ({} for a non-native weapon).
## The original explosion, when present, can play independently of the flight sprite.
static func options(world: Node, origin: Vector2, target: Node2D, shot: Variant = null) -> Dictionary:
	last_status = {}
	if world.combat_flights == null or not is_instance_valid(target): return {}
	var inputs: Dictionary = rows(world, shot)
	if inputs.weapon.is_empty(): last_status["flight"] = {"ok":false,"reason":"current523_ammo_effect_native_weapon_required"}; return {}
	var aim: Vector2 = target.combat_hit_position() if target.has_method("combat_hit_position") else target.global_position
	var flight_node: Node2D = _make(world,inputs,"flight",_facing(aim-origin))
	if flight_node != null:
		flight_node.set_as_top_level(true)
		flight_node.global_position = origin
		flight_node.visible = false
		world.combat_flights.add_child(flight_node)
		TwilightWorldRenderScale.follow_world(flight_node)
	var token: Dictionary = {"node":flight_node,"inputs":inputs,"world":weakref(world),"target":weakref(target),"point":origin}
	return {"visual_step":_step.bind(token),"visual_end":_end.bind(token),"current523_ammo_flight":last_status.duplicate(true)}

## Resolve once for the whole existing cast, even when it schedules several
## hits. Its direct SpellClass explosion still belongs to the spell itself.
static func source_spell_ammo(row: Dictionary, ammo_id: int, preview: Node) -> Dictionary:
	if ammo_id<=0 or not is_instance_valid(preview): return {}
	var selected: Dictionary = SELECT.spell_ammo(ammo_id,preview._reference_request_context)
	if not selected.get("ok",false): return {}
	if int(row.get("EffectExplosionSpriteID",0))>0: selected.explosion=0
	return selected

## A bullet the spell names itself (AmmoEffectSpriteIDForSpell): the explosion
## is that of its SpellClass row.
static func source_spell_sprite(sprite_id: int, preview: Node) -> Dictionary:
	if sprite_id<=0 or not is_instance_valid(preview): return {}
	var supplied: Dictionary = SELECT.SOURCE.source_tables(preview._reference_request_context)
	return {"flight":sprite_id,"explosion":0,"options":supplied.options} if supplied.get("ok",false) else {}

static func spell_ammo_options(world: Node, origin: Vector2, target: Node2D, ammo: Dictionary) -> Dictionary:
	if ammo.is_empty() or world.combat_flights==null or not is_instance_valid(target): return {}
	var aim: Vector2 = target.combat_hit_position() if target.has_method("combat_hit_position") else target.global_position
	var node: Node2D = _sprite(ammo.options,ammo.flight,"flight",_facing(aim-origin),{},true)
	if node==null and int(ammo.explosion)==0: return {}
	if node!=null:
		node.set_as_top_level(true)
		node.global_position=origin
		node.hide()
		world.combat_flights.add_child(node)
		TwilightWorldRenderScale.follow_world(node)
	var token: Dictionary = {"node":node}
	var options: Dictionary = {"visual_step":_step.bind(token),"visual_end":_remove_flight_visual.bind(token)}
	if int(ammo.explosion)>0: options["visual_impact"]=_spell_ammo_explosion.bind(weakref(world.combat_flights),ammo)
	return options

static func _spell_ammo_explosion(point: Vector2, owner: WeakRef, ammo: Dictionary) -> void:
	var flights: Node2D = owner.get_ref()
	if not is_instance_valid(flights): return
	var blast: Node2D = _sprite(ammo.options,ammo.explosion,"explosion",0,{},true)
	if blast!=null: _place_blast(flights,blast,point)

## One exact already-admitted class spell uses its own EffectSpriteID for
## travel. No general Arrow category or physical player stack is introduced.
static func spell_options(world: Node, origin: Vector2, target: Node2D, row: Dictionary) -> Dictionary:
	if world.combat_flights==null or not is_instance_valid(target) or row.get("ID")!=86758 or row.get("EffectSpriteID")!=25373 or row.get("EffectSpriteActionNo")!=0:return {}
	var options: Dictionary=source_spell_flight_options(world,origin,target,row)
	if not options.is_empty(): options["source_spell_flight_id"]=86758
	return options

## The admitted spell's own EffectSpriteID on its existing flight (the skill
## owner decides which rows travel: skill_service.source_projectile_row).
static func source_spell_flight_options(world: Node, origin: Vector2, target: Node2D, row: Dictionary) -> Dictionary:
	if world.combat_flights==null or not is_instance_valid(target) or int(row.get("EffectSpriteID",0))<=0:return {}
	var aim: Vector2=target.combat_hit_position() if target.has_method("combat_hit_position") else target.global_position
	var flight_node: Node2D=world.player.original_source_preview.prepare_current_source_spell_flight(row,_facing(aim-origin))
	if flight_node==null:return {}
	flight_node.set_as_top_level(true)
	world.combat_flights.add_child(flight_node)
	flight_node.global_position=origin
	TwilightWorldRenderScale.follow_world(flight_node)
	if not flight_node.advance_reference_source(0.0,"idle",flight_node._overlay_facing):
		flight_node.free()
		return {}
	flight_node.hide()
	var token: Dictionary={"node":flight_node}
	return {"visual_step":_step.bind(token),"visual_end":_remove_flight_visual.bind(token),"source_spell_flight_id":int(row.get("ID",0))}

static func _remove_flight_visual(token: Dictionary) -> void:
	var node: Variant=token.get("node")
	if is_instance_valid(node):
		node.hide()
		node.queue_free()
	token.erase("node")

static func _step(flight: Dictionary, token: Dictionary) -> bool:
	token["point"] = flight.position
	var node: Variant = token.get("node")
	if not is_instance_valid(node): return false
	var direction: Vector2 = (flight.position as Vector2)-(flight.previous as Vector2)
	if direction.length_squared() > 0.0001: node.set("_overlay_facing",posmod(_facing(direction)+3,8))
	node.global_position = flight.position
	node.visible = true
	return true

static func _end(token: Dictionary) -> void:
	var node: Variant = token.get("node")
	if is_instance_valid(node): node.queue_free()
	token.erase("node")
	var world: Node = token.world.get_ref()
	var target: Node2D = token.target.get_ref()
	if world == null or not is_instance_valid(target) or not is_instance_valid(world.combat_flights): return
	var end: Vector2 = target.combat_hit_position() if target.has_method("combat_hit_position") else target.global_position
	# Explosion only where the existing flight arrived (its hit), not on cancel.
	if (token.point as Vector2).distance_to(end) > 1.0: return
	if world.get("original_skills")!=null and world.original_skills.gunner.shot_explosion(target,end):
		token["explosion_started"] = true
		return
	var blast: Node2D = _make(world,token.inputs,"explosion",0)
	if blast == null: return
	_place_blast(world.combat_flights,blast,end)
	token["explosion_started"] = true

static func _place_blast(flights: Node2D, blast: Node2D, point: Vector2) -> void:
	blast.set_as_top_level(true)
	blast.global_position = point
	flights.add_child(blast)
	TwilightWorldRenderScale.follow_world(blast)

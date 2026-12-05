extends SceneTree
## Optional original-resource regression. Run with a disposable XDG profile,
## TWILIGHT_QA_DIGNITY_ORIGINAL pointing to the verified 523 pack, and
## --twilight-cooked-actors=<existing r6 root>. The normal-hit proc dispatcher
## runs with real monster damage and the original renderer on a small scene.

const RUNTIME = preload("res://scripts/skills/local_skill_runtime.gd")
const SOURCE_EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const SKILLS = preload("res://scripts/skills/skill_service.gd")
const CATALOG = preload("res://scripts/skills/skill_catalog.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const MONSTER = preload("res://scenes/Monster.tscn")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")

class Caster extends Node2D:
	var original_source_preview: Node2D
	var motion := {"facing8":0}

class SceneHost extends Node2D:
	var player: Caster
	var rng := RandomNumberGenerator.new()
	func _elemental_damage_to_monster(amount: int, _element: String, _target: TwilightMonster) -> int:
		return amount

class CatalogFixture extends RefCounted:
	var world: Node
	var schools: Dictionary = {}
	var current_official: Dictionary = {"records":[]}
	func enabled(_row: Dictionary) -> bool: return true
	func permitted(_row: Dictionary) -> bool: return true
	func resolve(row: Dictionary) -> Dictionary: return row.duplicate(true)

class HostVfx extends RefCounted:
	func emit_skill(_name: String, _phase: String, _point: Vector2, _from: Vector2) -> void: pass

class SkillFixture extends RefCounted:
	var catalog := CatalogFixture.new()
	var vfx := HostVfx.new()
	var world: SceneHost
	var targets_in_range: Array[TwilightMonster] = []
	var event_counts: Dictionary = {}
	var toggles: Dictionary = {}
	var charges: int = 0
	var original_calls: int = 0
	var source_owner: TwilightOriginalSkillService
	func _own_source_effect_row(row: Dictionary) -> Dictionary:
		return source_owner._own_source_effect_row(row)
	func spend(_row: Dictionary) -> bool:
		charges += 1
		return true
	func target_damage(amount: int, _target: TwilightMonster) -> int: return amount
	func presentation_id(skill: Dictionary) -> String: return str(skill.id)
	func targets(area: Dictionary, _target: TwilightMonster) -> Array[TwilightMonster]:
		var out: Array[TwilightMonster] = targets_in_range.duplicate()
		if area.shape=="single": out.resize(1)
		return out
	func _emit_verified_source_effect(_row: Dictionary, _stage: String, _point: Vector2) -> void: original_calls += 1

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void: run.call_deferred()

func check(value: bool, note: String) -> void:
	checks += 1
	if not value: failures.append(note)

func result_frames(preview: Node2D) -> Array[Dictionary]:
	var draws: Array[Dictionary] = []
	for view: Node2D in preview._overlay_nodes:
		var state: Dictionary = view.reference_source_frame_status()
		var ref_row: Dictionary = view._reference_overlay_parent.get("source_reference",{})
		draws.append({"spell":int(ref_row.row.ID),"stage":str(ref_row.stage),"sprite":int(state.get("source_actor_id",-1)),
			"action":int(state.get("source_action_id",-1)),"drawable":view.cooked_actor() and view._sprite_bounds(view._cooked_sprites).has_area(),
			"position":view.global_position})
	return draws

func pixel_areas(viewport: SubViewport, draws: Array) -> Array[int]:
	var areas: Array[int] = []
	if viewport == null: return areas
	for displayed: Node2D in draws:
		for view: Node2D in draws:
			view.set_process(false)
			view.visible = view == displayed
		await process_frame
		await RenderingServer.frame_post_draw
		areas.append(viewport.get_texture().get_image().get_used_rect().get_area())
	return areas

func run() -> void:
	SOURCE_EFFECT.raw_effects_in_play = false
	COMPOSITOR.screen_copy_available = false
	var path: String = OS.get_environment("TWILIGHT_QA_DIGNITY_ORIGINAL")
	if path.is_empty():
		print("DIGNITY_SOURCE_PROC_SKIPPED original fixture not configured")
		quit()
		return
	var read: Dictionary = PACK.read_descriptor(path.path_join("source523_pack.json"))
	if not read.get("ok",false):
		printerr("Verified original source descriptor is required")
		quit(2)
		return
	var setup: Dictionary = PACK.apply(PACK.selections(path,read.descriptor,PACK.read_addons(path)))
	if not setup.get("ok",false):
		printerr("Verified original source pack is required")
		quit(2)
		return
	var engine_world := SceneHost.new()
	var viewport: SubViewport
	if DisplayServer.get_name().to_lower() != "headless":
		viewport = SubViewport.new()
		viewport.size = Vector2i(160,128)
		viewport.transparent_bg = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		viewport.add_child(engine_world)
	else:
		root.add_child(engine_world)
	engine_world.player = Caster.new()
	engine_world.add_child(engine_world.player)
	var preview: Node2D = PREVIEW.new()
	engine_world.player.original_source_preview = preview
	engine_world.player.add_child(preview)
	var service := SkillFixture.new()
	service.world = engine_world
	service.catalog.world = engine_world
	service.source_owner = SKILLS.new()
	service.source_owner.catalog = CATALOG.new()
	service.source_owner.catalog.source523.configure_arguments()
	var identity := "lmref_fb788df51db28781"
	var record: Dictionary = service.source_owner.catalog.current_official.record_for(identity).duplicate(true)
	check(int(service._own_source_effect_row(record).get("ID",0))==87348,"the real original profile owner admits the learned root")
	check(record.get("id") == identity and record.get("local_kind") == "dignity","the current catalog provides the existing local proc")
	if not failures.is_empty():
		printerr(failures)
		quit(1)
		return
	record["proc_chance"] = 1.0
	var runtime: RefCounted = RUNTIME.new()
	runtime.configure(service)
	runtime.runtime_rows = [record]
	for x: float in [48.0,80.0]:
		var monster: TwilightMonster = MONSTER.instantiate()
		engine_world.add_child(monster)
		monster.global_position = Vector2(x,80.0)
		monster.target_player = null
		monster.hp = 100000
		monster.hp_bar.max_value = monster.hp
		monster.set_physics_process(false)
		monster.hide()
		service.targets_in_range.append(monster)
	runtime.on_hit(service.targets_in_range[0],{})
	var single: Array[Dictionary] = result_frames(preview)
	check(single.size()==1,"a single accepted proc owns one visual")
	if single.size()==1:
		check(single[0].spell==87338 and single[0].sprite==25282 and single[0].stage=="success" and single[0].drawable,
			"single successful hit displays its exact original drawable frame")
	check(service.targets_in_range[0].hp<100000 and service.targets_in_range[1].hp==100000,"actual damage remains single")
	var single_pixels: Array[int] = await pixel_areas(viewport,preview._overlay_nodes.duplicate())
	if viewport != null:
		check(single_pixels.size() == 1 and single_pixels[0] > 0,"the original single-hit sprite draws nontransparent pixels")
	for view: Node2D in preview._overlay_nodes.duplicate():
		view.free()
	preview._overlay_nodes.clear()
	runtime.cooldowns.clear()
	service.toggles[identity] = true
	runtime.windows[identity] = 10.0
	runtime.on_hit(service.targets_in_range[0],{})
	var area: Array[Dictionary] = result_frames(preview)
	check(area.size()==2 and area.all(func(x: Dictionary) -> bool: return x.spell==87368 and x.sprite==25395 and x.stage=="impact" and x.drawable),
		"each resolved area victim displays the exact original first area hit, never the single target sprite")
	check(service.targets_in_range[1].hp<100000 and service.charges==2 and service.original_calls==0,"applied damage and per-trigger cost remain separate from the render")
	var area_pixels: Array[int] = await pixel_areas(viewport,preview._overlay_nodes.duplicate())
	if viewport != null:
		check(area_pixels.size() == 2 and area_pixels.all(func(value: int) -> bool: return value > 0),"both selected original area sprites draw pixels")
	print("DIGNITY_SOURCE_PROC_RESULT ",JSON.stringify({"single":single,"area":area,"failures":failures,"checks":checks,
		"single_pixel_bounds_area":single_pixels,"area_pixel_bounds_area":area_pixels}))
	if viewport != null: viewport.queue_free()
	else: engine_world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

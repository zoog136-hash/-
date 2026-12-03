extends SceneTree
const MINIMAP = preload("res://scripts/maps/field_minimap.gd")
const COORD = preload("res://scripts/maps/world_coordinates.gd")
var failures: Array[String] = []
var checks := 0

class NativeField extends OriginalPlayableField:
	var calls: int = 0
	func region_at(_p: Vector2) -> Dictionary:
		calls += 1
		return {"name":"discarded dynamic area","type":"safe"}

class LegacyField extends PlayableField:
	var calls: int = 0
	func region_at(p: Vector2) -> Dictionary:
		calls += 1
		return {"name":"테스트 구역","type":"safe" if p.x<0 else "combat"}

class FieldViewWorld extends Node2D:
	var player := Node2D.new()
	var monsters_root := Node2D.new()
	func _init() -> void:
		add_child(player)
		add_child(monsters_root)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	var map := MINIMAP.new()
	var native := NativeField.new()
	native.data = {"short_name":"몽환의 섬"}
	map.field = native
	check(map._overlay_title(Vector2.ZERO)=="몽환의 섬","original field still shows its identical short name")
	check(map._overlay_title(Vector2(40,30))=="몽환의 섬" and native.calls==0,"movement does not trigger discarded original region query")
	var legacy := LegacyField.new()
	map.field = legacy
	check(map._overlay_title(Vector2(-1,0))=="테스트 구역 · 안전","legacy safe suffix unchanged")
	check(map._overlay_title(Vector2(1,0))=="테스트 구역 · 사냥터" and legacy.calls==2,"legacy area still queries the current position")
	map.field = null
	check(map._overlay_title(Vector2.ZERO)=="지역 지도","missing field title unchanged")
	var world := FieldViewWorld.new()
	map.world = world
	map.field = native
	native.set_meta("current523_source_field",true)
	map.bounds = Rect2(0,0,8192,4096)
	map._process(0.0)
	map._process(0.99)
	check(map.clock > 0.0 and map.clock < 0.02,"the source minimap waits a full second between redraws")
	map._process(0.02)
	check(is_equal_approx(map.clock,1.0),"the source minimap schedules one refresh per second")
	var initial_span: Vector2 = map._display_world_rect().size
	for point: Vector2 in [Vector2(0,2048),Vector2(8192,2048),Vector2(4096,0),Vector2(4096,4096)]:
		world.player.position = point
		var crop: Rect2 = map._display_world_rect()
		check(crop.get_center()==point and crop.size==initial_span,"fixed crop tracks an original map edge")
		check(COORD.minimap_to_world(map.area.get_center(),crop,map.area)==point,"drawing and input share the same projection")
	world.player.position=Vector2(4096,2048)
	var boss: TwilightMonster = preload("res://scenes/Monster.tscn").instantiate()
	var ordinary: TwilightMonster = preload("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(boss)
	world.monsters_root.add_child(ordinary)
	boss.position=world.player.position+Vector2(160,0)
	ordinary.position=world.player.position+Vector2(-160,0)
	boss.field_boss_presentation=true
	var view: Rect2 = map._display_world_rect()
	check(map._boss_marker_points(view)==PackedVector2Array([COORD.world_to_minimap(boss.position,view,map.area)]),
		"only the source boss slot is painted even when the combat record is ordinary")
	boss.dead=true
	check(map._boss_marker_points(view).is_empty(),"a dead boss and an ordinary actor leave no monster markers")
	map.free()
	world.free()
	print("FIELD_MINIMAP_OVERLAY_TITLE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(1 if not failures.is_empty() else 0)

extends Node2D
## Shared current523 loading art. Callers own status text and control input.
const PACK := preload("res://scripts/ui/original_ui/source_pack.gd")
const NAMED_TREE := preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
## Flushed boot marks inside the mount (phone 523.1447 stopped right after it).
const BOOT_LOG := preload("res://scripts/boot/boot_progress_log.gd")
const FX_LOADING := PACK.LOADING_FX_MEMBER
const FX_LOADING_FONT := "Font/font_B.ttf"
const FX_CLIP := "Fx_Loop"
const FX_DESIGN := Vector2(1600, 675)
var _design := FX_DESIGN
## LoadingScene's parts that say "loading": the Loading... line with its tip
## (LoadSceneLayout Deco) and the Fx_Loading indicator.
const DECO := "LoadSceneLayout/Deco"
const INDICATOR := "Fx_Loading_Layout"
var _world_scene: Node2D
var _world_nodes := {}
## The original loading font (font_B); null without the world loading picture.
var status_font: FontFile

## `deco` false keeps the original Loading... line out, for the developer
## build's longer status column in the same place.
func mount(host: Control, pack: RefCounted, deco: bool = true) -> Dictionary:
	if pack == null or not pack.manifest.get("scenes", {}).has(FX_LOADING):
		return {"ok": false, "reason": "fx_loading_missing_in_pack"}
	BOOT_LOG.mark("fx_build_world_begin")
	var built := _build_world(pack, deco)
	BOOT_LOG.mark("fx_build_world_done", {"ok": built.get("ok", false)})
	if not built.get("ok", false):
		built = NAMED_TREE.new(pack).scene_of(FX_LOADING, {"Text": {"visible": false}, "Text_Sub": {"visible": false}}, {})
		BOOT_LOG.mark("fx_scene_of_done", {"ok": built.get("ok", false)})
	if not built.get("ok", false): return built
	var scene: Node2D = built.scene
	var player: Node2D = built.get("player", scene)
	var played: Dictionary = player.play(FX_CLIP, true)
	BOOT_LOG.mark("fx_play_started", {"playing": played.get("ok", false)})
	_design = built.get("design", FX_DESIGN)
	name = "OriginalFxLoading"
	add_child(scene)
	host.add_child(self)
	BOOT_LOG.mark("fx_added_to_screen")
	# Above the backdrop, below the transition's status labels.
	host.move_child(self, 1)
	_fit(host)
	host.resized.connect(_fit.bind(host))
	BOOT_LOG.mark("fx_fitted", {"scale": snappedf(scale.x, 0.001)})
	return {"ok": true, "member": FX_LOADING, "world_layout": built.get("world_layout", ""), "clip": FX_CLIP, "playing": played.get("ok", false)}

func _build_world(pack: RefCounted, deco: bool) -> Dictionary:
	var member: String = PACK.WORLD_LOADING_MEMBER
	var layout: Dictionary = pack.scene(member)
	if layout.get("_source_sha256") != PACK.WORLD_LOADING_SHA or pack.scene(PACK.WORLD_LOADING_LAYOUT).get("_source_sha256") != PACK.WORLD_LOADING_LAYOUT_SHA:
		return {}
	var design := Vector2(1200, 675) # LoadingScene's authored size, with anchor (0, 0).
	var nodes := {}
	# Original backgrounds and their placement come from the source CSB.
	# Its own Loading... and tip (Deco) show; the game's measured progress goes
	# below them. Fx_Loading's two notices (문구 테스트, 다른 기기 접속) do not apply.
	var result: Dictionary = NAMED_TREE.new(pack).scene_of(member, {
		DECO: {"visible": deco},
		INDICATOR: {"visible": true},
		"Fx_Loading_Layout/Bg": {"visible": false},
		"Text": {"visible": false},
		"Text_Sub": {"visible": false},
	}, nodes)
	if not result.get("ok", false):
		return {}
	var scene: Node2D = result.scene
	var matches: Array[String] = NAMED_TREE.matches(nodes, "Fx_Loading_Layout")
	if matches.size() == 1:
		var child: Dictionary = scene.project_player([int(nodes[matches[0]].offset)])
		if child.get("ok", false) and child.get("source") == FX_LOADING:
			scene.position = Vector2(-0.5, 0.5) * design
			_world_scene = scene
			_world_nodes = nodes
			status_font = pack.font({"path": FX_LOADING_FONT, "resourceType": 0})
			return {"ok": true, "scene": scene, "player": child.player, "design": design, "world_layout": member}
	scene.free()
	return {}

## Loading is over: the picture stays, its Loading... and moving indicator go.
## False without the world loading picture (nothing would be left to show).
func rest() -> bool:
	if not is_instance_valid(_world_scene): return false
	for part: String in [DECO, INDICATOR]:
		var at: Dictionary = NAMED_TREE.locate(_world_scene, _world_nodes, part)
		if not at.get("ok", false) or not at.player.set_bound_visible(at.offset, false).get("ok", false): return false
	var moving: Dictionary = _world_scene.project_player([int(_world_nodes[NAMED_TREE.matches(_world_nodes, INDICATOR)[0]].offset)])
	if moving.get("ok", false): moving.player.stop()
	return true

## Our status line in the original font, for the strip under Loading...
func dress(label: Label, size: int) -> void:
	if status_font != null: label.add_theme_font_override("font", status_font)
	label.add_theme_font_size_override("font_size", size)

func _fit(host: Control) -> void:
	var area: Vector2 = host.size if host.size.x > 0 and host.size.y > 0 else host.get_viewport_rect().size
	var fit: float = minf(area.x / _design.x, area.y / _design.y)
	scale = Vector2.ONE * fit
	position = area * 0.5

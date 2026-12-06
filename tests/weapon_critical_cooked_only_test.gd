extends SceneTree
## The Android critical-hit path for every original WeaponType, cooked-only.
## Raw SP2 decoding is off (EFFECT.raw_effects_in_play = false) and the screen
## copy is unavailable, as on the phone. Every overlay comes from the cooked
## actor root given with --twilight-cooked-actors=<dir> (a subset of the r6
## pack holding its overlay_*.twca members and effects/effect_index.bin) plus,
## with --feedback-sidecar=<dir>, the ten pinned r6 feedback sidecar members
## admitted through the same STORE.admit_feedback_overlays call the phone's
## sidecar installer makes. Needs the private 523 definitions:
##   -- --source523-pack=<dir> --twilight-cooked-actors=<dir> [--feedback-sidecar=<dir>]
## Without the sidecar only Axe, DoubleSword and Claw have an r6 critical
## track, so the run reports which weapon types draw nothing (the phone's
## "크리티컬 이펙트 안 뜸" condition) and fails.
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const SUPPLEMENT = preload("res://scripts/boot/cooked_feedback_supplement.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const BACKGROUND = preload("res://scripts/resources/sp2_background_loader.gd")
const WORLD = preload("res://scripts/world.gd")
## Every WeaponType row with a declared CriticalEffectSpriteID in the 523 tables.
const WEAPON_TYPES: Array[int] = [1,2,3,4,5,6,7,8,9,10,11,12,34,54,74,84,102]

var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WEAPON_CRITICAL_COOKED_ONLY_FAIL: " + label)
	return ok

func argument(prefix: String) -> String:
	for item: String in OS.get_cmdline_user_args():
		if item.begins_with(prefix): return item.trim_prefix(prefix)
	return ""

func overlays(preview: Node, consumer: String, sprite: int) -> Array:
	return preview._overlay_nodes.filter(func(node: Variant) -> bool:
		return is_instance_valid(node) and not node.is_queued_for_deletion() and node._reference_overlay_parent.get("consumer") == consumer \
			and node.reference_bank_status.get("source_actor_id") == sprite and node.cooked_actor())

func has_pixels(node: Node2D) -> bool:
	for step: int in range(14):
		if step > 0: node.advance_reference_source(1.0 / 24.0,"idle",node._overlay_facing)
		for layer: Sprite2D in node._cooked_sprites:
			if layer.visible and layer.modulate.a > 0.0 and layer.texture != null:
				var image: Image = layer.texture.get_image()
				if image != null and (not image.is_compressed() or image.decompress() == OK) and image.get_used_rect().has_area(): return true
	return false

func admit_sidecar(folder: String) -> bool:
	for name: String in SUPPLEMENT.FILES:
		var path: String = folder.path_join(name)
		if not check(FileAccess.file_exists(path) and FileAccess.get_sha256(path) == SUPPLEMENT.FILES[name][1],"sidecar member is the pinned r6 feedback bundle: " + name): return false
	STORE.admit_feedback_overlays(STORE.root(),folder,SUPPLEMENT.FILES.keys())
	return true

func _run() -> void:
	EFFECT.raw_effects_in_play = false
	BACKGROUND.enabled = false
	COMPOSITOR.screen_copy_available = false
	if STORE.root().is_empty() or not EFFECT.select_combat_result("critical").get("ok",false):
		print("WEAPON_CRITICAL_COOKED_ONLY_PRIVATE_PACK_REQUIRED")
		quit(2)
		return
	var sidecar: String = argument("--feedback-sidecar=")
	if not sidecar.is_empty() and not admit_sidecar(sidecar):
		print("WEAPON_CRITICAL_COOKED_ONLY_RESULT ", JSON.stringify({"result":"FAIL","checks":checks,"failures":failures}))
		quit(1)
		return
	var preview: Node2D = PREVIEW.new()
	root.add_child(preview)
	var matrix: Dictionary = {}
	for weapon_type: int in WEAPON_TYPES:
		preview.clear_current523_combat_feedback()
		var selected: Dictionary = EFFECT.select_weapon_critical(weapon_type)
		var sprite: int = int(selected.get("sprite_id",-1))
		# The same order as TwilightWorld.monster_combat_feedback with result
		# titles off (Main's setting): the weapon's own original critical, then
		# the original shared Critical for the six incomplete weapon tracks.
		var drawn: String = ""
		if preview.notify_current_source_weapon_critical(weapon_type,Vector2(100,100),0):
			var own: Array = overlays(preview,"weapon_critical",sprite)
			if check(own.size() == 1,"WeaponType %d spawns one cooked weapon critical %d" % [weapon_type,sprite]):
				check(has_pixels(own[0]),"WeaponType %d critical %d draws original pixels" % [weapon_type,sprite])
				drawn = "weapon_critical:%d" % sprite
		elif weapon_type in WORLD.SOURCE_WEAPON_CRITICAL_FALLBACK_TYPES and preview.notify_current_source_combat_result("critical",Vector2(100,100)):
			var shared: Array = overlays(preview,"combat_result",16019)
			if check(shared.size() == 1,"WeaponType %d spawns the original shared Critical 16019" % weapon_type):
				check(has_pixels(shared[0]),"WeaponType %d shared Critical draws original pixels" % weapon_type)
				drawn = "combat_result:16019"
		matrix[str(weapon_type)] = drawn if not drawn.is_empty() else "NOTHING (%s, sprite %d)" % [str(preview.source_effect_status.get("reason",selected.get("reason",""))),sprite]
		check(not drawn.is_empty(),"WeaponType %d critical draws an original effect on the cooked-only path: %s" % [weapon_type,matrix[str(weapon_type)]])
	preview.clear_current523_combat_feedback()
	print("WEAPON_CRITICAL_COOKED_ONLY_MATRIX ", JSON.stringify(matrix))
	print("WEAPON_CRITICAL_COOKED_ONLY_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures,"sidecar":not sidecar.is_empty()}))
	quit(0 if failures.is_empty() else 1)

extends RefCounted
## Every test that loads this file takes --phone-drawing: it draws as on an
## Android phone from before Main is made (tests/support/phone_drawing.gd).
const PHONE = preload("res://tests/support/phone_drawing.gd")
static func _static_init() -> void:
	if PHONE.requested(): PHONE.apply()

# Render/benchmark harnesses launch with no save. Simulate the same class
# confirmation a player performs before benchmarking active gameplay.
# This is test-only and must not disable the production startup picker.
static func enter_game(world: Node, job: String = "기사") -> bool:
	var hud: Node = world.get_node_or_null("HUD")
	if hud == null:
		return false
	# The older benchmark baseline has no class picker, so proceed directly.
	if not hud.has_method("open_class_selection"):
		return true
	if not bool(hud.get("class_picker_initial")):
		if str(world.get("job_class"))==job: return true
		# A save or already-entered session uses the same class window from the
		# menu; the requested bow/mage capture must not silently keep a knight.
		hud.call("open_class_selection",false)
	var window: Control = hud.get("workspace") as Control
	if window == null:
		return false
	var selected: Button = window.find_child("Class_"+job,true,false) as Button
	var confirm: Button = window.find_child("ClassConfirm",true,false) as Button
	if selected == null or confirm == null:
		return false
	selected.pressed.emit()
	# With the original pack the class window also needs a gender (source
	# appearance): pick the first one that class allows.
	if confirm.disabled:
		for gender: Node in window.find_children("Gender_*","Button",true,false):
			if gender is Button and not (gender as Button).disabled:
				(gender as Button).pressed.emit()
				break
	if confirm.disabled:
		return false
	confirm.pressed.emit()
	_show_class_body(world, job)
	return not bool(hud.get("class_picker_initial")) and str(world.get("job_class")) == job

## The class window (used only without a character of the lobby) sets the class
## after the gender, so the player kept the body of the class before it and
## pictures of a chosen 요정 or 마법사 showed the male knight. A lobby character
## gets its own body from its save. Nothing is done when the body already fits.
static func _show_class_body(world: Node, job: String) -> void:
	if not world.has_method("_apply_transform_visual") or str(world.get("job_class")) != job: return
	var player: Node = world.get("player") as Node
	if player == null: return
	var context: Dictionary = world.call("_source_visual_context")
	var shown: Dictionary = player.get("source_visual_context")
	if shown.get("class_id") == context.class_id and shown.get("gender_id") == context.gender_id: return
	world.call("_apply_transform_visual", world.get("equipped_catalog").get("변신", {}))

## Allow the original map its existing budget. Once Main has completed boot
## and reported a failure, waiting more frames cannot open the source map.
static func wait_for_aden_source(tree: SceneTree, world: Node) -> void:
	for frame: int in 900:
		await tree.process_frame
		if world.current523_aden_source_active(): return
		if world._boot_loading_finished and world.loading_readiness().get("failed", false): return

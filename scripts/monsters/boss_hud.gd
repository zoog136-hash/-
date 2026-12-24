extends CanvasLayer
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")

var panel: PanelContainer
var title: Label
var bar: ProgressBar
var controller: Node
## Boss slots of the controller's list. Scanning every slot (1,579 on
## aden_world) each frame only to find the few boss ones cost ~0.3 ms per PC
## frame. Rebuilt when the slot list is replaced or resized.
var _boss_cache: Array[Dictionary] = []
var _boss_source: Array = []
var _boss_source_size: int = -1

func _boss_slots() -> Array[Dictionary]:
	var source: Array = controller.slots
	if not is_same(source, _boss_source) or source.size() != _boss_source_size or (not source.is_empty() and not is_same(source[0], _boss_first)):
		_boss_source = source
		_boss_source_size = source.size()
		_boss_first = source[0] if not source.is_empty() else null
		_boss_cache.clear()
		for slot: Dictionary in source:
			if str(slot.region.get("mode","")) == "boss": _boss_cache.append(slot)
	return _boss_cache
var _boss_first: Variant = null

## Half of the first design (panel 492, bar 460 x 18, name 19), user 2026-12-24:
## at full size it covered the boss's own name and original mark. The place
## (top centre, y 98) and the look are unchanged.
const BAR_SIZE := Vector2(230, 11)
const NAME_SIZE := 15
const PERCENT_SIZE := 9
const TOP := 98.0

func _ready() -> void:
	layer = 13
	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("20151ee8")
	style.border_color = Color("bc8758")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 1
	style.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel",style)
	# Anchored once: a longer name or another screen size re-centres it alone.
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_top = TOP
	add_child(panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation",0)
	panel.add_child(column)
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color",Color("f5d49c"))
	title.add_theme_font_size_override("font_size",NAME_SIZE)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)
	bar = ProgressBar.new()
	bar.custom_minimum_size = BAR_SIZE
	bar.add_theme_font_size_override("font_size",PERCENT_SIZE)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("c74657")
	bar.add_theme_stylebox_override("fill",fill)
	column.add_child(bar)
	panel.hide()

func _process(_delta: float) -> void:
	if not is_instance_valid(controller): return
	var nearest: TwilightMonster = null
	var near: int = 0
	var distance: float = 1000.0
	for slot: Dictionary in _boss_slots():
		var monster: TwilightMonster = slot.monster as TwilightMonster if is_instance_valid(slot.monster) else null
		if not is_instance_valid(monster) or monster.dead: continue
		var d: float = monster.global_position.distance_to(controller.world.player.global_position)
		if d < 1000.0: near += 1
		if d < distance: distance = d; nearest = monster
	# The boss the player chose comes first (raid 군왕 share one spot); it also
	# names a boss a stone brought, whose slot is not a boss slot.
	var chosen: Variant = controller.world.get("selected_monster") if is_instance_valid(controller.world) else null
	if is_instance_valid(chosen) and chosen is TwilightMonster and not chosen.dead and chosen.shows_boss_marker(): nearest = chosen
	# Read by the frame record of a slow frame; nothing is written otherwise.
	if near > 0: FRAME_HITCH.count_untrailed("boss.near", near)
	_present(nearest)

## Writes only what changed; the container lays itself out on a new name.
func _present(boss: TwilightMonster) -> void:
	var shown: bool = is_instance_valid(boss)
	if panel.visible != shown: panel.visible = shown
	if not shown: return
	var caption: String = boss.monster_name + (" · 격노" if boss.hp*2<boss.max_hp else "")
	if title.text != caption: title.text = caption
	if bar.max_value != boss.max_hp: bar.max_value = boss.max_hp
	if bar.value != boss.hp: bar.value = boss.hp

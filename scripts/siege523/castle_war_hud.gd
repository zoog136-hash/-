extends PanelContainer
## The 켄트 성 공성전 status strip: shown on every map while the siege runs
## (castle_war.gd makes and refreshes it once a second). Above all it tells a
## holder who left the castle how long the crown still waits (user decision
## 2026-12-23). Plain text, no picture; it takes no touch. With the original
## siege time bar on the screen (source_main_siege_hud.gd) it stands below it
## and leaves out what the bar tells: the original has no words for the walls
## and for the crown of a holder who is away.
signal second
const UI = preload("res://scripts/ui/renewal_theme.gd")
const TOP: float = 64.0
const BELOW_BAR: float = 96.0
## Panels of the same place; the strip goes below them.
const NEIGHBOURS: Array[String] = ["Orim523Hud","EscarosArtifacts"]
var _status: Label
var _away: Label

func _init() -> void:
	name = "KentWarHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_status = _line(box,"KentWarStatus",14,Color("f0e6d2"))
	_away = _line(box,"KentWarAway",16,Color("ff6b5e"))
	hide()
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(func() -> void: if visible: second.emit())
	add_child(timer)

func _line(box: Node, title: String, font: int, color: Color) -> Label:
	var line: Label = UI.label("",font,color)
	line.name = title
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_color_override("font_shadow_color",Color.BLACK)
	box.add_child(line)
	return line

## Whether the original time bar's place is free of the panels above.
static func room(hud: Node) -> bool:
	return hud != null and not NEIGHBOURS.map(hud.get_node_or_null).any(func(panel: Variant) -> bool: return panel is Control and panel.visible)

## `boss`: the boss HP bar of the same place (boss_hud.gd), or null.
func show_status(now: Dictionary, dead: bool, boss: Control = null, bar: bool = false) -> void:
	visible = not now.is_empty()
	if not visible: return
	# The death screen (z 4000) must not hide how long the crown waits.
	z_index = 4001 if dead else 10
	var top: float = BELOW_BAR if bar else TOP
	for panel: Variant in NEIGHBOURS.map(get_parent().get_node_or_null)+[boss]:
		if panel is Control and panel.visible: top = maxf(top,panel.position.y+panel.size.y+4.0)
	# No size of its own: as wide and high as the words, around the middle.
	offset_left = 0; offset_right = 0; offset_top = top; offset_bottom = top
	_status.text = str(now.walls) if bar else "%s 공성전 · 남은 시간 %s\n%s · %s" % [now.name,now.left,now.crown,now.walls]
	_away.visible = not str(now.away).is_empty()
	_away.text = "3분 안에 돌아오지 않으면 면류관을 빼앗깁니다 · 남은 시간 %s" % now.away

extends PanelContainer
## Drives the original screen of a running 오림의 흔적 on every
## dungeon_play.changed: the run screen (source_orim_run_hud), the minimap
## timers and the card choice (source_main_orim_skill_window). Without the
## original UI pack this panel itself is the screen: hero HP, Orim level and
## experience, owned skills, the skill cards and their reroll as plain controls.
var world: Node
var status: Label
var cards: HBoxContainer
var reroll_button: Button
var minimap := preload("res://scripts/ui/original_ui/source_orim_minimap_timers.gd").new()

func _exit_tree() -> void:
	minimap.close()

func configure(owner: Node) -> void:
	world = owner
	name = "Orim523Hud"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = 64
	custom_minimum_size = Vector2(600,0)
	var box := VBoxContainer.new()
	add_child(box)
	status = Label.new()
	status.name = "Orim523Status"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	cards = HBoxContainer.new()
	cards.name = "Orim523Cards"
	box.add_child(cards)
	reroll_button = Button.new()
	reroll_button.name = "Orim523Reroll"
	reroll_button.pressed.connect(func() -> void:
		var result: Dictionary = world.dungeon_play.reroll()
		if not result.get("ok",false): world.hud.show_message(str(result.get("reason","다시 고르기 실패")))
		refresh())
	box.add_child(reroll_button)
	world.dungeon_play.changed.connect(refresh)
	refresh()

func refresh() -> void:
	if not is_instance_valid(world): return
	var info: Dictionary = world.dungeon_play.orim_status()
	var running: bool = not info.is_empty() and str(world.dungeon_play.state.active.get("status",""))=="active"
	var controller: Variant = world.hud.get("original_main_ui_controller") if world.get("hud") != null else null
	minimap.update(controller,world.dungeon_play,int(Time.get_unix_time_from_system()))
	var native: bool = false
	var screen: bool = false
	if is_instance_valid(controller) and controller.has_method("show_orim_run"):
		screen = bool(controller.show_orim_run(world,info if running else {}).get("handled",false))
		native = bool(controller.show_orim_skill_choice(world).get("handled",false))
	# The picked item's own box lies above every original window.
	if native and is_instance_valid(world.loot_pickup.overlay) and world.loot_pickup.overlay.visible: world.loot_pickup.cancel()
	visible = running and not (screen and (native or (info.cards as Array).is_empty()))
	if not visible: return
	status.visible = not screen
	var skills: Array[String] = []
	for skill: Dictionary in info.skills: skills.append("%s Lv%d" % [str(skill.name),int(skill.level)])
	status.text = "오림의 흔적 · %s HP %d/%d · 오림 Lv %d (%d/%d) · %s\n스킬: %s" % [str(info.hero),int(info.hp),int(info.max),int(info.level),int(info.exp),int(info.next),str(info.land),", ".join(skills)]
	if native:
		cards.visible = false
		reroll_button.visible = false
		return
	var signature: String = JSON.stringify(info.cards)
	if cards.get_meta("signature","")!=signature:
		cards.set_meta("signature",signature)
		for child: Node in cards.get_children(): child.queue_free()
		for card: Dictionary in info.cards:
			var button := Button.new()
			button.name = "Orim523Card_%d" % int(card.group)
			button.text = "%s\n[%s]" % [str(card.name),str(card.type)]
			button.tooltip_text = str(card.desc)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.custom_minimum_size.y = 56
			var group: int = int(card.group)
			button.pressed.connect(func() -> void:
				var result: Dictionary = world.dungeon_play.choose_skill(group)
				world.hud.show_message(("스킬 습득: "+str(result.get("name",""))) if result.get("ok",false) else str(result.get("reason","")))
				refresh())
			cards.add_child(button)
	cards.visible = not (info.cards as Array).is_empty()
	reroll_button.visible = cards.visible and int(info.reroll_cost)>0
	reroll_button.text = "다시 고르기 (%d회째 · 비용 %d)" % [int(info.rerolls)+1,int(info.reroll_cost)]

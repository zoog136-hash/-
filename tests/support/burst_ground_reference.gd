extends TwilightGroundLootManager
## bd59e5ec reference probes. Keep the live owner, roll, flight, floor,
## input, grant and save paths shared with the candidate.

class PriorButton extends TwilightGroundLoot:
	func configure_source_ground(request: Dictionary) -> void:
		super.configure_source_ground(request)
		source_ground_label = Label.new()
		source_ground_label.text = ""
		source_ground_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		source_ground_label.position = Vector2(20,46)
		source_ground_label.add_theme_font_size_override("font_size",10)
		add_child(source_ground_label)
		source_ground_label.visible = not body_drawn()

	func name_rect() -> Rect2:
		for label: Label in [source_name_label, fallback_name_label]:
			if not is_instance_valid(label) or not label.is_visible_in_tree() or label.text.is_empty(): continue
			var font: Font = label.get_theme_font("font")
			var font_size: int = label.get_theme_font_size("font_size")
			var text_width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x if font != null else label.size.x
			var local := Rect2(Vector2((label.size.x - text_width) * 0.5, 0), Vector2(text_width, label.size.y))
			return label.get_global_transform_with_canvas() * local
		return Rect2()


func _floor_button() -> TwilightGroundLoot:
	return PriorButton.new()

func _legacy_title(item: Dictionary, item_name: String, _identity: int) -> String:
	return IDENTITY.display_name(item,item_name)

func _find_spot(origin: Vector2) -> Vector2:
	for ring: int in range(17):
		for side: int in range(1 if ring == 0 else 16):
			var point: Vector2 = origin + Vector2.from_angle(float(side) * TAU / 16.0) * float(ring * 38)
			if bool(world.call("_is_walkable_world", point)) and not _occupied(point):
				return point
	var cell: Vector2i = world.call("_nearest_walkable_cell", world.call("_world_to_cell", origin))
	var fallback: Vector2 = world.call("_cell_to_world", cell)
	return fallback if bool(world.call("_is_walkable_world", fallback)) and not _occupied(fallback) else Vector2.INF

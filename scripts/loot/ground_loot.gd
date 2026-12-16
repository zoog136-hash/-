extends Button
class_name TwilightGroundLoot

const VISUAL = preload("res://scripts/loot/drop_visual.gd")
const GROUND_SOURCE_VIEW = preload("res://scripts/loot/current523_ground_source_view.gd")
const DROP_EFFECT = preload("res://scripts/loot/current523_ground_drop_effect.gd")
const GRADE = preload("res://scripts/loot/current523_item_grade.gd")
const FIELD_CAMERA = preload("res://scripts/maps/field_camera_scale.gd")
const SOURCE_IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const NAME_CARD = preload("res://scripts/ui/original_ui/source_name_card.gd")
## TWILIGHT 근사: where the client puts an item's name card is not in the
## tables. The card node sits where the floor name has been since 2026-11
## (36 px above the floor point, centred), the original text 8 design px
## above it.
## Fallback card anchor when no item picture is drawn yet: 26px above the
## drop point (visual at (28,36)), the old fixed anchor.
const NAME_CARD_ANCHOR := Vector2(28, 10)
## Gap between the picture's top edge and the card bottom, in design px
## (NameCardLayout Text_NameCard y 8 minus the text lift; TWILIGHT 해석).
const NAME_PICTURE_GAP := 2.0
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
## TWILIGHT 근사 (user report 2026-12-10, "바닥 아이템이 이상하게 보임"): an item
## whose original ItemClass has no floor picture (SpriteID 0, e.g. most
## selection/reward boxes) shows its original inventory icon instead (user
## 2026-11-20: never invisible). That icon is a 64 px tile on an opaque black
## ground; drawn whole at 32 px it lay as a black square twice the size of
## the floor pictures. Only the icon itself is drawn: the black ground that
## touches the tile edge becomes transparent (the icon's own dark pixels stay),
## cropped to the icon and scaled so its longer side is the mean longer side
## of the original floor pictures (222 drawn native items measured on actual
## Main: mean 19.2 x 13.9, median 15 x 11 world px).
const FALLBACK_ICON_SIDE := 19.0
## Edge-connected pixels at most this bright (0..255 per channel) are the tile ground.
const FALLBACK_GROUND_MAX := 12
const FALLBACK_CACHE_LIMIT := 64
static var _floor_icons: Dictionary = {}
## Names of nearby drops are lifted by whole lines until they no longer
## overlap (TWILIGHT 근사: every drop keeps its own name over it, as the
## original; the original stacking rule is not in the tables).
var name_lift: float = 0.0
## Holds the name labels; hidden by 설정 > 출력 > 드롭 아이템 이름 출력.
var name_card: Node2D
var source_drop_effect: Node2D
var source_name_label: Label
var loot_id: String = ""
var visible_since: int = 0
var visual: TwilightDropVisual
var source_ground_view: Node2D
var source_ground_label: Label
var source_ground_status: Dictionary = {}
## Original inventory icon (ItemClass IconID) used when no original floor body
## can be drawn, so a dropped item is never an invisible floor record.
var fallback_icon: Texture2D
var fallback_icon_source: Callable
var fallback_sprite: Sprite2D
var fallback_icon_scene: TextureRect
var fallback_name_label: Label
var _name_font: FontFile

func configure(record: Dictionary, icon: Texture2D, slot: String, source_ground: Dictionary = {}, inventory_icon: Callable = Callable(), name_font: FontFile = null) -> void:
	fallback_icon_source = inventory_icon
	_name_font = name_font
	loot_id = str(record["id"])
	name = "GroundLoot_" + loot_id
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(56, 52)
	size = custom_minimum_size
	position = Vector2(float(record["position"][0]), float(record["position"][1])) - Vector2(28, 36)
	z_index = 20
	visible_since = Time.get_ticks_msec()
	for key: String in ["id", "item_name", "grade", "quantity"]:
		set_meta(key, record[key])
	set_meta("world_position", Vector2(float(record["position"][0]), float(record["position"][1])))
	tooltip_text = "%s ×%d" % [preload("res://scripts/ui/source523_item_identity.gd").plain_text(str(record["item_name"])), record["quantity"]]
	var empty := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "focus"]:
		add_theme_stylebox_override(state, empty)
	visual = VISUAL.new()
	visual.position = Vector2(28, 36)
	visual.configure(str(record["grade"]), null if source_ground.get("required",false) else icon, slot)
	visual.source_missing=not source_ground.get("required",false) and icon==null and record.get("item_record") is Dictionary and preload("res://scripts/cards/source_awakening_items.gd").recognized(record.item_record)
	if visual.source_missing:
		pass # No developer text on the floor (2026-11-20); the slot stays empty.
	add_child(visual)
	if source_ground.get("required",false): configure_source_ground(source_ground)
	else: _refresh_fallback()

func configure_source_ground(request: Dictionary) -> void:
	if not request.get("required",false) or not is_instance_valid(visual): return
	set_meta("source_display_name",str(request.get("display_name","")))
	# Keep the existing grade beam, selection ring and Button hit target. The
	# source item body comes only from ItemClass.SpriteID in the pinned SP2 bank.
	visual.source_missing = true
	visual.procedural_beam = false
	visual.set_process(false)
	visual.texture = null
	if is_instance_valid(visual.source_icon):
		visual.source_icon.queue_free()
		visual.source_icon = null
	visual.queue_redraw()
	if is_instance_valid(source_ground_view): source_ground_view.free()
	# Phone attribution of drop.view_configure (SP2 floor body, body action,
	# drop effect, fallback icon/name).
	var started: int = FRAME_HITCH.now()
	source_ground_view = GROUND_SOURCE_VIEW.new()
	visual.add_child(source_ground_view)
	var configured: bool = source_ground_view.call("configure_ground_source",request.get("original_item",{}),request.get("source_bank_context",{}),request.get("source_binding",{}),request.get("source_owner_context",{}),loot_id)
	source_ground_status = source_ground_view.get("selection_status").duplicate(true)
	started = FRAME_HITCH.detail_next("drop.ground_static", started)
	if not configured and source_ground_status.get("reason") == "current523_ground_original_member_and_renderer_role_unresolved":
		var body := DROP_EFFECT.new()
		visual.add_child(body)
		if body.configure_body(request.get("original_item",{}),request.get("source_bank_context",{})):
			configured = true
			source_ground_status = {"ok":true,"status":"selected_body_action","sprite_id":body.status.sprite_id,"action":body.status.action,"basis":body.status.basis,"static_picture_status":source_ground_status.get("static_picture_status",{})}
		else:
			source_ground_status["body_action_status"] = body.status.duplicate(true)
			body.queue_free()
		started = FRAME_HITCH.detail_next("drop.ground_body_action", started)
	# The pending label had no text, texture or input. Keep the actual
	# name, original effect and fallback controls on this same button.
	started = FRAME_HITCH.now()
	_configure_source_presentation(request)
	started = FRAME_HITCH.detail_next("drop.ground_effect", started)
	source_ground_view.connect("source_status_changed",_on_source_ground_status)
	_refresh_fallback()
	FRAME_HITCH.detail("drop.ground_fallback", started)

## Original drop effect behind the item body, and the item name over it in
## the original grade color (Grade.ColorID -> ColorTable). Nothing is shown
## in place of a missing original effect or color.
func _configure_source_presentation(request: Dictionary) -> void:
	var original: Dictionary = request.get("original_item",{})
	if is_instance_valid(source_drop_effect): source_drop_effect.free()
	source_drop_effect = DROP_EFFECT.new()
	source_drop_effect.z_index = -1
	visual.add_child(source_drop_effect)
	visual.move_child(source_drop_effect,0)
	source_drop_effect.configure(original,request.get("source_bank_context",{}))
	set_meta("source_drop_effect",source_drop_effect.status.duplicate(true))
	var color: Dictionary = GRADE.color_info({"source_grade_id":original.get("GradeID")})
	var title: String = str(get_meta("source_display_name",""))
	set_meta("source_name_color",color.duplicate(true))
	if title.is_empty() or not color.get("ok",false):
		if is_instance_valid(source_name_label): source_name_label.hide()
		return
	if not is_instance_valid(source_name_label):
		source_name_label = Label.new()
		source_name_label.name = "SourceItemName"
		_name_card().add_child(source_name_label)
	source_name_label.text = title if int(get_meta("quantity",1)) <= 1 else "%s (%d)" % [title,int(get_meta("quantity",1))]
	NAME_CARD.style(source_name_label, _name_font, color.color)
	source_name_label.show()
	_place_item_names()

func _on_source_ground_status(status: Dictionary) -> void:
	source_ground_status = status.duplicate(true)
	_refresh_fallback()

## True when the floor shows a picture of the item (original floor body or an
## original texture on the visual).
func body_drawn() -> bool:
	if not is_instance_valid(visual): return false
	if visual.texture != null and not visual.source_missing: return true
	return source_ground_status.get("ok",false) == true or source_ground_status.get("status") == "selected_body_action"

## An item whose original floor body cannot be drawn (no ItemClass row for a
## legacy catalog name, a missing SP2 sprite ...) still shows its original
## inventory icon and its name, so the floor record can be seen and picked up
## (user 2026-11-20: "바닥에 안떨어지고 삭제되고").
func _refresh_fallback() -> void:
	var drawn: bool = body_drawn()
	if not drawn and fallback_icon == null and fallback_icon_source.is_valid():
		var resolved: Variant = fallback_icon_source.call()
		fallback_icon_source = Callable()
		if resolved is Dictionary and resolved.get("route") == "source523_images":
			fallback_icon = resolved.get("texture") as Texture2D
			if resolved.get("reason") == "unsupported_csb": _mount_fallback_icon_scene(resolved)
	if not drawn and fallback_icon != null and not is_instance_valid(fallback_sprite) and is_instance_valid(visual):
		fallback_sprite = Sprite2D.new()
		fallback_sprite.name = "InventoryIconFallback"
		fallback_sprite.texture = floor_icon(fallback_icon)
		fallback_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var size: Vector2 = fallback_sprite.texture.get_size()
		var scale_factor: float = FALLBACK_ICON_SIDE / maxf(size.x,size.y) if size.x > 0 and size.y > 0 else 1.0
		fallback_sprite.scale = Vector2.ONE * scale_factor
		# Bottom of the icon on the drop point, like a floor picture.
		fallback_sprite.position = Vector2(0, 2.0 - size.y * scale_factor * 0.5)
		visual.add_child(fallback_sprite)
	if is_instance_valid(fallback_sprite): fallback_sprite.visible = not drawn
	if is_instance_valid(fallback_icon_scene):
		fallback_icon_scene.visible = not drawn
		fallback_icon_scene.process_mode = Node.PROCESS_MODE_DISABLED if drawn else Node.PROCESS_MODE_INHERIT
	var named: bool = is_instance_valid(source_name_label) and source_name_label.visible
	if not drawn and not named and not is_instance_valid(fallback_name_label):
		fallback_name_label = Label.new()
		fallback_name_label.name = "FloorItemName"
		var title: String = str(get_meta("source_display_name",""))
		if title.is_empty(): title = preload("res://scripts/ui/source523_item_identity.gd").plain_text(str(get_meta("item_name","")))
		var quantity: int = int(get_meta("quantity",1))
		fallback_name_label.text = title if quantity <= 1 else "%s (%d)" % [title,quantity]
		NAME_CARD.style(fallback_name_label, _name_font, VISUAL.grade_color(str(get_meta("grade","일반"))))
		_name_card().add_child(fallback_name_label)
	if is_instance_valid(fallback_name_label): fallback_name_label.visible = not drawn and not named
	_place_item_names()

func _mount_fallback_icon_scene(info: Dictionary) -> void:
	var icon := TextureRect.new()
	icon.name = "InventoryIconSceneFallback"
	# Animated original icon scenes keep their own drawing; same floor size.
	icon.position = Vector2(-FALLBACK_ICON_SIDE * 0.5, 2.0 - FALLBACK_ICON_SIDE)
	icon.size = Vector2(FALLBACK_ICON_SIDE, FALLBACK_ICON_SIDE)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visual.add_child(icon)
	var mounted: Dictionary = SOURCE_IMAGES.attach_original_icon(icon,info,{}, {"usage":"ground","trigger":"ground_inventory_icon_fallback"})
	if mounted.get("ok",false): fallback_icon_scene = icon
	else: icon.queue_free()

## Card anchor over the item picture that is shown now (original floor body,
## body action or inventory icon fallback): centred on the drop point, just
## above the picture's top edge. Pictures smaller than the old fixed anchor
## keep it, so short items do not pull the name into the drop effect.
func name_card_anchor() -> Vector2:
	var top: float = _picture_top()
	if is_nan(top): return NAME_CARD_ANCHOR
	return Vector2(NAME_CARD_ANCHOR.x, minf(NAME_CARD_ANCHOR.y, top - NAME_PICTURE_GAP))

func _picture_top() -> float:
	if not is_instance_valid(visual): return NAN
	var rects: Array[Rect2] = []
	if body_drawn():
		if is_instance_valid(source_ground_view):
			for child: Node in source_ground_view.get_children():
				if child is Sprite2D and String(child.name) == "StaticBody" and child.texture != null:
					rects.append(child.get_global_transform() * child.get_rect())
		for child: Node in visual.get_children():
			if child is DROP_EFFECT and child != source_drop_effect and is_instance_valid(child.visual) and child.visual.has_method("displayed_body_bounds"):
				var bounds: Rect2 = child.visual.displayed_body_bounds()
				if bounds.has_area(): rects.append(bounds)
		if not visual.source_missing and visual.texture != null:
			rects.append(visual.get_global_transform() * Rect2(-16, -28, 32, 32)) # drop_visual._draw
	else:
		if is_instance_valid(fallback_sprite) and fallback_sprite.texture != null:
			rects.append(fallback_sprite.get_global_transform() * fallback_sprite.get_rect())
		if is_instance_valid(fallback_icon_scene):
			rects.append(fallback_icon_scene.get_global_rect())
	if rects.is_empty(): return NAN
	var top: float = INF
	var inverse: Transform2D = get_global_transform().affine_inverse()
	for rect: Rect2 in rects:
		top = minf(top, (inverse * rect).position.y)
	return top

func _place_item_names() -> void:
	var anchor: Vector2 = name_card_anchor() - Vector2(0, name_lift)
	for label: Label in [source_name_label, fallback_name_label]:
		if is_instance_valid(label): FIELD_CAMERA.keep_screen_size(label, NAME_CARD.place(label, anchor))

## The original inventory icon without its black tile ground, cropped to the
## icon (cached per source texture; at most FALLBACK_CACHE_LIMIT kept).
static func floor_icon(texture: Texture2D) -> Texture2D:
	if texture == null: return texture
	var key: int = texture.get_instance_id()
	var cached: Variant = _floor_icons.get(key)
	if cached is Array and is_instance_valid(cached[0]) and cached[0] == texture: return cached[1]
	var image: Image = texture.get_image()
	if image == null or image.is_empty(): return texture
	image = image.duplicate()
	if image.is_compressed() and image.decompress() != OK: return texture
	image.convert(Image.FORMAT_RGBA8)
	var width: int = image.get_width()
	var height: int = image.get_height()
	var data: PackedByteArray = image.get_data()
	var cleared := PackedByteArray()
	cleared.resize(width * height)
	var stack := PackedInt32Array()
	for x: int in width:
		stack.append(x)
		stack.append((height - 1) * width + x)
	for y: int in height:
		stack.append(y * width)
		stack.append(y * width + width - 1)
	while not stack.is_empty():
		var at: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if cleared[at] != 0: continue
		var offset: int = at * 4
		if maxi(data[offset], maxi(data[offset + 1], data[offset + 2])) > FALLBACK_GROUND_MAX: continue
		cleared[at] = 1
		data[offset + 3] = 0
		var x: int = at % width
		if x > 0: stack.append(at - 1)
		if x < width - 1: stack.append(at + 1)
		if at >= width: stack.append(at - width)
		if at < (height - 1) * width: stack.append(at + width)
	var cleaned := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, data)
	var used: Rect2i = cleaned.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0: return texture
	var result: Texture2D = ImageTexture.create_from_image(cleaned.get_region(used))
	if _floor_icons.size() >= FALLBACK_CACHE_LIMIT: _floor_icons.clear()
	_floor_icons[key] = [texture, result]
	return result

# Multiple neighbours can test the same label during one burst. Reuse
# only its shaped width. Position, camera transform, visibility, and
# label box are always live (including every lift within spread_name).
var _width_frame := -1
var _width_text := ""
var _width_font: Font
var _width_size := 0
var _text_width := 0.0

## Screen rectangle of the shown name text, or an empty rect.
func name_rect() -> Rect2:
	for label: Label in [source_name_label, fallback_name_label]:
		if not is_instance_valid(label) or not label.is_visible_in_tree() or label.text.is_empty(): continue
		var font: Font = label.get_theme_font("font")
		var font_size: int = label.get_theme_font_size("font_size")
		var frame := Engine.get_process_frames()
		if _width_frame != frame or _width_font != font or _width_size != font_size or _width_text != label.text:
			_width_frame = frame
			_width_font = font
			_width_size = font_size
			_width_text = label.text
			if font != null: _text_width = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var text_width := _text_width if font != null else label.size.x
		var local := Rect2(Vector2((label.size.x - text_width) * 0.5, 0), Vector2(text_width, label.size.y))
		return label.get_global_transform_with_canvas() * local
	return Rect2()

## Lifts this name by whole lines while it overlaps one of `others`.
func spread_name(others: Array) -> void:
	var rect: Rect2 = name_rect()
	if not rect.has_area(): return
	var label: Label = source_name_label if is_instance_valid(source_name_label) and source_name_label.visible else fallback_name_label
	var line: float = label.size.y * 0.8 if is_instance_valid(label) else 12.0
	for step: int in 8:
		var hit: bool = false
		for other: Rect2 in others:
			if other.grow(-1.0).intersects(rect): hit = true; break
		if not hit: return
		name_lift += line
		_place_item_names()
		rect = name_rect()

func _name_card() -> Node2D:
	if not is_instance_valid(name_card):
		name_card = Node2D.new()
		name_card.name = "NameCard"
		name_card.visible = OPTION_PREFS.drop_item_names()
		add_child(name_card)
	return name_card

## 설정 > 출력 > 드롭 아이템 이름 출력 (Option_Tab_Etc Panel_DropItem).
func set_name_shown(shown: bool) -> void:
	if is_instance_valid(name_card): name_card.visible = shown

func set_selected(value: bool) -> void:
	visual.selected = value
	visual.queue_redraw()

func _gui_input(event: InputEvent) -> void:
	# Native touch is independent of desktop mouse emulation.
	if event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed and not event.canceled:
			pressed.emit()
		accept_event()

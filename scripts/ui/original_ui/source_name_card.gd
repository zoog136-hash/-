extends RefCounted
## The original 523 overhead name text: UI/OverheadScene.csb holds one name
## card, UI/Overhead/NameCardLayout.csb (SHA-256 1daae55a…b46), whose only
## child is Text_NameCard:
##   font Font/font_B.ttf, fontSize 18, outlineEnabled 1, outlineSize 1,
##   outlineColor ARGB(255, 26, 26, 26), shadowEnabled 0, no background,
##   hAlignment centre, anchorPoint (0.5, 0), position (0, 8).
## OverheadScene's root is 1200 x 675 design pixels; TWILIGHT's viewport is
## 720 high, so one design pixel is 720 / 675 screen pixels.
## The Overhead folder has no item-specific card, so floor item names use
## this same card (TWILIGHT 해석: the client's choice of card per object
## kind is code, not data). The text colour stays the caller's (an item's
## Grade.ColorID -> ColorTable value, a name state's colour, ...).
## World-space labels keep their on-screen size under the field camera
## (field_camera_scale.keep_screen_size), so the sizes here are screen
## pixels at the 720-high viewport.
const MEMBER := "UI/Overhead/NameCardLayout.csb"
const MEMBER_SHA256 := "1daae55a34ecaf7bb57115973df9319b9fb010ed90fb5cbc370f370622b88b46"
const FONT_PATH := "Font/font_B.ttf"
const DESIGN_HEIGHT := 675.0
const VIEWPORT_HEIGHT := 720.0
const DESIGN_FONT_SIZE := 18
const DESIGN_OUTLINE_SIZE := 1
const OUTLINE_COLOR := Color8(26, 26, 26, 255)
## Text_NameCard's bottom sits this many design pixels above the card node.
const DESIGN_TEXT_LIFT := 8.0
## Cocos's outlineSize is the FreeType stroke radius (pixels on each side);
## a Godot Label's outline_size draws outline_size / 4 pixels on each side
## (measured with font_B.ttf on the GL renderer: 2 -> 0.5, 4 -> 1, 8 -> 2).
const GODOT_OUTLINE_PER_SIDE_PIXEL := 4
## Wide enough for the longest original item names at this size.
const WIDTH := 280.0

static func design_scale() -> float:
	return VIEWPORT_HEIGHT / DESIGN_HEIGHT

static func font_size() -> int:
	return roundi(DESIGN_FONT_SIZE * design_scale())

static func outline_size() -> int:
	return maxi(1, roundi(DESIGN_OUTLINE_SIZE * design_scale() * GODOT_OUTLINE_PER_SIDE_PIXEL))

static func text_lift() -> float:
	return DESIGN_TEXT_LIFT * design_scale()

## Applies the card's text style to `label` (font only when the original
## font is available; Godot's default font otherwise).
static func style(label: Label, font: FontFile, color: Color) -> void:
	if font != null: label.add_theme_font_override("font", font)
	if not label.is_in_group(GROUP): label.add_to_group(GROUP)
	label.add_theme_font_size_override("font_size", font_size())
	label.add_theme_constant_override("outline_size", outline_size())
	label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 0)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE

## Every card styled here. A card styled before the original UI pack had
## mounted (its font_B not yet readable: the boot, a town or field built
## first) fell back to the theme font (NotoSansKR wght 500), whose glyphs and
## line box differ: on a device above 720 px high it drew the name off its
## stack (user 523.1728 "이름표 위치"). The HUD gives every such card the
## original font once the pack mounts (refont).
const GROUP := "source_name_cards"

## Gives `font` to every card in `tree` still drawn with the fallback font.
## Returns how many cards changed.
static func refont(tree: SceneTree, font: FontFile) -> int:
	if tree == null or font == null: return 0
	var changed: int = 0
	for node: Node in tree.get_nodes_in_group(GROUP):
		var label: Label = node as Label
		if label == null or not is_instance_valid(label): continue
		if label.has_theme_font_override("font") and label.get_theme_font("font") == font: continue
		label.add_theme_font_override("font", font)
		changed += 1
	return changed

## Places `label` so its text's bottom centre is `text_lift()` above
## `card_anchor` (the name card node, local to the label's parent).
## Returns the pivot that keeps that point fixed when scaled.
static func place(label: Label, card_anchor: Vector2) -> Vector2:
	var height: float = ceilf(float(font_size()) * 1.5)
	label.size = Vector2(WIDTH, height)
	label.position = card_anchor - Vector2(WIDTH * 0.5, height + text_lift())
	return Vector2(WIDTH * 0.5, height + text_lift())

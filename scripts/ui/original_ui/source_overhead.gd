extends RefCounted
## Where the original 523 overhead elements sit above an actor.
##
## Original data:
## - UIOverhead (SlotID / Order): slot 4 is the actor's name stack, in this
##   order: SubDesc 1, Status 2, HpMpDetect 3, NpcHpOnly 4, NpcMpOnly 5,
##   NpcHpMp 6, JobName 7, Name 8, NameCardTarget 9, NickName 10,
##   ClanName 11, InfluenceName 12. In slot 14 (marks over the head) the
##   chat bubble (TextChat 102) and emoticon (103) have the highest Order and
##   are drawn topmost, so a higher Order is further from the head
##   (TWILIGHT 해석: the stacking direction is client code; this is the
##   reading consistent with the bubble data). Slot 4 therefore stacks
##   upward from the head: HP bar, job title, name, nickname, clan name.
## - UI/Overhead/NameCard_HPMPLayout.csb: Img_BG anchor (0.5, 0) at y 4,
##   66 x 15 design px (HP and MP bars inside).
## - UI/Overhead/NameCard_HP_Layout_Boss.csb: Img_BG at y 4, 66 x 9.
## - UI/Overhead/NameCardLayout.csb: Text_NameCard anchor (0.5, 0) at y 8,
##   98 x 20 (source_name_card): one name element is 8 + 20 design px.
## - UI/Overhead/NameCard_NickName_Rank.csb: Text_NickName_Rank at y 0,
##   100 x 18, fontSize 16.
## The point the stack starts from is the actor's head: the top of the body
## as it is drawn (original_source_preview.displayed_body_bounds, the
## actor's own SP2 frame). TWILIGHT 근사: the client's own head point is
## code; the drawn body's top is the nearest data we have, read once per
## life from the first drawn pose so the names do not bounce with the
## animation.
const NAME_CARD = preload("res://scripts/ui/original_ui/source_name_card.gd")

## The overhead layer. In the original client the name stack (UIOverhead) is
## UI drawn over the world, so no body, roof or effect covers a name; here it
## was a plain child of the actor and sorted with the bodies (z 0), so a body
## standing lower on screen covered it. TWILIGHT 해석: one absolute layer
## above every world drawing (map objects are below 0, bodies 0-2, attack
## and skill effects up to 20) and below the short-lived damage and status
## numbers (30-40), which are drawn over the names as before.
const LAYER_Z := 25

## Puts an overhead element (and its children) on the overhead layer.
static func lift(item: CanvasItem) -> void:
	if item == null: return
	item.z_as_relative = false
	item.z_index = LAYER_Z

## --- HP bar (UI/Overhead/NameCard_HP_Layout_Boss.csb, SHA-256 of its fill
## picture pinned in HP_INDEX): Img_BG Hud_BossHeadBar_BG.png 66 x 9 and, two
## design pixels inside it, LoadingBar_HP CommonImg/Hud_HeadBar_Hp.png 62 x 5.
## It is the only overhead card with HP and no MP, so ordinary monsters use it
## too (TWILIGHT 해석: UIOverhead lists NpcHpOnly and NpcHpMp; which NPC shows
## which is client code).
const COMPLETE = preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const HP_INDEX := "res://data/ui/current523_overhead_hp_index.json"
const HP_BACK := {"path":"Hud_BossHeadBar_BG.png", "plistFile":"UI_Resource/Atlas_Hud.plist", "resourceType":1}
const HP_FILL := {"path":"CommonImg/Hud_HeadBar_Hp.png", "plistFile":"", "resourceType":0}
const HP_SIZE := Vector2(66.0, 9.0)
const HP_INSET := 2.0
## [background, fill] shared by every bar; read once per UI pack.
static var _hp_styles: Array = []
static var _hp_pack: WeakRef = null

## Draws `bar` with the original pictures. False (the bar keeps its look)
## without them.
static func style_hp_bar(bar: ProgressBar, pack: RefCounted) -> bool:
	if bar == null or pack == null: return false
	if _hp_pack == null or _hp_pack.get_ref() != pack:
		_hp_pack = weakref(pack)
		_hp_styles = _read_hp_styles(pack)
	if _hp_styles.is_empty(): return false
	bar.add_theme_stylebox_override("background", _hp_styles[0])
	bar.add_theme_stylebox_override("fill", _hp_styles[1])
	bar.size = HP_SIZE * NAME_CARD.design_scale()
	return true

static func _read_hp_styles(pack: RefCounted) -> Array:
	var back: Texture2D = pack.texture(HP_BACK) if pack.has_method("texture") else null
	var loose: RefCounted = COMPLETE.open_selected(HP_INDEX)
	var fill: Texture2D = loose.texture(HP_FILL) if loose != null else null
	if back == null or fill == null: return []
	var background := StyleBoxTexture.new()
	background.texture = back
	var bar := StyleBoxTexture.new()
	bar.texture = fill
	# ProgressBar draws the fill over its whole height from the left edge, its
	# width being the two side margins plus the value's share of the rest.
	var inset: float = px(HP_INSET)
	bar.set_expand_margin_all(-inset)
	bar.content_margin_left = inset
	bar.content_margin_right = inset
	return [background, bar]

const HPMP_LIFT := 4.0
const HPMP_HEIGHT := 15.0
const BOSS_HP_HEIGHT := 9.0
## NameCardLayout_BossMonster.csb: Img_Bg 78 x 78 at scale 0.68, centre y 21.5.
const BOSS_MARK_HEIGHT := 48.0
const NAME_HEIGHT := 20.0
const NICKNAME_HEIGHT := 18.0

static func px(design: float) -> float:
	return design * NAME_CARD.design_scale()

## Height of one name-card text element in the stack (its 8 px lift + text).
static func name_step() -> float:
	return px(NAME_CARD.DESIGN_TEXT_LIFT + NAME_HEIGHT)

## Height the HP bar element takes below the name (its 4 px lift + bar).
static func hp_step(boss: bool = false) -> float:
	return px(HPMP_LIFT + (BOSS_HP_HEIGHT if boss else HPMP_HEIGHT))

## The head: local y (in `owner`'s space) of the top of the body `preview`
## draws now, or NAN when nothing is drawn yet.
static func head_y(owner: Node2D, preview: Object) -> float:
	if owner == null or preview == null or not is_instance_valid(preview) or not preview.has_method("displayed_body_bounds"): return NAN
	var bounds: Rect2 = preview.displayed_body_bounds()
	if not bounds.has_area(): return NAN
	return owner.to_local(Vector2(bounds.get_center().x, bounds.position.y)).y

## Places a name-card `label` whose card node is `card_y` (local) on the
## stack and keeps its screen size scaling about the head point `head`.
static func place_name(label: Label, card_y: float, head: float) -> void:
	NAME_CARD.place(label, Vector2(0.0, card_y))
	label.pivot_offset = Vector2(0.0, head) - label.position

extends RefCounted
## The original 523 awakened-card look on a Change_Card_A_<grade> card cell
## (user report 2026-12-05: "카드 보기에서 각성카드들 각성이펙트가 안보여 ...
## 카드컬렉션에서 구분이 안돼 원본참조").
##
## Two original nodes carry it; neither is drawn or substituted here:
## * Change_Card_A_<grade> Panel_Root/Panel_Fx, the card's own hidden effect
##   panel. From 희귀 up it holds the card border light (Fx_Border_Glow
##   Fx_Simbol_01.png @Atlas_Common, Fx_Border_Seet
##   Fx_Seet_CardBorder_White_00.png @Atlas_Z_Fx_Seet_CardBorder_White).
##   Every awakenable card (BuffCardOptionAwakenGroup) and every IsAwaken
##   collection member is 영웅 or higher, so only those prefabs show it.
## * Change_Card_A_Amount Panel/Sp_Awaken, the client's awakened mark
##   (Com_Icn_Awaken.png @Atlas_Common2) laid over the card cell.
## Which panel the client toggles for an awakened card is not in the tables:
## showing Panel_Fx and Sp_Awaken for the awakened state is TWILIGHT 근사
## (docs/original_ui523_approx.md). A pack that lacks either scene or one of
## their textures leaves the card exactly as before (no fallback art).
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const AMOUNT="UI/Change/Change_Card_A_Amount.csb"
## Change_Card_A_Amount: Panel and its Sp_Awaken.
const AMOUNT_PANEL=188
const AWAKEN_MARK=3624
## Change_Card_A_Amount's Panel is placed by its bottom-left corner (62, 71,
## anchor 0.5) while Change_Card_A's Panel_Root is centred on the cell
## origin (0, 0, anchor 0.5): the overlay moves by that difference (y down).
const AMOUNT_ALIGN:=Vector2(-62.0,71.0)
const MARK_NAME="SourceCardAwakenMark"
## Change_Card_A_<grade> Panel_Root/Panel_Fx offsets (data/ui/base508_card_layout.json).
const PANEL_FX={
	"UI/Change/Change_Card_A_Common.csb":3104,"UI/Change/Change_Card_A_Rare.csb":3140,
	"UI/Change/Change_Card_A_Unique.csb":3528,"UI/Change/Change_Card_A_Legend.csb":3528,
	"UI/Change/Change_Card_A_Epic.csb":3524,"UI/Change/Change_Card_A_Myth.csb":3520,
	"UI/Change/Change_Card_A_Sole.csb":3552}
## Spec path of the panel for name-spec card rows (source_main_change_page).
const PANEL_FX_PATH="Panel_Root/Panel_Fx"
## Awakening (BuffCardOptionAwakenGroup) and IsAwaken members start at 영웅.
const GRADES: Array[String]=["영웅","전설","신화","유일"]

static func shows(grade: String) -> bool:
	return grade in GRADES

## The Panel_Fx subtree offsets of `member` when every sprite in it has its
## original texture in `pack`; empty otherwise (the card then stays plain).
static func panel_fx_scope(pack: RefCounted, member: String) -> Array[int]:
	var scope: Array[int]=[]
	if pack==null or not PANEL_FX.has(member):return scope
	if not pack.manifest.get("scenes",{}).has(member):return scope
	var node: Dictionary=Scene._node_at_offset(pack.scene(member).get("nodeTree",{}),int(PANEL_FX[member]))
	if node.get("classname")!="Panel" or _name(node)!="Panel_Fx":return scope
	var found: Array[int]=[]
	if not _textures_ready(pack,node,found):return scope
	return found

## The Change_Card_A_Amount scene with only Sp_Awaken shown, placed on a
## Change_Card_A cell; null when the pack lacks the scene or its texture.
static func mark(pack: RefCounted) -> Node2D:
	if pack==null or not pack.manifest.get("scenes",{}).has(AMOUNT):return null
	var tree: Dictionary=pack.scene(AMOUNT).get("nodeTree",{})
	var panel: Dictionary=Scene._node_at_offset(tree,AMOUNT_PANEL)
	var icon: Dictionary=Scene._node_at_offset(tree,AWAKEN_MARK)
	if _name(panel)!="Panel" or _name(icon)!="Sp_Awaken" or icon.get("classname")!="Sprite":return null
	if pack.texture(icon.get("options",{}).get("fileNameData",{}))==null:return null
	var scene:=Scene.new()
	var built: Dictionary=scene.configure_nodes(pack,AMOUNT,[AMOUNT_PANEL,AWAKEN_MARK],{AWAKEN_MARK:{"visible":true}})
	if not built.get("ok",false):
		scene.free()
		return null
	scene.name=MARK_NAME
	scene.position=AMOUNT_ALIGN
	return scene

## Change_Card_A_Amount Panel/Icon_New (Hud_IconNew.png): the client's NEW
## mark on a card cell. Which cards the client marks and when it clears is not
## in the tables: a card acquired since the window last listed it is TWILIGHT
## 근사 (docs/original_ui523_approx.md).
const NEW_MARK=5268
const NEW_MARK_NAME="SourceCardNewMark"

## The Change_Card_A_Amount scene with only Icon_New shown, placed on a
## Change_Card_A cell; null when the pack lacks the scene or its texture.
static func new_mark(pack: RefCounted) -> Node2D:
	if pack==null or not pack.manifest.get("scenes",{}).has(AMOUNT):return null
	var tree: Dictionary=pack.scene(AMOUNT).get("nodeTree",{})
	var panel: Dictionary=Scene._node_at_offset(tree,AMOUNT_PANEL)
	var icon: Dictionary=Scene._node_at_offset(tree,NEW_MARK)
	if _name(panel)!="Panel" or _name(icon)!="Icon_New" or icon.get("classname")!="Sprite":return null
	if pack.texture(icon.get("options",{}).get("fileNameData",{}))==null:return null
	var scene:=Scene.new()
	var built: Dictionary=scene.configure_nodes(pack,AMOUNT,[AMOUNT_PANEL,NEW_MARK],{NEW_MARK:{"visible":true}})
	if not built.get("ok",false):
		scene.free()
		return null
	scene.name=NEW_MARK_NAME
	scene.position=AMOUNT_ALIGN
	return scene

static func add_new_mark(pack: RefCounted, card: Node2D) -> bool:
	if card==null:return false
	var badge: Node2D=new_mark(pack)
	if badge==null:return false
	card.add_child(badge)
	return true

## Adds the awakened mark to a built card cell; true when it was mounted.
static func add_mark(pack: RefCounted, card: Node2D) -> bool:
	if card==null:return false
	var badge: Node2D=mark(pack)
	if badge==null:return false
	card.add_child(badge)
	return true

static func _name(node: Dictionary) -> String:
	var options: Dictionary=node.get("options",{})
	return str(options.get("widgetOptions",options.get("nodeOptions",options)).get("name",""))

static func _textures_ready(pack: RefCounted, node: Dictionary, found: Array[int]) -> bool:
	found.append(int(node.get("_offset",-1)))
	if node.get("classname")=="Sprite" and pack.texture(node.get("options",{}).get("fileNameData",{}))==null:return false
	for child: Dictionary in node.get("children",[]):
		if not _textures_ready(pack,child,found):return false
	return true

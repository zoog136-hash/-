extends SceneTree
## Shared chrome keeps each original node's authored colour and opacity on its
## StyleBoxTexture. Common_MessageBox SlotBg (6948) is a white radius texture
## that the original tints (15,13,11) at alpha 127; untinted it painted every
## inset (skill detail, selection lists) white under light text.
## Synthetic node tree and texture, no private pack.
const Chrome = preload("res://scripts/ui/original_ui/source_common_chrome.gd")
var checks: int = 0
var failures: Array[String] = []

class FakePack extends RefCounted:
	var manifest_sha256: String = "b".repeat(64)
	var image_texture: Texture2D
	func texture(_reference: Dictionary) -> Texture2D: return image_texture

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SOURCE_COMMON_CHROME_TINT_FAIL: ", label)

func _node(offset: int, color: Array, alpha: float) -> Dictionary:
	return {"_offset":offset,"classname":"ImageView","options":{"capInsets":[9.0,9.0,12.0,12.0],"scale9Enabled":1.0,"fileNameData":{"path":"Img_Bg_Radius5.png","resourceType":1.0},"widgetOptions":{"color":color,"alpha":alpha}}}

func _initialize() -> void:
	var image: Image = Image.create(30, 30, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var pack := FakePack.new()
	pack.image_texture = ImageTexture.create_from_image(image)
	var tree: Dictionary = {"_offset":152,"options":{},"children":[_node(6948,[255.0,15.0,13.0,11.0],127.0),_node(8940,[255.0,255.0,255.0,255.0],255.0),{"_offset":9000,"classname":"ImageView","options":{"fileNameData":{"path":"x.png"},"widgetOptions":{}}}]}
	var well: StyleBoxTexture = Chrome._style(pack, tree, 6948, "fileNameData", 5)
	check(well != null and well.texture == pack.image_texture, "well keeps the original texture")
	check(well != null and well.modulate_color.is_equal_approx(Color8(15, 13, 11, 127)), "well carries the authored (15,13,11) colour at alpha 127")
	check(well != null and well.get_meta("original_ui_source", {}).get("node_offset") == 6948, "well still names its original node")
	var frame: StyleBoxTexture = Chrome._style(pack, tree, 8940, "fileNameData", 8)
	check(frame != null and frame.modulate_color == Color.WHITE, "untinted authored frame stays white")
	var bare: StyleBoxTexture = Chrome._style(pack, tree, 9000, "fileNameData", 8)
	check(bare != null and bare.modulate_color == Color.WHITE, "a node without colour fields is not tinted")
	check(Chrome.authored_color({"options":{"widgetOptions":{"color":[255.0,1.0,2.0],"alpha":10.0}}}) == Color.WHITE, "a malformed colour is ignored")
	var theme := Theme.new()
	Chrome.apply_theme(theme, {"well":well,"frame":frame})
	var listing: StyleBox = theme.get_stylebox("panel", "ItemList")
	check(listing is StyleBoxTexture and (listing as StyleBoxTexture).modulate_color.a < 0.6, "ItemList inset is translucent dark, not opaque white")
	print("SOURCE_COMMON_CHROME_TINT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

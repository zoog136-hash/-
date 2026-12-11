extends SceneTree
## Original bitmap font descriptors (source_bitmap_font_data.gd) parse with
## and without a UTF-8 byte order mark. 523.1683: in the exported game the
## "\\ufeff" string literal compiled to an empty string, the BOM check was
## always true and the first letter of every descriptor was dropped ("info"
## -> "nfo"), so every original bitmap font label (출석체크 Text_day) failed.
## The check now reads the code point; this test also fails if the literal
## form comes back.
const FONT=preload("res://scripts/ui/original_ui/source_bitmap_font_data.gd")
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	var descriptor: String="info face=\"Arial\" size=42 unicode=1\r\ncommon lineHeight=42 base=34 scaleW=128 scaleH=128 pages=1 packed=0\r\npage id=0 file=\"a.png\"\r\nchars count=1\r\nchar id=48 x=0 y=0 width=10 height=10 xoffset=0 yoffset=0 xadvance=10 page=0 chnl=15\r\n"
	var plain: Dictionary=FONT.parse(descriptor.to_utf8_buffer())
	check(plain.get("ok",false) and plain.font_data.info.face=="Arial","a descriptor without a BOM parses: "+str(plain))
	var bom: PackedByteArray=PackedByteArray([0xEF,0xBB,0xBF])
	bom.append_array(descriptor.to_utf8_buffer())
	var marked: Dictionary=FONT.parse(bom)
	check(marked.get("ok",false) and marked.font_data.glyphs.has(48),"a descriptor with a BOM parses: "+str(marked))
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_bitmap_font_data.gd")
	check(not source.contains("begins_with(\"\\ufeff\")") and source.contains("unicode_at(0)==0xFEFF"),"the BOM is tested by code point, not by a string literal")
	print("BITMAP_FONT_BOM_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
